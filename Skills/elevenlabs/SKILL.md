---
name: elevenlabs
description: >
  Use the ElevenLabs API from the command line with the elevenlabs CLI. Use when
  you need to turn text into speech audio (MP3, WAV/PCM) with a chosen voice,
  transcribe an audio or video file to text with word timestamps, list or search
  ElevenLabs voices and add one to the account, or check how many characters of
  the ElevenLabs subscription are used and when they reset.
homepage: https://github.com/Cocoanetics/SwiftElevenLabs
metadata:
  openclaw:
    emoji: "🗣️"
    os: ["darwin", "linux"]
    requires:
      bins: ["elevenlabs"]
      env: ["ELEVENLABS_API_KEY"]
    install:
      - id: brew
        kind: brew
        formula: cocoanetics/tap/elevenlabs
        bins: ["elevenlabs"]
        label: "Install elevenlabs via Homebrew"
---

# ElevenLabs CLI

`elevenlabs` calls the ElevenLabs API: text to speech, speech to text (Scribe),
voices and usage. Every command takes `--json` for machine-readable output.

## Setup

```sh
brew install cocoanetics/tap/elevenlabs
elevenlabs --version
```

The API key comes from the environment variable `ELEVENLABS_API_KEY`, and only
from there. If it is missing, every command fails with the error code
`missing_api_key`; ask the user to set it. Never print, echo, log or write the
key into a file, a command line or a message.

## Commands

| You want | Command |
| --- | --- |
| Speech from text | `elevenlabs tts "text" --voice <voice-id> -o out.mp3` |
| Speech from a text file or stdin | `elevenlabs tts --text-file in.txt --voice <id> -o out.wav` / `… \| elevenlabs tts --voice <id> -o out.mp3` |
| Text from audio/video | `elevenlabs stt file.mp3 [--language en]` |
| Transcript with word timings | `elevenlabs stt file.mp3 --json` |
| Your voices | `elevenlabs voices` |
| Search the voice library | `elevenlabs voices --search "calm narrator" [--language de] [--gender female]` |
| Add a library voice | `elevenlabs voices --add <voice-id> --owner <public-owner-id> --name "Name"` |
| Characters used / left / reset | `elevenlabs usage` |

`elevenlabs <command> --help` lists every option.

## Text to speech

- `--voice` is a voice ID (from `elevenlabs voices`), not a name.
- `--model` defaults to `eleven_multilingual_v2`; others: `eleven_v3`,
  `eleven_flash_v2_5`, `eleven_turbo_v2_5`, …
- `--format`: `mp3_44100_128` (default), `mp3_44100_192`, `pcm_16000` … `pcm_48000`,
  `ulaw_8000`, `opus_48000_128`. Writing to a `.wav` file requests `pcm_44100`
  (or the `pcm_*` rate you give) and adds a WAV header; `.pcm` gets raw 16-bit
  little-endian mono samples. Higher-quality formats need a paid plan.
- Reproducibility: `--seed <n>` with the same text and settings gives
  (mostly) the same audio.
- Long texts: split into chunks and pass `--previous-text` / `--next-text` (the
  neighbouring chunks) and `--previous-request-id <id>` (the `request_id` of up to
  three previous chunks, repeat the option) so the voice flows across chunks.
- `--language <iso-639-1>` enforces a language; `--stability`, `--similarity`,
  `--style`, `--speed`, `--speaker-boost`/`--no-speaker-boost` override the voice
  settings; `--normalization auto|on|off` controls reading of numbers.
- `--alignment timing.json` also writes per-character start/end times.

`--json` prints:

```json
{"bytes": 123456, "character_count": 42, "format": "mp3_44100_128", "output": "out.mp3", "request_id": "…"}
```

## Speech to text

`elevenlabs stt <file>` prints the transcript. `--json` prints the full result:
`text`, `language_code`, `language_probability` and `words` (each with `text`,
`start`, `end` in seconds, `type` = `word`/`spacing`/`audio_event`, and
`speaker_id` with `--diarize`). Options: `--model scribe_v1|scribe_v2`,
`--language`, `--timestamps none|word|character`, `--diarize`, `--speakers <n>`,
`--no-audio-events`.

## Voices

Without options, lists the account's voices (`voice_id`, `name`, `category`,
tab-separated). `--search` (and `--language`, `--gender`, `--age`, `--accent`,
`--page`, `--page-size`) searches the public library; each line shows
`voice_id`, `public_owner_id`, `name` and traits. To use a library voice for TTS,
add it with `--add <voice_id> --owner <public_owner_id> --name <name>` and use
the returned voice ID.

## Usage

`elevenlabs usage --json` prints `character_count`, `character_limit`,
`characters_remaining`, `next_character_count_reset_unix`, `resets_at` (ISO 8601),
`tier` and `status`. Check it before a large TTS job: TTS bills one character per
character of text.

## Errors

The exit status is non-zero on failure. With `--json`, the error is printed on
stdout as:

```json
{"error": {"code": "voice_not_found", "message": "…", "status": 404, "request_id": "…"}}
```

`code` is the API's status (e.g. `voice_not_found`, `quota_exceeded`) or one of
`missing_api_key`, `rate_limited`, `transport_error`, `invalid_request`, or
`invalid_arguments` (a bad option or value; exit status 64).
Rate limits (429) and server errors (5xx) are retried automatically with backoff
before an error is reported. A timeout during `tts`, `stt` or a sound generation
is not retried, because the request may already have been billed; check
`elevenlabs usage` before running it again.
