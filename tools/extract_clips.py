#!/usr/bin/env python3
"""Extract multi-game 1080p MP4 beat clips (up to 3 distinct games per beat) and build manifest.

Sources:
- data/kgb_beats.json (55 beats + multi-game `game_references` with timestamps & YouTube URLs)
- data/video_sources.json (resolved YouTube titles, authors, and availability status)
- ~/.local/share/godot/app_userdata/KGB_Agent/videos/hl2_ep2_full.mp4 (local 1080p60)
- ~/.local/share/godot/app_userdata/KGB_Agent/videos/hl2_ep1_full.mp4 (local 1080p60)
- Cached XML [348]/[430]/[431] clips & yt-dlp HLS section fetches for other games
"""

from __future__ import annotations

import argparse
import contextlib
import json
import os
import re
import secrets
import shutil
import stat
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Mapping
from urllib.parse import urlparse

REPO_ROOT = Path(__file__).resolve().parent.parent
KGB_BEATS_PATH = REPO_ROOT / "data" / "kgb_beats.json"
VIDEO_SOURCES_PATH = REPO_ROOT / "data" / "video_sources.json"
MANIFEST_PATH = REPO_ROOT / "data" / "video_clips_manifest.json"
CLIPS_DIR = REPO_ROOT / "assets" / "clips"

VIDEOS_DIR = Path.home() / ".local/share/godot/app_userdata/KGB_Agent/videos"
HL2_EP2_LOCAL = VIDEOS_DIR / "hl2_ep2_full.mp4"
HL2_EP1_LOCAL = VIDEOS_DIR / "hl2_ep1_full.mp4"
def get_default_yt_cache_dir() -> Path:
    """Return the per-user cache directory for YouTube source videos."""
    xdg_cache = os.environ.get("XDG_CACHE_HOME", "").strip()
    base = Path(xdg_cache) if xdg_cache else (Path.home() / ".cache")
    return base / "kgb-agent" / "yt_sources"


def ensure_private_cache_dir(cache_dir: Path) -> Path:
    """Ensure cache_dir exists as a non-symlink user-owned directory with mode 0700."""
    if cache_dir.is_symlink():
        raise ValueError(f"Refusing to use symlink cache directory: {cache_dir}")
    cache_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
    st = os.lstat(cache_dir)
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISDIR(st.st_mode):
        raise ValueError(f"Cache directory path is not a real directory: {cache_dir}")
    if hasattr(os, "getuid") and st.st_uid != os.getuid():
        raise PermissionError(f"Refusing to use cache directory not owned by current user: {cache_dir}")
    try:
        os.chmod(cache_dir, 0o700)
    except OSError:
        pass
    return cache_dir


def is_safe_cache_file(path: Path) -> bool:
    """Return True if path is an existing regular non-symlink file owned by the current user."""
    if path.is_symlink():
        return False
    try:
        st = os.lstat(path)
    except OSError:
        return False
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISREG(st.st_mode):
        return False
    if hasattr(os, "getuid") and st.st_uid != os.getuid():
        return False
    return True


def get_cached_video(vid: str, cache_dir: Path | None = None) -> Path | None:
    """Return a validated cached video path for vid, or None if missing or unsafe."""
    base = YT_CACHE_DIR if cache_dir is None else cache_dir
    if base.is_symlink():
        return None
    candidate = base / f"{vid}.mp4"
    if not is_safe_cache_file(candidate):
        return None
    return candidate


def _validate_temp_file_path(tmp_path: Path) -> None:
    """Validate that tmp_path and its parent directory are private, user-owned, and not symlinks."""
    ensure_private_cache_dir(tmp_path.parent)
    if tmp_path.is_symlink():
        raise ValueError(f"Refusing to use symlink temp file: {tmp_path}")
    try:
        st = os.lstat(tmp_path)
    except FileNotFoundError:
        return
    if stat.S_ISLNK(st.st_mode):
        raise ValueError(f"Refusing to use symlink temp file: {tmp_path}")
    if not stat.S_ISREG(st.st_mode):
        raise ValueError(f"Refusing to use non-regular temp file: {tmp_path}")
    if hasattr(os, "getuid") and st.st_uid != os.getuid():
        raise PermissionError(f"Refusing to use temp file not owned by current user: {tmp_path}")


TMP_SECTIONS_DIR: Path | None = None
YT_CACHE_DIR = get_default_yt_cache_dir()

ENV_CLIPS_DIR = "KGB_CLIPS_DIR"
ENV_VIDEOS_DIR = "KGB_VIDEOS_DIR"
ENV_CACHE_DIR = "KGB_CACHE_DIR"
ENV_TEMP_DIR = "KGB_TEMP_DIR"

TOOL_INSTALL_HINTS: dict[str, str] = {
    "ffmpeg": (
        "Install FFmpeg (e.g. 'sudo apt install ffmpeg', 'brew install ffmpeg', "
        "or 'winget install Gyan.FFmpeg') and ensure it is on PATH."
    ),
    "ffprobe": (
        "ffprobe is bundled with FFmpeg. Install FFmpeg and ensure ffprobe is on PATH."
    ),
    "yt-dlp": (
        "Install yt-dlp (e.g. 'pip install yt-dlp', 'brew install yt-dlp', "
        "'winget install yt-dlp.yt-dlp') or install uv so 'uvx yt-dlp' is available on PATH."
    ),
    "node": (
        "Install Node.js (https://nodejs.org/) if YouTube requires an external JS runtime."
    ),
}


@dataclass(frozen=True)
class ExtractPaths:
    """Resolved filesystem paths used during clip extraction."""

    clips_dir: Path
    videos_dir: Path
    cache_dir: Path
    temp_dir: Path

    @property
    def hl2_ep2_local(self) -> Path:
        return self.videos_dir / "hl2_ep2_full.mp4"

    @property
    def hl2_ep1_local(self) -> Path:
        return self.videos_dir / "hl2_ep1_full.mp4"


def default_paths() -> ExtractPaths:
    """Return default portable paths based on REPO_ROOT, private cache, and a unique temp dir."""
    tmp_root = Path(tempfile.gettempdir())
    temp_dir = (
        TMP_SECTIONS_DIR
        if TMP_SECTIONS_DIR is not None
        else tmp_root / f"kgb_agent_sections_{os.getpid()}_{secrets.token_hex(6)}"
    )
    return ExtractPaths(
        clips_dir=CLIPS_DIR,
        videos_dir=VIDEOS_DIR,
        cache_dir=get_default_yt_cache_dir(),
        temp_dir=temp_dir,
    )


