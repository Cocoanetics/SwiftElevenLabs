import ArgumentParser
import ElevenLabs
import Foundation

struct STTCommand: AsyncParsableCommand {
	static let configuration = CommandConfiguration(
		commandName: "stt",
		abstract: "Transcribe an audio or video file with Scribe.",
		discussion: "Prints the transcript. With --json, prints the full result including word timestamps."
	)

	@OptionGroup var global: GlobalOptions

	@Argument(help: "The audio or video file to transcribe.")
	var file: String

	@Option(name: .long, help: "The model ID.")
	var model: String = ModelID.scribeV1.rawValue

	@Option(name: .long, help: "Language code of the speech; omit to detect it.")
	var language: String?

	@Option(name: .long, help: "Timestamp granularity: none, word or character.")
	var timestamps: String = TimestampGranularity.word.rawValue

	@Flag(name: .long, help: "Label which speaker said each word.")
	var diarize = false

	@Option(name: .long, help: "The maximum number of speakers (1…32), a hint for --diarize.")
	var speakers: Int?

	@Flag(name: .long, inversion: .prefixedNo, help: "Tag sounds such as (laughter) in the transcript (the API's default is on).")
	var audioEvents: Bool?

	func validate() throws {
		if TimestampGranularity(rawValue: timestamps) == nil {
			throw ValidationError("--timestamps must be none, word or character.")
		}
	}

	func run() async throws {
		try await global.run {
			let client = try global.makeClient()
			var request = try SpeechToTextRequest(
				fileURL: URL(filePath: file),
				model: ModelID(rawValue: model),
				languageCode: language,
				timestampsGranularity: TimestampGranularity(rawValue: timestamps) ?? .word
			)
			request.diarize = diarize ? true : nil
			request.numberOfSpeakers = speakers
			request.tagAudioEvents = audioEvents

			let transcription = try await client.speechToText(request)

			if global.json {
				try printJSON(transcription)
			} else {
				print(transcription.text)
			}
		}
	}
}
