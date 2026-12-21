# Security Policy

## Supported Versions

Security fixes are applied to the latest release and the `main` branch.

| Version | Supported |
| ------- | --------- |
| `main`  | Yes       |
| Latest release (`v1.x`) | Yes |
| Older releases | No |

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Instead, report security issues privately using **GitHub Security Advisories** ("Report a vulnerability" in the repository's **Security** tab):
https://github.com/Neo-DannyDeTour/kgb-agent/security/advisories/new

When reporting a vulnerability, please include:

- A clear description of the vulnerability and its potential impact.
- Step-by-step instructions or a proof-of-concept to reproduce the issue.
- Affected platform(s) (Linux, Windows, macOS) and Godot / KGB Agent version.
- Any suggested remediation, if known.

## Response Expectations

- We aim to acknowledge new reports within **5 business days**.
- We will coordinate with you on validation, remediation, and disclosure timing once confirmed.

## Scope Notes

- **API keys**: AI provider keys (Gemini, Claude, OpenAI, Custom endpoints) are stored locally in the user's Godot `user://` data directory. Never commit keys or personal project files to the repository.
- **Bundled FFmpeg binaries**: Security vulnerabilities in upstream FFmpeg libraries (`addons/ffmpeg/`) are tracked upstream by the [FFmpeg project](https://ffmpeg.org/security.html) and `EIRTeam.FFmpeg`. Because FFmpeg is dynamically linked as shared libraries, users can also replace them with patched builds as noted in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
