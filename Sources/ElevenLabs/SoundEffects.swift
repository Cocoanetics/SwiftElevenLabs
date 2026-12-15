import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A sound-effect request for `POST /v1/sound-generation`.
public struct SoundEffectRequest: Sendable, Equatable {
	/// A description of the sound, e.g. "a wooden door creaking open".
	public var text: String
	/// 0.5…30 seconds; `nil` lets the model choose.
	public var durationSeconds: Double?
	/// 0…1. Higher follows the prompt more literally.
	public var promptInfluence: Double?
	/// The audio format of the result.
	public var outputFormat: OutputFormat

	public init(text: String, durationSeconds: Double? = nil, promptInfluence: Double? = nil, outputFormat: OutputFormat = .mp3_44100_128) {
		self.text = text
		self.durationSeconds = durationSeconds
		self.promptInfluence = promptInfluence
		self.outputFormat = outputFormat
	}

	struct Body: Encodable {
		let text: String
		let durationSeconds: Double?
		let promptInfluence: Double?

		enum CodingKeys: String, CodingKey {
			case text
			case durationSeconds = "duration_seconds"
			case promptInfluence = "prompt_influence"
		}
	}
}

extension ElevenLabsClient {
	/// Generates a sound effect from a text description.
	///
	/// `POST /v1/sound-generation`
	public func soundEffect(_ request: SoundEffectRequest) async throws(ElevenLabsError) -> SpeechAudio {
		guard !request.text.isEmpty else {
			throw .invalidRequest("The sound description is empty.")
		}

		let query = [URLQueryItem(name: "output_format", value: request.outputFormat.rawValue)]
		var urlRequest = try makeRequest(method: "POST", path: "v1/sound-generation", query: query, accept: "audio/*")
		urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
		let body = SoundEffectRequest.Body(text: request.text, durationSeconds: request.durationSeconds, promptInfluence: request.promptInfluence)
		urlRequest.httpBody = try jsonBody(body)
		let result = try await send(urlRequest)
		return SpeechAudio(audio: result.data, format: request.outputFormat, requestID: result.requestID)
	}
}