def resolve_paths(
    clips_dir: str | Path | None = None,
    videos_dir: str | Path | None = None,
    cache_dir: str | Path | None = None,
    temp_dir: str | Path | None = None,
    env: Mapping[str, str] | None = None,
) -> ExtractPaths:
    """Resolve paths with precedence: explicit CLI arg > environment variable > default."""
    environ = os.environ if env is None else env
    defaults = default_paths()

    def _pick(cli_val: str | Path | None, env_key: str, default_val: Path) -> Path:
        if cli_val is not None and str(cli_val).strip():
            return Path(cli_val).expanduser()
        env_val = environ.get(env_key, "").strip()
        if env_val:
            return Path(env_val).expanduser()
        return default_val

    return ExtractPaths(
        clips_dir=_pick(clips_dir, ENV_CLIPS_DIR, defaults.clips_dir),
        videos_dir=_pick(videos_dir, ENV_VIDEOS_DIR, defaults.videos_dir),
        cache_dir=_pick(cache_dir, ENV_CACHE_DIR, defaults.cache_dir),
        temp_dir=_pick(temp_dir, ENV_TEMP_DIR, defaults.temp_dir),
    )


def resolve_yt_dlp_cmd() -> list[str] | None:
    """Return command prefix to run yt-dlp via direct binary or uvx fallback."""
    yt_dlp_bin = shutil.which("yt-dlp")
    if yt_dlp_bin:
        return [yt_dlp_bin]
    uvx_bin = shutil.which("uvx")
    if uvx_bin:
        return [uvx_bin, "yt-dlp"]
    return None


def check_required_tools(need_remote: bool = True) -> list[str]:
    """Check required external CLI binaries and return human-readable missing-tool errors."""
    errors: list[str] = []
    for tool in ("ffmpeg", "ffprobe"):
        if not shutil.which(tool):
            errors.append(f"Missing required binary '{tool}'. {TOOL_INSTALL_HINTS[tool]}")
    if need_remote and resolve_yt_dlp_cmd() is None:
        errors.append(
            f"Missing required binary 'yt-dlp' (or 'uvx'). {TOOL_INSTALL_HINTS['yt-dlp']}"
        )
    return errors


def build_yt_dlp_command(
    video_url: str,
    start_sec: int,
    dur_sec: int,
    tmp_path: Path,
    yt_dlp_cmd: list[str] | None = None,
    node_bin: str | None = ...,  # type: ignore[assignment]
    allow_remote_components: bool = False,
) -> list[str]:
    """Build the yt-dlp section download command using detected binaries."""
    validated_url = validate_youtube_url(video_url)
    prefix = yt_dlp_cmd if yt_dlp_cmd is not None else resolve_yt_dlp_cmd()
    if not prefix:
        raise FileNotFoundError(
            f"Missing required binary 'yt-dlp' (or 'uvx'). {TOOL_INSTALL_HINTS['yt-dlp']}"
        )
    resolved_node = shutil.which("node") if node_bin is ... else node_bin
    end_sec = start_sec + dur_sec + 2
    fmt = (
        "312+140/311+140/232+140/"
        "bestvideo[protocol=m3u8][height<=1080][fps<=60]+bestaudio[ext=m4a]/"
        "bestvideo[height<=1080][fps<=60][vcodec^=avc1][ext=mp4]+bestaudio[ext=m4a]/"
        "bestvideo[height<=1080][fps<=60]+bestaudio/"
        "best[height<=1080][ext=mp4]/best[height<=1080]"
    )
    cmd = list(prefix)
    if resolved_node:
        cmd.extend(["--js-runtimes", f"node:{resolved_node}"])
    if allow_remote_components:
        cmd.extend(["--remote-components", "ejs:github"])
    cmd.extend(
        [
            "--no-playlist",
            "-f", fmt,
            "--download-sections", f"*{start_sec}-{end_sec}",
            "--merge-output-format", "mp4",
            "-o", str(tmp_path),
            "--",
            validated_url,
        ]
    )
    return cmd

