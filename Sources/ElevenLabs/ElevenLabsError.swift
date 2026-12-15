import Foundation

/// The errors an ``ElevenLabsClient`` call can throw.
///
/// Every case that comes from an HTTP response carries the `request-id` the API
/// returned, so a failed call can be quoted to ElevenLabs support.
public enum ElevenLabsError: Error, Sendable, Equatable {
	/// The API key passed to the client was empty.
	case missingAPIKey

	/// The API answered with a non-success status code.
	///
	/// `code` is the machine-readable `detail.status` (e.g. `voice_not_found`)
	/// when the body carried one; `message` is the human-readable explanation.
	case http(status: Int, code: String?, message: String?, requestID: String?)

	/// The API answered 429 and the retries allowed by the ``RetryPolicy`` are used up.
	case rateLimited(retryAfter: TimeInterval?, message: String?, requestID: String?)

	/// The request never produced an HTTP response (offline, DNS, TLS, timeout, …).
	case transport(String)

	/// The response arrived but its body was not what the endpoint documents.
	case decoding(String, requestID: String?)

	/// The task was cancelled before the request finished.
	case cancelled

	/// The caller passed an argument the client cannot send (e.g. an unreadable file).
	case invalidRequest(String)

	/// The `request-id` header of the failed response, if there was one.
	public var requestID: String? {
		switch self {
		case .http(_, _, _, let requestID), .rateLimited(_, _, let requestID), .decoding(_, let requestID):
			return requestID
		case .missingAPIKey, .transport, .invalidRequest, .cancelled:
			return nil
		}
	}

	/// The HTTP status code, if the error came from a response.
	public var statusCode: Int? {
		switch self {
		case .http(let status, _, _, _):
			return status
		case .rateLimited:
			return 429
		default:
			return nil
		}
	}
}

extension ElevenLabsError: LocalizedError {
	public var errorDescription: String? {
		let suffix = requestID.map { " (request-id \($0))" } ?? ""

		switch self {
		case .missingAPIKey:
			return "No ElevenLabs API key was provided."
		case .http(let status, let code, let message, _):
			let detail = [code, message].compactMap { $0 }.joined(separator: ": ")
			return "ElevenLabs API error \(status)" + (detail.isEmpty ? "" : ": \(detail)") + suffix
		case .rateLimited(let retryAfter, let message, _):
			var text = "ElevenLabs rate limit exceeded"
			if let message { text += ": \(message)" }
			if let retryAfter, retryAfter.isFinite, retryAfter >= 0 {
				text += " (retry after \(Int(min(retryAfter, 86_400).rounded(.up))) s)"
			}
			return text + suffix
		case .transport(let description):
			return "Could not reach the ElevenLabs API: \(description)"
		case .decoding(let description, _):
			return "Unexpected response from the ElevenLabs API: \(description)" + suffix
		case .invalidRequest(let description):
			return description
		case .cancelled:
			return "The request was cancelled."
		}
	}
}
