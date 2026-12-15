# SwiftElevenLabs

[![Swift](https://github.com/Cocoanetics/SwiftElevenLabs/actions/workflows/swift.yml/badge.svg)](https://github.com/Cocoanetics/SwiftElevenLabs/actions/workflows/swift.yml)
[![SwiftLint](https://github.com/Cocoanetics/SwiftElevenLabs/actions/workflows/swiftlint.yml/badge.svg)](https://github.com/Cocoanetics/SwiftElevenLabs/actions/workflows/swiftlint.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Swift client and CLI for the [ElevenLabs API](https://elevenlabs.io/docs/api-reference):
text to speech, speech to text, voices and usage.

- **`ElevenLabs`** library: `async`/`await`, `Sendable` value types, typed errors,
  retry with backoff for rate limits and server errors. No dependencies beyond
  Foundation; builds on macOS, iOS, tvOS, watchOS, visionOS and Linux.
- **`elevenlabs`** command-line tool: `tts`, `stt`, `voices`, `usage`, each with
  `--json` output.

## Install

### CLI (Homebrew)

```sh
brew install cocoanetics/tap/elevenlabs
```

Or build it yourself:

```sh
swift build -c release --product elevenlabs
cp "$(swift build -c release --product elevenlabs --show-bin-path)/elevenlabs" /usr/local/bin/
```

### Library (Swift Package Manager)

```swift
dependencies: [
	.package(url: "https://github.com/Cocoanetics/SwiftElevenLabs.git", from: "1.0.0")
],
targets: [
	.target(name: "MyApp", dependencies: [
		.product(name: "ElevenLabs", package: "SwiftElevenLabs")
	])
]
```

## The API key

The library takes the key as an initialiser parameter and never reads it from a
file or the environment. The CLI reads it from `ELEVENLABS_API_KEY`:

```sh
export ELEVENLABS_API_KEY=…   # from https://elevenlabs.io/app/settings/api-keys
```

The key is only ever sent in the `xi-api-key` header. The client's
`description`, `debugDescription` and mirror redact it, and the CLI never prints it.

## Library quick start

```swift
import ElevenLabs

let client = ElevenLabsClient(apiKey: apiKey)

// Text to speech
let speech = try await client.textToSpeech(TextToSpeechRequest(
	text: "It was a dark and stormy night.",
	voiceID: "JBFqnCBsd6RMkjVDRZzb",
	model: .multilingualV2,
	outputFormat: .mp3_44100_192,
	seed: 42
))
try speech.audio.write(to: URL(filePath: "speech.mp3"))
print(speech.requestID ?? "", speech.characterCount ?? 0)
```

### Long texts in chunks (PCM → WAV)

Pass the neighbouring text (and the previous request IDs) so that prosody stays
continuous across chunks, request raw PCM, and wrap it in a WAV header:

```swift
var previousIDs: [String] = []
for (index, chunk) in chunks.enumerated() {
	let speech = try await client.textToSpeech(TextToSpeechRequest(
		text: chunk,
		voiceID: voiceID,
		outputFormat: .pcm_44100,
		seed: 42,
		previousText: index > 0 ? chunks[index - 1] : nil,
		nextText: index + 1 < chunks.count ? chunks[index + 1] : nil,
		previousRequestIDs: previousIDs.isEmpty ? nil : Array(previousIDs.suffix(3))
	))
	let wav = WAV.data(pcm: speech.audio, sampleRate: speech.format.sampleRate ?? 44_100)
	try wav.write(to: URL(filePath: "chunk-\(index).wav"))
	if let id = speech.requestID { previousIDs.append(id) }
}
```

### Timestamps

```swift
let timed = try await client.textToSpeechWithTimestamps(request)
for (character, start) in zip(timed.alignment?.characters ?? [], timed.alignment?.characterStartTimesSeconds ?? []) {
	print(character, start)
}
```

### Speech to text (Scribe)

```swift
let transcription = try await client.speechToText(
	try SpeechToTextRequest(fileURL: URL(filePath: "interview.mp3"), languageCode: "en")
)
print(transcription.text)
for word in transcription.words where word.type == "word" {
	print(word.text, word.start ?? 0, word.end ?? 0)
}
```

### Voices and usage

```swift
let mine = try await client.voices()
print(mine.map(\.name))

let page = try await client.searchSharedVoices(SharedVoiceQuery(search: "narrator", language: "en"))
if let voice = page.voices.first {
	let newID = try await client.addSharedVoice(voiceID: voice.voiceID, publicOwnerID: voice.publicOwnerID, name: "Narrator")
	print("Added as \(newID)")
}

let usage = try await client.usage()
print("\(usage.characterCount)/\(usage.characterLimit), resets \(usage.resetDate?.formatted() ?? "?")")
```

### Errors and retries

Every call throws `ElevenLabsError`. Responses with 429 or 5xx are retried with
exponential backoff (honouring `Retry-After` in seconds or as an HTTP date)
according to the client's `RetryPolicy` (default: 3 retries, 1 s doubling to at
most 30 s). A request that never reached the server is retried too; a timeout or
dropped connection is retried only for read-only requests, never for a billable
POST such as text to speech, which might otherwise be generated and charged twice.
Errors from a response carry the API's `request-id`:

```swift
do {
	_ = try await client.textToSpeech(request)
} catch {
	print(error.localizedDescription, error.statusCode ?? 0, error.requestID ?? "")
}

// A client that waits longer before giving up on rate limits:
let patient = ElevenLabsClient(apiKey: apiKey, retryPolicy: RetryPolicy(maxRetries: 6, maxDelay: .seconds(60)))
```

## CLI quick start

```sh
# Text to speech (format from --format; .wav output requests PCM and adds a header)
elevenlabs tts "Hello from Swift." --voice JBFqnCBsd6RMkjVDRZzb -o hello.mp3
elevenlabs tts --text-file chapter1.txt --voice JBFqnCBsd6RMkjVDRZzb \
  --model eleven_multilingual_v2 --seed 42 --next-text "Chapter two." -o chapter1.wav --json
echo "From standard input" | elevenlabs tts --voice JBFqnCBsd6RMkjVDRZzb -o stdin.mp3

# Speech to text
elevenlabs stt interview.mp3 --language en
elevenlabs stt interview.mp3 --diarize --json > transcript.json

# Voices
elevenlabs voices                                  # your voices
elevenlabs voices --search narrator --language en  # the voice library
elevenlabs voices --add <voice-id> --owner <public-owner-id> --name "Narrator"

# Usage
elevenlabs usage --json
```

`elevenlabs <command> --help` lists every option. With `--json`, results and
errors are printed as JSON on stdout (errors as `{"error": {"code", "message",
"status", "request_id"}}`) and the exit status is non-zero on failure.

## Documentation

The library carries DocC documentation; build it with Xcode
(**Product › Build Documentation**) or `swift package generate-documentation`
with the [Swift-DocC plugin](https://github.com/swiftlang/swift-docc-plugin).

An agent skill for the CLI lives in [`Skills/elevenlabs`](Skills/elevenlabs/SKILL.md).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Security issues: [SECURITY.md](SECURITY.md).

## License

MIT — see [LICENSE](LICENSE).