# Curated V1 primary clips: (source_video_id, source_game, start_sec, duration_sec, caption)
V1_PRIMARY_SPECS: dict[int, tuple[str, str, int, int, str]] = {
    1: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 94, 6, "HL2:EP2 — Gravity Gun door tutorial (MOUSE1/MOUSE2 prompt)"),
    2: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 295, 8, "HL2:EP2 — White Forest radio transmission with Kleiner, Eli & Magnusson"),
    3: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 1978, 9, "HL2:EP2 — Friction: pulling heavy metal hopper off the cellar hatch with Gravity Gun"),
    4: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 55, 8, "HL2:EP2 — Cutscene handoff: Alyx gives Gordon the Gravity Gun"),
    5: ("hJyGL1rCe3w", "The Last of Us Part II", 116, 8, "The Last of Us Part II — Ellie sprints through hospital lobby chasing Nora"),
    6: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 780, 7, "HL2:EP2 — Antlion cavern combat with SPAS-12 Shotgun"),
    7: ("MgitaUVTLO0", "Half-Life 2: Episode 1", 1582, 12, "HL2:EP1 — Loop/Spiral: leaving Alyx at Direct Intervention core room & returning after containment loop"),
    8: ("MgitaUVTLO0", "Half-Life 2: Episode 1", 1095, 8, "HL2:EP1 — Citadel core 3-part energy ball battle puzzle"),
    9: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 8426, 8, "HL2:EP2 — New mechanic: Magnusson Device launched onto Strider"),
    10: ("cx08xV9xYsQ", "Half-Life 2: Episode 1", 896, 8, "HL2:EP1 — Turning Combine energy balls back against soldiers"),
    11: ("JoV9o6b91Sc", "Half-Life 1", 5264, 9, "Half-Life 1 — Take something away: captured Gordon wakes unarmed inside trash compactor"),
    12: ("uTbebe8_gF4", "Black Mesa", 669, 10, "Black Mesa — 'Guitar solo' design commentary (Radiator Yang on first combat room)"),
    13: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 975, 8, "HL2:EP2 — Victory Mine Shaft 36 Antlion wave defense"),
    14: ("mmyqmpE42sw", "The Last of Us Part I", 41, 9, "The Last of Us Part I — Turret section: pinned behind cover by the Suburbs house sniper"),
    15: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 796, 7, "HL2:EP2 — Antlion Worker acid-spitter enemy debut"),
    16: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 8248, 8, "HL2:EP2 — Enemy mix: Strider flanked by Combine Hunters"),
    17: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 762, 8, "HL2:EP2 — Atmosphere shift into bioluminescent Antlion caverns"),
    18: ("vEUk2KnAtik", "NieR: Automata", 650, 12, "NieR: Automata — Genre change: seamless shift between top-down bullet hell, 3D action, and 2D sidescroller"),
    19: ("MgitaUVTLO0", "Half-Life 2: Episode 1", 3790, 8, "HL2:EP1 — Sprint cover-to-cover under Combine sniper fire"),
    20: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 7466, 9, "HL2:EP2 — Big battle begins: Strider wakes up and storms White Forest courtyard"),
    21: ("MgitaUVTLO0", "Half-Life 2: Episode 1", 5120, 8, "HL2:EP1 — Combine Gunship rooftop boss battle"),
    22: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 240, 8, "HL2:EP2 — Locating and inserting power plug to restore comms"),
    23: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 10, 8, "HL2:EP2 — Platforming out of crashed submerged train car"),
    24: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 110, 7, "HL2:EP2 — Establishing mood vista of White Forest & Citadel superportal"),
    25: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 5460, 9, "HL2:EP2 — Path cut off: Muscle Car stops at Combine roadblock barrier"),
    26: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 127, 8, "HL2:EP2 — SUDDENLY! Portal shockwave erupts and collapses railway bridge"),
    27: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 688, 8, "HL2:EP2 — Flooded cramped underwater mine tunnel trap"),
    28: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 1491, 8, "HL2:EP2 — Antlion final defense: all 3 shaft warning lights activate simultaneously"),
    30: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 653, 7, "HL2:EP2 — Free roam exploration through mine interior offices"),
    31: ("MgitaUVTLO0", "Half-Life 2: Episode 1", 5880, 8, "HL2:EP1 — Exit 17 evolving-route backtracking escort"),
    32: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 472, 7, "HL2:EP2 — Foreshadowing: first distant glimpse of Strider & Hunters"),
    33: ("MgitaUVTLO0", "Half-Life 2: Episode 1", 3635, 8, "HL2:EP1 — Callback reminder: Antlion burrows return"),
    34: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 4798, 8, "HL2:EP2 — Vehicle movement mechanics: driving the Muscle Car"),
    35: ("MgitaUVTLO0", "Half-Life 2: Episode 1", 4110, 7, "HL2:EP1 — Pacing breather while Alyx hacks Combine terminal"),
    37: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 2598, 7, "HL2:EP2 — Harvesting glowing Antlion grub nuggets in cavern"),
    38: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 6098, 8, "HL2:EP2 — Timed Muscle Car race against Dog to White Forest"),
    39: ("cx08xV9xYsQ", "Half-Life 2: Episode 1", 898, 8, "HL2:EP1 — Weaponized energy ball traps against Combine soldiers"),
    40: ("X3qJFHGFl8o", "Resident Evil 4", 23411, 8, "Resident Evil 4 — Locked inside suspended cages with U-3 ('It') boss"),
    41: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 5991, 8, "HL2:EP2 — Dog leaps onto Combine Strider and slams it to the ground"),
    43: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 8338, 8, "HL2:EP2 — Strategizing: clear Hunters first before Magnusson strike"),
    44: ("azSDUhu0l-w", "Halo 3", 34, 8, "Halo 3 — Hidden Monkey Family Easter egg on Sierra 117"),
    45: ("mjnP7ZsvyFI", "Judas", 59, 8, "Judas — Narrative fork: choose between Sheriff or robot girl ('You can only bring one')"),
    46: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 148, 7, "HL2:EP2 — Friendly NPC companion Alyx Vance"),
    47: ("WjZXbsp8szI", "Star Wars Jedi Knight: Jedi Academy", 158, 8, "Jedi Academy (Ord Mantell) — Bomb-planting objective while dodging Boba Fett"),
    48: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 8420, 8, "HL2:EP2 — Skill mastery inversion: hunting Striders with Magnusson Device"),
    49: ("fOtGg-aFsgs", "Black Mesa", 8, 8, "Black Mesa (Surface Tension) — F-15 airstrikes bombing canyon in background"),
    50: ("PR9E4jpAy3U", "The Last of Us Part II", 26, 8, "The Last of Us Part II — Optional museum dinosaur climb interactivity"),
    51: ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 742, 7, "HL2:EP2 — Mine armory resource room & SPAS-12 pickup"),
    52: ("3VadSCw0U9k", "Tomb Raider (2013)", 182, 8, "Tomb Raider (2013) — Camera-facing Crash Bandicoot escape run reference"),
    54: ("MgitaUVTLO0", "Half-Life 2: Episode 1", 3975, 8, "HL2:EP1 — Opportunistic board-breaking so Alyx can snipe zombies"),
    55: ("1u1HaMN3-vI", "Uncharted 2: Among Thieves", 33, 8, "Uncharted 2 — Pacing reversal: peaceful Tibetan village & petting yak after train combat"),
}

