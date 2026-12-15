# Vision

SwiftElevenLabs is the complete, native Swift way to use ElevenLabs: one library and one command-line tool that any Swift app, server or agent can depend on without Python, Node or a third-party HTTP stack.

## What it is for

- **Producing speech reliably and reproducibly:** text-to-speech with seeds, context (`previous_text` / `next_text`), lossless output formats and timestamps, so that the same request always maps to the same cached take.
- **Checking speech:** Scribe transcription with word timings, to verify what was recorded.
- **Managing the account:** voices (own and library), usage and quota.
- **Serving agents:** every CLI command has `--json`, and a SKILL.md tells agents how to use it.

## Principles

- Typed, async/await, Sendable; errors that say what went wrong, including the request ID.
- The key always comes from the caller (parameter, environment, vault), never from a file, never logged.
- No live calls in tests; behaviour is pinned with recorded responses.
- Follows the API closely; no invented abstractions that hide what ElevenLabs does.

## Out of scope

Audio editing and mastering (that's [SwiftTimeline](https://github.com/Cocoanetics/SwiftTimeline)), conversational agents and telephony, UI.

## Users

bookforge (audiobooks), ClawdCast (podcasts), MissionControl (quota probe), and anyone who wants ElevenLabs from Swift.
