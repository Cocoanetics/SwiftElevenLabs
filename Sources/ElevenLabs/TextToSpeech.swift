import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Per-request overrides of a voice's stored settings. Leave a value `nil` to use the voice's own.
public struct VoiceSettings: Sendable, Codable, Equatable {
	/// 0…1. Lower is more expressive, higher is more consistent.
	public var stability: Double?
	/// 0…1. How closely the output follows the original voice.
	public var similarityBoost: Double?
	/// 0…1. Style exaggeration; adds latency when above 0.
	public var style: Double?
	/// Boosts similarity to the original speaker at slightly higher latency.
	public var useSpeakerBoost: Bool?
	/// 0.7…1.2. Speaking rate; 1.0 is normal.
	public var speed: Double?

	public init(stability: Double? = nil, similarityBoost: Double? = nil, style: Double? = nil, useSpeakerBoost: Bool? = nil, speed: Double? = nil) {
		self.stability = stability
		self.similarityBoost = similarityBoost
		self.style = style
		self.useSpeakerBoost = useSpeakerBoost
		self.speed = speed
	}

	enum CodingKeys: String, CodingKey {
		case stability
		case similarityBoost = "similarity_boost"
		case style
		case useSpeakerBoost = "use_speaker_boost"
		case speed
	}
}

/// Whether the API normalises numbers, dates and abbreviations into words before speaking.
public enum TextNormalization: String, Sendable, Codable {
	case auto
	case on
	case off
}

/// A text-to-speech request for `POST /v1/text-to-speech/{voice_id}`.
public struct TextToSpeechRequest: Sendable, Equatable {
	/// The text to speak.
	public var text: String
	/// The voice to speak it with.
	public var voiceID: String
	/// The model; defaults to ``ModelID/multilingualV2``.
	public var model: ModelID
	/// The audio format of the result; defaults to ``OutputFormat/mp3_44100_128``.
	public var outputFormat: OutputFormat
	/// Per-request voice setting overrides.
	public var voiceSettings: VoiceSettings?
	/// ISO 639-1 language code to enforce (supported by the Flash/Turbo and v3+ models).
	public var languageCode: String?
	/// 0…4294967295. The same seed, text and settings give (mostly) the same audio.
	public var seed: UInt32?
	/// The text that came before this request, to keep prosody continuous across chunks.
	public var previousText: String?
	/// The text that comes after this request.
	public var nextText: String?
	/// Request IDs of up to three preceding generations, for continuity.
	public var previousRequestIDs: [String]?
	/// Request IDs of up to three following generations.
	public var nextRequestIDs: [String]?
	/// Number and abbreviation normalisation.
	public var applyTextNormalization: TextNormalization?
	/// Set to `false` for zero-retention mode (enterprise only).
	public var enableLogging: Bool?

	public init(
		text: String,
		voiceID: String,
		model: ModelID = .multilingualV2,
		outputFormat: OutputFormat = .mp3_44100_128,
		voiceSettings: VoiceSettings? = nil,
		languageCode: String? = nil,
		seed: UInt32? = nil,
		previousText: String? = nil,
		nextText: String? = nil,
		previousRequestIDs: [String]? = nil,
		nextRequestIDs: [String]? = nil,
		applyTextNormalization: TextNormalization? = nil,
		enableLogging: Bool? = nil
	) {
		self.text = text
		self.voiceID = voiceID
		self.model = model
		self.outputFormat = outputFormat
		self.voiceSettings = voiceSettings
		self.languageCode = languageCode
		self.seed = seed
		self.previousText = previousText
		self.nextText = nextText
		self.previousRequestIDs = previousRequestIDs
		self.nextRequestIDs = nextRequestIDs
		self.applyTextNormalization = applyTextNormalization
		self.enableLogging = enableLogging
	}

	/// The JSON body; voice ID, output format and logging travel in the URL.
	struct Body: Encodable {
		let text: String
		let modelID: ModelID
		let voiceSettings: VoiceSettings?
		let languageCode: String?
		let seed: UInt32?
		let previousText: String?
		let nextText: String?
		let previousRequestIDs: [String]?
		let nextRequestIDs: [String]?
		let applyTextNormalization: TextNormalization?

		enum CodingKeys: String, CodingKey {
			case text
			case modelID = "model_id"
			case voiceSettings = "voice_settings"
			case languageCode = "language_code"
			case seed
			case previousText = "previous_text"
			case nextText = "next_text"
			case previousRequestIDs = "previous_request_ids"
			case nextRequestIDs = "next_request_ids"
			case applyTextNormalization = "apply_text_normalization"
		}
	}

	var body: Body {
		Body(
			text: text,
			modelID: model,
			voiceSettings: voiceSettings,
			languageCode: languageCode,
			seed: seed,
			previousText: previousText,
			nextText: nextText,
			previousRequestIDs: previousRequestIDs,
			nextRequestIDs: nextRequestIDs,
			applyTextNormalization: applyTextNormalization
		)
	}

