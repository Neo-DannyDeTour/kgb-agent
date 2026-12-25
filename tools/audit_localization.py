#!/usr/bin/env python3
"""Offline EN/RU localization parity audit for KGB Agent.

Validates:
1. scripts/ui/loc.gd & scripts/ui/loc_v2.gd dictionary parity (EN & RU, no duplicates).
2. All 8 data/*_breakdown.json files (EN title/label/notes + RU title_ru/label_ru/notes_ru).
3. data/propp_data.json (all worked examples and segments have *_ru fields + genre_note_ru).
4. data/frameworks.json (all 10 frameworks and items have *_ru fields).
5. data/kgb_beats.json (backtracking_options_ru matches backtracking_options).
6. data/craft_lessons.json, data/formalism_extract.json, data/book_boulevard.json.
7. Static scan of scripts/tabs/*.gd and key scripts/ui/*.gd for bare unlocalized UI literals.

Uses Python 3 standard library only. Exits 0 on full parity, non-zero otherwise.
"""

from __future__ import annotations

import glob
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CYRILLIC_RE = re.compile(r"[А-Яа-яЁё]")


def has_cyrillic(text: str) -> bool:
    return bool(CYRILLIC_RE.search(text or ""))


def parse_loc_dict(gd_path: Path) -> tuple[dict[str, tuple[str, str]], list[str]]:
    """Parses `"key": {"en": "...", "ru": "..."}` entries from loc.gd / loc_v2.gd."""
    errors: list[str] = []
    entries: dict[str, tuple[str, str]] = {}
    text = gd_path.read_text(encoding="utf-8")

    # Match key entries spanning one or two lines inside STRINGS / EXTRA.
    # Supports escaped quotes inside strings.
    pattern = re.compile(
        r'"([^"]+)"\s*:\s*\{\s*"en"\s*:\s*"((?:[^"\\]|\\.)*)"\s*,\s*"ru"\s*:\s*"((?:[^"\\]|\\.)*)"\s*\}',
        re.MULTILINE,
    )
    for m in pattern.finditer(text):
        key, en_val, ru_val = m.group(1), m.group(2), m.group(3)
        if key in entries:
            errors.append(f"{gd_path.name}: duplicate key '{key}'")
        entries[key] = (en_val, ru_val)
        if not en_val.strip():
            errors.append(f"{gd_path.name}: key '{key}' has empty 'en' value")
        if not ru_val.strip():
            errors.append(f"{gd_path.name}: key '{key}' has empty 'ru' value")
    return entries, errors


def audit_loc_dictionaries() -> list[str]:
    errors: list[str] = []
    loc_path = ROOT / "scripts/ui/loc.gd"
    loc_v2_path = ROOT / "scripts/ui/loc_v2.gd"

    loc_entries, e1 = parse_loc_dict(loc_path)
    v2_entries, e2 = parse_loc_dict(loc_v2_path)
    errors.extend(e1)
    errors.extend(e2)

    if len(loc_entries) < 100:
        errors.append(f"loc.gd: unexpectedly low key count ({len(loc_entries)})")
    if len(v2_entries) < 100:
        errors.append(f"loc_v2.gd: unexpectedly low key count ({len(v2_entries)})")

    return errors


def audit_breakdowns() -> list[str]:
    errors: list[str] = []
    files = sorted(glob.glob(str(ROOT / "data/*_breakdown.json")))
    if len(files) < 8:
        errors.append(f"Expected at least 8 breakdown files, found {len(files)}")

    for fpath in files:
        p = Path(fpath)
        data = json.loads(p.read_text(encoding="utf-8"))
        title = data.get("title", "")
        title_ru = data.get("title_ru", "")
        if not title.strip() or has_cyrillic(title):
            errors.append(f"{p.name}: invalid EN title '{title}'")
        if not title_ru.strip() or not has_cyrillic(title_ru):
            errors.append(f"{p.name}: missing or non-Russian title_ru '{title_ru}'")

        for idx, entry in enumerate(data.get("entries", [])):
            eid = entry.get("id", f"idx_{idx}")
            label = entry.get("label", "")
            label_ru = entry.get("label_ru", "")
            notes = entry.get("notes", "")
            notes_ru = entry.get("notes_ru", "")

            if not label.strip():
                errors.append(f"{p.name}[{eid}]: empty EN label")
            elif has_cyrillic(label):
                errors.append(f"{p.name}[{eid}]: Cyrillic found in EN label '{label}'")

            if not label_ru.strip():
                errors.append(f"{p.name}[{eid}]: empty RU label_ru")

            if has_cyrillic(notes):
                errors.append(f"{p.name}[{eid}]: Cyrillic found in EN notes")
            if notes.strip() and not notes_ru.strip():
                errors.append(f"{p.name}[{eid}]: non-empty notes missing notes_ru")
            if notes_ru.strip() and not notes.strip():
                errors.append(f"{p.name}[{eid}]: non-empty notes_ru missing EN notes")

    return errors


