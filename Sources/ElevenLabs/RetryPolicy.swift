import Foundation

/// How an ``ElevenLabsClient`` retries rate-limited (429) and server-error (5xx) responses.
///
/// The delay before retry *n* (counted from 0) is `baseDelay * 2^n`, capped at
/// `maxDelay`. A `Retry-After` header on the response takes precedence when it is
/// present, still capped at `maxDelay`.
public struct RetryPolicy: Sendable, Equatable {
	/// How many times a failed request is sent again. `0` disables retrying.
	public var maxRetries: Int

	/// The delay before the first retry.
	public var baseDelay: Duration

	/// The longest the client waits between two attempts.
	public var maxDelay: Duration

	public init(maxRetries: Int = 3, baseDelay: Duration = .seconds(1), maxDelay: Duration = .seconds(30)) {
		self.maxRetries = max(0, maxRetries)
		self.baseDelay = baseDelay
		self.maxDelay = maxDelay
	}

	/// Three retries, starting at one second and doubling up to 30 seconds.
	public static let `default` = RetryPolicy()

	/// Never retry; every 429 or 5xx surfaces immediately.
	public static let none = RetryPolicy(maxRetries: 0)

	/// Whether a response with this status code is worth sending again.
	static func isRetryable(status: Int) -> Bool {
		status == 429 || (500...599).contains(status)
	}

	/// The delay before retry number `attempt` (0-based).
	func delay(forAttempt attempt: Int, retryAfter: TimeInterval?) -> Duration {
		if let retryAfter, retryAfter >= 0 {
			return min(.milliseconds(Int64(retryAfter * 1000)), maxDelay)
		}

		let factor = 1 << min(attempt, 30)
		return min(baseDelay * factor, maxDelay)
	}
}
