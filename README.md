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
- **55 Beats Library & Video Reference Vault** — Browse all **55 Kinematic Gameplay Beats** + **14 backtracking patterns**, **165 curated timestamped YouTube references** (117 credited sources) with optional local clip caching, drag-and-drop custom clip/GIF attachment, and interactive video timeline breakdowns of **Half-Life 2: Episode One** (121 beat markers) and **Half-Life 2: Episode Two** (147 beat markers) with analytics and JSONL export.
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
   *(Includes bundled FFmpeg GDExtension libraries, `LICENSE`, and `THIRD_PARTY_NOTICES.md`. Third-party YouTube clips are not bundled; open timestamped YouTube links directly from the player, attach your own local clips, or cache clips locally using `tools/extract_clips.py`.)*

### Windows (`x86_64`)
1. Download `KGB_Agent-v1.0.0-windows-x86_64.zip`.
2. Extract the archive and launch `KGB_Agent.exe`.
   *(Includes bundled FFmpeg DLLs, `LICENSE`, and `THIRD_PARTY_NOTICES.md`. Third-party YouTube clips are not bundled.)*

### macOS (`Universal — Apple Silicon & Intel`)
1. Download `KGB_Agent-v1.0.0-macos-universal.zip`.
2. Extract and remove the quarantine attribute (unsigned cross-compiled build):
   ```bash
   xattr -cr KGB_Agent.app
   open KGB_Agent.app
   ```
   > **Note:** Inline MP4 video playback is unavailable on macOS because upstream `EIRTeam.FFmpeg` ships Linux and Windows binaries only. All workspace tabs, Propp Lab, Beat Studio, Frameworks, timestamped YouTube links, and AI features work normally.

---

## Building from Source

- **Engine**: Godot `4.8.stable` (Forward Plus, Jolt Physics)
- **Clone & Open**:
  ```bash
  git clone https://github.com/Neo-DannyDeTour/kgb-agent.git
  ```
  Open `project.godot` in Godot 4.8.
- **Note on Video Clips & Book Covers**: Third-party YouTube video clips (`assets/clips/*.mp4`) and book cover images are not committed to Git or bundled in public releases. Beat captions, credits, and timestamped YouTube URLs live in `data/video_clips_manifest.json` so you can watch references on YouTube directly from the Beats Library, attach your own local MP4/WebM/GIF clips via drag-and-drop, or opt in to caching local clips on your own machine with:
  ```bash
  python3 tools/extract_clips.py
  ```
  Book Boulevard renders clean typographic cover cards for all 202 entries without requiring third-party cover images.
- **Exporting (Linux Desktop)**: Run `./export.sh` (or export via Godot Editor using `export_presets.cfg`). This exports the updated Linux release directly to `~/Desktop/KGB_Agent/KGB_Agent.x86_64`, copies `LICENSE` and `THIRD_PARTY_NOTICES.md`, and refreshes the `~/Desktop/KGB_Agent.desktop` launcher.

---

## License & Third-Party Notices

- **Original Code & Datasets**: Licensed under the **[MIT License](LICENSE)** (`Copyright (c) 2025-2026 Neo-DannyDeTour`). This covers all original KGB Agent source code (`scripts/`, `scenes/`, `resources/`, `tools/`, `tests/`, `export.sh`, `project.godot`) and original JSON datasets (`data/`).
- **Third-Party Components**: Bundled `EIRTeam.FFmpeg` (MIT), dynamically linked **FFmpeg** shared libraries (LGPL-3.0-or-later), and the **Godot Engine** runtime (MIT) remain under their respective licenses. See **[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)** for full license texts, FFmpeg build configurations, shared-library replacement details, and source offer instructions.
- **Contributing**: See [CONTRIBUTING.md](CONTRIBUTING.md), [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md), and [SECURITY.md](SECURITY.md).
