import ArgumentParser
import ElevenLabs
import Foundation

struct UsageCommand: AsyncParsableCommand {
	static let configuration = CommandConfiguration(
		commandName: "usage",
		abstract: "Show the characters used, the limit and the reset date of the current period."
	)

	@OptionGroup var global: GlobalOptions

	func run() async throws {
		try await global.run {
			let usage = try await global.makeClient().usage()
			let resetsAt = usage.resetDate.map { $0.formatted(.iso8601) }

			if global.json {
				try printJSON(UsageResult(usage: usage, charactersRemaining: usage.charactersRemaining, resetsAt: resetsAt))
			} else {
				print("Characters used: \(usage.characterCount) of \(usage.characterLimit) (\(usage.charactersRemaining) left)")
				if let resetsAt {
					print("Resets: \(resetsAt)")
				}
				if let tier = usage.tier {
					print("Tier: \(tier)" + (usage.status.map { " (\($0))" } ?? ""))
				}
			}
		}
	}
}

/// The subscription fields plus derived values, flattened into one JSON object.
struct UsageResult: Encodable {
	let usage: Usage
	let charactersRemaining: Int
	let resetsAt: String?

	enum CodingKeys: String, CodingKey {
		case charactersRemaining = "characters_remaining"
		case resetsAt = "resets_at"
	}

	func encode(to encoder: any Encoder) throws {
		try usage.encode(to: encoder)
		var container = encoder.container(keyedBy: CodingKeys.self)
		try container.encode(charactersRemaining, forKey: .charactersRemaining)
		try container.encodeIfPresent(resetsAt, forKey: .resetsAt)
	}
}