def audit_propp() -> list[str]:
    errors: list[str] = []
    p = ROOT / "data/propp_data.json"
    data = json.loads(p.read_text(encoding="utf-8"))
    examples = data.get("worked_examples", [])
    if len(examples) != 55:
        errors.append(f"propp_data.json: expected 55 worked_examples, found {len(examples)}")

    for idx, ex in enumerate(examples):
        eid = ex.get("id", f"idx_{idx}")
        for field in ("title_ru", "source_ru"):
            if not str(ex.get(field, "")).strip():
                errors.append(f"propp_data.json[{eid}]: missing {field}")
        if str(ex.get("genre_note", "")).strip() and not str(ex.get("genre_note_ru", "")).strip():
            errors.append(f"propp_data.json[{eid}]: missing genre_note_ru")
        for s_idx, seg in enumerate(ex.get("segments", [])):
            for field in ("function_name_ru", "story_text_ru", "explanation_ru"):
                if not str(seg.get(field, "")).strip():
                    errors.append(f"propp_data.json[{eid}].seg[{s_idx}]: missing {field}")

    return errors


def audit_frameworks() -> list[str]:
    errors: list[str] = []
    p = ROOT / "data/frameworks.json"
    data = json.loads(p.read_text(encoding="utf-8"))

    # Top-level framework keys
    expected_fws = {
        "campbell",
        "harmon",
        "propp",
        "borges",
        "booker",
        "vonnegut",
        "polti",
        "aristotle",
        "save_the_cat",
        "act_structures",
    }
    for fw_key in sorted(expected_fws):
        if fw_key not in data:
            errors.append(f"frameworks.json: missing framework '{fw_key}'")
            continue
        fw = data[fw_key]
        if not str(fw.get("name_ru", "")).strip():
            errors.append(f"frameworks.json[{fw_key}]: missing name_ru")

        # Check all list-of-dict collections inside each framework
        for list_key, val in fw.items():
            if not isinstance(val, list) or not val or not isinstance(val[0], dict):
                continue
            for i, item in enumerate(val):
                for field in (
                    "name",
                    "phase",
                    "summary",
                    "game_example",
                    "arc",
                    "dynamic",
                    "game_application",
                ):
                    if field in item and str(item[field]).strip():
                        ru_key = f"{field}_ru"
                        if not str(item.get(ru_key, "")).strip():
                            errors.append(f"frameworks.json[{fw_key}.{list_key}[{i}]]: missing {ru_key}")
                for arr_field in ("roles", "examples"):
                    if arr_field in item and isinstance(item[arr_field], list) and item[arr_field]:
                        ru_key = f"{arr_field}_ru"
                        ru_arr = item.get(ru_key)
                        if not isinstance(ru_arr, list) or len(ru_arr) != len(item[arr_field]):
                            errors.append(f"frameworks.json[{fw_key}.{list_key}[{i}]]: missing or mismatched {ru_key}")

    return errors


