import ArgumentParser
import ElevenLabs
import Foundation

struct VoicesCommand: AsyncParsableCommand {
	static let configuration = CommandConfiguration(
		commandName: "voices",
		abstract: "List your voices, search the voice library, or add a library voice.",
		discussion: """
		Without options, lists the voices in your account.
		--search (and the filters) searches the public voice library instead.
		--add VOICE_ID --owner PUBLIC_OWNER_ID --name NAME adds a library voice to your account.
		"""
	)

	@OptionGroup var global: GlobalOptions

	@Option(name: .long, help: "Search the public voice library for this text.")
	var search: String?

	@Option(name: .long, help: "Library filter: ISO 639-1 language code.")
	var language: String?

	@Option(name: .long, help: "Library filter: gender.")
	var gender: String?

	@Option(name: .long, help: "Library filter: age, e.g. young, middle_aged, old.")
	var age: String?

	@Option(name: .long, help: "Library filter: accent.")
	var accent: String?

	@Option(name: .long, help: "Library results per page (1…100).")
	var pageSize: Int = 30

	@Option(name: .long, help: "Library result page, starting at 0.")
	var page: Int = 0

	@Option(name: .long, help: "Add the library voice with this voice ID to your account.")
	var add: String?

	@Option(name: .long, help: "The public owner ID of the voice to --add (shown by --search).")
	var owner: String?

	@Option(name: .long, help: "The name the voice gets in your account (with --add).")
	var name: String?

	private var searchesLibrary: Bool {
		search != nil || language != nil || gender != nil || age != nil || accent != nil
	}

	func validate() throws {
		if add != nil {
			guard owner != nil else {
				throw ValidationError("--add needs --owner, the voice's public owner ID (shown by --search).")
			}
			guard let name, !name.isEmpty else {
				throw ValidationError("--add needs --name, the name the voice gets in your account.")
			}
			if searchesLibrary {
				throw ValidationError("--add cannot be combined with --search or library filters.")
			}
		}
	}

	func run() async throws {
		try await global.run {
			let client = try global.makeClient()

			if let add, let owner, let name {
				let voiceID = try await client.addSharedVoice(voiceID: add, publicOwnerID: owner, name: name)
				if global.json {
					try printJSON(["voice_id": voiceID, "name": name])
				} else {
					print("Added \"\(name)\" to your voices as \(voiceID)")
				}
			} else if searchesLibrary {
				let query = SharedVoiceQuery(search: search, language: language, gender: gender, age: age, accent: accent, pageSize: pageSize, page: page)
				let result = try await client.searchSharedVoices(query)
				if global.json {
					try printJSON(result)
				} else {
					printLibrary(result)
				}
			} else {
				let voices = try await client.voices()
				if global.json {
					try printJSON(voices)
				} else {
					for voice in voices {
						print([voice.voiceID, voice.name, voice.category ?? ""].joined(separator: "\t"))
					}
				}
			}
		}
	}

	private func printLibrary(_ result: SharedVoicePage) {
		for voice in result.voices {
			let traits = [voice.language, voice.accent, voice.gender, voice.age, voice.useCase].compactMap { $0 }.filter { !$0.isEmpty }
			print([voice.voiceID, voice.publicOwnerID, voice.name, traits.joined(separator: ", ")].joined(separator: "\t"))
		}

		if result.hasMore {
			print("More results: --page \(page + 1)")
		}
	}
}
