# Contributing

Thanks for helping! Issues and pull requests are welcome.

## Ground rules

- **No secrets.** Never commit an API key, and never paste one into an issue,
  a test, a log or a fixture. The library must keep taking the key from its caller
  only; the CLI reads it from `ELEVENLABS_API_KEY` and nowhere else.
- **No live API calls in tests.** Tests talk to `StubServer` / `StubURLProtocol`
  (see `Tests/ElevenLabsTests/StubURLProtocol.swift`), which answers canned
  responses in-process. CI has no key.
- **No third-party HTTP stack.** The `ElevenLabs` library depends only on
  Foundation (FoundationNetworking on Linux). ArgumentParser is used by the CLI only.
- **Swift Testing only**, no XCTest.

## Workflow

```sh
swift build --build-tests
swift test
swiftlint lint --strict   # CI runs the same pinned SwiftLint
swiftformat .             # optional; tabs, see .swiftformat
```

1. Fork and create a branch.
2. Add or update tests for the behaviour you change.
3. Update `README.md`, the DocC catalog (`Sources/ElevenLabs/ElevenLabs.docc`),
   `Skills/elevenlabs/SKILL.md` and `CHANGELOG.md` when user-facing behaviour changes.
4. Open a pull request against `main`.

## Adding an endpoint

1. Add the request/response types and an `ElevenLabsClient` extension in a new
   file under `Sources/ElevenLabs/`, with explicit `CodingKeys` for the API's
   snake_case names and `throws(ElevenLabsError)` on the public method.
2. Send it through `makeRequest(…)` and `send(_:)` so it gets the auth header,
   retries and error mapping.
3. Test the request the stub received (method, path, query, body) and the decoding.

## Releases

Versions come from git tags (`1.0.0`, no `v` prefix); the CLI's `--version` reads
the tag (or a `.version` file in source tarballs) at build time. After tagging,
`Scripts/release-homebrew.sh` points the `cocoanetics/tap/elevenlabs` formula at
the new tarball.
