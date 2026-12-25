#!/usr/bin/env python3
"""Dependency-free documentation drift lint check for KGB Agent.

Validates `README.md`, `docs/index.html`, and repository code/templates against
registries and guardrails, failing if:
  1. Either doc contains a hardcoded release/version badge (e.g. `release-v1.2.0`).
  2. `README.md`, `docs/index.html`, `scripts/`, `.github/ISSUE_TEMPLATE/`, or
     `tools/generate_package_manifests.py` contains banned disabled-surface URLs
     or unpublished install commands.
  3. Any `docs/media/` image reference points to a missing file.
  4. Any exporter format registered in `scripts/data/exporters/narrative_exporter.gd`
     is missing from `README.md` or `docs/index.html`.
  5. Any game breakdown JSON file in `data/*_breakdown.json` is missing from
     `README.md` or `docs/index.html`.
  6. Any AI provider environment variable fallback in `scripts/data/secret_store.gd`
     is missing from `README.md` or `docs/index.html`.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass, field
import json
from pathlib import Path
import re
import sys
from typing import Sequence

REPO_ROOT = Path(__file__).resolve().parent.parent

HARDCODED_BADGE_RE = re.compile(
    r"img\.shields\.io/badge/(?:release|version)-v?\d+",
    re.IGNORECASE,
)

BANNED_PATTERNS: tuple[tuple[str, str], ...] = (
    ("neo-dannydetour.github.io", "disabled GitHub Pages URL"),
    ("github.com/Neo-DannyDeTour/kgb-agent/discussions", "disabled GitHub Discussions URL"),
    ("itch.io", "unpublished itch.io storefront reference"),
    ("brew install --cask kgb-agent", "unpublished Homebrew Cask install command"),
    ("winget install NeoDannyDeTour.KGBAgent", "unpublished Winget install command"),
    ("package-manifests.zip", "unpublished package-manifests archive reference"),
)

DEFAULT_BANNED_SCAN_RELPATHS: tuple[Path, ...] = (
    Path("scripts"),
    Path(".github") / "ISSUE_TEMPLATE",
    Path("tools") / "generate_package_manifests.py",
)

EXCLUDED_BANNED_SCAN_RELPATHS: frozenset[Path] = frozenset(
    {
        Path("tools") / "lint_docs.py",
        Path("tests") / "test_docs_lint.py",
    }
)

# Canonical disambiguation regexes for shipped breakdown IDs so substring overlaps
# (e.g., "Half-Life 2" vs "Half-Life", or "Half-Life 2: Episode One" vs "Half-Life 2")
# do not produce false positives.
CANONICAL_BREAKDOWN_PATTERNS: dict[str, tuple[str, str]] = {
    "hl1": ("Half-Life", r"\bHalf-Life\b(?!\s*2)"),
    "hl2": (
        "Half-Life 2",
        r"\bHalf-Life\s+2\b(?!\s*:\s*(?:Episode|Lost\s+Coast|Downfall))",
    ),
    "hl2_ep1": ("Half-Life 2: Episode One", r"\bEpisode\s+(?:One|1)\b"),
    "hl2_ep2": ("Half-Life 2: Episode Two", r"\bEpisode\s+(?:Two|2)\b"),
    "hl2_lost_coast": ("Half-Life 2: Lost Coast", r"\bLost\s+Coast\b"),
    "hl2_downfall": ("Half-Life 2: Downfall", r"\bDownfall\b"),
    "black_mesa": ("Black Mesa", r"\bBlack\s+Mesa\b"),
    "journey": ("Journey", r"\bJourney\b"),
}


@dataclass(frozen=True)
class ExporterSpec:
    """Single exporter format parsed from `narrative_exporter.gd`."""

    ext: str
    label_en: str


@dataclass(frozen=True)
class BreakdownSpec:
    """Single game breakdown discovered from `data/*_breakdown.json`."""

    file_name: str
    video_id: str
    display_name: str
    pattern: str


@dataclass
class DocLintResult:
    """Combined lint outcome across `README.md` and `docs/index.html`."""

    exporters: list[ExporterSpec] = field(default_factory=list)
    breakdowns: list[BreakdownSpec] = field(default_factory=list)
    env_vars: list[str] = field(default_factory=list)
    media_checked: int = 0
    banned_files_checked: int = 0
    errors: list[str] = field(default_factory=list)

    @property
    def ok(self) -> bool:
        return not self.errors


def parse_exporter_specs(exporters_gd: Path) -> tuple[list[ExporterSpec], list[str]]:
    """Parses `(ext, label_en)` pairs from `get_format_specs()` in `narrative_exporter.gd`."""
    if not exporters_gd.is_file():
        return [], [f"{exporters_gd}: file not found"]
    text = exporters_gd.read_text(encoding="utf-8")
    fn_match = re.search(
        r"static\s+func\s+get_format_specs\b.*?return\s*\[(.*?)\n\s*\]",
        text,
        re.DOTALL,
    )
    if fn_match is None:
        return [], [f"{exporters_gd}: could not find `get_format_specs()` return array"]

    block = fn_match.group(1)
    dict_blocks = re.findall(r"\{([^{}]*)\}", block, re.DOTALL)
    specs: list[ExporterSpec] = []
    for entry in dict_blocks:
        ext_m = re.search(r'"ext"\s*:\s*"([^"]+)"', entry)
        lbl_m = re.search(r'"label_en"\s*:\s*"([^"]+)"', entry)
        if ext_m and lbl_m:
            specs.append(ExporterSpec(ext=ext_m.group(1).strip(), label_en=lbl_m.group(1).strip()))

    if not specs:
        return [], [f"{exporters_gd}: no exporter format entries parsed from `get_format_specs()`"]
    return specs, []


def parse_env_vars(secret_store_gd: Path) -> tuple[list[str], list[str]]:
    """Parses environment variable names from `const ENV_KEY_MAP` in `secret_store.gd`."""
    if not secret_store_gd.is_file():
        return [], [f"{secret_store_gd}: file not found"]
    text = secret_store_gd.read_text(encoding="utf-8")
    map_match = re.search(
        r"const\s+ENV_KEY_MAP\b(?:\s*:\s*Dictionary)?\s*=\s*\{(.*?)\}",
        text,
        re.DOTALL,
    )
    if map_match is None:
        return [], [f"{secret_store_gd}: could not find `const ENV_KEY_MAP`"]

    env_vars = re.findall(r'"[^"]+"\s*:\s*"([A-Z0-9_]+)"', map_match.group(1))
    if not env_vars:
        return [], [f"{secret_store_gd}: no environment variable names parsed from `ENV_KEY_MAP`"]
    return env_vars, []


def discover_breakdowns(data_dir: Path) -> tuple[list[BreakdownSpec], list[str]]:
    """Discovers all `*_breakdown.json` files in `data_dir`."""
    if not data_dir.is_dir():
        return [], [f"{data_dir}: directory not found"]

    files = sorted(data_dir.glob("*_breakdown.json"))
    if not files:
        return [], [f"{data_dir}: no `*_breakdown.json` files found"]

    specs: list[BreakdownSpec] = []
    errors: list[str] = []
    for path in files:
        try:
            payload = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            errors.append(f"{path}: failed to parse JSON ({exc})")
            continue

        video_id = str(payload.get("video_id", "")).strip() or path.stem.removesuffix("_breakdown")
        if video_id in CANONICAL_BREAKDOWN_PATTERNS:
            display_name, pattern = CANONICAL_BREAKDOWN_PATTERNS[video_id]
        else:
            raw_title = str(payload.get("title", "")).strip()
            cleaned = re.split(r"\s+(?:—|-|\|)\s+|\(", raw_title, maxsplit=1)[0].strip()
            display_name = cleaned or video_id.replace("_", " ").title()
            pattern = rf"\b{re.escape(display_name)}\b"
        specs.append(
            BreakdownSpec(
                file_name=path.name,
                video_id=video_id,
                display_name=display_name,
                pattern=pattern,
            )
        )
    return specs, errors


def _extract_media_refs(doc_text: str, is_html: bool) -> list[str]:
    """Extracts referenced filenames under `docs/media/` from Markdown or HTML."""
    if is_html:
        return re.findall(
            r"""(?:src|href)\s*=\s*["'](?:docs/)?media/([A-Za-z0-9._-]+)["']""",
            doc_text,
        )
    return re.findall(r"docs/media/([A-Za-z0-9._-]+)", doc_text)


