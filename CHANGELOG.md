# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.0]

### Added

- `ElevenLabs` library: `ElevenLabsClient` with `async`/`await`, `Sendable` types
  and typed `ElevenLabsError` errors that carry the API's `request-id`.
- Text to speech with model, voice settings, `seed`, `language_code`,
  `output_format`, `previous_text`/`next_text`, previous/next request IDs and text
  normalisation; a with-timestamps variant returning character alignment.
- Speech to text (Scribe) with language, word/character timestamps, diarisation
  and audio-event tagging.
- Voices: list account voices, search the voice library, add a library voice.
- Usage: characters used, limit and reset date of the current period.
- Sound effects generation.
- `WAV` helper to wrap PCM output in a WAV header.
- Retry with exponential backoff for 429 and 5xx responses, honouring `Retry-After`
  (seconds or HTTP date). Timeouts and dropped connections are retried only for
  idempotent requests, so billable generations are never replayed.
- With `--json`, argument and validation errors are printed as the JSON error
  envelope too (`invalid_arguments`).
- `elevenlabs` CLI with `tts`, `stt`, `voices` (`--search`, `--add`) and `usage`,
  each with `--json`; `--version` from the git tag.
- Agent skill `Skills/elevenlabs/SKILL.md`.

[Unreleased]: https://github.com/Cocoanetics/SwiftElevenLabs/compare/1.0.0...HEAD
[1.0.0]: https://github.com/Cocoanetics/SwiftElevenLabs/releases/tag/1.0.0
