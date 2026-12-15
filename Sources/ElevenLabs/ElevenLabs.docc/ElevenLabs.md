# ``ElevenLabs``

A Swift client for the ElevenLabs API: text to speech, speech to text, voices and usage.

## Overview

``ElevenLabsClient`` wraps the ElevenLabs REST API with `async`/`await`, `Sendable`
value types and a typed ``ElevenLabsError``. It needs nothing beyond Foundation
(FoundationNetworking on Linux).

The API key is always passed in by the caller. The library never reads it from a
file or the environment and never logs it.

```swift
import ElevenLabs

let client = ElevenLabsClient(apiKey: apiKey)

let speech = try await client.textToSpeech(TextToSpeechRequest(
	text: "Chapter one.",
	voiceID: "JBFqnCBsd6RMkjVDRZzb",
	model: .multilingualV2,
	outputFormat: .pcm_44100,
	seed: 42,
	nextText: "It was a dark and stormy night."
))

let wav = WAV.data(pcm: speech.audio, sampleRate: speech.format.sampleRate ?? 44_100)
```

Rate-limited (429) and server-error (5xx) responses are retried with exponential
backoff according to the client's ``RetryPolicy``, honouring `Retry-After`. A
timeout or dropped connection is retried only for read-only requests, so a
billable generation is never sent twice. Errors
from a response carry the API's `request-id` in ``ElevenLabsError/requestID``.

## Topics

### Client

- ``ElevenLabsClient``
- ``RetryPolicy``
- ``ElevenLabsError``

### Text to speech

- ``TextToSpeechRequest``
- ``VoiceSettings``
- ``TextNormalization``
- ``SpeechAudio``
- ``Alignment``
- ``ModelID``
- ``OutputFormat``
- ``WAV``

### Speech to text

- ``SpeechToTextRequest``
- ``TimestampGranularity``
- ``Transcription``

### Voices

- ``Voice``
- ``SharedVoice``
- ``SharedVoiceQuery``
- ``SharedVoicePage``

### Usage

- ``Usage``

### Sound effects

- ``SoundEffectRequest``
