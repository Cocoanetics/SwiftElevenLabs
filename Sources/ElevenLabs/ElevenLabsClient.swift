import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A client for the ElevenLabs REST API.
///
/// The API key comes from the caller and only ever leaves the client in the
/// `xi-api-key` request header. It is not written to logs, and the client's
/// `description`, `debugDescription` and mirror redact it.
///
/// ```swift
/// let client = ElevenLabsClient(apiKey: key)
/// let speech = try await client.textToSpeech(TextToSpeechRequest(text: "Hello", voiceID: "JBFqnCBsd6RMkjVDRZzb"))
/// ```
public struct ElevenLabsClient: Sendable {
	/// The production API endpoint.
	public static let defaultBaseURL = URL(string: "https://api.elevenlabs.io")!

	private let apiKey: String

	/// The root every endpoint path is appended to.
	public let baseURL: URL

	/// The session requests are sent through. Tests pass one with a stub `URLProtocol`.
	public let session: URLSession

	/// How 429 and 5xx responses are retried.
	public let retryPolicy: RetryPolicy

	/// Creates a client.
	///
	/// - Parameters:
	///   - apiKey: Your ElevenLabs API key. The library never reads it from a file or the environment.
	///   - baseURL: The API root; change it for a proxy or a regional endpoint.
	///   - session: The URL session to send requests through.
	///   - retryPolicy: How rate-limited and server-error responses are retried.
	public init(
		apiKey: String,
		baseURL: URL = ElevenLabsClient.defaultBaseURL,
		session: URLSession = .shared,
		retryPolicy: RetryPolicy = .default
	) {
		self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
		self.baseURL = baseURL
		self.session = session
		self.retryPolicy = retryPolicy
	}
}

// MARK: - Redaction

extension ElevenLabsClient: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
	public var description: String {
		"ElevenLabsClient(baseURL: \(baseURL.absoluteString), apiKey: <redacted>)"
	}

	public var debugDescription: String {
		description
	}

	public var customMirror: Mirror {
		Mirror(self, children: ["baseURL": baseURL, "apiKey": "<redacted>", "retryPolicy": retryPolicy], displayStyle: .struct)
	}
}

// MARK: - Transport

/// A successful HTTP exchange.
struct HTTPResult {
	let data: Data
	let response: HTTPURLResponse

	var requestID: String? {
		response.elevenLabsRequestID
	}
}

extension HTTPURLResponse {
	/// ElevenLabs sends `request-id`; `x-request-id` is accepted as a fallback.
	var elevenLabsRequestID: String? {
		value(forHTTPHeaderField: "request-id") ?? value(forHTTPHeaderField: "x-request-id")
	}
}

extension ElevenLabsClient {
	/// Builds a request for `path` (relative to ``baseURL``) with the auth header set.
	func makeRequest(
		method: String,
		path: String,
		query: [URLQueryItem] = [],
		accept: String = "application/json"
	) throws(ElevenLabsError) -> URLRequest {
		guard !apiKey.isEmpty else {
			throw .missingAPIKey
		}

		guard var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false) else {
			throw .invalidRequest("Invalid base URL \(baseURL.absoluteString)")
		}

		if !query.isEmpty {
			components.queryItems = query
		}

		guard let url = components.url else {
			throw .invalidRequest("Could not build a URL for \(path)")
		}

