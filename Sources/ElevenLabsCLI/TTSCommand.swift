import ArgumentParser
import ElevenLabs
import Foundation

struct TTSCommand: AsyncParsableCommand {
	static let configuration = CommandConfiguration(
		commandName: "tts",
		abstract: "Convert text to speech and write the audio to a file.",
		discussion: """
		The text comes from the argument, from --text-file, or from standard input.
		Writing to a .wav file requests PCM (pcm_44100 unless --format names another
		pcm_* rate) and adds a WAV header; any other extension gets the raw audio.
		"""
	)

	@OptionGroup var global: GlobalOptions

	@Argument(help: "The text to speak. Omit it to use --text-file or standard input.")
	var text: String?

	@Option(name: .long, help: "Read the text from this file.")
	var textFile: String?

	@Option(name: .long, help: "The voice ID.")
	var voice: String

	@Option(name: [.short, .long], help: "The audio file to write (.mp3, .wav, .pcm, …).")
	var output: String

	@Option(name: .long, help: "The model ID.")
	var model: String = ModelID.multilingualV2.rawValue

	@Option(name: .long, help: "The output format, e.g. mp3_44100_128, mp3_44100_192, pcm_44100. Default: mp3_44100_128, or pcm_44100 for .wav.")
	var format: String?

	@Option(name: .long, help: "ISO 639-1 language code to enforce.")
	var language: String?

	@Option(name: .long, help: "Seed for (mostly) deterministic output, 0…4294967295.")
	var seed: UInt32?

	@Option(name: .long, help: "Text that precedes this text, for continuous prosody.")
	var previousText: String?

	@Option(name: .long, help: "Text that follows this text, for continuous prosody.")
	var nextText: String?

	@Option(name: .long, help: "Request ID of a preceding generation (repeatable, up to 3).")
	var previousRequestID: [String] = []

	@Option(name: .long, help: "Request ID of a following generation (repeatable, up to 3).")
	var nextRequestID: [String] = []

	@Option(name: .long, help: "Voice stability, 0…1.")
	var stability: Double?

	@Option(name: .long, help: "Voice similarity boost, 0…1.")
	var similarity: Double?

	@Option(name: .long, help: "Style exaggeration, 0…1.")
	var style: Double?

	@Option(name: .long, help: "Speaking rate, 0.7…1.2.")
	var speed: Double?

	@Flag(name: .long, inversion: .prefixedNo, help: "Use speaker boost.")
	var speakerBoost: Bool?

	@Option(name: .long, help: "Text normalisation: auto, on or off.")
	var normalization: String?

	@Option(name: .long, help: "Also write per-character timing to this JSON file.")
	var alignment: String?

	func validate() throws {
		if text != nil, textFile != nil {
			throw ValidationError("Pass the text either as an argument or with --text-file, not both.")
		}

		if let normalization, TextNormalization(rawValue: normalization) == nil {
			throw ValidationError("--normalization must be auto, on or off.")
		}

		if isWAV, !resolvedFormat.isPCM {
			throw ValidationError("A .wav output needs a pcm_* --format.")
		}
	}

	private var isWAV: Bool {
		URL(filePath: output).pathExtension.lowercased() == "wav"
	}

	private var resolvedFormat: OutputFormat {
		if let format {
			return OutputFormat(rawValue: format)
		}
		return isWAV ? .pcm_44100 : .mp3_44100_128
	}

	func run() async throws {
		try await global.run {
			let client = try global.makeClient()
			let request = TextToSpeechRequest(
				text: try readText(),
				voiceID: voice,
				model: ModelID(rawValue: model),
				outputFormat: resolvedFormat,
				voiceSettings: voiceSettings,
				languageCode: language,
				seed: seed,
				previousText: previousText,
				nextText: nextText,
				previousRequestIDs: previousRequestID.isEmpty ? nil : previousRequestID,
				nextRequestIDs: nextRequestID.isEmpty ? nil : nextRequestID,
				applyTextNormalization: normalization.flatMap(TextNormalization.init(rawValue:))
			)

			let speech = alignment == nil ? try await client.textToSpeech(request) : try await client.textToSpeechWithTimestamps(request)
			let audio = isWAV ? WAV.data(pcm: speech.audio, sampleRate: speech.format.sampleRate ?? 44_100) : speech.audio
			try write(audio, to: output)

			if let alignment, let timing = speech.alignment {
				let encoder = JSONEncoder()
				encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
				try write(try encoder.encode(timing), to: alignment)
			}

			let result = TTSResult(
				output: output,
				bytes: audio.count,
				format: speech.format.rawValue,
				requestID: speech.requestID,
				characterCount: speech.characterCount,
				alignmentFile: speech.alignment == nil ? nil : alignment
			)

			if global.json {
				try printJSON(result)
			} else {
				let requestInfo = speech.requestID.map { ", request-id \($0)" } ?? ""
				print("Wrote \(audio.count) bytes of \(speech.format) to \(output)\(requestInfo)")
			}
		}
	}

	private var voiceSettings: VoiceSettings? {
		let settings = VoiceSettings(stability: stability, similarityBoost: similarity, style: style, useSpeakerBoost: speakerBoost, speed: speed)
		return settings == VoiceSettings() ? nil : settings
	}

	private func readText() throws -> String {
		let raw: String
		if let text {
			raw = text
		} else if let textFile {
			do {
				raw = try String(contentsOf: URL(filePath: textFile), encoding: .utf8)
			} catch {
				throw CLIError(code: "invalid_request", message: "Could not read \(textFile): \(error.localizedDescription)")
			}
		} else {
			raw = String(bytes: FileHandle.standardInput.readDataToEndOfFile(), encoding: .utf8) ?? ""
		}

		let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty else {
			throw CLIError(code: "invalid_request", message: "There is no text to speak.")
		}
		return trimmed
	}
}

struct TTSResult: Encodable {
	let output: String
	let bytes: Int
	let format: String
	let requestID: String?
	let characterCount: Int?
	let alignmentFile: String?

	enum CodingKeys: String, CodingKey {
		case output
		case bytes
		case format
		case requestID = "request_id"
		case characterCount = "character_count"
		case alignmentFile = "alignment_file"
	}
}

/// Writes `data` to `path` atomically, reporting failures as a `CLIError`.
func write(_ data: Data, to path: String) throws {
	do {
		try data.write(to: URL(filePath: path), options: .atomic)
	} catch {
		throw CLIError(code: "write_failed", message: "Could not write \(path): \(error.localizedDescription)")
	}
}