# Curated slot overrides (beat_id, slot_idx_1based) -> (vid, game, ts, dur, caption, splice_segments_or_none)
CURATED_SLOT_SPECS: dict[tuple[int, int], tuple[str, str, int, int, str, list[tuple[str, int, int]] | None]] = {
    (3, 3): ("ZX-03yBcm3k", "Half-Life: Alyx", 1509, 9, "Half-Life: Alyx — Friction: clearing stacked drums blocking the doorway", None),
    (4, 2): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 22, 9, "HL2:EP1 — Opening cutscene: Citadel top detonates as Alyx shields her eyes", None),
    (5, 2): ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 604, 9, "HL2:EP2 — Move forward: stepping out of mine shack toward Victory Mine chasm", None),
    (5, 3): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 656, 9, "HL2:EP1 — Move forward: crossing Citadel ledge with Alyx right before Stalker car", None),
    (6, 2): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 2990, 9, "HL2:EP1 — Street battle: Combine soldier firefight in City 17 garage yard", None),
    (6, 3): ("ZX-03yBcm3k", "Half-Life: Alyx", 5790, 9, "Half-Life: Alyx — Fairview Junction Combine soldier battle", None),
    (7, 1): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 1582, 12, "HL2:EP1 — Loop/Spiral: leaving Alyx at Direct Intervention core room & returning after containment loop", [("MgitaUVTLO0", 1582, 6), ("MgitaUVTLO0", 2053, 6)]),
    (7, 2): ("JoV9o6b91Sc", "Half-Life 1", 2502, 9, "Half-Life 1 — Blast Pit spiral: multi-arm central rocket silo connecting all side loops", None),
    (7, 3): ("U6xcxnzeVB0", "Half-Life 2", 15466, 12, "Half-Life 2 — Spiral callback: Point Insertion Breencast plaza revisited as rebels tear it down", [("zG3weSAw6yQ", 331, 6), ("U6xcxnzeVB0", 15466, 6)]),
    (9, 3): ("ZX-03yBcm3k", "Half-Life: Alyx", 1454, 9, "Half-Life: Alyx — New mechanic: unlocking Combine wiring node with Alyx's multitool", None),
    (10, 2): ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 3619, 9, "HL2:EP2 — Old mechanic in new context: Gravity Gun clears metal roof sheets so Vortigaunt can charge lift", None),
    (11, 2): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 2551, 9, "HL2:EP1 — Lowlife darkness: entering pitch-black underground garage with only a flashlight", None),
    (11, 3): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 1576, 9, "HL2:EP1 — Take something away: supercharged Gravity Gun stripped back to normal power", None),
    (12, 3): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 1352, 9, "HL2:EP1 — Guitar solo vista: first dramatic reveal of the unstable Citadel core", None),
    (13, 3): ("X3qJFHGFl8o", "Resident Evil 4", 10498, 9, "Resident Evil 4 — Hold the line: sniping Zealots to protect Ashley while she cranks the bridge", None),
    (14, 2): ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 4997, 9, "HL2:EP2 — Autogun turret: flanking Combine suppression turret using steel cover", None),
    (16, 3): ("X3qJFHGFl8o", "Resident Evil 4", 4651, 9, "Resident Evil 4 — Enemy transformation: Ganado head bursts into Plaga tentacle mid-fight", None),
    (18, 1): ("vEUk2KnAtik", "NieR: Automata", 650, 12, "NieR: Automata — Genre change: seamless shift between top-down bullet hell, 3D action, and 2D sidescroller", [("vEUk2KnAtik", 650, 4), ("vEUk2KnAtik", 682, 4), ("vEUk2KnAtik", 699, 4)]),
    (18, 2): ("f75ynKkIqe8", "Bayonetta 3", 3640, 12, "Bayonetta 3 — Genre change: 3D Witch Time action spliced with 2D stealth elevator side chapter", [("f75ynKkIqe8", 3640, 6), ("3gh48xYji4w", 255, 6)]),
    (18, 3): ("NOUcITeL5Xs", "Batman: Arkham Asylum", 275, 10, "Batman: Arkham Asylum — Genre change: 2.5D stealth platforming in Scarecrow nightmare", None),
    (19, 3): ("yKRGlaXozEM", "Mass Effect 3", 2769, 9, "Mass Effect 3 — Cover to cover: advancing through Mars lab glass under turret fire", None),
    (22, 2): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 3732, 8, "HL2:EP1 — Find the key: turning red gas valve in Urban Flight to shut off fire barricade", None),
    (22, 3): ("ZX-03yBcm3k", "Half-Life: Alyx", 11286, 9, "Half-Life: Alyx — Find the key: pulling electro dog's heart as a power generator", None),
    (23, 2): ("7Ni5wXyD7xM", "Titanfall 2", 251, 9, "Titanfall 2 — Dynamic platforming: running and wall-jumping through Into the Abyss moving factory", None),
    (23, 3): ("brFEN4x9Xao", "Black Mesa", 2764, 9, "Black Mesa — Platforming across broken Office Complex elevator shaft", None),
    (24, 3): ("ZX-03yBcm3k", "Half-Life: Alyx", 62, 9, "Half-Life: Alyx — Establishing moment: towering Citadel skyline and Combine dropship", None),
    (25, 2): ("U6xcxnzeVB0", "Half-Life 2", 5469, 9, "Half-Life 2 — Path cut off: Alyx closes Nova Prospekt blast doors behind Gordon", None),
    (25, 3): ("brFEN4x9Xao", "Black Mesa", 10214, 9, "Black Mesa — Path cut off: cliffside canyon trail blocked by collapse", None),
    (26, 2): ("ZX-03yBcm3k", "Half-Life: Alyx", 413, 9, "Half-Life: Alyx — SUDDENLY!: Combine raid sirens blare as soldiers storm the street", None),
    (26, 3): ("brFEN4x9Xao", "Black Mesa", 1371, 9, "Black Mesa — SUDDENLY!: resonance energy blast hits scientist across corridor", None),
    (28, 3): ("ZX-03yBcm3k", "Half-Life: Alyx", 11122, 8, "Half-Life: Alyx — Difficulty spike: 2 electro zombies (Revivers) in Northern Star Hotel", None),
    (29, 3): ("brFEN4x9Xao", "Black Mesa", 2700, 8, "Black Mesa — Optional encounter: security guard behind fence in Office Complex", None),
    (30, 2): ("ZX-03yBcm3k", "Half-Life: Alyx", 505, 8, "Half-Life: Alyx — Free roam through City 17 courtyard & atmosphere buildup", None),
    (32, 3): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 4962, 8, "HL2:EP1 — Foreshadowing: Combine Gunship swoops past shattered window before rooftop boss", None),
    (34, 2): ("9N9wczHkb-4", "Half-Life: Alyx", 4, 8, "Half-Life: Alyx — VR ladder climbing mechanics onto rooftop in Chapter 1", None),
    (34, 3): ("X3qJFHGFl8o", "Resident Evil 4", 4075, 8, "Resident Evil 4 — Boat vehicle movement mechanics across the lake", None),
    (36, 2): ("X3qJFHGFl8o", "Resident Evil 4", 1372, 8, "Resident Evil 4 — Boulder chase quick-time event (QTE) sprint & dodge", None),
    (38, 2): ("BlHtF0g_rbI", "Devil May Cry", 13, 8, "Devil May Cry — Timed plane escape sequence out of collapsing cavern", None),
    (38, 3): ("X3qJFHGFl8o", "Resident Evil 4", 26856, 8, "Resident Evil 4 — Final island jetski escape on a hard countdown timer", None),
    (39, 3): ("brFEN4x9Xao", "Black Mesa", 2588, 8, "Black Mesa — Helpful trap: electrified flooded office floor kills headcrabs", None),
    (41, 2): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 5066, 8, "HL2:EP1 — Hospital corridor firefight between zombies and Combine soldiers", None),
    (41, 3): ("ZX-03yBcm3k", "Half-Life: Alyx", 2121, 8, "Half-Life: Alyx — Barnacle grabs and eats zombie in Quarantine Zone", None),
    (42, 2): ("hEBA8QAh9T0", "Resident Evil 2 Remake", 56, 8, "Resident Evil 2 Remake — Playable Ada Wong section hacking with EMF Visualizer", None),
    (42, 3): ("TtFQw0IjhlY", "Nier: Automata", 136, 8, "NieR: Automata — Change of playable character: little robot carrying bucket of oil", None),
    (44, 3): ("qWowE4veXLo", "Max Payne 2", 38, 8, "Max Payne 2 — Secret developer memorial room ('In Memoriam' Easter egg)", None),
    (45, 2): ("smZ3vKiYZBE", "Gears of War", 62, 8, "Gears of War — Act 1 choice: safe tutorial route vs direct combat through prison blocks", None),
    (45, 3): ("X3qJFHGFl8o", "Resident Evil 4", 1200, 8, "Resident Evil 4 — Optional treasure hunting & branching village combat approaches (XML [300]).", None),
    (47, 2): ("C5a_TYmiwHg", "Half-Life 2: Episode 2", 382, 8, "HL2:EP2 — White Forest radio briefing: objective to deliver Citadel data for rocket launch", None),
    (47, 3): ("MgitaUVTLO0", "Half-Life 2: Episode 1", 274, 8, "HL2:EP1 — Citadel objective briefing: must go back inside the Citadel core", None),
    (50, 2): ("gTrr4g7CD1o", "Half-Life 2", 544, 8, "Half-Life 2 — Optional interactivity: teleporting props on Kleiner's Lab mini-teleporter", None),
}

