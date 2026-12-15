# Security

## Reporting a vulnerability

Please report security problems privately through
[GitHub's security advisories](https://github.com/Cocoanetics/SwiftElevenLabs/security/advisories/new)
rather than in a public issue.

## API keys

- The `ElevenLabs` library only uses the API key passed to `ElevenLabsClient`'s
  initialiser. It never reads files or environment variables, never logs the key,
  and redacts it from the client's descriptions and mirror.
- The `elevenlabs` CLI reads the key from `ELEVENLABS_API_KEY` only and never prints it.
- If you believe a key was exposed, revoke it at
  <https://elevenlabs.io/app/settings/api-keys>.
