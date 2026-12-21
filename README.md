# KGB Agent — Kinematic Gameplay Base

> *"Kinematic Gameplay Base is my personal Magnum Opus - the work of my life. It won't get any better after that. I can die happy now. Let Allah see that I'm no lazy schmuck - I just need a bit more cash, please."*

**KGB Agent (Kinematic Gameplay Base)** is a desktop narrative & game-design workstation built in **Godot 4.8** with full **EN / RU** bilingual UI, local **Ollama** + **Google AI Studio (Gemini)** streaming integration, and a curated library of gameplay pacing, structuralist narratology, and film-craft references.

---

## Key Features

- **Projects Workspace** — Create, search, duplicate, export, and manage multi-chapter **Game Projects** with a shared **Game Bible** (characters, world, items, enemies, protagonist, tone constraints).
- **Beat Studio (3-Stage Workflow)** — Build story & pacing structures per chapter with an interactive **Act Matrix** (`SEQ. XXXX` beat codes), draggable **Saved Generated Beats Bank**, Game Bible / macro-framework injection, undo/redo, and streaming **AI Writer** with anti-slop craft rules.
- **Script (Screenplay Editor)** — Fountain-based screenplay editor synced with every chapter beat and `SEQ. XXXX` code, live BBCode preview, title page editor, renumbering, search, inline notes, AI drafting, and export to `.fountain`, `.md`, and printable Courier HTML/PDF.
- **Ref Board** — Infinite pan/zoom visual reference canvas per chapter or project-wide, with image placement and tagged video/audio media references.
- **History** — Persistent snapshot timeline (up to 50 entries per project) with `Ctrl+Z` / `Ctrl+Y` undo/redo and one-click restore.
- **55 Beats Library & Video Reference Vault** — Browse all **55 Kinematic Gameplay Beats** + **14 backtracking patterns**, **165 curated 1080p60 MP4 clips** (117 credited sources), drag-and-drop custom clip/GIF attachment, and interactive video timeline breakdowns of **Half-Life 2: Episode One** (121 beat markers) and **Half-Life 2: Episode Two** (147 beat markers) with analytics and JSONL export.
- **Propp Lab** — Explore Vladimir Propp's **31 narrative functions**, **7 character archetypes**, algebraic notation, **55 worked examples**, and an interactive **Formula Builder** with live parser/validator.
- **Frameworks & Craft** — Reference **10 macro story frameworks** (Campbell, Harmon, Propp, Borges, Booker, Vonnegut, Polti, Aristotle, Save the Cat, Act Structures), Russian Formalism (Shklovsky, Gogol's *The Overcoat*), craft lessons, **One-Page GDD** template + filled example, and **202 curated books** in Book Boulevard.
- **AI Settings** — Configure **multi-provider AI**: local **Ollama** (hardware/VRAM inspection, model listing, one-click model pulling), **Google AI Studio (Gemini)**, **Anthropic Claude**, **OpenAI**, or any **Custom OpenAI-compatible** endpoint (e.g. OpenRouter).

---

## Downloads & Running

Download the prebuilt archive for your platform from the **[GitHub Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)** page:

### Linux (`x86_64`)
1. Download `KGB_Agent-v1.0.0-linux-x86_64.zip`.
2. Extract and run:
   ```bash
   unzip KGB_Agent-v1.0.0-linux-x86_64.zip
   cd KGB_Agent-linux-x86_64
   ./KGB_Agent.x86_64
   ```
   *(Includes all 165 MP4 reference clips and bundled FFmpeg GDExtension libraries.)*

### Windows (`x86_64`)
1. Download `KGB_Agent-v1.0.0-windows-x86_64.zip`.
2. Extract the archive and launch `KGB_Agent.exe`.
   *(Includes all 165 MP4 reference clips and bundled FFmpeg DLLs.)*

### macOS (`Universal — Apple Silicon & Intel`)
1. Download `KGB_Agent-v1.0.0-macos-universal.zip`.
2. Extract and remove the quarantine attribute (unsigned cross-compiled build):
   ```bash
   xattr -cr KGB_Agent.app
   open KGB_Agent.app
   ```
   > **Note:** Inline MP4 video playback is unavailable on macOS because upstream `EIRTeam.FFmpeg` ships Linux and Windows binaries only. All 6 workspace tabs, Propp Lab, Beat Studio, Frameworks, and AI features work normally.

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
  - To use bundled clips locally from source, either copy `assets/clips/` from a Linux or Windows release archive into the project root, or regenerate them with `tools/extract_clips.py`:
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
  - Use `--out-dir <path>` to write to a custom directory, and `--install-desktop` on Linux to also install/refresh `~/Desktop/KGB_Agent.desktop` and `~/.local/share/applications/kgb-agent.desktop`. Set `GODOT_BIN` if your Godot 4.8 binary is not on `PATH`.
