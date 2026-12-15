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

	@Test("A dropped connection is not replayed for a billable POST")
	func lostConnectionNotRetriedForPost() async throws {
		let server = StubServer([.fail(.networkConnectionLost), StubResponse(status: 200, body: Data([1]))])

		await #expect(throws: ElevenLabsError.self) {
			try await server.client().textToSpeech(TextToSpeechRequest(text: "x", voiceID: "v"))
		}
		#expect(server.requests.count == 1)
	}

	@Test("A dropped connection is retried for an idempotent GET")
	func lostConnectionRetriedForGet() async throws {
		let server = StubServer([.fail(.timedOut), .json(Self.usageJSON)])

		let usage = try await server.client().usage()

		#expect(usage.characterCount == 1000)
		#expect(server.requests.count == 2)
	}

	@Test("A failure before the request reached the server is retried for a POST too")
	func unreachableRetriedForPost() async throws {
		let server = StubServer([.fail(.cannotConnectToHost), StubResponse(status: 200, body: Data([1]))])

		let speech = try await server.client().textToSpeech(TextToSpeechRequest(text: "x", voiceID: "v"))

		#expect(speech.audio == Data([1]))
		#expect(server.requests.count == 2)
	}

	@Test("Retry-After accepts delay-seconds and HTTP-dates and is bounded")
	func retryAfterParsing() {
		let now = Date(timeIntervalSince1970: 784_111_757) // Sun, 06 Nov 1994 08:49:17 GMT

		#expect(RetryPolicy.parseRetryAfter("7") == 7)
		#expect(RetryPolicy.parseRetryAfter(" 2.5 ") == 2.5)
		#expect(RetryPolicy.parseRetryAfter("Sun, 06 Nov 1994 08:49:37 GMT", now: now) == 20)
		#expect(RetryPolicy.parseRetryAfter("Sunday, 06-Nov-94 08:49:37 GMT", now: now) == 20)
		#expect(RetryPolicy.parseRetryAfter("Sun Nov  6 08:49:37 1994", now: now) == 20)
		#expect(RetryPolicy.parseRetryAfter("Sun, 06 Nov 1994 08:00:00 GMT", now: now) == 0)
		#expect(RetryPolicy.parseRetryAfter("10000000000000000") == RetryPolicy.maxRetryAfter)
		#expect(RetryPolicy.parseRetryAfter("-5") == 0)
		#expect(RetryPolicy.parseRetryAfter("inf") == nil)
		#expect(RetryPolicy.parseRetryAfter("nan") == nil)
		#expect(RetryPolicy.parseRetryAfter("soon") == nil)
	}

	@Test("A huge or non-finite Retry-After cannot overflow the delay")
	func retryAfterOverflow() {
		let policy = RetryPolicy.default

		#expect(policy.delay(forAttempt: 0, retryAfter: 1e16) == .seconds(30))
		#expect(policy.delay(forAttempt: 0, retryAfter: .infinity) == .seconds(1))
		#expect(policy.delay(forAttempt: 1, retryAfter: .nan) == .seconds(2))

		let error = ElevenLabsError.rateLimited(retryAfter: 1e300, message: nil, requestID: nil)
		#expect(error.localizedDescription.contains("retry after 86400 s"))
	}

	@Test("An HTTP-date Retry-After on a 503 sets the wait")
	func retryAfterDateHeader() async throws {
		let formatter = DateFormatter()
		formatter.locale = Locale(identifier: "en_US_POSIX")
		formatter.timeZone = TimeZone(identifier: "GMT")
		formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
		let past = formatter.string(from: Date(timeIntervalSinceNow: -60))

		let server = StubServer([
			.json(#"{"detail": "busy"}"#, status: 503, headers: ["Retry-After": past]),
			.json(Self.usageJSON)
		])
		// A date in the past means "now": the retry happens without the 10 s base delay.
		let client = server.client(retryPolicy: RetryPolicy(maxRetries: 1, baseDelay: .seconds(10), maxDelay: .seconds(10)))
		let clock = ContinuousClock()
		let start = clock.now

		_ = try await client.usage()

		#expect(clock.now - start < .seconds(5))
		#expect(server.requests.count == 2)
	}
}