	var query: [URLQueryItem] {
		var items = [URLQueryItem(name: "output_format", value: outputFormat.rawValue)]
		if let enableLogging {
			items.append(URLQueryItem(name: "enable_logging", value: enableLogging ? "true" : "false"))
		}
		return items
	}
}

/// Generated audio and what the API reported about it.
public struct SpeechAudio: Sendable, Equatable {
	/// The audio bytes in ``format``. PCM is headerless; see ``WAV/data(pcm:sampleRate:)``.
	public let audio: Data
	/// The format the audio was requested in.
	public let format: OutputFormat
	/// The `request-id` header; pass it as `previousRequestIDs` of the next chunk.
	public let requestID: String?
	/// The `x-character-count` header: characters billed for this request.
	public let characterCount: Int?
	/// Character timing, present when requested ``ElevenLabsClient/textToSpeechWithTimestamps(_:)``.
	public let alignment: Alignment?
	/// Character timing of the normalised text the model actually spoke.
	public let normalizedAlignment: Alignment?

	public init(
		audio: Data,
		format: OutputFormat,
		requestID: String? = nil,
		characterCount: Int? = nil,
		alignment: Alignment? = nil,
		normalizedAlignment: Alignment? = nil
	) {
		self.audio = audio
		self.format = format
		self.requestID = requestID
		self.characterCount = characterCount
		self.alignment = alignment
		self.normalizedAlignment = normalizedAlignment
	}
}

/// Per-character timing of generated speech.
public struct Alignment: Sendable, Codable, Equatable {
	public let characters: [String]
	public let characterStartTimesSeconds: [Double]
	public let characterEndTimesSeconds: [Double]

	public init(characters: [String], characterStartTimesSeconds: [Double], characterEndTimesSeconds: [Double]) {
		self.characters = characters
		self.characterStartTimesSeconds = characterStartTimesSeconds
		self.characterEndTimesSeconds = characterEndTimesSeconds
	}

	enum CodingKeys: String, CodingKey {
		case characters
		case characterStartTimesSeconds = "character_start_times_seconds"
		case characterEndTimesSeconds = "character_end_times_seconds"
	}
}

struct TimestampedSpeechResponse: Decodable {
	let audioBase64: String
	let alignment: Alignment?
	let normalizedAlignment: Alignment?

	enum CodingKeys: String, CodingKey {
		case audioBase64 = "audio_base64"
		case alignment
		case normalizedAlignment = "normalized_alignment"
	}
}

extension ElevenLabsClient {
	/// Converts text to speech.
	///
	/// `POST /v1/text-to-speech/{voice_id}`
	public func textToSpeech(_ request: TextToSpeechRequest) async throws(ElevenLabsError) -> SpeechAudio {
		let urlRequest = try speechRequest(request, path: "v1/text-to-speech/\(try pathComponent(request.voiceID))", accept: "audio/*")
		let result = try await send(urlRequest)

		return SpeechAudio(
			audio: result.data,
			format: request.outputFormat,
			requestID: result.requestID,
			characterCount: result.response.value(forHTTPHeaderField: "x-character-count").flatMap { Int($0) }
		)
	}

	/// Converts text to speech and returns per-character timing alongside the audio.
	///
	/// `POST /v1/text-to-speech/{voice_id}/with-timestamps`
	public func textToSpeechWithTimestamps(_ request: TextToSpeechRequest) async throws(ElevenLabsError) -> SpeechAudio {
		let path = "v1/text-to-speech/\(try pathComponent(request.voiceID))/with-timestamps"
		let result = try await send(try speechRequest(request, path: path, accept: "application/json"))
		let response = try decode(TimestampedSpeechResponse.self, from: result)

		guard let audio = Data(base64Encoded: response.audioBase64) else {
			throw .decoding("audio_base64 is not valid Base64", requestID: result.requestID)
		}

		return SpeechAudio(
			audio: audio,
			format: request.outputFormat,
			requestID: result.requestID,
			characterCount: result.response.value(forHTTPHeaderField: "x-character-count").flatMap { Int($0) },
			alignment: response.alignment,
			normalizedAlignment: response.normalizedAlignment
		)
	}

	private func speechRequest(_ request: TextToSpeechRequest, path: String, accept: String) throws(ElevenLabsError) -> URLRequest {
		guard !request.text.isEmpty else {
			throw .invalidRequest("The text to speak is empty.")
		}

		var urlRequest = try makeRequest(method: "POST", path: path, query: request.query, accept: accept)
		urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
		urlRequest.httpBody = try jsonBody(request.body)
		return urlRequest
	}

	/// Validates an ID that is placed into a URL path.
	func pathComponent(_ id: String) throws(ElevenLabsError) -> String {
		let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty, !trimmed.contains("/"), !trimmed.contains("?"), !trimmed.contains("#"), trimmed != "..", trimmed != "." else {
			throw .invalidRequest("Invalid ID \"\(id)\".")
		}
		return trimmed
	}
}
