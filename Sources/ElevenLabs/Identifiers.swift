import Foundation

/// A text-to-speech, speech-to-text or sound model ID such as `eleven_multilingual_v2`.
///
/// The constants cover the common models; any other ID works through
/// ``init(rawValue:)`` or a string literal, so new models need no library update.
public struct ModelID: RawRepresentable, Hashable, Sendable, Codable, ExpressibleByStringLiteral, CustomStringConvertible {
	public let rawValue: String

	public init(rawValue: String) {
		self.rawValue = rawValue
	}

	public init(stringLiteral value: String) {
		self.rawValue = value
	}

	public init(from decoder: any Decoder) throws {
		rawValue = try decoder.singleValueContainer().decode(String.self)
	}

	public func encode(to encoder: any Encoder) throws {
		var container = encoder.singleValueContainer()
		try container.encode(rawValue)
	}

	public var description: String {
		rawValue
	}

	// Text to speech

	/// `eleven_v4`
	public static let elevenV4: ModelID = "eleven_v4"
	/// `eleven_v3`
	public static let elevenV3: ModelID = "eleven_v3"
	/// `eleven_multilingual_v2`, the default for ``TextToSpeechRequest``.
	public static let multilingualV2: ModelID = "eleven_multilingual_v2"
	/// `eleven_flash_v2_5`
	public static let flashV2_5: ModelID = "eleven_flash_v2_5"
	/// `eleven_turbo_v2_5`
	public static let turboV2_5: ModelID = "eleven_turbo_v2_5"

	// Speech to text

	/// `scribe_v1`, the default for ``SpeechToTextRequest``.
	public static let scribeV1: ModelID = "scribe_v1"
	/// `scribe_v2`
	public static let scribeV2: ModelID = "scribe_v2"
}

/// An audio `output_format` such as `mp3_44100_128` or `pcm_44100`.
///
/// The format string is `codec_samplerate[_bitrate]`. Higher-quality formats
/// (e.g. `mp3_44100_192`, `pcm_44100`) need a Creator or Pro subscription.
public struct OutputFormat: RawRepresentable, Hashable, Sendable, Codable, ExpressibleByStringLiteral, CustomStringConvertible {
	public let rawValue: String

	public init(rawValue: String) {
		self.rawValue = rawValue
	}

	public init(stringLiteral value: String) {
		self.rawValue = value
	}

	public init(from decoder: any Decoder) throws {
		rawValue = try decoder.singleValueContainer().decode(String.self)
	}

	public func encode(to encoder: any Encoder) throws {
		var container = encoder.singleValueContainer()
		try container.encode(rawValue)
	}

	public var description: String {
		rawValue
	}

	public static let mp3_22050_32: OutputFormat = "mp3_22050_32"
	public static let mp3_44100_64: OutputFormat = "mp3_44100_64"
	public static let mp3_44100_96: OutputFormat = "mp3_44100_96"
	public static let mp3_44100_128: OutputFormat = "mp3_44100_128"
	public static let mp3_44100_192: OutputFormat = "mp3_44100_192"
	public static let pcm_16000: OutputFormat = "pcm_16000"
	public static let pcm_22050: OutputFormat = "pcm_22050"
	public static let pcm_24000: OutputFormat = "pcm_24000"
	public static let pcm_44100: OutputFormat = "pcm_44100"
	public static let pcm_48000: OutputFormat = "pcm_48000"
	public static let ulaw_8000: OutputFormat = "ulaw_8000"
	public static let opus_48000_128: OutputFormat = "opus_48000_128"

	/// The codec part: `mp3`, `pcm`, `ulaw`, `alaw` or `opus`.
	public var codec: String {
		String(rawValue.prefix { $0 != "_" })
	}

	/// The sample rate in Hz, if the format string names one.
	public var sampleRate: Int? {
		let parts = rawValue.split(separator: "_")
		return parts.count >= 2 ? Int(parts[1]) : nil
	}

	/// Whether the audio is raw 16-bit little-endian mono PCM without a header.
	public var isPCM: Bool {
		codec == "pcm"
	}

	/// The usual file extension for audio in this format.
	public var fileExtension: String {
		switch codec {
		case "mp3": return "mp3"
		case "pcm": return "pcm"
		case "opus": return "opus"
		case "ulaw", "alaw": return "raw"
		default: return codec
		}
	}
}
