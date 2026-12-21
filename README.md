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

Download the lightweight core archive (~80 MB) for your platform from the **[Latest GitHub Release](https://github.com/Neo-DannyDeTour/kgb-agent/releases/latest)** (or browse all versions on **[GitHub Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)**). Verify downloads with the `SHA256SUMS.txt` file attached to each release.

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
   > **Note:** Inline MP4 video playback is unavailable on macOS because upstream `EIRTeam.FFmpeg` ships Linux and Windows binaries only. All workspace tabs, Beat Studio, Script, Ref Board, History, Propp Lab, Frameworks, and AI features work normally, and source credit links open directly in your browser.

### Optional Video Media Pack (`KGB_Agent-media-pack-clips.zip`)
To enable offline inline playback of all **165 curated 1080p60 MP4 reference clips** in the 55 Beats Library (Linux and Windows), download **`KGB_Agent-media-pack-clips.zip`** (~1.1 GB) once from **[GitHub Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)** and extract it into either location:

- **Recommended (persists across core app upgrades):** extract into your KGB Agent user data directory (`user://`):
  - **Linux:** `~/.local/share/godot/app_userdata/KGB_Agent/`
  - **Windows:** `%APPDATA%\Godot\app_userdata\KGB_Agent\`
- **Portable (app folder):** extract into the unpacked `KGB_Agent` folder next to `KGB_Agent.x86_64` or `KGB_Agent.exe` so `assets/clips/*.mp4` sits beside the executable.

---

## Building from Source

- **Engine**: Godot `4.8.stable` (Forward Plus, Jolt Physics)
- **Clone & Open**:
  ```bash
  git clone https://github.com/Neo-DannyDeTour/kgb-agent.git
  ```
  Open `project.godot` in Godot 4.8.
- **Note on Video Clips**: The 1.1 GB `assets/clips/*.mp4` collection is excluded from Git history to keep the repository lightweight. To use bundled clips locally from source, extract `KGB_Agent-media-pack-clips.zip` into the project root (or `user://`), or regenerate them with `tools/extract_clips.py`.
- **Exporting (Linux Desktop)**:
  - Run `./export.sh` to export the Linux release to `~/Desktop/KGB_Agent/KGB_Agent.x86_64` and refresh `~/Desktop/KGB_Agent.desktop`.
  - Run `./export.sh --no-clips` (optionally with `--run`) to test a lightweight core build without copying the 1.1 GB `assets/clips/*.mp4` files.
  - Run `./tools/package_media_pack.sh` to package local `assets/clips/*.mp4` files into `KGB_Agent-media-pack-clips.zip`.