PRESLICED_OFFSETS: dict[str, int] = {
    "uTbebe8_gF4": 655,
}


ALLOWED_YOUTUBE_HOSTS = frozenset({
    "youtube.com",
    "www.youtube.com",
    "m.youtube.com",
    "youtu.be",
})
YT_VIDEO_ID_RE = re.compile(r"^[A-Za-z0-9_-]{11}$")


def validate_youtube_url(url: str) -> str:
    """Validate that a video URL is a safe HTTPS YouTube URL without option-injection characters."""
    if not isinstance(url, str) or not url:
        raise ValueError(f"Invalid YouTube URL: {url!r}")
    if url.startswith("-"):
        raise ValueError(f"Invalid YouTube URL (must not start with '-'): {url!r}")
    if any(ch.isspace() or ord(ch) < 0x20 or ord(ch) == 0x7F for ch in url):
        raise ValueError(f"Invalid YouTube URL (contains whitespace or control characters): {url!r}")
    parsed = urlparse(url)
    if parsed.scheme != "https":
        raise ValueError(f"Invalid YouTube URL scheme (expected https): {url!r}")
    if parsed.username is not None or parsed.password is not None:
        raise ValueError(f"Invalid YouTube URL (userinfo not allowed): {url!r}")
    if parsed.hostname not in ALLOWED_YOUTUBE_HOSTS:
        raise ValueError(f"Invalid YouTube URL host: {url!r}")
    if parsed.port not in (None, 443):
        raise ValueError(f"Invalid YouTube URL port: {url!r}")
    return url


def resolve_video_url(vid: str, video_sources: dict[str, dict[str, Any]]) -> str:
    """Resolve and validate a video URL from video_sources, falling back only for valid 11-char IDs."""
    raw_url = video_sources.get(vid, {}).get("url")
    if raw_url is not None and raw_url != "":
        try:
            return validate_youtube_url(raw_url)
        except ValueError as exc:
            print(f"[WARN] Invalid video_sources URL for {vid!r}: {exc}", file=sys.stderr, flush=True)
            raise
    if not isinstance(vid, str) or not YT_VIDEO_ID_RE.fullmatch(vid):
        msg = f"Invalid YouTube video ID for fallback URL: {vid!r}"
        print(f"[WARN] {msg}", file=sys.stderr, flush=True)
        raise ValueError(msg)
    return validate_youtube_url(f"https://www.youtube.com/watch?v={vid}")


def extract_yt_id(url: str) -> str:
    """Extract 11-character YouTube video ID from a URL."""
    m = re.search(r"(?:v=|youtu\.be/)([A-Za-z0-9_-]{11})", url or "")
    return m.group(1) if m else ""


def normalize_game_key(game_name: str) -> str:
    """Normalize game title so e.g. 'Black Mesa (Surface Tension)' matches 'Black Mesa'."""
    g = game_name.strip().lower()
    if g.startswith("black mesa"):
        return "black mesa"
    if g.startswith("half-life 2: episode 2") or g.startswith("hl2:ep2"):
        return "hl2_ep2"
    if g.startswith("half-life 2: episode 1") or g.startswith("hl2:ep1"):
        return "hl2_ep1"
    if g.startswith("half-life: alyx"):
        return "hl_alyx"
    if g.startswith("half-life 1") or g == "half-life":
        return "hl1"
    return g


def probe_clip(path: Path) -> dict[str, Any]:
    """Run ffprobe to return verified width, height, fps, duration, codec, and audio presence."""
    res = subprocess.run(
        [
            "ffprobe", "-v", "error",
            "-show_entries", "stream=codec_type,codec_name,width,height,r_frame_rate",
            "-show_entries", "format=duration",
            "-of", "json",
            str(path),
        ],
        capture_output=True,
        text=True,
        check=True,
    )
    info = json.loads(res.stdout)
    streams = info.get("streams", [])
    vstream = next((s for s in streams if s.get("codec_type") == "video"), None)
    astream = next((s for s in streams if s.get("codec_type") == "audio"), None)
    if not vstream:
        raise RuntimeError(f"No video stream in {path}")
    num, den = vstream["r_frame_rate"].split("/")
    fps = round(float(num) / float(den), 2) if float(den) > 0 else 0.0
    return {
        "width": int(vstream["width"]),
        "height": int(vstream["height"]),
        "fps": fps,
        "codec": vstream.get("codec_name", ""),
        "has_audio": astream is not None,
        "duration": round(float(info["format"]["duration"]), 2),
    }


def has_audio_stream(src_path: Path) -> bool:
    """Return True if source media contains an audio stream."""
    res = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=codec_type", "-of", "csv=p=0", str(src_path)],
        capture_output=True,
        text=True,
    )
    return "audio" in res.stdout