		var request = URLRequest(url: url)
		request.httpMethod = method
		request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
		request.setValue(accept, forHTTPHeaderField: "Accept")
		return request
	}

	/// Sends `request`, retrying 429/5xx responses and transient network failures
	/// according to ``retryPolicy``.
	///
	/// A failure that may have happened after the server received the request
	/// (a timeout or a dropped connection) is only retried for idempotent methods:
	/// replaying a POST could create, and bill, the same generation twice.
	func send(_ request: URLRequest) async throws(ElevenLabsError) -> HTTPResult {
		var attempt = 0

		while true {
			let data: Data
			let urlResponse: URLResponse

			do {
				(data, urlResponse) = try await session.data(for: request)
			} catch let error as URLError where error.code == .cancelled {
				throw .cancelled
			} catch is CancellationError {
				throw .cancelled
			} catch let error as URLError where Self.isSafeToRetry(error, method: request.httpMethod) && attempt < retryPolicy.maxRetries {
				try await pause(retryPolicy.delay(forAttempt: attempt, retryAfter: nil))
				attempt += 1
				continue
			} catch {
				throw .transport(error.localizedDescription)
			}

			guard let response = urlResponse as? HTTPURLResponse else {
				throw .transport("The response was not an HTTP response.")
			}

			if (200..<300).contains(response.statusCode) {
				return HTTPResult(data: data, response: response)
			}

			let retryAfter = response.value(forHTTPHeaderField: "Retry-After").flatMap { RetryPolicy.parseRetryAfter($0) }

			if RetryPolicy.isRetryable(status: response.statusCode), attempt < retryPolicy.maxRetries {
				try await pause(retryPolicy.delay(forAttempt: attempt, retryAfter: retryAfter))
				attempt += 1
				continue
			}

			throw Self.error(status: response.statusCode, body: data, requestID: response.elevenLabsRequestID, retryAfter: retryAfter)
		}
	}

	private func pause(_ duration: Duration) async throws(ElevenLabsError) {
		guard duration > .zero else {
			return
		}

		do {
			try await Task.sleep(for: duration)
		} catch {
			throw .cancelled
		}
	}

	/// Whether a transport failure can be retried without risking a duplicate
	/// server-side operation.
	static func isSafeToRetry(_ error: URLError, method: String?) -> Bool {
		switch error.code {
		case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .notConnectedToInternet:
			// The request never reached the server.
			return true
		case .timedOut, .networkConnectionLost:
			// The server may already have processed (and billed) the request.
			return ["GET", "HEAD", "OPTIONS"].contains((method ?? "GET").uppercased())
		default:
			return false
		}
	}

	/// Maps an error response to an ``ElevenLabsError``, reading the API's
	/// `{"detail": {"status": …, "message": …}}`, `{"detail": "…"}` and
	/// validation-error `{"detail": [{"msg": …}]}` bodies.
	static func error(status: Int, body: Data, requestID: String?, retryAfter: TimeInterval?) -> ElevenLabsError {
		var code: String?
		var message: String?

		if let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
			switch json["detail"] {
			case let detail as [String: Any]:
				code = detail["status"] as? String ?? detail["code"] as? String
				message = detail["message"] as? String
			case let detail as String:
				message = detail
			case let details as [[String: Any]]:
				let messages = details.compactMap { $0["msg"] as? String }
				message = messages.isEmpty ? nil : messages.joined(separator: "; ")
			default:
				message = json["message"] as? String
			}
		} else if let text = String(data: body, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
			message = String(text.prefix(500))
		}

		if status == 429 {
			return .rateLimited(retryAfter: retryAfter, message: message, requestID: requestID)
		}

		return .http(status: status, code: code, message: message, requestID: requestID)
	}

	// MARK: JSON helpers

	static var decoder: JSONDecoder {
		JSONDecoder()
	}

	static var encoder: JSONEncoder {
		let encoder = JSONEncoder()
		encoder.outputFormatting = [.sortedKeys]
		return encoder
	}

	func decode<T: Decodable>(_ type: T.Type, from result: HTTPResult) throws(ElevenLabsError) -> T {
		do {
			return try Self.decoder.decode(T.self, from: result.data)
		} catch {
			throw .decoding(String(describing: error), requestID: result.requestID)
		}
	}

	func jsonBody(_ value: some Encodable) throws(ElevenLabsError) -> Data {
		do {
			return try Self.encoder.encode(value)
		} catch {
			throw .invalidRequest("Could not encode the request body: \(error)")
		}
	}

	func getJSON<T: Decodable>(_ type: T.Type, path: String, query: [URLQueryItem] = []) async throws(ElevenLabsError) -> T {
		let request = try makeRequest(method: "GET", path: path, query: query)
		return try decode(T.self, from: try await send(request))
	}
}
