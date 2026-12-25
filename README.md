# KGB Agent — Kinematic Gameplay Base

**Open-source Godot 4.8 narrative & game-design workstation for gameplay pacing, beat matrices, Fountain screenwriting, visual moodboards, and Proppian narratology.**

[![Release](https://img.shields.io/badge/release-v1.2.0-4D8BFF?style=flat-square)](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)
[![Docs](https://img.shields.io/badge/docs-GitHub%20Pages-34D399?style=flat-square)](https://neo-dannydetour.github.io/kgb-agent/)
[![Engine](https://img.shields.io/badge/Godot-4.8%20(GDScript)-478CBF?style=flat-square&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![UI Languages](https://img.shields.io/badge/UI-EN%20%2F%20RU-34D399?style=flat-square)](#key-features)
[![AI Providers](https://img.shields.io/badge/AI-Ollama%20%7C%20Gemini%20%7C%20Claude%20%7C%20OpenAI%20%7C%20OpenRouter-F59E0B?style=flat-square)](#key-features)
[![Platforms](https://img.shields.io/badge/platforms-Linux%20%7C%20Windows%20%7C%20macOS-1E242D?style=flat-square)](#downloads--running)

**KGB Agent (Kinematic Gameplay Base)** is a desktop narrative & game-design workstation built in **Godot 4.8** with full **EN / RU** bilingual UI localization, multi-provider streaming AI (**Ollama**, **Google AI Studio / Gemini**, **Anthropic Claude**, **OpenAI**, and **OpenRouter** / custom OpenAI-compatible endpoints), **Fountain Screenplay Studio**, **Ref Board**, **Version History**, and a curated library of **55 Kinematic Gameplay Beats**, **165 1080p60 video clips**, and **Propp Lab**.

![KGB Agent full-window desktop workspace showing Beat Studio Act Matrix and Saved Generated Beats Bank](docs/media/hero-workspace.png)

---

## Workflow Preview

Design chapter pacing in **Beat Studio** (`SEQ. XXXX` Act Matrix), jump directly into synced **Fountain Screenplay Studio** scenes, and organize visual & audio direction on the infinite **Ref Board**:

![Animated workflow preview cycling through Beat Studio Act Matrix, synced Fountain Screenplay Studio, and Ref Board](docs/media/workflow-preview.gif)

---

## Workspace Gallery

| Surface | Preview |
| :--- | :--- |
| **Beat Studio — Act Matrix**<br><br>Build multi-act chapter structures with `SEQ. XXXX` beat codes, `Shift`/`Ctrl` multi-cell selection, Backtracking #31 modifiers, Game Bible injection, and a draggable Saved Generated Beats Bank. | ![Beat Studio Act Matrix with multi-selected beat cells and Backtracking #31 modifiers](docs/media/surface-beat-studio.png) |
| **Fountain Screenplay Studio**<br><br>Draft Fountain scripts synced to every chapter beat and `SEQ. XXXX` code, with live formatted Courier preview, inline notes, AI scene drafting, and one-click export to `.fountain`, `.md`, and printable HTML/PDF. | ![Fountain Screenplay Studio with Sequence Navigator, Fountain editor, and live formatted preview](docs/media/surface-screenplay-studio.png) |
| **Ref Board**<br><br>PureRef-style infinite pan/zoom reference canvas per chapter or project-wide, pairing placed concept imagery with a tagged Video & Audio Refs sidebar. | ![Ref Board infinite pan and zoom visual reference canvas with Video and Audio Refs sidebar](docs/media/surface-ref-board.png) |
| **Propp Lab & Formula Builder**<br><br>Explore Vladimir Propp's 31 narrative functions, 7 character archetypes, and 55 worked examples, or compose algebraic formulas (`α β γ δ A¹⁵ B C ↑ D E F H I K ↓ Pr Rs W`) with live validation and Beat Studio export. | ![Propp Lab Formula Builder with clickable symbol palette, subtype drawer, and live validation](docs/media/surface-propp-lab.png) |
| **55 Beats Library & Video Reference Vault**<br><br>Browse all 55 Kinematic Gameplay Beats and 14 backtracking patterns with 165 curated 1080p60 MP4 clips (FFmpeg GDExtension), speed/loop controls, drag-and-drop custom clips, and Half-Life 2: Episode One & Two timeline breakdowns. | ![55 Beats Library and Video Reference Vault showing beat catalog, 1080p60 video player, and timeline breakdown strip](docs/media/surface-video-vault.png) |

---

## Key Features

- **Projects Workspace** — Create, search, import (`.kgb.zip`, `.fountain`, `.md`), duplicate, export (`.kgb.zip` bundles, One-Page GDD, JSON, CSV), and manage multi-chapter **Game Projects** with a shared **Game Bible** (characters, world, items, enemies, protagonist, tone constraints).
- **Beat Studio (3-Stage Workflow)** — Build story & pacing structures per chapter with an interactive **Act Matrix** (`SEQ. XXXX` beat codes), draggable **Saved Generated Beats Bank**, Game Bible / macro-framework injection, undo/redo, and streaming **AI Writer** with anti-slop craft rules.
- **Script (Screenplay Editor)** — Fountain-based screenplay editor synced with every chapter beat and `SEQ. XXXX` code, live BBCode preview, title page editor, renumbering, search, inline notes, AI drafting, and export to `.fountain`, `.md`, structured `.json`/`.csv`, printable Courier HTML (opens in browser for Print / Save as PDF), and narrative engine formats (`.ink`, `.yarn`, `.twee`, canonical `.json`, `.articy.json`).
  > **Export Node ID Migration Note:** Exported narrative engine node identifiers (`node_id` in Canonical JSON, Ink knots, Yarn Spinner `title:`, Twine/Twee 3 passage names, and articy:draft `TechnicalName`) now use the immutable `beat_<beat_uid>` format (e.g. `beat_b_1`) instead of the legacy `seq_<seq_code>_<beat_uid>` format so reordering beats or renumbering `SEQ.` codes never breaks game-engine targets. Existing cell links referencing legacy `seq_<seq_code>_<beat_uid>` strings remain supported as aliases, while `seq_code` and `seq_label` continue to be emitted as display metadata, headings, tags, and comments.
- **Ref Board** — Infinite pan/zoom visual reference canvas per chapter or project-wide, with image placement and tagged video/audio media references.
- **History** — Persistent snapshot timeline (up to 50 entries per project) with `Ctrl+Z` / `Ctrl+Y` undo/redo and one-click restore.
- **55 Beats Library & Video Reference Vault** — Browse all **55 Kinematic Gameplay Beats** + **14 backtracking patterns**, **165 curated 1080p60 MP4 clips** (117 credited sources), drag-and-drop custom clip/GIF attachment, and interactive video timeline breakdowns of **Half-Life 2: Episode One** (121 beat markers) and **Half-Life 2: Episode Two** (147 beat markers) with analytics and JSONL export.
- **Propp Lab** — Explore Vladimir Propp's **31 narrative functions**, **7 character archetypes**, algebraic notation, **55 worked examples**, and an interactive **Formula Builder** with live parser/validator.
- **Frameworks & Craft** — Reference **10 macro story frameworks** (Campbell, Harmon, Propp, Borges, Booker, Vonnegut, Polti, Aristotle, Save the Cat, Act Structures), Russian Formalism (Shklovsky, Gogol's *The Overcoat*), craft lessons, **One-Page GDD** template + filled example, and **202 curated books** in Book Boulevard.
- **AI Settings** — Configure **multi-provider AI**: local **Ollama** (hardware/VRAM inspection, model listing, one-click model pulling), **Google AI Studio (Gemini)**, **Anthropic Claude**, **OpenAI**, or any **Custom OpenAI-compatible** endpoint (e.g. OpenRouter).

---

## Downloads & Running

Visit the **[Documentation & Download Portal](https://neo-dannydetour.github.io/kgb-agent/)** or download the lightweight core archive (~80 MB) for your platform from the **[Latest GitHub Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)** (or browse all versions on **[GitHub Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)**). Verify downloads with the `SHA256SUMS.txt` file attached to each release.

Tagged releases also publish core builds to **itch.io** (via `butler` when configured) and attach versioned **Homebrew Cask**, **Winget**, and **Flatpak** manifests (`KGB_Agent-<tag>-package-manifests.zip`) tied to `SHA256SUMS.txt`.

All workspace tabs (**Projects**, **Beat Studio**, **Script**, **Ref Board**, **History**, **55 Beats Library**, **Propp Lab**, **Frameworks & Craft**, and **AI Settings**) work out of the box without downloading the optional video media pack.

### Linux (`x86_64`)
1. Download the latest `KGB_Agent-<version>-linux-x86_64.zip` from **[Latest Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)**.
2. Extract and run:
   ```bash
   unzip KGB_Agent-*-linux-x86_64.zip
   cd KGB_Agent-linux-x86_64
   ./KGB_Agent.x86_64
   ```
   *(Includes bundled FFmpeg GDExtension libraries for inline MP4 playback.)*

### Windows (`x86_64`)
1. Download the latest `KGB_Agent-<version>-windows-x86_64.zip` from **[Latest Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)**.
2. Extract the archive and launch `KGB_Agent.exe`.
   *(Authenticode-signed binary with bundled FFmpeg DLLs for inline MP4 playback.)*

### macOS (`Universal — Apple Silicon & Intel`)
1. Download the latest `KGB_Agent-<version>-macos-universal.zip` from **[Latest Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)**.
2. Extract and open `KGB_Agent.app` directly (Developer ID signed and Apple notarized).
   > **Note:** Inline MP4 video playback is unavailable on macOS because upstream `EIRTeam.FFmpeg` ships Linux and Windows binaries only. All 9 workspace tabs, Screenplay Studio, Ref Board, History, Propp Lab, Beat Studio, Frameworks, and multi-provider AI features work normally, and source credit links open directly in your browser.

### Optional Video Media Pack (`KGB_Agent-media-pack-clips.zip`)
To enable offline inline playback of all **165 curated 1080p60 MP4 reference clips** in the 55 Beats Library (Linux and Windows), download **`KGB_Agent-media-pack-clips.zip`** (~1.1 GB) once from **[GitHub Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)** and extract it into either location:

- **Recommended (persists across core app upgrades):** extract into your KGB Agent user data directory (`user://`):
  - **Linux:** `~/.local/share/godot/app_userdata/KGB_Agent/`
  - **Windows:** `%APPDATA%\Godot\app_userdata\KGB_Agent\`
- **Portable (app folder):** extract into the unpacked `KGB_Agent` folder next to `KGB_Agent.x86_64` or `KGB_Agent.exe` so `assets/clips/*.mp4` sits beside the executable.

---

## Building from Source

- **Engine**: Godot `4.8.stable` (`Forward Plus`, `Jolt Physics`, and `multi_bounce_occlusion` enabled in `project.godot`) with matching Godot 4.8 export templates installed.
- **Clone & Open**:
  ```bash
  git clone https://github.com/Neo-DannyDeTour/kgb-agent.git
  ```
  Open `project.godot` in Godot `4.8.stable`.
- **Video Clips & Media Prerequisites**:
  - The 1.1 GB `assets/clips/*.mp4` collection is excluded from Git history (`.gitignore`) to keep the repository lightweight.
  - When local MP4 clips are missing, `VideoClipPlayer` displays a localized missing-clip notice while keeping the external YouTube credit link button active so you can still open the reference source directly in your browser.
  - To use bundled clips locally from source, extract `KGB_Agent-media-pack-clips.zip` into the project root (or `user://`), or regenerate them with `tools/extract_clips.py`:
    ```bash
    python3 tools/extract_clips.py
    ```
  - **CLI prerequisites for `tools/extract_clips.py`**:
    - Python `3.10+`
    - `ffmpeg` and `ffprobe` (required for probing and H.264/AAC encoding)
    - `yt-dlp` (or `uvx` to invoke `uvx yt-dlp`) for downloading remote YouTube clip sections
    - `node` (Node.js, optional/recommended for YouTube JS runtime support; omitted automatically if not installed)
  - Optional path overrides are supported via CLI flags (`--clips-dir`, `--videos-dir`, `--cache-dir`, `--temp-dir`) or environment variables (`KGB_CLIPS_DIR`, `KGB_VIDEOS_DIR`, `KGB_CACHE_DIR`, `KGB_TEMP_DIR`).
- **Exporting (Linux, Windows, macOS)**:
  - Use `./export.sh` (or export from the Godot Editor using `export_presets.cfg`). Exports default to the Git-ignored `releases/<target>/` directory:
    ```bash
    ./export.sh --target linux    # -> releases/linux/KGB_Agent.x86_64
    ./export.sh --target windows  # -> releases/windows/KGB_Agent.exe
    ./export.sh --target macos    # -> releases/macos/KGB_Agent.zip
    ```
  - Use `--no-clips` to export a lightweight core build without copying `assets/clips/*.mp4`.
  - Use `--out-dir <path>` to write to a custom directory, and `--install-desktop` on Linux to also install/refresh `~/Desktop/KGB_Agent.desktop` and `~/.local/share/applications/kgb-agent.desktop`. Set `GODOT_BIN` if your Godot 4.8 binary is not on `PATH`.
  - Run `./tools/package_media_pack.sh` to package local `assets/clips/*.mp4` files into `KGB_Agent-media-pack-clips.zip`.
  - Showcase assets under `docs/` are ignored by Godot (`docs/.gdignore`) and excluded from all desktop export presets.

---

## Community, Documentation & Discussions

- **Documentation & Download Portal**: **[neo-dannydetour.github.io/kgb-agent](https://neo-dannydetour.github.io/kgb-agent/)**
- **Community Hub**: Have a question about local Ollama setup, Fountain export, or sharing a custom story framework? Start a thread in **[GitHub Discussions](https://github.com/Neo-DannyDeTour/kgb-agent/discussions)**.
- **Bug Reports & Feature Requests**: Open an **[Issue](https://github.com/Neo-DannyDeTour/kgb-agent/issues/new/choose)** — or use **About → Copy Diagnostics / Report Bug** inside the app.