def audit_kgb_beats() -> list[str]:
    errors: list[str] = []
    p = ROOT / "data/kgb_beats.json"
    data = json.loads(p.read_text(encoding="utf-8"))
    en_opts = data.get("backtracking_options", [])
    ru_opts = data.get("backtracking_options_ru", [])
    if len(en_opts) != 14:
        errors.append(f"kgb_beats.json: expected 14 backtracking_options, found {len(en_opts)}")
    if len(ru_opts) != len(en_opts):
        errors.append(f"kgb_beats.json: backtracking_options_ru length {len(ru_opts)} != {len(en_opts)}")
    for idx, opt in enumerate(ru_opts):
        if not str(opt).strip() or not has_cyrillic(str(opt)):
            errors.append(f"kgb_beats.json: backtracking_options_ru[{idx}] missing Russian text")
    return errors


def audit_reference_libraries() -> list[str]:
    errors: list[str] = []

    # 1. formalism_extract.json
    fe = json.loads((ROOT / "data/formalism_extract.json").read_text(encoding="utf-8"))
    for sec_key in ("gogol_overcoat", "formal_method"):
        sec = fe.get(sec_key, {})
        for f in ("title_ru", "author_ru"):
            if not str(sec.get(f, "")).strip():
                errors.append(f"formalism_extract.json[{sec_key}]: missing {f}")
        for f in ("core_principles_ru", "key_techniques_ru", "game_design_takeaways_ru", "notable_quotes_ru"):
            if not isinstance(sec.get(f), list) or not sec.get(f):
                errors.append(f"formalism_extract.json[{sec_key}]: missing {f}")

    # 2. craft_lessons.json
    cl = json.loads((ROOT / "data/craft_lessons.json").read_text(encoding="utf-8"))
    st = cl.get("stranger_things", {})
    for f in ("title_ru", "core_premise_ru"):
        if not str(st.get(f, "")).strip():
            errors.append(f"craft_lessons.json[stranger_things]: missing {f}")
    for i, lesson in enumerate(st.get("lessons", [])):
        for f in ("title_ru", "summary_ru", "game_design_takeaway_ru"):
            if not str(lesson.get(f, "")).strip():
                errors.append(f"craft_lessons.json[stranger_things.lessons[{i}]]: missing {f}")
    lc = st.get("lithub_complement", {})
    for f in ("note_ru", "multi_strand_architecture_ru"):
        if not str(lc.get(f, "")).strip():
            errors.append(f"craft_lessons.json[stranger_things.lithub_complement]: missing {f}")
    for i, site in enumerate(cl.get("literature_sites", [])):
        for f in ("title_ru", "core_idea_ru"):
            if not str(site.get(f, "")).strip():
                errors.append(f"craft_lessons.json[literature_sites[{i}]]: missing {f}")
        if not isinstance(site.get("key_lessons_ru"), list) or not site.get("key_lessons_ru"):
            errors.append(f"craft_lessons.json[literature_sites[{i}]]: missing key_lessons_ru")
    shk = cl.get("shklovsky_screenwriting", {})
    for f in ("title_ru", "author_ru", "note_ru"):
        if not str(shk.get(f, "")).strip():
            errors.append(f"craft_lessons.json[shklovsky_screenwriting]: missing {f}")
    for i, rule in enumerate(shk.get("rules", [])):
        for f in ("title_ru", "principle_ru", "details_ru", "game_design_takeaway_ru"):
            if not str(rule.get(f, "")).strip():
                errors.append(f"craft_lessons.json[shklovsky_screenwriting.rules[{i}]]: missing {f}")
    if not isinstance(shk.get("table_of_contents_ru"), list) or not shk.get("table_of_contents_ru"):
        errors.append("craft_lessons.json[shklovsky_screenwriting]: missing table_of_contents_ru")
    th = cl.get("thesis_on_story_notes", {})
    for f in ("source_post_ru", "core_workflow_ru", "writing_routine_ru"):
        if not str(th.get(f, "")).strip():
            errors.append(f"craft_lessons.json[thesis_on_story_notes]: missing {f}")
    for f in ("lynch_quotes_ru", "referenced_frameworks_and_creators_ru"):
        if not isinstance(th.get(f), list) or not th.get(f):
            errors.append(f"craft_lessons.json[thesis_on_story_notes]: missing {f}")

    # 3. book_boulevard.json
    bb = json.loads((ROOT / "data/book_boulevard.json").read_text(encoding="utf-8"))
    entries = bb.get("entries", [])
    if len(entries) != 222:
        errors.append(f"book_boulevard.json: expected 222 entries, found {len(entries)}")
    for idx, entry in enumerate(entries):
        eid = entry.get("id", idx)
        if not str(entry.get("section_ru", "")).strip():
            errors.append(f"book_boulevard.json[{eid}]: missing section_ru")
        if not str(entry.get("title_ru", "")).strip():
            errors.append(f"book_boulevard.json[{eid}]: missing title_ru")
        if str(entry.get("notes", "")).strip() and not str(entry.get("notes_ru", "")).strip():
            errors.append(f"book_boulevard.json[{eid}]: missing notes_ru")

    return errors


