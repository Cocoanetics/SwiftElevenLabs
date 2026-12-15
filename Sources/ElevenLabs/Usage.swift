import Foundation

/// Character usage of the current billing period, from your subscription.
public struct Usage: Sendable, Codable, Equatable {
	/// The subscription tier, e.g. `creator`.
	public let tier: String?
	/// The subscription status, e.g. `active`.
	public let status: String?
	/// Characters used in the current period.
	public let characterCount: Int
	/// Characters available in the current period.
	public let characterLimit: Int
	/// When the character count resets, as a Unix timestamp.
	public let nextCharacterCountResetUnix: Int?

	public init(tier: String? = nil, status: String? = nil, characterCount: Int, characterLimit: Int, nextCharacterCountResetUnix: Int? = nil) {
		self.tier = tier
		self.status = status
		self.characterCount = characterCount
		self.characterLimit = characterLimit
		self.nextCharacterCountResetUnix = nextCharacterCountResetUnix
	}

	/// Characters left in the current period (never negative).
	public var charactersRemaining: Int {
		max(characterLimit - characterCount, 0)
	}

	/// When the character count resets.
	public var resetDate: Date? {
		nextCharacterCountResetUnix.map { Date(timeIntervalSince1970: TimeInterval($0)) }
	}

	enum CodingKeys: String, CodingKey {
		case tier
		case status
		case characterCount = "character_count"
		case characterLimit = "character_limit"
		case nextCharacterCountResetUnix = "next_character_count_reset_unix"
	}
}

extension ElevenLabsClient {
	/// Characters used, the limit and the reset date of the current period.
	///
	/// `GET /v1/user/subscription`
	public func usage() async throws(ElevenLabsError) -> Usage {
		try await getJSON(Usage.self, path: "v1/user/subscription")
	}
}
