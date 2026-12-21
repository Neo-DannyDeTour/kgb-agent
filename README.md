# KGB Agent — Kinematic Gameplay Base

**Open-source Godot 4.8 narrative & game-design workstation for gameplay pacing, beat matrices, Fountain screenwriting, visual moodboards, and Proppian narratology.**

[![Release](https://img.shields.io/badge/release-v1.1.0-4D8BFF?style=flat-square)](https://github.com/Neo-DannyDeTour/kgb-agent/releases/tag/v1.1.0)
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

- **Projects Workspace** — Create, search, duplicate, export, and manage multi-chapter **Game Projects** with a shared **Game Bible** (characters, world, items, enemies, protagonist, tone constraints).
- **Beat Studio (3-Stage Workflow)** — Build story & pacing structures per chapter with an interactive **Act Matrix** (`SEQ. XXXX` beat codes), draggable **Saved Generated Beats Bank**, Game Bible / macro-framework injection, undo/redo, and streaming **AI Writer** with anti-slop craft rules.
- **Script (Fountain Screenplay Studio)** — Fountain-based screenplay editor synced with every chapter beat and `SEQ. XXXX` code, live BBCode preview, title page editor, renumbering, search, inline notes, AI drafting, and export to `.fountain`, `.md`, and printable Courier HTML/PDF.
- **Ref Board** — Infinite pan/zoom visual reference canvas per chapter or project-wide, with image placement and tagged video/audio media references.
- **History** — Persistent snapshot timeline (up to 50 entries per project) with `Ctrl+Z` / `Ctrl+Y` undo/redo and one-click restore.
- **55 Beats Library & Video Reference Vault** — Browse all **55 Kinematic Gameplay Beats** + **14 backtracking patterns**, **165 curated 1080p60 MP4 clips** (117 credited sources), drag-and-drop custom clip/GIF attachment, and interactive video timeline breakdowns of **Half-Life 2: Episode One** (121 beat markers) and **Half-Life 2: Episode Two** (147 beat markers) with analytics and JSONL export.
- **Propp Lab** — Explore Vladimir Propp's **31 narrative functions**, **7 character archetypes**, algebraic notation, **55 worked examples**, and an interactive **Formula Builder** with live parser/validator.
- **Frameworks & Craft** — Reference **10 macro story frameworks** (Campbell, Harmon, Propp, Borges, Booker, Vonnegut, Polti, Aristotle, Save the Cat, Act Structures), Russian Formalism (Shklovsky, Gogol's *The Overcoat*), craft lessons, **One-Page GDD** template + filled example, and **202 curated books** in Book Boulevard.
- **AI Settings** — Configure **multi-provider AI**: local **Ollama** (hardware/VRAM inspection, model listing, one-click model pulling), **Google AI Studio (Gemini)**, **Anthropic Claude**, **OpenAI**, or any **Custom OpenAI-compatible** endpoint (e.g. OpenRouter).

---

## Downloads & Running

Download the prebuilt `v1.1.0` archive for your platform from the **[GitHub Releases](https://github.com/Neo-DannyDeTour/kgb-agent/releases)** page:

### Linux (`x86_64`)
1. Download `KGB_Agent-v1.1.0-linux-x86_64.zip`.
2. Extract and run:
   ```bash
   unzip KGB_Agent-v1.1.0-linux-x86_64.zip
   cd KGB_Agent-linux-x86_64
   ./KGB_Agent.x86_64
   ```
   *(Includes all 165 MP4 reference clips and bundled FFmpeg GDExtension libraries.)*

### Windows (`x86_64`)
1. Download `KGB_Agent-v1.1.0-windows-x86_64.zip`.
2. Extract the archive and launch `KGB_Agent.exe`.
   *(Includes all 165 MP4 reference clips and bundled FFmpeg DLLs.)*

### macOS (`Universal — Apple Silicon & Intel`)
1. Download `KGB_Agent-v1.1.0-macos-universal.zip`.
2. Extract and remove the quarantine attribute (unsigned cross-compiled build):
   ```bash
   xattr -cr KGB_Agent.app
   open KGB_Agent.app
   ```
   > **Note:** Inline MP4 video playback is unavailable on macOS because upstream `EIRTeam.FFmpeg` ships Linux and Windows binaries only. All 9 workspace tabs, Screenplay Studio, Ref Board, History, Propp Lab, Beat Studio, Frameworks, and multi-provider AI features work normally.

---

## Building from Source

- **Engine**: Godot `4.8.stable` (Forward Plus, Jolt Physics)
- **Clone & Open**:
  ```bash
  git clone https://github.com/Neo-DannyDeTour/kgb-agent.git
  ```
  Open `project.godot` in Godot 4.8.
- **Note on Video Clips**: The 1.1 GB `assets/clips/*.mp4` collection is excluded from Git history to keep the repository lightweight. To use bundled clips locally from source, copy `assets/clips/` from either the Linux or Windows release archive into the project root, or regenerate them with `tools/extract_clips.py`.
- **Exporting (Linux Desktop)**: Run `./export.sh` (or export via Godot Editor using `export_presets.cfg`). This exports the updated Linux release directly to `~/Desktop/KGB_Agent/KGB_Agent.x86_64` and refreshes the `~/Desktop/KGB_Agent.desktop` launcher. Showcase assets under `docs/` are ignored by Godot (`docs/.gdignore`) and excluded from all desktop export presets.

---

## Community & Discussions

Have a question about local Ollama setup, Fountain export, or sharing a custom story framework? Start a thread in **[GitHub Discussions](https://github.com/Neo-DannyDeTour/kgb-agent/discussions)** — or open an **[Issue](https://github.com/Neo-DannyDeTour/kgb-agent/issues)** for bug reports and feature requests.