def _exporter_name_tokens(label_en: str) -> list[str]:
    """Extracts readable format name tokens from `label_en` before parenthetical extension."""
    base = label_en.split("(", 1)[0].strip()
    tokens = [tok.strip() for tok in base.split("/") if tok.strip()]
    return tokens or [base]


def _check_banned_patterns(label: str, text: str) -> list[str]:
    """Checks `text` for any forbidden URL or unpublished channel pattern."""
    errors: list[str] = []
    lower_text = text.lower()
    for needle, reason in BANNED_PATTERNS:
        idx = lower_text.find(needle.lower())
        if idx != -1:
            line = text.count("\n", 0, idx) + 1
            errors.append(f"{label}:{line}: forbidden reference `{needle}` ({reason})")
    return errors


def _format_scan_label(path: Path, repo_root: Path) -> str:
    """Formats a scanned file path relative to `repo_root` when possible."""
    try:
        return path.resolve().relative_to(repo_root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def scan_banned_patterns(
    scan_paths: Sequence[Path],
    repo_root: Path,
) -> tuple[int, list[str]]:
    """Scans files and directories in `scan_paths` for `BANNED_PATTERNS`."""
    resolved_root = repo_root.resolve()
    excluded = {(resolved_root / rel).resolve() for rel in EXCLUDED_BANNED_SCAN_RELPATHS}
    excluded.add(Path(__file__).resolve())

    files_checked = 0
    seen: set[Path] = set()
    errors: list[str] = []

    for target in scan_paths:
        if target.is_dir():
            candidates = sorted(p for p in target.rglob("*") if p.is_file())
        elif target.is_file():
            candidates = [target]
        else:
            errors.append(f"{_format_scan_label(target, resolved_root)}: path not found")
            continue

        for file_path in candidates:
            resolved = file_path.resolve()
            if resolved in excluded or resolved in seen:
                continue
            seen.add(resolved)
            try:
                text = file_path.read_text(encoding="utf-8")
            except (OSError, UnicodeDecodeError):
                continue
            files_checked += 1
            label = _format_scan_label(file_path, resolved_root)
            errors.extend(_check_banned_patterns(label, text))

    return files_checked, errors


def lint_docs(
    readme_path: Path,
    docs_html_path: Path,
    media_dir: Path,
    exporters_gd: Path,
    data_dir: Path,
    secret_store_gd: Path,
    repo_root: Path | None = None,
    extra_banned_scan_paths: Sequence[Path] | None = None,
) -> DocLintResult:
    """Runs all documentation drift checks and returns a `DocLintResult`."""
    errors: list[str] = []

    exporters, exp_errs = parse_exporter_specs(exporters_gd)
    errors.extend(exp_errs)

    breakdowns, bd_errs = discover_breakdowns(data_dir)
    errors.extend(bd_errs)

    env_vars, env_errs = parse_env_vars(secret_store_gd)
    errors.extend(env_errs)

    docs: list[tuple[str, Path, bool, str]] = []
    for label, path, is_html in (
        ("README.md", readme_path, False),
        ("docs/index.html", docs_html_path, True),
    ):
        if not path.is_file():
            errors.append(f"{label}: file not found at {path}")
        else:
            docs.append((label, path, is_html, path.read_text(encoding="utf-8")))

    media_checked = 0

    for label, _path, is_html, text in docs:
        # 1. Hardcoded release/version badges
        for match in HARDCODED_BADGE_RE.finditer(text):
            line = text.count("\n", 0, match.start()) + 1
            errors.append(
                f"{label}:{line}: hardcoded release version badge `{match.group(0)}` is not allowed; "
                "use a dynamic GitHub release badge"
            )

        # 2. Banned disabled-surface URLs & unpublished package channels
        errors.extend(_check_banned_patterns(label, text))

        # 3. Local docs/media/ references
        for media_name in _extract_media_refs(text, is_html=is_html):
            media_checked += 1
            if not (media_dir / media_name).is_file():
                errors.append(
                    f"{label}: referenced media file `docs/media/{media_name}` does not exist"
                )

        # 4. Exporter format coverage
        for spec in exporters:
            ext_re = re.compile(rf"(?<![.\w])\.{re.escape(spec.ext)}(?!\w)", re.IGNORECASE)
            if not ext_re.search(text):
                errors.append(
                    f"{label}: missing exporter extension `.{spec.ext}` ({spec.label_en})"
                )
            name_tokens = _exporter_name_tokens(spec.label_en)
            if not any(re.search(re.escape(tok), text, re.IGNORECASE) for tok in name_tokens):
                errors.append(
                    f"{label}: missing exporter name for `{spec.label_en}`"
                )

        # 5. Game breakdown coverage
        for bd in breakdowns:
            if not re.search(bd.pattern, text, re.IGNORECASE):
                errors.append(
                    f"{label}: missing game breakdown `{bd.display_name}` (from `data/{bd.file_name}`)"
                )

        # 6. AI provider environment variable fallback coverage
        for env_var in env_vars:
            if not re.search(rf"\b{re.escape(env_var)}\b", text):
                errors.append(
                    f"{label}: missing AI provider environment variable fallback `{env_var}`"
                )

    effective_root = repo_root if repo_root is not None else REPO_ROOT
    scan_paths = (
        list(extra_banned_scan_paths)
        if extra_banned_scan_paths is not None
        else [effective_root / rel for rel in DEFAULT_BANNED_SCAN_RELPATHS]
    )
    banned_files_checked, banned_errs = scan_banned_patterns(scan_paths, effective_root)
    errors.extend(banned_errs)

    return DocLintResult(
        exporters=exporters,
        breakdowns=breakdowns,
        env_vars=env_vars,
        media_checked=media_checked,
        banned_files_checked=banned_files_checked,
        errors=errors,
    )


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Lint KGB Agent README.md and docs/index.html for drift and broken links."
    )
    parser.add_argument(
        "--readme",
        type=Path,
        default=REPO_ROOT / "README.md",
        help="Path to README.md",
    )
    parser.add_argument(
        "--docs-html",
        type=Path,
        default=REPO_ROOT / "docs" / "index.html",
        help="Path to docs/index.html",
    )
    parser.add_argument(
        "--media-dir",
        type=Path,
        default=REPO_ROOT / "docs" / "media",
        help="Path to docs/media directory",
    )
    parser.add_argument(
        "--exporters-gd",
        type=Path,
        default=REPO_ROOT / "scripts" / "data" / "exporters" / "narrative_exporter.gd",
        help="Path to scripts/data/exporters/narrative_exporter.gd",
    )
    parser.add_argument(
        "--data-dir",
        type=Path,
        default=REPO_ROOT / "data",
        help="Path to data directory containing *_breakdown.json files",
    )
    parser.add_argument(
        "--secret-store-gd",
        type=Path,
        default=REPO_ROOT / "scripts" / "data" / "secret_store.gd",
        help="Path to scripts/data/secret_store.gd",
    )
    parser.add_argument(
        "--repo-root",
        type=Path,
        default=REPO_ROOT,
        help="Repository root for scanning scripts, issue templates, and manifest generators",
    )
    args = parser.parse_args(argv)

    result = lint_docs(
        readme_path=args.readme,
        docs_html_path=args.docs_html,
        media_dir=args.media_dir,
        exporters_gd=args.exporters_gd,
        data_dir=args.data_dir,
        secret_store_gd=args.secret_store_gd,
        repo_root=args.repo_root,
    )
    if not result.ok:
        for err in result.errors:
            print(f"[DOC-LINT ERROR] {err}", file=sys.stderr)
        print(
            f"Documentation lint failed with {len(result.errors)} error(s).",
            file=sys.stderr,
        )
        return 1

    print(
        f"Documentation lint passed: {len(result.exporters)} exporters, "
        f"{len(result.breakdowns)} breakdowns, {len(result.env_vars)} env vars, "
        f"{result.media_checked} media references, "
        f"{result.banned_files_checked} repo files verified."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
