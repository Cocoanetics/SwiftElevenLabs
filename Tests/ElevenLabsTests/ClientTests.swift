@testable import ElevenLabs
import Foundation
import Testing

@Suite("Client: retries, errors and key handling")
struct ClientTests {
	private static let usageJSON = """
	{"tier": "creator", "status": "active", "character_count": 1000, "character_limit": 100000, "next_character_count_reset_unix": 1800000000}
	"""

	@Test("Retries 429 and 5xx, then succeeds")
	func retriesThenSucceeds() async throws {
		let server = StubServer([
			.json(#"{"detail": {"status": "too_many_concurrent_requests", "message": "Slow down"}}"#, status: 429, headers: ["Retry-After": "0"]),
			.json(#"{"detail": "upstream"}"#, status: 503),
			.json(Self.usageJSON)
		])

		let usage = try await server.client().usage()

		#expect(usage.characterCount == 1000)
		#expect(server.requests.count == 3)
	}

	@Test("Surfaces 429 as rateLimited with the request ID once retries are used up")
	func rateLimitedAfterRetries() async throws {
		let limited = StubResponse.json(
			#"{"detail": {"status": "rate_limited", "message": "Too many requests"}}"#,
			status: 429,
			headers: ["request-id": "req-429", "Retry-After": "0"]
		)
		let server = StubServer([limited, limited, limited])

		await #expect(throws: ElevenLabsError.rateLimited(retryAfter: 0, message: "Too many requests", requestID: "req-429")) {
			try await server.client().usage()
		}
		#expect(server.requests.count == 3)
	}

	@Test("Does not retry 4xx errors and maps detail.status and detail.message")
	func clientErrorNotRetried() async throws {
		let server = StubServer([
			.json(#"{"detail": {"status": "voice_not_found", "message": "A voice with that ID does not exist."}}"#, status: 404, headers: ["request-id": "req-404"])
		])

		do {
			_ = try await server.client().textToSpeech(TextToSpeechRequest(text: "x", voiceID: "missing"))
			Issue.record("Expected an error")
		} catch {
			#expect(error == .http(status: 404, code: "voice_not_found", message: "A voice with that ID does not exist.", requestID: "req-404"))
			#expect(error.requestID == "req-404")
			#expect(error.statusCode == 404)
			#expect(error.localizedDescription.contains("req-404"))
		}
		#expect(server.requests.count == 1)
	}

	@Test("Maps validation errors (422) to their messages")
	func validationError() async throws {
		let server = StubServer([
			.json(#"{"detail": [{"loc": ["body", "text"], "msg": "field required", "type": "value_error.missing"}]}"#, status: 422)
		])

		await #expect(throws: ElevenLabsError.http(status: 422, code: nil, message: "field required", requestID: nil)) {
			try await server.client().usage()
		}
	}

	@Test("RetryPolicy.none surfaces a 500 immediately")
	func noRetries() async throws {
		let server = StubServer([.json(#"{"detail": "boom"}"#, status: 500), .json(Self.usageJSON)])

		await #expect(throws: ElevenLabsError.http(status: 500, code: nil, message: "boom", requestID: nil)) {
			try await server.client(retryPolicy: .none).usage()
		}
		#expect(server.requests.count == 1)
	}

	@Test("Backoff doubles from the base delay, is capped, and honours Retry-After")
	func backoff() {
		let policy = RetryPolicy(maxRetries: 5, baseDelay: .seconds(1), maxDelay: .seconds(10))
		let delays = (0..<5).map { policy.delay(forAttempt: $0, retryAfter: nil) }

		#expect(delays == [.seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(10)])
		#expect(policy.delay(forAttempt: 0, retryAfter: 3) == .seconds(3))
		#expect(policy.delay(forAttempt: 0, retryAfter: 60) == .seconds(10))
	}

	@Test("An empty API key fails before any request is sent")
	func missingKey() async throws {
		let server = StubServer([.json(Self.usageJSON)])

		await #expect(throws: ElevenLabsError.missingAPIKey) {
			try await server.client(apiKey: "  ").usage()
		}
		#expect(server.requests.isEmpty)
	}

	@Test("The API key never appears in the client's descriptions")
	func keyIsRedacted() {
		let client = ElevenLabsClient(apiKey: "sk_secret_value")
		var dumped = ""
		dump(client, to: &dumped)

		for text in [String(describing: client), String(reflecting: client), dumped] {
			#expect(!text.contains("sk_secret_value"))
			#expect(text.contains("redacted"))
		}
	}

	@Test("Usage derives the remaining characters and the reset date")
	func usage() async throws {
		let server = StubServer([.json(Self.usageJSON)])
		let usage = try await server.client().usage()

		#expect(server.requests.first?.url.path == "/v1/user/subscription")
		#expect(usage.characterLimit == 100_000)
		#expect(usage.charactersRemaining == 99_000)
		#expect(usage.resetDate == Date(timeIntervalSince1970: 1_800_000_000))
		#expect(usage.tier == "creator")
	}
}