def encode_clip(src_path: Path, start_sec: int, dur_sec: int, out_path: Path, crf: int = 22) -> None:
    """Encode a crisp H.264 MP4 clip (capped <=1080p, no upscaling) with AAC audio."""
    vf = "scale='min(1920,iw)':'min(1080,ih)':force_original_aspect_ratio=decrease,pad=ceil(iw/2)*2:ceil(ih/2)*2"
    tmp_out = out_path.with_suffix(".tmp.mp4")
    if has_audio_stream(src_path):
        cmd = [
            "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
            "-ss", str(max(0, start_sec)),
            "-t", str(dur_sec),
            "-i", str(src_path),
            "-vf", vf,
            "-c:v", "libx264", "-crf", str(crf), "-preset", "medium", "-pix_fmt", "yuv420p",
            "-movflags", "+faststart",
            "-c:a", "aac", "-b:a", "128k",
            str(tmp_out),
        ]
    else:
        cmd = [
            "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
            "-ss", str(max(0, start_sec)),
            "-t", str(dur_sec),
            "-i", str(src_path),
            "-f", "lavfi", "-t", str(dur_sec), "-i", "anullsrc=channel_layout=stereo:sample_rate=44100",
            "-map", "0:v:0", "-map", "1:a:0",
            "-shortest",
            "-vf", vf,
            "-c:v", "libx264", "-crf", str(crf), "-preset", "medium", "-pix_fmt", "yuv420p",
            "-movflags", "+faststart",
            "-c:a", "aac", "-b:a", "128k",
            str(tmp_out),
        ]
    subprocess.run(cmd, check=True)
    tmp_out.replace(out_path)


def download_section_to_temp(
    video_url: str,
    start_sec: int,
    dur_sec: int,
    tmp_path: Path,
    allow_remote_components: bool = False,
) -> None:
    """Download a short timestamped section using yt-dlp --download-sections (preferring HLS m3u8)."""
    validated_url = validate_youtube_url(video_url)
    _validate_temp_file_path(tmp_path)
    if tmp_path.exists():
        tmp_path.unlink()
    cmd = build_yt_dlp_command(
        validated_url,
        start_sec,
        dur_sec,
        tmp_path,
        allow_remote_components=allow_remote_components,
    )
    subprocess.run(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        timeout=120,
        check=True,
    )


