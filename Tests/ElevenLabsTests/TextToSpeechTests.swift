import ElevenLabs
import Foundation
import Testing

@Suite("Text to speech")
struct TextToSpeechTests {
	@Test("Sends voice, model, format, seed and continuity text; returns the audio and headers")
	func textToSpeech() async throws {
		let audio = Data([0x01, 0x02, 0x03, 0x04])
		let server = StubServer([
			StubResponse(status: 200, headers: ["Content-Type": "audio/pcm", "request-id": "req-1", "x-character-count": "12"], body: audio)
		])

		let request = TextToSpeechRequest(
			text: "Hello world.",
			voiceID: "voice123",
			model: .multilingualV2,
			outputFormat: .pcm_44100,
			voiceSettings: VoiceSettings(stability: 0.5, speed: 1.1),
			languageCode: "de",
			seed: 42,
			previousText: "Before.",
			nextText: "After.",
			previousRequestIDs: ["req-0"]
		)
		let speech = try await server.client().textToSpeech(request)

		#expect(speech.audio == audio)
		#expect(speech.format == .pcm_44100)
		#expect(speech.requestID == "req-1")
		#expect(speech.characterCount == 12)

		let sent = try #require(server.requests.first)
		#expect(sent.method == "POST")
		#expect(sent.url.path == "/v1/text-to-speech/voice123")
		#expect(sent.queryValue("output_format") == "pcm_44100")
		#expect(sent.header("xi-api-key") == "test-key")

		let body = sent.jsonBody
		#expect(body["text"] as? String == "Hello world.")
		#expect(body["model_id"] as? String == "eleven_multilingual_v2")
		#expect(body["seed"] as? Int == 42)
		#expect(body["language_code"] as? String == "de")
		#expect(body["previous_text"] as? String == "Before.")
		#expect(body["next_text"] as? String == "After.")
		#expect(body["previous_request_ids"] as? [String] == ["req-0"])
		let settings = try #require(body["voice_settings"] as? [String: Any])
		#expect(settings["stability"] as? Double == 0.5)
		#expect(settings["speed"] as? Double == 1.1)
		#expect(settings["similarity_boost"] == nil)
		#expect(body["next_request_ids"] == nil)
	}

	@Test("Decodes Base64 audio and alignment from the with-timestamps endpoint")
	func withTimestamps() async throws {
		let server = StubServer([
			.json("""
			{"audio_base64": "AQID",
			 "alignment": {"characters": ["H", "i"], "character_start_times_seconds": [0, 0.1], "character_end_times_seconds": [0.1, 0.2]},
			 "normalized_alignment": null}
			""", headers: ["request-id": "req-2"])
		])

		let speech = try await server.client().textToSpeechWithTimestamps(TextToSpeechRequest(text: "Hi", voiceID: "v"))

		#expect(speech.audio == Data([1, 2, 3]))
		#expect(speech.alignment?.characters == ["H", "i"])
		#expect(speech.alignment?.characterEndTimesSeconds == [0.1, 0.2])
		#expect(speech.normalizedAlignment == nil)
		#expect(speech.requestID == "req-2")
		#expect(server.requests.first?.url.path == "/v1/text-to-speech/v/with-timestamps")
	}

	@Test("Rejects an empty text and a voice ID that would change the path, without a request")
	func invalidInput() async throws {
		let server = StubServer([])
		let client = server.client()

		await #expect(throws: ElevenLabsError.invalidRequest("The text to speak is empty.")) {
			try await client.textToSpeech(TextToSpeechRequest(text: "", voiceID: "v"))
		}
		await #expect(throws: ElevenLabsError.self) {
			try await client.textToSpeech(TextToSpeechRequest(text: "x", voiceID: "../v1/user"))
		}
		#expect(server.requests.isEmpty)
	}

	@Test("Output format exposes codec, sample rate and file extension")
	func outputFormat() {
		#expect(OutputFormat.pcm_44100.isPCM)
		#expect(OutputFormat.pcm_44100.sampleRate == 44_100)
		#expect(OutputFormat.mp3_44100_192.codec == "mp3")
		#expect(OutputFormat.mp3_44100_192.fileExtension == "mp3")
		#expect(!OutputFormat.mp3_44100_192.isPCM)
		#expect(OutputFormat(rawValue: "pcm_24000").sampleRate == 24_000)
	}

	@Test("WAV wraps PCM with a 44-byte RIFF header")
	func wav() {
		let pcm = Data(repeating: 0x7F, count: 100)
		let wav = WAV.data(pcm: pcm, sampleRate: 44_100)

		#expect(wav.count == 144)
		#expect(String(bytes: wav.prefix(4), encoding: .ascii) == "RIFF")
		#expect(String(bytes: wav[8..<12], encoding: .ascii) == "WAVE")
		#expect(String(bytes: wav[36..<40], encoding: .ascii) == "data")
		#expect(wav[24..<28].elementsEqual([0x44, 0xAC, 0x00, 0x00]))
		#expect(wav[40..<44].elementsEqual([100, 0, 0, 0]))
		#expect(wav.suffix(100) == pcm)
	}
}
