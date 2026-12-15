import ElevenLabs
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A canned HTTP response.
struct StubResponse: Sendable {
	var status: Int = 200
	var headers: [String: String] = [:]
	var body = Data()
	/// When set, the request fails with this transport error instead of a response.
	var failure: URLError.Code?

	static func fail(_ code: URLError.Code) -> StubResponse {
		StubResponse(failure: code)
	}

	static func json(_ string: String, status: Int = 200, headers: [String: String] = [:]) -> StubResponse {
		StubResponse(status: status, headers: headers.merging(["Content-Type": "application/json"]) { current, _ in current }, body: Data(string.utf8))
	}
}

/// A request as the stub received it, with the body read from the stream.
struct RecordedRequest: Sendable {
	let method: String
	let url: URL
	let headers: [String: String]
	let body: Data

	func header(_ name: String) -> String? {
		headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
	}

	var jsonBody: [String: Any] {
		(try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:]
	}

	func queryValue(_ name: String) -> String? {
		URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
	}
}

/// Serves canned responses, one after another, to requests for one stub host.
///
/// Each test gets its own host (`stub-<uuid>.test`), so tests running in
/// parallel never see each other's responses. No request leaves the process.
final class StubServer: @unchecked Sendable {
	let host = "stub-\(UUID().uuidString.lowercased()).test"
	private let lock = NSLock()
	private var responses: [StubResponse]
	private var recorded: [RecordedRequest] = []

	init(_ responses: [StubResponse]) {
		self.responses = responses
		StubURLProtocol.register(self)
	}

	var requests: [RecordedRequest] {
		lock.withLock { recorded }
	}

	/// A client whose requests all go to this stub, retrying without delay.
	func client(apiKey: String = "test-key", retryPolicy: RetryPolicy = RetryPolicy(maxRetries: 2, baseDelay: .zero, maxDelay: .zero)) -> ElevenLabsClient {
		let configuration = URLSessionConfiguration.ephemeral
		configuration.protocolClasses = [StubURLProtocol.self]
		return ElevenLabsClient(
			apiKey: apiKey,
			baseURL: URL(string: "https://\(host)")!,
			session: URLSession(configuration: configuration),
			retryPolicy: retryPolicy
		)
	}

	fileprivate func respond(to request: RecordedRequest) -> StubResponse {
		lock.withLock {
			recorded.append(request)
			return responses.isEmpty ? StubResponse(status: 599, body: Data("no stubbed response left".utf8)) : responses.removeFirst()
		}
	}
}

/// The stub servers by host. All access goes through `lock`.
private final class StubRegistry: @unchecked Sendable {
	private let lock = NSLock()
	private var servers: [String: StubServer] = [:]

	func register(_ server: StubServer) {
		lock.withLock { servers[server.host] = server }
	}

	func server(for host: String) -> StubServer? {
		lock.withLock { servers[host] }
	}
}

final class StubURLProtocol: URLProtocol {
	private static let registry = StubRegistry()

	static func register(_ server: StubServer) {
		registry.register(server)
	}

	private static func server(for host: String?) -> StubServer? {
		host.flatMap { registry.server(for: $0) }
	}

	override static func canInit(with request: URLRequest) -> Bool {
		request.url?.host?.hasSuffix(".test") == true
	}

	override static func canonicalRequest(for request: URLRequest) -> URLRequest {
		request
	}

	override func startLoading() {
		guard let url = request.url, let server = Self.server(for: url.host) else {
			client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
			return
		}

		let recorded = RecordedRequest(
			method: request.httpMethod ?? "GET",
			url: url,
			headers: request.allHTTPHeaderFields ?? [:],
			body: request.httpBody ?? Self.read(request.httpBodyStream)
		)
		let stub = server.respond(to: recorded)

		if let failure = stub.failure {
			client?.urlProtocol(self, didFailWithError: URLError(failure))
			return
		}

		guard let response = HTTPURLResponse(url: url, statusCode: stub.status, httpVersion: "HTTP/1.1", headerFields: stub.headers) else {
			client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
			return
		}

		client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
		client?.urlProtocol(self, didLoad: stub.body)
		client?.urlProtocolDidFinishLoading(self)
	}

	override func stopLoading() {}

	private static func read(_ stream: InputStream?) -> Data {
		guard let stream else { return Data() }

		var data = Data()
		var buffer = [UInt8](repeating: 0, count: 16_384)
		stream.open()
		defer { stream.close() }

		while stream.hasBytesAvailable {
			let count = stream.read(&buffer, maxLength: buffer.count)
			guard count > 0 else { break }
			data.append(buffer, count: count)
		}
		return data
	}
}