def encode_splice(segments: list[tuple[Path, int, int]], out_path: Path, crf: int = 22) -> None:
    """Splice multiple (src_path, start_sec, dur_sec) segments using normalized concat filter."""
    dims = []
    for src, _, _ in segments:
        p = probe_clip(src)
        dims.append((p["width"], p["height"]))
    tw = (min(1920, min(w for w, _ in dims)) // 2) * 2
    th = (min(1080, min(h for _, h in dims)) // 2) * 2
    tmp_out = out_path.with_suffix(".tmp.mp4")
    inputs: list[str] = []
    fc_parts: list[str] = []
    concat_inputs: list[str] = []
    for i, (src, start_sec, dur_sec) in enumerate(segments):
        inputs.extend(["-ss", str(max(0, start_sec)), "-t", str(dur_sec), "-i", str(src)])
        fc_parts.append(
            f"[{i}:v]scale={tw}:{th}:force_original_aspect_ratio=decrease,"
            f"pad={tw}:{th}:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=30,format=yuv420p[v{i}];"
        )
        if has_audio_stream(src):
            fc_parts.append(
                f"[{i}:a]aresample=44100:async=1,aformat=sample_fmts=fltp:channel_layouts=stereo[a{i}];"
            )
        else:
            fc_parts.append(f"anullsrc=channel_layout=stereo:sample_rate=44100:d={dur_sec}[a{i}];")
        concat_inputs.append(f"[v{i}][a{i}]")
    fc = "".join(fc_parts) + "".join(concat_inputs) + f"concat=n={len(segments)}:v=1:a=1[vout][aout]"
    cmd = [
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        *inputs,
        "-filter_complex", fc,
        "-map", "[vout]", "-map", "[aout]",
        "-c:v", "libx264", "-crf", str(crf), "-preset", "medium", "-pix_fmt", "yuv420p",
        "-movflags", "+faststart", "-c:a", "aac", "-b:a", "128k",
        str(tmp_out),
    ]
    subprocess.run(cmd, check=True)
    tmp_out.replace(out_path)


def build_clip_plan(
    beats: list[dict[str, Any]],
    video_sources: dict[str, dict[str, Any]],
    paths: ExtractPaths | None = None,
    yt_cache_dir: Path | None = None,
) -> dict[int, list[dict[str, Any]]]:
    """Plan up to 3 distinct-game clips for every beat 1..55."""
    resolved = paths if paths is not None else default_paths()
    effective_cache_dir = yt_cache_dir if yt_cache_dir is not None else resolved.cache_dir
    plan: dict[int, list[dict[str, Any]]] = {}

    def src_priority(vid: str) -> int:
        if vid == "C5a_TYmiwHg" and resolved.hl2_ep2_local.exists():
            return 0
        if vid == "MgitaUVTLO0" and resolved.hl2_ep1_local.exists():
            return 1
        if get_cached_video(vid, effective_cache_dir) is not None:
            return 2
        if vid in ("ZX-03yBcm3k", "brFEN4x9Xao", "X3qJFHGFl8o", "tOTqN8c8PLg"):
            return 3
        return 4

    for b in beats:
        bid = int(b["id"])
        slots: dict[int, dict[str, Any]] = {}
        used_games: set[str] = set()

        if (bid, 1) in CURATED_SLOT_SPECS:
            vid, game, ts, dur, cap, splice = CURATED_SLOT_SPECS[(bid, 1)]
            slots[1] = {
                "beat_id": bid,
                "filename": f"beat_{bid:02d}.mp4",
                "vid": vid,
                "game": game,
                "ts": ts,
                "dur": dur,
                "caption": cap,
                "splice": splice,
            }
            used_games.add(normalize_game_key(game))
        elif bid in V1_PRIMARY_SPECS:
            vid, game, ts, dur, cap = V1_PRIMARY_SPECS[bid]
            slots[1] = {
                "beat_id": bid,
                "filename": f"beat_{bid:02d}.mp4",
                "vid": vid,
                "game": game,
                "ts": ts,
                "dur": dur,
                "caption": cap,
                "splice": None,
            }
            used_games.add(normalize_game_key(game))

        for slot_idx in (2, 3):
            if (bid, slot_idx) in CURATED_SLOT_SPECS:
                vid, game, ts, dur, cap, splice = CURATED_SLOT_SPECS[(bid, slot_idx)]
                slots[slot_idx] = {
                    "beat_id": bid,
                    "filename": f"beat_{bid:02d}_c{slot_idx}.mp4",
                    "vid": vid,
                    "game": game,
                    "ts": ts,
                    "dur": dur,
                    "caption": cap,
                    "splice": splice,
                }
                used_games.add(normalize_game_key(game))

        # Candidate references from kgb_beats.json sorted by local availability first
        candidates = []
        for ref in b.get("game_references", []):
            vid = extract_yt_id(ref.get("url", ""))
            if not vid:
                continue
            smeta = video_sources.get(vid, {})
            if smeta and smeta.get("status") not in ("available", None, ""):
                continue
            candidates.append((src_priority(vid), ref, vid))
        candidates.sort(key=lambda x: x[0])

        open_slots = [idx for idx in (1, 2, 3) if idx not in slots]
        for _, ref, vid in candidates:
            if not open_slots:
                break
            game = str(ref.get("game", "Unknown"))
            gkey = normalize_game_key(game)
            if gkey in used_games:
                continue
            slot_idx = open_slots.pop(0)
            ts = int(ref.get("time_sec", 0))
            note = str(ref.get("note_en", "")).strip() or b.get("title_en", "")
            fname = f"beat_{bid:02d}.mp4" if slot_idx == 1 else f"beat_{bid:02d}_c{slot_idx}.mp4"
            dur = 6
            # Clamp start timestamp within video duration if known
            max_dur = int(video_sources.get(vid, {}).get("duration_sec", 0) or 0)
            if max_dur > dur + 2 and ts >= max_dur - dur:
                ts = max(0, max_dur - dur - 2)
            slots[slot_idx] = {
                "beat_id": bid,
                "filename": fname,
                "vid": vid,
                "game": game,
                "ts": ts,
                "dur": dur,
                "caption": f"{game} — {note}",
                "splice": None,
            }
            used_games.add(gkey)

        plan[bid] = [slots[idx] for idx in sorted(slots)]
    return plan


def process_one_clip(
    job: dict[str, Any],
    video_sources: dict[str, dict[str, Any]],
    force: bool = False,
    paths: ExtractPaths | None = None,
    allow_remote_components: bool = False,
    yt_cache_dir: Path | None = None,
) -> tuple[int, dict[str, Any]]:
    """Extract or verify one clip and return (beat_id, clip_manifest_dict)."""
    resolved = paths if paths is not None else default_paths()
    effective_cache_dir = yt_cache_dir if yt_cache_dir is not None else resolved.cache_dir
    bid = job["beat_id"]
    vid = job["vid"]
    ts = job["ts"]
    dur = job["dur"]
    out_path = resolved.clips_dir / job["filename"]
    smeta = video_sources.get(vid, {})

    need_encode = force or not out_path.exists()
    if not need_encode:
        try:
            probe = probe_clip(out_path)
            if not probe["has_audio"] or probe["duration"] < 4.0:
                need_encode = True
        except Exception:
            need_encode = True

    if need_encode:
        if job.get("splice"):
            temp_files: list[Path] = []
            segs: list[tuple[Path, int, int]] = []
            try:
                for idx, (svid, sts, sdur) in enumerate(job["splice"]):
                    if svid == "C5a_TYmiwHg" and resolved.hl2_ep2_local.exists():
                        segs.append((resolved.hl2_ep2_local, sts, sdur))
                    elif svid == "MgitaUVTLO0" and resolved.hl2_ep1_local.exists():
                        segs.append((resolved.hl2_ep1_local, sts, sdur))
                    else:
                        surl = resolve_video_url(svid, video_sources)
                        tmp_sec = resolved.temp_dir / f"{svid}_{sts}_{sdur}_{bid}_p{idx}.mp4"
                        _validate_temp_file_path(tmp_sec)
                        download_section_to_temp(
                            surl,
                            sts,
                            sdur,
                            tmp_sec,
                            allow_remote_components=allow_remote_components,
                        )
                        temp_files.append(tmp_sec)
                        segs.append((tmp_sec, 0, sdur))
                encode_splice(segs, out_path, crf=22)
            finally:
                for tf in temp_files:
                    if not tf.parent.is_symlink() and not tf.is_symlink() and tf.exists():
                        tf.unlink()
        elif vid == "C5a_TYmiwHg" and resolved.hl2_ep2_local.exists():
            encode_clip(resolved.hl2_ep2_local, ts, dur, out_path, crf=22)
        elif vid == "MgitaUVTLO0" and resolved.hl2_ep1_local.exists():
            encode_clip(resolved.hl2_ep1_local, ts, dur, out_path, crf=22)
        elif (cached_video := get_cached_video(vid, effective_cache_dir)) is not None:
            offset = max(0, ts - PRESLICED_OFFSETS.get(vid, 0))
            encode_clip(cached_video, offset, dur, out_path, crf=22)
        else:
            url = resolve_video_url(vid, video_sources)
            tmp_sec = resolved.temp_dir / f"{vid}_{ts}_{dur}_{bid}.mp4"
            _validate_temp_file_path(tmp_sec)
            download_section_to_temp(
                url,
                ts,
                dur,
                tmp_sec,
                allow_remote_components=allow_remote_components,
            )
            try:
                encode_clip(tmp_sec, 0, dur, out_path, crf=22)
            finally:
                if not tmp_sec.parent.is_symlink() and not tmp_sec.is_symlink() and tmp_sec.exists():
                    tmp_sec.unlink()

    probe = probe_clip(out_path)
    base_url = smeta.get("url", f"https://www.youtube.com/watch?v={vid}")
    source_url = f"{base_url}&t={ts}s" if ts > 0 and "t=" not in base_url else base_url
    entry = {
        "beat_id": bid,
        "clip_path": f"res://assets/clips/{job['filename']}",
        "source_video_id": vid,
        "source_game": job["game"],
        "source_author": smeta.get("author", "Unknown"),
        "source_title": smeta.get("title", vid),
        "source_url": source_url,
        "timestamp_sec": ts,
        "width": probe["width"],
        "height": probe["height"],
        "fps": probe["fps"],
        "caption": job["caption"],
    }
    return bid, entry


def build_arg_parser() -> argparse.ArgumentParser:
    """Create the CLI argument parser for extract_clips.py."""
    parser = argparse.ArgumentParser(description="Extract multi-game beat clips for KGB Agent.")
    parser.add_argument("--workers", type=int, default=5, help="Parallel workers for remote clips")
    parser.add_argument("--force", action="store_true", help="Re-encode all clips even if present")
    parser.add_argument(
        "--allow-remote-components",
        action="store_true",
        help="Allow yt-dlp to fetch remote JS solver components (ejs:github)",
    )
    parser.add_argument(
        "--clips-dir",
        type=Path,
        default=None,
        help=f"Output directory for extracted MP4 clips (env: {ENV_CLIPS_DIR}, default: <repo>/assets/clips)",
    )
    parser.add_argument(
        "--videos-dir",
        type=Path,
        default=None,
        help=f"Directory containing optional local HL2 walkthrough MP4s (env: {ENV_VIDEOS_DIR})",
    )
    parser.add_argument(
        "--cache-dir",
        "--yt-cache-dir",
        dest="cache_dir",
        type=Path,
        default=None,
        help=f"Directory containing cached <video_id>.mp4 files (env: {ENV_CACHE_DIR}, default: ~/.cache/kgb-agent/yt_sources)",
    )
    parser.add_argument(
        "--temp-dir",
        type=Path,
        default=None,
        help=f"Temporary directory for downloaded clip sections (env: {ENV_TEMP_DIR}, default: per-run private temporary directory)",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_arg_parser()
    args = parser.parse_args(argv)
    has_explicit_temp_dir = (
        (args.temp_dir is not None and str(args.temp_dir).strip() != "")
        or bool(os.environ.get(ENV_TEMP_DIR, "").strip())
        or TMP_SECTIONS_DIR is not None
    )
    temp_ctx = (
        contextlib.nullcontext(None)
        if has_explicit_temp_dir
        else tempfile.TemporaryDirectory(prefix="kgb_agent_sections_")
    )
    with temp_ctx as managed_temp_dir:
        paths = resolve_paths(
            clips_dir=args.clips_dir,
            videos_dir=args.videos_dir,
            cache_dir=args.cache_dir,
            temp_dir=args.temp_dir if has_explicit_temp_dir else managed_temp_dir,
        )

        paths.clips_dir.mkdir(parents=True, exist_ok=True)
        ensure_private_cache_dir(paths.temp_dir)
        yt_cache_dir: Path = paths.cache_dir
        if yt_cache_dir.is_symlink():
            raise ValueError(f"Refusing to use symlink cache directory: {yt_cache_dir}")
        if not yt_cache_dir.exists() or yt_cache_dir == YT_CACHE_DIR:
            ensure_private_cache_dir(yt_cache_dir)

        with open(KGB_BEATS_PATH, encoding="utf-8") as f:
            beats = json.load(f)["beats"]
        with open(VIDEO_SOURCES_PATH, encoding="utf-8") as f:
            sources_list = json.load(f).get("videos", [])
        video_sources = {v["id"]: v for v in sources_list if "id" in v}

        plan = build_clip_plan(beats, video_sources, paths=paths, yt_cache_dir=yt_cache_dir)
        all_jobs = []
        for bid in sorted(plan):
            for idx, j in enumerate(plan[bid]):
                j["slot_idx"] = idx
                all_jobs.append(j)

        print(f"Planned {len(all_jobs)} clips across {len(plan)} beats.", flush=True)

        results_by_beat: dict[int, list[tuple[int, dict[str, Any]]]] = {bid: [] for bid in plan}
        local_jobs = [
            j for j in all_jobs
            if (j["vid"] == "C5a_TYmiwHg" and paths.hl2_ep2_local.exists())
            or (j["vid"] == "MgitaUVTLO0" and paths.hl2_ep1_local.exists())
            or get_cached_video(j["vid"], yt_cache_dir) is not None
            or (not args.force and (paths.clips_dir / j["filename"]).exists())
        ]
        remote_jobs = [j for j in all_jobs if j not in local_jobs]

        need_remote = bool(remote_jobs) or any(
            j.get("splice")
            and any(
                not (
                    (svid == "C5a_TYmiwHg" and paths.hl2_ep2_local.exists())
                    or (svid == "MgitaUVTLO0" and paths.hl2_ep1_local.exists())
                )
                for svid, _, _ in j["splice"]
            )
            for j in local_jobs
        )
        tool_errors = check_required_tools(need_remote=need_remote)
        if tool_errors:
            for err in tool_errors:
                print(f"[ERROR] {err}", file=sys.stderr, flush=True)
            return 1

        if need_remote and not shutil.which("node"):
            print(
                f"[INFO] 'node' not found on PATH; omitting --js-runtimes for yt-dlp. {TOOL_INSTALL_HINTS['node']}",
                file=sys.stderr,
                flush=True,
            )

        print(f"Processing {len(local_jobs)} local/cached clips and {len(remote_jobs)} remote clips...", flush=True)

        # Local encodes with 4 workers
        with ThreadPoolExecutor(max_workers=4) as ex:
            futs = {
                ex.submit(
                    process_one_clip,
                    j,
                    video_sources,
                    args.force,
                    paths,
                    args.allow_remote_components,
                    yt_cache_dir,
                ): j
                for j in local_jobs
            }
            for fut in as_completed(futs):
                j = futs[fut]
                try:
                    bid, entry = fut.result()
                    results_by_beat[bid].append((j["slot_idx"], entry))
                    print(f"[OK] {j['filename']} ({entry['source_game']}) {entry['width']}x{entry['height']}@{entry['fps']}", flush=True)
                except Exception as exc:
                    print(f"[ERR] {j['filename']} ({j['vid']} @ {j['ts']}s): {exc}", file=sys.stderr, flush=True)

        # Remote yt-dlp section downloads + encodes
        with ThreadPoolExecutor(max_workers=args.workers) as ex:
            futs = {
                ex.submit(
                    process_one_clip,
                    j,
                    video_sources,
                    args.force,
                    paths,
                    args.allow_remote_components,
                    yt_cache_dir,
                ): j
                for j in remote_jobs
            }
            for fut in as_completed(futs):
                j = futs[fut]
                try:
                    bid, entry = fut.result()
                    results_by_beat[bid].append((j["slot_idx"], entry))
                    print(f"[OK] {j['filename']} ({entry['source_game']}) {entry['width']}x{entry['height']}@{entry['fps']}", flush=True)
                except Exception as exc:
                    print(f"[WARN] Skipped {j['filename']} ({j['vid']} @ {j['ts']}s): {exc}", file=sys.stderr, flush=True)

        manifest_clips: dict[str, dict[str, Any]] = {}
        total_clips = 0
        for bid in sorted(results_by_beat):
            ordered = [e for _, e in sorted(results_by_beat[bid], key=lambda x: x[0])]
            if not ordered:
                continue
            primary = dict(ordered[0])
            primary["clips"] = ordered
            manifest_clips[str(bid)] = primary
            total_clips += len(ordered)

        with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
            json.dump({"clips": manifest_clips}, f, indent=2, ensure_ascii=False)

        print(f"Manifest written: {len(manifest_clips)}/55 beats covered, {total_clips} total clips -> {MANIFEST_PATH}")
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
