import ElevenLabs
import Foundation
import Testing

@Suite("Speech to text, voices and sound effects")
struct SpeechToTextAndVoicesTests {
	@Test("Uploads the audio as multipart form data and decodes words")
	func speechToText() async throws {
		let server = StubServer([
			.json("""
			{"language_code": "en", "language_probability": 0.99, "text": "Hello there",
			 "words": [
			   {"text": "Hello", "start": 0.0, "end": 0.4, "type": "word", "speaker_id": "speaker_0", "logprob": -0.1},
			   {"text": " ", "start": 0.4, "end": 0.45, "type": "spacing"},
			   {"text": "there", "start": 0.45, "end": 0.8, "type": "word"}
			 ],
			 "transcription_id": "tr-1"}
			""")
		])

		let request = SpeechToTextRequest(audio: Data("RIFFfake".utf8), fileName: "chapter.wav", languageCode: "en", diarize: true)
		let transcription = try await server.client().speechToText(request)

		#expect(transcription.text == "Hello there")
		#expect(transcription.languageCode == "en")
		#expect(transcription.words.count == 3)
		#expect(transcription.words[0].speakerID == "speaker_0")
		#expect(transcription.words[2].end == 0.8)
		#expect(transcription.transcriptionID == "tr-1")

		let sent = try #require(server.requests.first)
		#expect(sent.url.path == "/v1/speech-to-text")
		let contentType = try #require(sent.header("Content-Type"))
		#expect(contentType.hasPrefix("multipart/form-data; boundary="))

		let body = try #require(String(bytes: sent.body, encoding: .utf8))
		#expect(body.contains("name=\"model_id\"\r\n\r\nscribe_v1\r\n"))
		#expect(body.contains("name=\"language_code\"\r\n\r\nen\r\n"))
		#expect(body.contains("name=\"timestamps_granularity\"\r\n\r\nword\r\n"))
		#expect(body.contains("name=\"diarize\"\r\n\r\ntrue\r\n"))
		#expect(body.contains("filename=\"chapter.wav\""))
		#expect(body.contains("RIFFfake"))
		#expect(!body.contains("num_speakers"))
		#expect(body.hasSuffix("--\r\n"))
	}

	@Test("A transcript without words decodes to an empty list")
	func transcriptWithoutWords() async throws {
		let server = StubServer([.json(#"{"language_code": "de", "language_probability": 1, "text": "Hallo"}"#)])
		let transcription = try await server.client().speechToText(SpeechToTextRequest(audio: Data([1]), timestampsGranularity: .none))

		#expect(transcription.words.isEmpty)
		#expect(transcription.text == "Hallo")
	}

	@Test("Lists the account's voices")
	func voices() async throws {
		let server = StubServer([
			.json("""
			{"voices": [{"voice_id": "v1", "name": "George", "category": "premade", "labels": {"accent": "british"}, "preview_url": "https://example.com/p.mp3", "extra": 1}]}
			""")
		])

		let voices = try await server.client().voices()

		let expected = Voice(voiceID: "v1", name: "George", category: "premade", labels: ["accent": "british"], previewURL: "https://example.com/p.mp3")
		#expect(voices == [expected])
		#expect(server.requests.first?.url.path == "/v1/voices")
	}

	@Test("Searches the voice library with only the given filters")
	func searchLibrary() async throws {
		let server = StubServer([
			.json("""
			{"voices": [{"public_owner_id": "owner1", "voice_id": "lib1", "name": "Narrator",
			             "accent": "american", "gender": "male", "language": "en", "use_case": "narrative_story"}],
			 "has_more": true}
			""")
		])

		let page = try await server.client().searchSharedVoices(SharedVoiceQuery(search: "narrator", language: "en", pageSize: 10))

		#expect(page.hasMore)
		#expect(page.voices.first?.publicOwnerID == "owner1")
		#expect(page.voices.first?.useCase == "narrative_story")

		let sent = try #require(server.requests.first)
		#expect(sent.url.path == "/v1/shared-voices")
		#expect(sent.queryValue("search") == "narrator")
		#expect(sent.queryValue("language") == "en")
		#expect(sent.queryValue("page_size") == "10")
		#expect(sent.queryValue("gender") == nil)
	}

	@Test("Adds a library voice to the account under a new name")
	func addSharedVoice() async throws {
		let server = StubServer([.json(#"{"voice_id": "new-voice"}"#)])

		let voiceID = try await server.client().addSharedVoice(voiceID: "lib1", publicOwnerID: "owner1", name: "Book Narrator")

		#expect(voiceID == "new-voice")
		let sent = try #require(server.requests.first)
		#expect(sent.method == "POST")
		#expect(sent.url.path == "/v1/voices/add/owner1/lib1")
		#expect(sent.jsonBody["new_name"] as? String == "Book Narrator")
	}

	@Test("Generates a sound effect")
	func soundEffect() async throws {
		let server = StubServer([StubResponse(status: 200, headers: ["request-id": "sfx-1"], body: Data([9, 9]))])

		let effect = try await server.client().soundEffect(SoundEffectRequest(text: "door creak", durationSeconds: 2))

		#expect(effect.audio == Data([9, 9]))
		#expect(effect.requestID == "sfx-1")
		let sent = try #require(server.requests.first)
		#expect(sent.url.path == "/v1/sound-generation")
		#expect(sent.jsonBody["duration_seconds"] as? Double == 2)
	}

	@Test("A body that does not match the endpoint is a decoding error with the request ID")
	func decodingError() async throws {
		let server = StubServer([.json(#"{"unexpected": true}"#, headers: ["request-id": "req-bad"])])

		do {
			_ = try await server.client().voices()
			Issue.record("Expected an error")
		} catch {
			guard case .decoding(_, let requestID) = error else {
				Issue.record("Expected a decoding error, got \(error)")
				return
			}
			#expect(requestID == "req-bad")
		}
	}
}
