import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// How finely a transcription is timed.
public enum TimestampGranularity: String, Sendable, Codable, CaseIterable {
	case none
	case word
	case character
}

/// A speech-to-text (Scribe) request for `POST /v1/speech-to-text`.
public struct SpeechToTextRequest: Sendable, Equatable {
	/// The audio or video file contents.
	public var audio: Data
	/// The file name sent with the upload; its extension helps the API detect the format.
	public var fileName: String
	/// The model; defaults to ``ModelID/scribeV1``.
	public var model: ModelID
	/// ISO 639-1 or 639-3 code of the spoken language; `nil` lets the model detect it.
	public var languageCode: String?
	/// Word or character timestamps; defaults to ``TimestampGranularity/word``.
	public var timestampsGranularity: TimestampGranularity
	/// Whether to label which speaker said each word.
	public var diarize: Bool?
	/// The maximum number of speakers, 1…32, as a hint for diarisation.
	public var numberOfSpeakers: Int?
	/// Whether to tag sounds such as `(laughter)` in the transcript.
	public var tagAudioEvents: Bool?

	public init(
		audio: Data,
		fileName: String = "audio.mp3",
		model: ModelID = .scribeV1,
		languageCode: String? = nil,
		timestampsGranularity: TimestampGranularity = .word,
		diarize: Bool? = nil,
		numberOfSpeakers: Int? = nil,
		tagAudioEvents: Bool? = nil
	) {
		self.audio = audio
		self.fileName = fileName
		self.model = model
		self.languageCode = languageCode
		self.timestampsGranularity = timestampsGranularity
		self.diarize = diarize
		self.numberOfSpeakers = numberOfSpeakers
		self.tagAudioEvents = tagAudioEvents
	}

	/// Reads the audio from `fileURL` and uses its file name.
	public init(
		fileURL: URL,
		model: ModelID = .scribeV1,
		languageCode: String? = nil,
		timestampsGranularity: TimestampGranularity = .word
	) throws(ElevenLabsError) {
		let audio: Data
		do {
			audio = try Data(contentsOf: fileURL)
		} catch {
			throw .invalidRequest("Could not read \(fileURL.path): \(error.localizedDescription)")
		}
		self.init(audio: audio, fileName: fileURL.lastPathComponent, model: model, languageCode: languageCode, timestampsGranularity: timestampsGranularity)
	}

	var form: MultipartForm {
		var form = MultipartForm()
		form.addField("model_id", model.rawValue)
		if let languageCode { form.addField("language_code", languageCode) }
		form.addField("timestamps_granularity", timestampsGranularity.rawValue)
		if let diarize { form.addField("diarize", diarize ? "true" : "false") }
		if let numberOfSpeakers { form.addField("num_speakers", String(numberOfSpeakers)) }
		if let tagAudioEvents { form.addField("tag_audio_events", tagAudioEvents ? "true" : "false") }
		form.addFile("file", fileName: fileName, data: audio)
		return form
	}
}

/// The result of a speech-to-text request.
public struct Transcription: Sendable, Codable, Equatable {
	/// The detected (or requested) language code.
	public let languageCode: String?
	/// Confidence in ``languageCode``, 0…1.
	public let languageProbability: Double?
	/// The full transcript.
	public let text: String
	/// Words, spacing and audio events with timing; empty when timestamps were off.
	public let words: [Word]
	/// The ID ElevenLabs assigned to this transcription.
	public let transcriptionID: String?

	public init(languageCode: String?, languageProbability: Double?, text: String, words: [Word], transcriptionID: String? = nil) {
		self.languageCode = languageCode
		self.languageProbability = languageProbability
		self.text = text
		self.words = words
		self.transcriptionID = transcriptionID
	}

	public init(from decoder: any Decoder) throws {
		let container = try decoder.container(keyedBy: CodingKeys.self)
		languageCode = try container.decodeIfPresent(String.self, forKey: .languageCode)
		languageProbability = try container.decodeIfPresent(Double.self, forKey: .languageProbability)
		text = try container.decode(String.self, forKey: .text)
		words = try container.decodeIfPresent([Word].self, forKey: .words) ?? []
		transcriptionID = try container.decodeIfPresent(String.self, forKey: .transcriptionID)
	}

	enum CodingKeys: String, CodingKey {
		case languageCode = "language_code"
		case languageProbability = "language_probability"
		case text
		case words
		case transcriptionID = "transcription_id"
	}

	/// One timed element of a transcript.
	public struct Word: Sendable, Codable, Equatable {
		/// The word, the whitespace, or the audio event text.
		public let text: String
		/// Start time in seconds.
		public let start: Double?
		/// End time in seconds.
		public let end: Double?
		/// `word`, `spacing` or `audio_event`.
		public let type: String
		/// The speaker label when diarisation was on.
		public let speakerID: String?
		/// Log probability of the word.
		public let logprob: Double?

		public init(text: String, start: Double?, end: Double?, type: String, speakerID: String? = nil, logprob: Double? = nil) {
			self.text = text
			self.start = start
			self.end = end
			self.type = type
			self.speakerID = speakerID
			self.logprob = logprob
		}

		enum CodingKeys: String, CodingKey {
			case text
			case start
			case end
			case type
			case speakerID = "speaker_id"
			case logprob
		}
	}
}

extension ElevenLabsClient {
	/// Transcribes audio with Scribe.
	///
	/// `POST /v1/speech-to-text`
	public func speechToText(_ request: SpeechToTextRequest) async throws(ElevenLabsError) -> Transcription {
		guard !request.audio.isEmpty else {
			throw .invalidRequest("The audio to transcribe is empty.")
		}

		let form = request.form
		var urlRequest = try makeRequest(method: "POST", path: "v1/speech-to-text")
		urlRequest.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
		urlRequest.httpBody = form.body
		return try decode(Transcription.self, from: try await send(urlRequest))
	}
}

/// A `multipart/form-data` body.
struct MultipartForm {
	let boundary = "ElevenLabs-\(UUID().uuidString)"
	private var data = Data()

	var contentType: String {
		"multipart/form-data; boundary=\(boundary)"
	}

	mutating func addField(_ name: String, _ value: String) {
		append("--\(boundary)\r\n")
		append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
		append("\(value)\r\n")
	}

	mutating func addFile(_ name: String, fileName: String, data fileData: Data, mimeType: String = "application/octet-stream") {
		let safeName = fileName.replacingOccurrences(of: "\"", with: "_").replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
		append("--\(boundary)\r\n")
		append("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(safeName)\"\r\n")
		append("Content-Type: \(mimeType)\r\n\r\n")
		data.append(fileData)
		append("\r\n")
	}

	/// The body including the closing boundary.
	var body: Data {
		var result = data
		result.append(Data("--\(boundary)--\r\n".utf8))
		return result
	}

	private mutating func append(_ string: String) {
		data.append(Data(string.utf8))
	}
}
