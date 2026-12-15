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

	/// The longest `Retry-After` the client keeps; anything larger is clamped to it.
	static let maxRetryAfter: TimeInterval = 86_400

	/// Parses a `Retry-After` header: either delay-seconds or an HTTP-date.
	///
	/// Returns a finite, non-negative number of seconds no larger than
	/// ``maxRetryAfter``, or `nil` when the value is neither form.
	static func parseRetryAfter(_ value: String, now: Date = Date()) -> TimeInterval? {
		let trimmed = value.trimmingCharacters(in: .whitespaces)
		let seconds: TimeInterval

		if let number = TimeInterval(trimmed) {
			seconds = number
		} else if let date = httpDate(trimmed) {
			seconds = date.timeIntervalSince(now)
		} else {
			return nil
		}

		guard seconds.isFinite else {
			return nil
		}
		return min(max(seconds, 0), maxRetryAfter)
	}

	/// Parses the IMF-fixdate form (`Sun, 06 Nov 1994 08:49:37 GMT`) plus the
	/// obsolete RFC 850 and asctime forms HTTP-date also allows.
	private static func httpDate(_ string: String) -> Date? {
		let formatter = DateFormatter()
		formatter.locale = Locale(identifier: "en_US_POSIX")
		formatter.timeZone = TimeZone(identifier: "GMT")

		for format in ["EEE, dd MMM yyyy HH:mm:ss zzz", "EEEE, dd-MMM-yy HH:mm:ss zzz", "EEE MMM d HH:mm:ss yyyy"] {
			formatter.dateFormat = format
			if let date = formatter.date(from: string) {
				return date
			}
		}
		return nil
	}

	/// The delay before retry number `attempt` (0-based).
	func delay(forAttempt attempt: Int, retryAfter: TimeInterval?) -> Duration {
		if let retryAfter, retryAfter.isFinite, retryAfter >= 0 {
			// Cap in floating point first so the integer conversion cannot overflow.
			let capped = min(retryAfter, Self.seconds(maxDelay), Self.maxRetryAfter)
			return min(.milliseconds(Int64((capped * 1000).rounded(.up))), maxDelay)
		}

		let factor = 1 << min(attempt, 30)
		return min(baseDelay * factor, maxDelay)
	}

	private static func seconds(_ duration: Duration) -> TimeInterval {
		let components = duration.components
		return TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
	}
}
