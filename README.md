# KGB Agent — Kinematic Gameplay Base

**Open-source Godot 4.8 narrative & game-design workstation for gameplay pacing, beat matrices, Fountain screenwriting, visual moodboards, and Proppian narratology.**

[![Release](https://img.shields.io/github/v/release/Neo-DannyDeTour/kgb-agent?style=flat-square&color=4D8BFF)](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)
[![Engine](https://img.shields.io/badge/Godot-4.8%20(GDScript)-478CBF?style=flat-square&logo=godotengine&logoColor=white)](https://godotengine.org/)
[![UI Languages](https://img.shields.io/badge/UI-EN%20%2F%20RU-34D399?style=flat-square)](#key-features)
[![AI Providers](https://img.shields.io/badge/AI-Ollama%20%7C%20Gemini%20%7C%20Claude%20%7C%20OpenAI%20%7C%20OpenRouter-F59E0B?style=flat-square)](#5-minute-first-run-quickstart--ai-setup)
[![Platforms](https://img.shields.io/badge/platforms-Linux%20%7C%20Windows%20%7C%20macOS-1E242D?style=flat-square)](#downloads--running)

**KGB Agent (Kinematic Gameplay Base)** is an offline-first desktop narrative & game-design workstation built in **Godot 4.8** with full **EN / RU** bilingual UI localization, **Split View** (`Ctrl+\` / `Cmd+\`), multi-provider streaming AI (**Ollama**, **Google AI Studio / Gemini**, **Anthropic Claude**, **OpenAI**, and **OpenRouter** / custom OpenAI-compatible endpoints), **Fountain & Final Draft (`.fdx`) Screenplay Studio** with **native Courier 12pt US Letter PDF export**, **5 game-engine narrative exporters** (`.json`, `.ink`, `.yarn`, `.twee`, `.articy.json`), **Ref Board**, **Version History**, the bundled **`Signal Tower 09`** starter project, and a curated library of **55 Kinematic Gameplay Beats**, **8 game timeline breakdowns**, **165 1080p60 video clips**, and **Propp Lab**.

![KGB Agent full-window desktop workspace showing Beat Studio Act Matrix and Saved Generated Beats Bank](docs/media/hero-workspace.png)

---

## Workflow Preview

Design chapter pacing in **Beat Studio** (`SEQ. XXXX` Act Matrix), jump directly into synced **Fountain Screenplay Studio** scenes (or work side-by-side in **Split View** with `Ctrl+\` / `Cmd+\`), and organize visual & audio direction on the infinite **Ref Board**:

![Animated workflow preview cycling through Beat Studio Act Matrix, synced Fountain Screenplay Studio, and Ref Board](docs/media/workflow-preview.gif)

---

## Workspace Gallery

| Surface | Preview |
| :--- | :--- |
| **Beat Studio — Act Matrix**<br><br>Build multi-act chapter structures with `SEQ. XXXX` beat codes, `Shift`/`Ctrl` multi-cell selection, Backtracking #31 modifiers, Game Bible injection, Split View (`Ctrl+\` / `Cmd+\`), and a draggable Saved Generated Beats Bank. | ![Beat Studio Act Matrix with multi-selected beat cells and Backtracking #31 modifiers](docs/media/surface-beat-studio.png) |
| **Fountain Screenplay Studio**<br><br>Draft Fountain scripts synced to every chapter beat and `SEQ. XXXX` code, with live formatted Courier preview, inline notes, AI scene drafting, **Final Draft `.fdx`** import/export, **native Courier 12pt US Letter PDF** export, and **5 game-engine exporters** (`.json`, `.ink`, `.yarn`, `.twee`, `.articy.json`). | ![Fountain Screenplay Studio with Sequence Navigator, Fountain editor, and live formatted preview](docs/media/surface-screenplay-studio.png) |
| **Ref Board**<br><br>PureRef-style infinite pan/zoom reference canvas per chapter or project-wide, pairing placed concept imagery with a tagged Video & Audio Refs sidebar. | ![Ref Board infinite pan and zoom visual reference canvas with Video and Audio Refs sidebar](docs/media/surface-ref-board.png) |
| **Propp Lab & Formula Builder**<br><br>Explore Vladimir Propp's 31 narrative functions, 7 character archetypes, and 55 worked examples, or compose algebraic formulas (`α β γ δ A¹⁵ B C ↑ D E F H I K ↓ Pr Rs W`) with live validation and Beat Studio export. | ![Propp Lab Formula Builder with clickable symbol palette, subtype drawer, and live validation](docs/media/surface-propp-lab.png) |
| **55 Beats Library & Video Reference Vault**<br><br>Browse all 55 Kinematic Gameplay Beats and 14 backtracking patterns with 165 curated 1080p60 MP4 clips (FFmpeg GDExtension), speed/loop controls, drag-and-drop custom clips, and **8 interactive game timeline breakdowns** (Half-Life, Half-Life 2, Episode One, Episode Two, Lost Coast, Downfall, Black Mesa, and Journey). | ![55 Beats Library and Video Reference Vault showing beat catalog, 1080p60 video player, and timeline breakdown strip](docs/media/surface-video-vault.png) |

---

## Key Features

- **Projects Workspace & Starter Project** — Create, search, import (`.kgb.zip`, `.fountain`, `.fdx`, `.md`), duplicate, export (`.kgb.zip` bundles, One-Page GDD, JSON, CSV, and all 5 engine narrative formats), and manage multi-chapter **Game Projects** with a shared **Game Bible** (characters, world, items, enemies, protagonist, tone constraints). Includes the bundled **`Signal Tower 09`** starter project accessible in one click from the Quick-Start strip.
- **Split View (`Ctrl+\` / `Cmd+\`)** — Work side-by-side across paired workspace surfaces (such as Beat Studio + Screenplay Studio or Ref Board) from the top bar toggle or keyboard shortcut.
- **Beat Studio (3-Stage Workflow)** — Build story & pacing structures per chapter with an interactive **Act Matrix** (`SEQ. XXXX` beat codes), draggable **Saved Generated Beats Bank**, Game Bible / macro-framework injection, undo/redo, and streaming **AI Writer** with anti-slop craft rules.
- **Script (Screenplay Editor & Exporters)** — Fountain-based screenplay editor synced with every chapter beat and `SEQ. XXXX` code, live BBCode preview, title page editor, renumbering, search, inline notes, AI drafting, **Final Draft `.fdx`** import & export, **native Courier 12pt US Letter PDF export** (with configurable title page, scene numbers, notes/synopses, and chapter/sequence headings), `.fountain`, `.md`, `.csv`, HTML, and **5 game-engine narrative exporters**:
  - **Canonical JSON** (`.json`)
  - **Ink** (`.ink`)
  - **Yarn Spinner** (`.yarn`)
  - **Twine / Twee 3** (`.twee`)
  - **articy:draft JSON** (`.articy.json`)
  > **Export Node ID Migration Note:** Exported narrative engine node identifiers (`node_id` in Canonical JSON, Ink knots, Yarn Spinner `title:`, Twine/Twee 3 passage names, and articy:draft `TechnicalName`) now use the immutable `beat_<beat_uid>` format (e.g. `beat_b_1`) instead of the legacy `seq_<seq_code>_<beat_uid>` format so reordering beats or renumbering `SEQ.` codes never breaks game-engine targets. Existing cell links referencing legacy `seq_<seq_code>_<beat_uid>` strings remain supported as aliases, while `seq_code` and `seq_label` continue to be emitted as display metadata, headings, tags, and comments.
- **Ref Board** — Infinite pan/zoom visual reference canvas per chapter or project-wide, with image placement and tagged video/audio media references.
- **History** — Persistent snapshot timeline (up to 50 entries per project) with `Ctrl+Z` / `Ctrl+Y` undo/redo and one-click restore.
- **55 Beats Library & Video Reference Vault** — Browse all **55 Kinematic Gameplay Beats** + **14 backtracking patterns**, **165 curated 1080p60 MP4 clips** (117 credited sources), drag-and-drop custom clip/GIF attachment, and **8 interactive game timeline breakdowns** with analytics and JSONL export:
  - **Half-Life** (210 beat markers)
  - **Half-Life 2** (288 beat markers)
  - **Half-Life 2: Episode One** (121 beat markers)
  - **Half-Life 2: Episode Two** (147 beat markers)
  - **Half-Life 2: Lost Coast** (15 beat markers)
  - **Half-Life 2: Downfall** (35 beat markers)
  - **Black Mesa** (104 beat markers)
  - **Journey** (52 beat markers)
- **Propp Lab** — Explore Vladimir Propp's **31 narrative functions**, **7 character archetypes**, algebraic notation, **55 worked examples**, and an interactive **Formula Builder** with live parser/validator.
- **Frameworks & Craft** — Reference **10 macro story frameworks** (Campbell, Harmon, Propp, Borges, Booker, Vonnegut, Polti, Aristotle, Save the Cat, Act Structures), Russian Formalism (Shklovsky, Gogol's *The Overcoat*), craft lessons, **One-Page GDD** template + filled example, and **202 curated books** in Book Boulevard.
- **AI Settings** — Configure **multi-provider AI**: local **Ollama** (hardware/VRAM inspection, model listing, one-click model pulling), **Google AI Studio (Gemini)**, **Anthropic Claude**, **OpenAI**, or any **Custom OpenAI-compatible** endpoint (e.g. OpenRouter), with encrypted local key storage and environment variable fallbacks.

---

## 5-Minute First-Run Quickstart & AI Setup

### 1. Start Offline — No AI Required
KGB Agent is **offline-first**. All 9 workspace tabs (**Projects**, **Beat Studio**, **Script**, **Ref Board**, **History**, **55 Beats Library**, **Propp Lab**, **Frameworks & Craft**, and **AI Settings**) work immediately with zero network access, no account, and no API key.

### 2. Open `Signal Tower 09` & Explore Split View
1. Launch KGB Agent and go to the **Projects** tab.
2. In the **Quick-Start** strip at the top, click **Open Starter Project** to load **`Signal Tower 09`** (a complete pre-populated coastal relay tower vertical slice with a Game Bible, Act Matrix beats, and synced Fountain scenes).
3. Press **`Ctrl+\`** (Windows/Linux) or **`Cmd+\`** (macOS) — or click **Split View** in the top bar — to inspect Beat Studio alongside Screenplay Studio or Ref Board.
4. Try exporting `Signal Tower 09` from **Script** as **Native Courier 12pt US Letter PDF**, **Final Draft (`.fdx`)**, or any of the **5 game-engine formats** (`.json`, `.ink`, `.yarn`, `.twee`, `.articy.json`).

### 3. Optional: Local AI with Ollama (Private & Free)
1. Install [Ollama](https://ollama.com/) and start the local Ollama server (`ollama serve`).
2. Pull a model from your terminal (or use the one-click model puller inside **AI Settings**):
   ```bash
   ollama pull qwen2.5:7b
   ```
3. Open **AI Settings** in KGB Agent, select **Ollama**, verify the detected hardware/VRAM and model list, and choose your pulled model.

### 4. Optional: Cloud AI, Encrypted Key Storage & Environment Variables
1. Open **AI Settings**, choose **Google AI Studio (Gemini)**, **Anthropic Claude**, **OpenAI**, or **Custom OpenAI-compatible**, and paste your API key.
2. Saved keys are encrypted locally in `user://secrets.cfg` using machine-scoped encryption (`SecretStore`) rather than plaintext settings.
3. Prefer not to save keys on disk? Leave the in-app key field blank and set the corresponding environment variable before launching KGB Agent — KGB Agent automatically falls back to:
   - `GEMINI_API_KEY` — Google AI Studio / Gemini
   - `ANTHROPIC_API_KEY` — Anthropic Claude
   - `OPENAI_API_KEY` — OpenAI
   - `CUSTOM_AI_API_KEY` — Custom OpenAI-compatible endpoint (e.g. OpenRouter)

---

## Downloads & Running

Download the lightweight core archive for your platform from the **[Latest GitHub Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)** (or browse all versions on **[GitHub Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)**). Each release ships 3 direct platform ZIP archives:

- `KGB_Agent-<version>-linux-x86_64.zip`
- `KGB_Agent-<version>-windows-x86_64.zip`
- `KGB_Agent-<version>-macos-universal.zip`

All 9 workspace tabs (**Projects**, **Beat Studio**, **Script**, **Ref Board**, **History**, **55 Beats Library**, **Propp Lab**, **Frameworks & Craft**, and **AI Settings**) work out of the box without downloading the optional video clips.

### Linux (`x86_64`)
1. Download `KGB_Agent-<version>-linux-x86_64.zip` from **[Latest Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)**.
2. Extract and run:
   ```bash
   unzip KGB_Agent-*-linux-x86_64.zip
   cd KGB_Agent-linux-x86_64
   ./KGB_Agent.x86_64
   ```
   *(Includes bundled FFmpeg GDExtension libraries for inline MP4 playback.)*

### Windows (`x86_64`)
1. Download `KGB_Agent-<version>-windows-x86_64.zip` from **[Latest Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)** *(if a new tag is still rolling out across platforms, browse **[All Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)** for the latest Windows build)*.
2. Extract the archive and launch `KGB_Agent.exe`.
   *(Includes bundled FFmpeg DLLs for inline MP4 playback.)*

### macOS (`Universal — Apple Silicon & Intel`)
1. Download `KGB_Agent-<version>-macos-universal.zip` from **[Latest Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)** *(if a new tag is still rolling out across platforms, browse **[All Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)** for the latest macOS build)*.
2. Extract and open `KGB_Agent.app`.
   > **Note:** Inline MP4 video playback is unavailable on macOS because upstream `EIRTeam.FFmpeg` ships Linux and Windows binaries only. All 9 workspace tabs, Screenplay Studio, Ref Board, History, Propp Lab, Beat Studio, Frameworks, and multi-provider AI features work normally, and source credit links open directly in your browser.

### Optional Video Reference Clips (165 MP4 Clips)
All 55 Beats and 8 game timeline breakdowns work without local MP4 files (external source credit links open directly in your browser). To enable offline inline playback of all **165 curated 1080p60 MP4 reference clips** on Linux and Windows:

1. **In-App ZIP Importer (Recommended):** Click **Get Media Pack** inside the Theory Library video player (or download `KGB_Agent-media-pack-clips.zip` from **[Latest Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)**), then click **Import Media Pack (.zip)** and select the downloaded archive. Clips are safely extracted into `user://assets/clips/` in the background and start playing immediately without restarting.
2. **Manual Extraction / From Source:** You can also generate clips locally with `python3 tools/extract_clips.py` (see **Building from Source** below) or click **Open Media Folder** to extract `KGB_Agent-media-pack-clips.zip` into:
   - **User data directory (`user://`, persists across core app upgrades):**
     - **Linux:** `~/.local/share/godot/app_userdata/KGB_Agent/`
     - **Windows:** `%APPDATA%\Godot\app_userdata\KGB_Agent\`
   - **Portable (app folder):** the unpacked `KGB_Agent` folder next to `KGB_Agent.x86_64` or `KGB_Agent.exe` so `assets/clips/*.mp4` sits beside the executable.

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
  - To use bundled clips locally from source, regenerate them with `tools/extract_clips.py`:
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
  - Run `./tools/package_media_pack.sh` to package local `assets/clips/*.mp4` files into a media pack ZIP.
  - Showcase assets under `docs/` are ignored by Godot (`docs/.gdignore`) and excluded from all desktop export presets.

---

## Releases, Support & Issue Tracker

- **Downloads & Release Notes**: **[GitHub Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)** (always points to the latest builds for Linux, Windows, and macOS).
- **Questions, Bug Reports & Feature Requests**: Open an **[Issue](https://github.com/Neo-DannyDeTour/kgb-agent/issues/new/choose)** on GitHub — or use **About → Copy Diagnostics / Report Bug** inside the app.
- **Static Docs Portal Source**: Browse [`docs/index.html`](docs/index.html) locally in any browser (zero build step or external JS dependencies).
