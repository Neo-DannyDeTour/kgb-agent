# Contributing to KGB Agent

Thank you for your interest in contributing to **KGB Agent (Kinematic Gameplay Base)**!

## Code of Conduct

This project adheres to the [Code of Conduct](CODE_OF_CONDUCT.md). By participating, you are expected to uphold this code.

## License & Media Policy

- Original code (`scripts/`, `scenes/`, `resources/`, `tools/`, `tests/`) and original JSON datasets (`data/`) are licensed under the **MIT License** (see [LICENSE](LICENSE)).
- Bundled third-party components (`addons/ffmpeg/`) are governed by their respective licenses as documented in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- **Do not commit third-party copyrighted media** (such as YouTube video clips, `assets/clips/*.mp4`, or copyrighted book cover images). Video references belong in `data/video_clips_manifest.json` as metadata and timestamped URLs only.

## Development Setup

1. Install **Godot 4.8** (Forward Plus, Jolt Physics).
2. Fork and clone the repository:
   ```bash
   git clone https://github.com/Neo-DannyDeTour/kgb-agent.git
   cd kgb-agent
   ```
3. Open `project.godot` in the Godot 4.8 Editor.
4. *(Optional)* To cache local reference clips on your own machine for offline playback, run:
   ```bash
   python3 tools/extract_clips.py
   ```
   Generated `.mp4` files in `assets/clips/` are git-ignored and are not bundled into public releases.

## Code Style & Quality

- **GDScript**: Follow the rules configured in `gdlintrc`:
  - Use tabs for indentation (no mixed tabs and spaces).
  - Keep lines at or under 100 characters.
  - Use explicit static type annotations (the project enables strict GDScript typing warnings in `project.godot`).
  - Maintain consistent class definition ordering (signals, consts, exports, public vars, private vars, `@onready` vars, methods).
  - Add bilingual (`en` / `ru`) strings in `scripts/ui/loc.gd` for all user-facing UI text.
- **Python (`tools/`)**: Use standard Python 3 with repository-relative paths (`Path(__file__).resolve().parent.parent`)—never commit machine-specific absolute paths.

## Testing

Before opening a pull request, run the headless smoke test suite in Godot:

```bash
godot --headless --script res://tests/smoke_test.gd
```

If you modified Python utilities under `tools/`, also verify syntax:

```bash
python3 -m py_compile tools/extract_clips.py
```

## Submitting a Pull Request

1. Create a feature branch from `main` (e.g., `git checkout -b feat/my-improvement`).
2. Keep pull requests focused on a single feature, bug fix, or documentation improvement.
3. Fill out the [Pull Request Template](.github/PULL_REQUEST_TEMPLATE.md), including verification steps and screenshots for UI changes.
4. Ensure no unpermissioned third-party assets or secrets are included in your diff.