# Static UI literal scan: catches bare English UI copy assigned directly to
# .text, .tooltip_text, or .placeholder_text instead of Loc.t(...).
UI_ASSIGN_RE = re.compile(
    r'\.(?:text|tooltip_text|placeholder_text)\s*=\s*"([^"]+)"'
)
# Allowlist for non-prose literals (icons, short codes, format placeholders, technical tokens, sample names).
ALLOWED_LITERAL_RE = re.compile(
    r'^('
    r'[\W\d_]+|'                      # pure symbols/numbers/punctuation (e.g. "+", "x", "—", "...")
    r'%\S+(?:\s*%\S+)*|'              # pure printf format strings
    r'EN|RU|AI|OK|ID|GDD|CSV|PDF|MD|JSON|HTTP|URL|API|SEQ|ACT|FPS|'
    r'KGB|PROPP|LLM|GPU|CPU|RAM|VRAM|Ollama|Gemini|Claude|OpenAI|'
    r'https?://\S+|'                  # URLs
    r'res://\S+|user://\S+|'          # Godot paths
    r'[A-Z0-9_.\-/:#\[\] ]{1,8}'      # short UI badges/codes like "A1", "R1C1", "00:00", "v2.2"
    r')$'
)


def audit_ui_scripts() -> list[str]:
    errors: list[str] = []
    targets = sorted(glob.glob(str(ROOT / "scripts/tabs/*.gd"))) + [
        str(ROOT / "scripts/ui/beat_matrix_cell.gd"),
        str(ROOT / "scripts/ui/beat_slot_dialog.gd"),
        str(ROOT / "scripts/ui/ref_image_card.gd"),
    ]
    for fpath in targets:
        p = Path(fpath)
        if not p.exists():
            continue
        for lineno, line in enumerate(p.read_text(encoding="utf-8").splitlines(), start=1):
            stripped = line.strip()
            if stripped.startswith("#"):
                continue
            for m in UI_ASSIGN_RE.finditer(stripped):
                lit = m.group(1)
                # Ignore BBCode-only wrappers or technical tokens
                plain = re.sub(r"\[/?[a-zA-Z0-9_=# ]+\]", "", lit).strip()
                if not plain or ALLOWED_LITERAL_RE.match(plain):
                    continue
                # Flag if it contains alphabetic words (likely human-facing English prose)
                if re.search(r"[A-Za-z]{3,}", plain):
                    errors.append(
                        f"{p.relative_to(ROOT)}:{lineno}: possible unlocalized UI literal \"{lit}\""
                    )
    return errors


def run_audit() -> list[str]:
    errors: list[str] = []
    errors.extend(audit_loc_dictionaries())
    errors.extend(audit_breakdowns())
    errors.extend(audit_propp())
    errors.extend(audit_frameworks())
    errors.extend(audit_kgb_beats())
    errors.extend(audit_reference_libraries())
    errors.extend(audit_ui_scripts())
    return errors


def main() -> int:
    errors = run_audit()
    if errors:
        print(f"LOCALIZATION AUDIT FAILED ({len(errors)} issue(s)):", file=sys.stderr)
        for err in errors[:50]:
            print(f"  - {err}", file=sys.stderr)
        if len(errors) > 50:
            print(f"  ... and {len(errors) - 50} more.", file=sys.stderr)
        return 1
    print("LOCALIZATION AUDIT PASSED: Full EN/RU parity verified across dictionaries, datasets, and UI scripts.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
