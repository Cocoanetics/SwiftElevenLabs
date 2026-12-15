# Agent Guidelines

- **Platform Target**: macOS 13 / iOS 16 / tvOS 16 / watchOS 9 / visionOS 1, declared in `Package.swift`. The library also builds on Linux (FoundationNetworking); keep Apple-only frameworks out of `Sources/ElevenLabs`, and import `FoundationNetworking` under `#if canImport(FoundationNetworking)` wherever `URLRequest`/`URLSession` is used.
- **Toolchain**: the manifest declares `swift-tools-version:6.1` and builds in the Swift 6 language mode (strict concurrency).
- **Concurrency**: `async`/`await` only; every public type is `Sendable`.
- **Errors**: public client methods are `throws(ElevenLabsError)`. Errors from a response must carry its `request-id`.
- **API key**: from the caller only. Never read it from a file or the environment in the library, never log or print it, and keep it out of tests, fixtures and docs (use placeholders).
- **Unit Testing**: Swift Testing only, no XCTest. Never call the live API: use `StubServer` from `Tests/ElevenLabsTests/StubURLProtocol.swift`, which gives each test its own stub host.
- **Dependencies**: the library depends on Foundation only. ArgumentParser is for the CLI.
- **Style**: tabs (`.editorconfig`, `.swiftformat`); CI runs `swiftlint lint --strict`.

## Testing

- `swift build --build-tests` then `swift test`; `swift test --filter ClientTests` to iterate on one suite.
- Smoke-test the CLI with `swift run elevenlabs --help`; without `ELEVENLABS_API_KEY` every API command must fail with `missing_api_key`.

## Documentation

When behaviour changes, update `README.md`, `Sources/ElevenLabs/ElevenLabs.docc/ElevenLabs.md`, `Skills/elevenlabs/SKILL.md` and `CHANGELOG.md`.
