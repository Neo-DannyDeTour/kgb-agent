#!/usr/bin/env python3
"""Parse exported KGB breakdown markdown docs into standardized JSON files.

Generates:
  - data/journey_breakdown.json
  - data/hl1_breakdown.json
  - data/hl2_breakdown.json
  - data/hl2_lost_coast_breakdown.json
  - data/hl2_downfall_breakdown.json
  - data/black_mesa_breakdown.json

Matches the schema of data/hl2_ep1_breakdown.json and validates all beat IDs
against data/kgb_beats.json (1..55).
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Dict, List, Optional, Tuple

REPO_ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = REPO_ROOT / "data"
SCRATCH_SRC = Path(
    "/home/dkd/.gemini/antigravity/brain/b17aff5b-0d17-441b-9bd4-8d30c72d8565/scratch"
)

# Canonical mapping from old beat numbering in doc3_art_to_formula_hl.md to
# the 55 canonical beat IDs in data/kgb_beats.json.
DOC3_OLD_TO_CANON: Dict[int, int] = {
    1: 1,    # Tutorial
    2: 2,    # Story Beat / Banter / Lore
    3: 3,    # Delay of Resolution -> Friction / BUT
    4: 4,    # Cutscene / Non-Interactive Bit
    5: 5,    # Move Forward / Trail / Run Away
    6: 6,    # Combat / Battle
    7: 7,    # Loop / Spiral / Hub
    8: 8,    # Puzzle
    9: 9,    # New Mechanic / Ability
    10: 10,  # Old Mechanic - New Context
    11: 11,  # Take Something Away / Bad Visibility
    12: 12,  # Unique, One-Time Set Piece / Guitar Solo
    13: 13,  # Defend The Area
    14: 14,  # Turret / Sniper Section
    15: 15,  # New Enemy / Weapon / Item / Character
    16: 16,  # New Enemy Mix / AI / Transformation
    17: 17,  # Change of Atmosphere / Pace / Assets
    18: 18,  # Genre Change / Camera
    19: 19,  # Cover-to-Cover
    20: 21,  # Boss Battle (old #20 -> canonical #21)
    21: 22,  # Find The Key / Valve / Switch (old #21 -> canonical #22)
    22: 23,  # Platforming (old #22 -> canonical #23)
    23: 24,  # Establishing Moment / Mood (old #23 -> canonical #24)
    24: 25,  # Sudden Change of Route (old #24 -> canonical #25)
    25: 26,  # SUDDENLY! (old #25 -> canonical #26)
    26: 27,  # Trap Room (old #26 -> canonical #27)
    27: 28,  # Difficulty Progression (old #27 -> canonical #28)
    28: 28,  # Difficulty Spike
    29: 29,  # Optional Adventure / Challenge
    30: 30,  # Freeroam / Atmosphere Buildup
    31: 31,  # Backtracking
    32: 20,  # Big Battle (old #32 -> canonical #20)
    33: 32,  # Glimpse of Future Events / Foreshadowing (old #33 -> canonical #32)
    34: 33,  # Callback / Reminder (old #34 -> canonical #33)
    35: 34,  # Movement Mechanics (old #35 -> canonical #34)
    36: 35,  # Filler (old #36 -> canonical #35)
    37: 36,  # Minigames and QTEs (old #37 -> canonical #36)
    40: 39,  # Traps / Environment as an Advantage (old #40 -> canonical #39)
    42: 41,  # NPCs Fight Each Other (old #42 -> canonical #41)
    46: 45,  # Forks (old #46 -> canonical #45)
    47: 46,  # Ally NPC (old #47 -> canonical #46)
    48: 47,  # Tasks (old #48 -> canonical #47)
}

# Ordered keyword rules (regex, canonical beat_id). Multiple matches are preserved
# in order without duplicates.
KEYWORD_RULES: List[Tuple[str, int]] = [
    # Direct Russian & English exact beat names
    (r"\bтуториал|\btutorial\b|\bучимся\b|\bhow to use\b|\bpick up that can\b", 1),
    (r"\bкатсцен|\bкасцен|\bcutscene\b|\bnon-interactive\b|\blogo\b", 4),
    (r"\bгитарное соло|\bguitar solo\b|\bset piece\b|\bscripted scene\b|\bscripted sequence\b|\bcool vista\b|\bvista\b|\bmichael bay\b|\bepic shot\b|\bepic destruction\b|\bкомпозиция\b", 12),
    (r"\bновая механика|\bnew mechanic|\bnew ability|\bапгрейд|\bupgrade\b|\bтелепортац|\bdouble jump\b|\blong jump\b|\bturbo\b|\bbugbait\b|\bhealing chamber|\bhealth charger|\barmor charger|\bпылесос\b", 9),
    (r"\bold mechanic|\balternative use|\bmulti-use\b|\bcreative execution|\bdifferent contexts\b|\bturn .* against|\bused to our advantage\b|\breuse the same things\b|\bkill zombies with flairs\b|\bkill them with stuff\b|\buse rockets to open\b", 10),
    (r"\bотберите|\btake .* away\b|\bcapture us\b|\btrash compactor\b|\bbad visibility\b|\bdark place\b|\bdark room\b|\bwe can'?t .* anymore\b|\bno longer\b", 11),
    (r"\bсмена жанра|\bgenre change\b|\bгонка\b|\bхоррор\b|\bстелс\b|\bstealth\b|\bcamera\b", 18),
    (r"\bот укрытия к укрытию|\bcover-to-cover\b|\bбуря\b", 19),
    (r"\bсмена атмосферы|\bchange of atmosphere|\bchange of pace|\bтемно и страшно|\bснег\b|\bпесчаная буря|\bяркое и позитивное|\bmorning\b|\boutside\b|\bfresh air\b|\bsurface for the first time\b", 17),
    (r"\bнастроени|\bсоздание атмосферы|\bestablishing\b|\bmood\b|\boppression\b|\bdepressed people\b|\bbloody chair\b|\bweird machines\b|\bawesome\b|\bunsettling\b", 24),
    (r"\bвнезапно|\bsuddenly\b|\bambush\b|\bзасада\b|\braid in action\b|\bshelling\b|\bfloor explodes\b", 26),
    (r"\bсмена маршрута|\bchange of route|\bchange of path|\bsudden change|\bunexpected route\b|\balternative route\b|\balternative path\b|\bblocked\b|\busual .* closed\b|\bnot an option\b", 25),
    (r"\bтрени|\bdelay of resolution\b|\bpostpone the resolution\b|\bbreak the pattern\b|\bvent fall\b|\bhole in the wall\b|\bhole in the ceiling\b|\bfriction\b|\bclear the path\b|\bdestroy that obstacle\b|\bmove the box|\bmove objects\b|\bdestructib\b|\bsteam tubes\b|\btoxic sludge\b|\bdisable\b", 3),
    (r"\bкомната-ловушка|\btrap room\b|\bminefield\b|\bmines\b|\btripmine\b|\bарена\b|\byou'?ve got to be kidding me\b", 27),
    (r"\bловушки в помощь|\bhelpful trap|\bfire trap\b|\bcar trap\b|\bcart trap\b|\ba trap\b|\bsawblade|\bbarrel\b|\bexplosive room\b|\bflammable\b|\btraps\b|\benvironment as an advantage\b", 39),
    (r"\bбольшая битва|\bbig battle\b|\bbig fight\b|\bstrider fight\b", 20),
    (r"\bboss battle\b|\bboss fight\b|\bбитва с боссом\b|\bnihilant\b|\bgonarch\b|\bhelicopter boss\b", 21),
    (r"\bоборона|\bdefense\b|\bdefend\b|\bhold the line\b|\bterritory defense\b", 13),
    (r"\bturret section\b|\bтунель\b|\bsniper section\b|\bsniper intro\b|\bsniper\b|\bspecial turrets\b|\bsuppressor\b", 14),
    (r"\bпетл|\bспирал|\bхаб\b|\bloop\b|\bspiral\b|\bhub\b|\binterconnected|\bthe citadel\b|\bcitadel moment\b|\bweenie\b|\bsee where we have to go\b|\bsame place where the level\b", 7),
    (r"\bпазл|\bпаззл|\bpuzzle\b|\bзагадк", 8),
    (r"\bплатформинг|\bplatforming\b|\bfloor is lava\b|\bmoving geometry\b|\bcrawl|\bclimb|\bnavigation challenge\b|\bjump\b|\bplatform\b", 23),
    (r"\bнайди ключ|\bвентиль|\bпереключатель|\bfind the key\b|\bvalve\b|\bswitch off\b|\bturn off\b|\bturn the lights\b|\bopen the gate\b|\bopen the door\b|\bgenerator\b|\bpush the button\b|\bactivate\b|\bpower up\b|\bforce field\b|\bcombine gate\b|\bbutton\b|\bsecret entrance\b|\bgate\b", 22),
    (r"\bбэктрекинг|\bbacktrack|\breturn back\b|\breturn to\b|\bspace is used twice\b", 31),
    (r"\bпредзнаменовани|\bупоминание будущих|\bбудущих событий|\bforeshadowing\b|\bglimpse of future\b|\bfuture events\b|\bnever going to see\b|\bnever going to visit\b|\bg-?man\b|\bshows us where we are going\b|\btele?screen\b|\btv screen\b|\bgoing to play a larger role\b|\bget there much later\b", 32),
    (r"\bнапоминание|\bcallback\b|\breminder\b|\bis back\b|\breturns\b|\breturning\b|\bagain\b|\bbreencast\b|\balready\b", 33),
    (r"\bновый враг|\bновый противник|\bновый персонаж|\bновое оружие|\bnew enemy\b|\bnew weapon\b|\bnew character\b|\bnew gun\b|\bnew scanners\b|\bintro\b|\bweapon \d+\b|\bcrowbar\b|\bshotgun\b|\bcrossbow\b|\bgauss gun\b|\bfly gun\b|\brpg\b|\bhecu\b|\bblack ops\b|\bvortigaunt\b|\bheadcrab\b|\bzombie\b|\bbarnacle\b|\bbullsquid\b|\bgargantua\b|\bsnark\b|\bbug\b|\bcontroller\b|\btank\b|\bhelicopter\b|\bstrider\b|\bgunship\b|\bdropship\b|\bantlion\b|\bmanhack\b|\bstalker\b|\badvisor\b|\bturret\b|\broller mine\b|\bmetrocops?\b|\brevolver\b|\bhev suit\b|\barmor\b|\bbull\b|\bhoundeye\b|\bdog\b|\bd0g\b|\bfish\b|\bthumper", 15),
    (r"\bnew combination\b|\bdifferent combinations\b|\bvariety of other enemies\b|\bnew enemies and situations\b", 16),
    (r"\bnpc\b.*\bfight|\bnpc\b.*\bwar\b|\bnpc\b.*\bубивают\b|\bv soldiers\b|\bv antlions\b|\bantlions v\b|\bcombine v\b|\bcombine and rebels\b|\bnpc fight\b", 41),
    (r"\bколлекционировани|\bcollectib|\bшарф|\bиероглиф|\bдофамин", 37),
    (r"\bвандализм|\bresource|\bgoodies\b|\bsupplies\b|\barmory\b|\bweapon stache\b|\bstash\b", 51),
    (r"\bопциональн|\boptional\b|\bмурал|\bchance encounter\b|\bside\b|\bsecrets?\b", 29),
    (r"\bактивность на фоне|\bbackground activity\b|\bпадающая звезда|\bheadcrab pods\b|\bcars\b|\bpeople waiting\b|\bbeat(?:ing)? people\b|\bbeat(?:ing)? a man\b", 49),
    (r"\bзадача|\bквест|\btask\b|\bquest\b|\bnew goal\b|\bobjective\b|\bfire the rocket\b|\bget to\b|\bwe have to\b|\bfind dad\b|\bfind mossman\b", 47),
    (r"\bдружественн|\bfriendly npc\b|\bally npc\b|\balyx\b|\bbarney\b|\bkleiner\b|\beli\b|\bmossman\b|\bfather grigory\b|\blazslo\b|\blamarr\b|\bscientists?\b|\brebel base\b|\bfirst npc\b|\bgoddess\b", 46),
    (r"\bувеличение сложности|\bdifficulty\b|\badvanced challenge\b|\bhard\b|\btense\b|\bbutt clenching\b", 28),
    (r"\bфиллер|\bfiller\b|\bповторени|\brepeat(?:ing)? themselves\b", 35),
    (r"\bмини-игр|\bminigame|\bqte\b", 36),
    (r"\bforks?\b|\bразвилка|\bвыбор|\bchoice\b|\bwhatever order\b", 45),
    (r"\bfree ?roam\b|\bсвободное передвижени|\bwalking simulator\b", 30),
    (r"\bпесочниц|\bsandbox\b|\bsystem\b", 53),
    (r"\bтест навыков|\binversion\b|\bnow the hunter\b|\barmed and dangerous\b|\bcocky freeman\b", 48),
    (r"\bмеханика передвижени|\bmovement mechanic|\bairboat\b|\bbuggy\b|\btrain\b|\bswim|\belevator\b|\blift\b|\bride\b|\bcar\b|\bboat\b|\boff-road\b|\binto water\b|\bcart\b|\bmonorail\b|\bcrane\b", 34),
    (r"\bбитва|\bcombat\b|\bbattle\b|\bkill\b|\bshoot|\bfight\b|\battack\b|\bвзрыв|\bexplod", 6),
    (r"\bсюжет|\bдиалог|\bлор|\bstory\b|\bbanter\b|\blore\b|\bspeech\b|\btalk\b|\bexplain|\bdiscuss|\bguy\b|\blady\b|\btraitor\b|\bbreen\b|\brecap\b|\bcat\b|\bradio\b", 2),
    (r"\bидем вперед|\bдвигаемся вперед|\bвперед|\bmove forward\b|\btrail\b|\brun away\b|\bgo outside\b|\bgo up\b|\benter\b|\bthrough the tunnel\b|\binside the\b|\bto the roof\b|\bunderground\b|\bsewers\b|\bkitchen\b|\blaundry\b|\bbasement\b|\bgraveyard\b|\bplaza\b|\bchurch\b|\bmines\b|\btown\b|\bwarehouse\b|\bbunkers\b|\bbridge\b|\broof\b|\bsmall town\b|\bdestroyed building\b", 5),
]

COMPILED_RULES: List[Tuple[re.Pattern[str], int]] = [
    (re.compile(pat, re.IGNORECASE | re.UNICODE), bid) for pat, bid in KEYWORD_RULES
]


def load_valid_beat_ids() -> set[int]:
    """Load canonical beat IDs from data/kgb_beats.json."""
    beats_path = DATA_DIR / "kgb_beats.json"
    with beats_path.open("r", encoding="utf-8") as fh:
        payload = json.load(fh)
    ids = {int(b["id"]) for b in payload.get("beats", [])}
    assert ids == set(range(1, 56)), f"Expected beat IDs 1..55, got {sorted(ids)}"
    return ids


def strip_base64_and_images(text: str) -> str:
    """Remove base64 image payloads and markdown image definitions/tags."""
    text = re.sub(r"data:image/[^;]+;base64,[A-Za-z0-9+/=\s]+", "", text)
    text = re.sub(r"^\[image\d+\]:.*$", "", text, flags=re.MULTILINE)
    text = re.sub(r"!\[[^\]]*\]\[[^\]]*\]", "", text)
    text = re.sub(r"!\[[^\]]*\]\([^)]*\)", "", text)
    return text


def clean_md_text(text: str) -> str:
    """Unescape Google-Docs markdown exports and strip formatting wrappers."""
    # Replace markdown links [label](url) -> label
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)
    # Remove strikethrough segments when accompanied by replacement text
    text = re.sub(r"~~[^~]+~~\s*", "", text)
    # Unescape common backslash-escaped punctuation
    text = re.sub(r"\\([\-!.\+#\|()\[\]{}*_:])", r"\1", text)
    # Strip bold/italic markers
    text = text.replace("**", "").replace("__", "")
    text = re.sub(r"(?<!\w)\*(?!\s)([^*]+?)(?<!\s)\*(?!\w)", r"\1", text)
    # Collapse whitespace
    text = re.sub(r"[ \t]+", " ", text).strip()
    return text


def parse_timestamp(ts: str) -> int:
    """Convert M:SS or H:MM:SS string to integer seconds."""
    parts = [int(p) for p in ts.strip().split(":")]
    if len(parts) == 2:
        return parts[0] * 60 + parts[1]
    if len(parts) == 3:
        return parts[0] * 3600 + parts[1] * 60 + parts[2]
    raise ValueError(f"Invalid timestamp: {ts}")


def format_time_str(sec: int) -> str:
    """Format integer seconds as M:SS or H:MM:SS matching hl2_ep1_breakdown.json."""
    sec = max(0, int(sec))
    h = sec // 3600
    m = (sec % 3600) // 60
    s = sec % 60
    if h > 0:
        return f"{h}:{m:02d}:{s:02d}"
    return f"{m}:{s:02d}"


def map_text_to_beat_ids(
    text: str,
    valid_ids: set[int],
    doc3_old_numbers: bool = False,
) -> List[int]:
    """Map entry label/notes text to non-empty canonical beat IDs in 1..55."""
    ids: List[int] = []

    if doc3_old_numbers:
        for m in re.finditer(r"\\?#(\d{1,2})\b", text):
            raw_num = int(m.group(1))
            canon = DOC3_OLD_TO_CANON.get(raw_num, raw_num)
            if canon in valid_ids and canon not in ids:
                ids.append(canon)
    else:
        for m in re.finditer(r"(?:#|№)(\d{1,2})\b", text):
            num = int(m.group(1))
            if num in valid_ids and num not in ids:
                # Avoid matching "gate #2" / "ride #2" / "turret section #2"
                prefix = text[max(0, m.start() - 12):m.start()].lower()
                if any(w in prefix for w in ("gate", "ride", "section", "generator")):
                    continue
                ids.append(num)

    cleaned = clean_md_text(text)
    for pat, bid in COMPILED_RULES:
        if pat.search(cleaned) and bid in valid_ids and bid not in ids:
            ids.append(bid)

    if not ids:
        ids.append(24 if re.search(r"robot|scientist|barney|look|vib", cleaned, re.I) else 2)
    return ids[:5]


def finalize_entries(
    raw_entries: List[Dict[str, object]],
    id_prefix: str,
    known_duration_sec: Optional[int] = None,
) -> Tuple[List[Dict[str, object]], int]:
    """Interpolate missing timestamps, sort monotonically, assign IDs and end_sec."""
    n = len(raw_entries)
    assert n > 0, f"No entries extracted for {id_prefix}"

    # Track explicit timestamps
    ts_indices = [i for i, e in enumerate(raw_entries) if e["time_sec"] is not None]
    if not ts_indices:
        for i, e in enumerate(raw_entries):
            e["time_sec"] = i * 30
    else:
        first_idx = ts_indices[0]
        first_t = int(raw_entries[first_idx]["time_sec"])  # type: ignore[arg-type]
        for i in range(first_idx):
            raw_entries[i]["time_sec"] = max(0, first_t - (first_idx - i) * 30)

        for pos in range(len(ts_indices) - 1):
            a = ts_indices[pos]
            b = ts_indices[pos + 1]
            ta = int(raw_entries[a]["time_sec"])  # type: ignore[arg-type]
            tb = int(raw_entries[b]["time_sec"])  # type: ignore[arg-type]
            span = b - a
            if span > 1:
                for step in range(1, span):
                    if tb >= ta:
                        interp = round(ta + (tb - ta) * (step / span))
                    else:
                        interp = ta + step * 30
                    raw_entries[a + step]["time_sec"] = int(interp)

        last_idx = ts_indices[-1]
        last_t = int(raw_entries[last_idx]["time_sec"])  # type: ignore[arg-type]
        for i in range(last_idx + 1, n):
            raw_entries[i]["time_sec"] = last_t + (i - last_idx) * 30

    # Preserve original relative order when timestamps tie
    indexed = list(enumerate(raw_entries))
    indexed.sort(key=lambda pair: (int(pair[1]["time_sec"]), pair[0]))  # type: ignore[arg-type]

    final: List[Dict[str, object]] = []
    for idx, (_, e) in enumerate(indexed):
        t_sec = int(e["time_sec"])  # type: ignore[arg-type]
        if idx + 1 < n:
            next_t = int(indexed[idx + 1][1]["time_sec"])  # type: ignore[arg-type]
            end_sec = next_t if next_t > t_sec else t_sec + 30
        else:
            if known_duration_sec is not None and known_duration_sec > t_sec:
                end_sec = min(t_sec + 60, known_duration_sec)
            else:
                end_sec = t_sec + 30

        final.append(
            {
                "id": f"{id_prefix}_{idx + 1:03d}",
                "time_sec": t_sec,
                "time_str": format_time_str(t_sec),
                "end_sec": end_sec,
                "beat_ids": e["beat_ids"],
                "label": str(e["label"]).strip(),
                "notes": str(e["notes"]).strip(),
                "chapter": str(e["chapter"]).strip(),
            }
        )

    max_end = max(int(item["end_sec"]) for item in final)  # type: ignore[arg-type]
    if known_duration_sec is not None and known_duration_sec >= max_end:
        duration_sec = known_duration_sec
    else:
        duration_sec = max_end
    return final, duration_sec


def split_label_and_notes(text: str) -> Tuple[str, str]:
    """Split a concise beat label from trailing notes when delimited by '. ' or ' — '."""
    cleaned = clean_md_text(text)
    if " — " in cleaned:
        left, right = cleaned.split(" — ", 1)
        return left.strip(), right.strip()
    if ". " in cleaned and len(cleaned) > 65:
        left, right = cleaned.split(". ", 1)
        if 3 <= len(left) <= 70:
            return left.strip(), right.strip()
    return cleaned, ""


def parse_journey(valid_ids: set[int]) -> Dict[str, object]:
    """Parse doc1_journey.md -> data/journey_breakdown.json."""
    text = strip_base64_and_images((SCRATCH_SRC / "doc1_journey.md").read_text("utf-8"))
    lines = text.splitlines()
    raw: List[Dict[str, object]] = []
    chapter = ""
    current_entry: Optional[Dict[str, object]] = None
    in_levels = False

    ts_item_re = re.compile(r"^\d+\.\s+(?:(\d{1,2}:\d{2}(?::\d{2})?)\s*\\?-\s*)?(.*)$")
    chapter_re = re.compile(r"^##\s+\*\*([^*]+)\*\*\s*$")

    for line in lines:
        stripped = line.strip()
        ch_m = chapter_re.match(stripped)
        if ch_m:
            in_levels = True
            chapter = clean_md_text(ch_m.group(1))
            current_entry = None
            continue
        if not in_levels:
            continue
        if stripped.startswith("Таким образом оказалось"):
            current_entry = None
            break
        if not stripped:
            continue

        item_m = ts_item_re.match(stripped)
        if item_m and not line.startswith("    "):
            ts_str = item_m.group(1)
            body_raw = item_m.group(2)
            t_sec = parse_timestamp(ts_str) if ts_str else None
            label, notes = split_label_and_notes(body_raw)
            current_entry = {
                "time_sec": t_sec,
                "beat_ids": map_text_to_beat_ids(body_raw, valid_ids),
                "label": label,
                "notes": notes,
                "chapter": chapter,
            }
            raw.append(current_entry)
        elif current_entry is not None:
            extra = clean_md_text(stripped)
            if extra:
                prev = str(current_entry["notes"])
                current_entry["notes"] = f"{prev} | {extra}" if prev else extra

    entries, duration_sec = finalize_entries(raw, "jrn")
    return {
        "video_id": "journey",
        "title": "Journey — KGB Breakdown (ЛВЛ-01 to ЛВЛ-08)",
        "author": "Danny Detour",
        "url": "",
        "local_filename": "",
        "duration_sec": duration_sec,
        "entries": entries,
    }


def parse_hl1(valid_ids: set[int]) -> Dict[str, object]:
    """Parse doc3_art_to_formula_hl.md -> data/hl1_breakdown.json."""
    text = strip_base64_and_images(
        (SCRATCH_SRC / "doc3_art_to_formula_hl.md").read_text("utf-8")
    )
    lines = text.splitlines()
    raw: List[Dict[str, object]] = []
    chapter = ""
    in_chapters = False

    chapter_re = re.compile(r"^##\s+\*\*([^*]+)\*\*\s*$")
    item_re = re.compile(r"^\d+\.\s+(?:(\d{1,2}:\d{2}(?::\d{2})?)\s*\\?-\s*)?(.*)$")

    for line in lines:
        stripped = line.strip()
        ch_m = chapter_re.match(stripped)
        if ch_m:
            in_chapters = True
            chapter = clean_md_text(ch_m.group(1))
            continue
        if not in_chapters or not stripped:
            continue
        if stripped.startswith("on average,"):
            break

        item_m = item_re.match(stripped)
        if item_m:
            ts_str = item_m.group(1)
            body_raw = item_m.group(2)
            t_sec = parse_timestamp(ts_str) if ts_str else None
            # Remove leading old #NN tokens from display label while keeping them for mapping
            label_src = re.sub(r"\\?#\d{1,2}\s*", "", body_raw)
            label, notes = split_label_and_notes(label_src)
            if not label:
                label = clean_md_text(body_raw)
            beat_ids = map_text_to_beat_ids(body_raw, valid_ids, doc3_old_numbers=True)
            raw.append(
                {
                    "time_sec": t_sec,
                    "beat_ids": beat_ids,
                    "label": label,
                    "notes": notes,
                    "chapter": chapter,
                }
            )
        elif chapter == "Nihilant" and "Boss Battle" in stripped:
            beat_ids = map_text_to_beat_ids(stripped, valid_ids, doc3_old_numbers=True)
            raw.append(
                {
                    "time_sec": None,
                    "beat_ids": beat_ids,
                    "label": "Boss Battle (Nihilanth)",
                    "notes": "",
                    "chapter": "Nihilanth",
                }
            )

    entries, duration_sec = finalize_entries(raw, "hl1", known_duration_sec=11014)
    return {
        "video_id": "hl1",
        "title": "HALF-LIFE: Full Game Walkthrough",
        "author": "Bolloxed",
        "url": "https://www.youtube.com/watch?v=JoV9o6b91Sc",
        "local_filename": "hl1_full.mp4",
        "duration_sec": duration_sec,
        "entries": entries,
    }


HL2_CHAPTER_MAP: Dict[str, str] = {
    "POINT INSERTION": "Chapter 1: Point Insertion",
    "A RED LETTER DAY": "Chapter 2: A Red Letter Day",
    "ROUTE CANAL": "Chapter 3: Route Canal",
    "WATER HAZARD": "Chapter 4: Water Hazard",
    "BLACK MESA EAST": "Chapter 5: Black Mesa East",
    "WE DON’T GO TO RAVENHOLM": "Chapter 6: We Don't Go to Ravenholm",
    "WE DON'T GO TO RAVENHOLM": "Chapter 6: We Don't Go to Ravenholm",
    "HIGHWAY 17": "Chapter 7: Highway 17",
    "SANDTRAPS": "Chapter 8: Sandtraps",
    "NOVA PROSPEKT": "Chapter 9: Nova Prospekt",
    "ENTANGLEMENT": "Chapter 9A: Entanglement",
    "ANTICITIZEN ONE": "Chapter 10: Anticitizen One",
    "FOLLOW FREEMAN": "Chapter 11: Follow Freeman",
    "OUR BENEFACTORS": "Chapter 12: Our Benefactors",
    "DARK ENERGY": "Chapter 13: Dark Energy",
}


def parse_hl2(doc2_lines: List[str], valid_ids: set[int]) -> Dict[str, object]:
    """Parse HL2 Timings section from doc2_hl2_bm.md -> data/hl2_breakdown.json."""
    start_idx = next(i for i, ln in enumerate(doc2_lines) if ln.strip() == "HL2 Timings")
    raw: List[Dict[str, object]] = []
    chapter = ""
    item_re = re.compile(r"^\d+\.\s+(\d{1,2}:\d{2}(?::\d{2})?)\s*\\?-\s*(.*)$")

    for line in doc2_lines[start_idx + 1:]:
        stripped = line.strip()
        if stripped == "HL2:EP1":
            break
        if not stripped:
            continue
        if stripped in HL2_CHAPTER_MAP:
            chapter = HL2_CHAPTER_MAP[stripped]
            continue
        m = item_re.match(stripped)
        if m and chapter:
            t_sec = parse_timestamp(m.group(1))
            body_raw = m.group(2)
            label, notes = split_label_and_notes(body_raw)
            raw.append(
                {
                    "time_sec": t_sec,
                    "beat_ids": map_text_to_beat_ids(body_raw, valid_ids),
                    "label": label,
                    "notes": notes,
                    "chapter": chapter,
                }
            )

    entries, duration_sec = finalize_entries(raw, "hl2")
    return {
        "video_id": "hl2",
        "title": "Half-Life 2 — Full Game Breakdown",
        "author": "Danny Detour",
        "url": "https://www.youtube.com/watch?v=V3orI5aAn_g",
        "local_filename": "hl2_full.mp4",
        "duration_sec": duration_sec,
        "entries": entries,
    }


def parse_lost_coast(doc2_lines: List[str], valid_ids: set[int]) -> Dict[str, object]:
    """Parse Lost Coast section from doc2_hl2_bm.md -> data/hl2_lost_coast_breakdown.json."""
    start_idx = next(i for i, ln in enumerate(doc2_lines) if ln.strip() == "Lost Coast")
    raw: List[Dict[str, object]] = []
    line_re = re.compile(r"^(\d{1,2}:\d{2}(?::\d{2})?)\s*\\?-\s*(.*)$")

    for line in doc2_lines[start_idx + 1:]:
        stripped = line.strip()
        if stripped.startswith("Episode 2"):
            break
        m = line_re.match(stripped)
        if m:
            t_sec = parse_timestamp(m.group(1))
            body_raw = m.group(2)
            label, notes = split_label_and_notes(body_raw)
            raw.append(
                {
                    "time_sec": t_sec,
                    "beat_ids": map_text_to_beat_ids(body_raw, valid_ids),
                    "label": label,
                    "notes": notes,
                    "chapter": "Lost Coast",
                }
            )

    entries, duration_sec = finalize_entries(raw, "hl2_lc")
    return {
        "video_id": "hl2_lost_coast",
        "title": "Half-Life 2: Lost Coast",
        "author": "Danny Detour",
        "url": "https://www.youtube.com/watch?v=PAZqHKYOhSM",
        "local_filename": "hl2_lost_coast.mp4",
        "duration_sec": duration_sec,
        "entries": entries,
    }


def parse_downfall(doc2_lines: List[str], valid_ids: set[int]) -> Dict[str, object]:
    """Parse Downfall section from doc2_hl2_bm.md -> data/hl2_downfall_breakdown.json."""
    start_idx = next(i for i, ln in enumerate(doc2_lines) if ln.strip() == "Downfall")
    raw: List[Dict[str, object]] = []
    chapter = "Village & Surface"
    top_bullet_re = re.compile(r"^\*\s+(?:(\d{1,2}:\d{2}(?::\d{2})?)\s*\\?-\s*)?(.*)$")
    sub_bullet_re = re.compile(r"^\s+\*\s+(.*)$")
    current_entry: Optional[Dict[str, object]] = None

    for line in doc2_lines[start_idx + 1:]:
        if line.strip().startswith("[Level With Me:"):
            break
        if not line.strip():
            continue

        sub_m = sub_bullet_re.match(line)
        if sub_m and current_entry is not None:
            extra = clean_md_text(sub_m.group(1))
            if extra:
                prev = str(current_entry["notes"])
                current_entry["notes"] = f"{prev} | {extra}" if prev else extra
            continue

        top_m = top_bullet_re.match(line.strip())
        if top_m:
            ts_str = top_m.group(1)
            body_raw = top_m.group(2)
            cleaned_body = clean_md_text(body_raw)
            # Fold pure intro/retrospective commentary into adjacent entry notes
            if cleaned_body.startswith("The best map I can think of"):
                continue
            if cleaned_body.startswith("I just rewatched the video again") and current_entry:
                prev = str(current_entry["notes"])
                current_entry["notes"] = f"{prev} | {cleaned_body}" if prev else cleaned_body
                continue
            if "enter the mines" in cleaned_body.lower():
                chapter = "Mines & Outpost"
            t_sec = parse_timestamp(ts_str) if ts_str else None
            label, notes = split_label_and_notes(body_raw)
            current_entry = {
                "time_sec": t_sec,
                "beat_ids": map_text_to_beat_ids(body_raw, valid_ids),
                "label": label,
                "notes": notes,
                "chapter": chapter,
            }
            raw.append(current_entry)

    entries, duration_sec = finalize_entries(raw, "hl2_df", known_duration_sec=1207)
    return {
        "video_id": "hl2_downfall",
        "title": "Half-Life 2: DOWNFALL - Full Walkthrough 【NO Commentary】",
        "author": "Bolloxed",
        "url": "https://www.youtube.com/watch?v=DL8DxVjGpfA",
        "local_filename": "hl2_downfall.mp4",
        "duration_sec": duration_sec,
        "entries": entries,
    }


BM_CHAPTER_MAP: Dict[str, str] = {
    "BLACK MESA INBOUND": "Chapter 1: Black Mesa Inbound",
    "ANOMALOUS MATERIALS": "Chapter 2: Anomalous Materials",
    "UNFORESEEN CONSEQUENCES": "Chapter 3: Unforeseen Consequences",
    "OFFICE COMPLEX": "Chapter 4: Office Complex",
    "WE’VE GOT HOSTILES": "Chapter 5: We've Got Hostiles",
    "WE'VE GOT HOSTILES": "Chapter 5: We've Got Hostiles",
    "BLAST PIT": "Chapter 6: Blast Pit",
    "POWER UP": "Chapter 7: Power Up",
    "ON A RAIL": "Chapter 8: On a Rail",
    "APPREHENSION": "Chapter 9: Apprehension",
    "RESIDUE PROCESS": "Chapter 10: Residue Processing",
    "QUESTIONABLE ETHICS": "Chapter 11: Questionable Ethics",
    "SURFACE TENSION": "Chapter 12: Surface Tension",
    "FORGET ABOUT FREEMAN": "Chapter 13: Forget About Freeman",
    "LAMBDA CORE": "Chapter 14: Lambda Core",
}


def parse_black_mesa(doc2_lines: List[str], valid_ids: set[int]) -> Dict[str, object]:
    """Parse BLACK MESA section from doc2_hl2_bm.md -> data/black_mesa_breakdown.json."""
    start_idx = next(i for i, ln in enumerate(doc2_lines) if ln.strip() == "BLACK MESA")
    raw: List[Dict[str, object]] = []
    chapter = ""
    in_enemies = False
    pending_ts: Optional[int] = None

    bullet_re = re.compile(
        r"^\*\s+(?:~~\d{1,2}:\d{2}(?::\d{2})?~~\s+)?(?:(\d{1,2}:\d{2}(?::\d{2})?)(?:-\d{1,2}:\d{2}(?::\d{2})?)?\s+)?(.*)$"
    )
    inline_ts_re = re.compile(r"^(\d{1,2}:\d{2}(?::\d{2})?)\s+(.*)$")
    bare_ts_re = re.compile(r"^(\d{1,2}:\d{2}(?::\d{2})?)$")

    for line in doc2_lines[start_idx + 1:]:
        stripped = line.strip()
        if stripped.startswith("Once again, another great example"):
            break
        if not stripped:
            continue
        if stripped in BM_CHAPTER_MAP:
            chapter = BM_CHAPTER_MAP[stripped]
            in_enemies = False
            pending_ts = None
            continue
        if not chapter:
            continue
        if stripped == "TIME WHEN ENEMIES APPEAR":
            in_enemies = True
            pending_ts = None
            continue
        if stripped == "Valves":
            in_enemies = False
            continue

        bare_m = bare_ts_re.match(stripped)
        if bare_m:
            pending_ts = parse_timestamp(bare_m.group(1))
            continue

        bullet_m = bullet_re.match(stripped)
        if bullet_m:
            ts_str = bullet_m.group(1)
            body_raw = bullet_m.group(2)
            t_sec = parse_timestamp(ts_str) if ts_str else None
            label, notes = split_label_and_notes(body_raw)
            if in_enemies:
                label = f"New enemy: {label}"
                beat_ids = [15]
                entry_chapter = "Enemy Debuts"
            else:
                beat_ids = map_text_to_beat_ids(body_raw, valid_ids)
                if chapter == "Chapter 1: Black Mesa Inbound" and 32 not in beat_ids:
                    beat_ids.append(32)
                entry_chapter = chapter
            raw.append(
                {
                    "time_sec": t_sec,
                    "beat_ids": beat_ids,
                    "label": label,
                    "notes": notes,
                    "chapter": entry_chapter,
                }
            )
            pending_ts = None
            continue

        inline_m = inline_ts_re.match(stripped)
        if inline_m:
            t_sec = parse_timestamp(inline_m.group(1))
            body_raw = inline_m.group(2)
            label, notes = split_label_and_notes(body_raw)
            raw.append(
                {
                    "time_sec": t_sec,
                    "beat_ids": map_text_to_beat_ids(body_raw, valid_ids),
                    "label": label,
                    "notes": notes,
                    "chapter": chapter,
                }
            )
            pending_ts = None
            continue

        if pending_ts is not None:
            label, notes = split_label_and_notes(stripped)
            raw.append(
                {
                    "time_sec": pending_ts,
                    "beat_ids": map_text_to_beat_ids(stripped, valid_ids),
                    "label": label,
                    "notes": notes,
                    "chapter": chapter,
                }
            )
            pending_ts = None

    entries, duration_sec = finalize_entries(raw, "bm", known_duration_sec=15230)
    return {
        "video_id": "black_mesa",
        "title": "BLACK MESA - Full Walkthrough",
        "author": "Bolloxed",
        "url": "https://www.youtube.com/watch?v=brFEN4x9Xao",
        "local_filename": "black_mesa_full.mp4",
        "duration_sec": duration_sec,
        "entries": entries,
    }


def validate_breakdown(data: Dict[str, object], valid_ids: set[int]) -> None:
    """Validate required schema fields, non-empty entries, beat_ids, and sorting."""
    required_top = {
        "video_id",
        "title",
        "author",
        "url",
        "local_filename",
        "duration_sec",
        "entries",
    }
    missing = required_top - set(data.keys())
    assert not missing, f"{data.get('video_id')} missing top keys: {missing}"

    entries = data["entries"]
    assert isinstance(entries, list) and len(entries) > 0, (
        f"{data['video_id']} has empty entries!"
    )

    prev_t = -1
    req_entry = {
        "id",
        "time_sec",
        "time_str",
        "end_sec",
        "beat_ids",
        "label",
        "notes",
        "chapter",
    }
    for e in entries:
        assert req_entry <= set(e.keys()), f"Entry missing keys: {req_entry - set(e.keys())}"
        t_sec = int(e["time_sec"])
        end_sec = int(e["end_sec"])
        assert t_sec >= prev_t, f"{data['video_id']} unsorted: {t_sec} < {prev_t}"
        assert end_sec > t_sec, f"{data['video_id']} bad end_sec: {end_sec} <= {t_sec}"
        bids = e["beat_ids"]
        assert isinstance(bids, list) and len(bids) > 0, (
            f"{data['video_id']} entry {e['id']} has empty beat_ids"
        )
        for bid in bids:
            assert isinstance(bid, int) and bid in valid_ids, (
                f"{data['video_id']} entry {e['id']} has invalid beat_id: {bid}"
            )
        prev_t = t_sec


def main() -> None:
    """Generate and validate all 6 breakdown JSON files."""
    valid_ids = load_valid_beat_ids()
    doc2_clean = strip_base64_and_images((SCRATCH_SRC / "doc2_hl2_bm.md").read_text("utf-8"))
    doc2_lines = doc2_clean.splitlines()

    outputs: List[Tuple[str, Dict[str, object]]] = [
        ("journey_breakdown.json", parse_journey(valid_ids)),
        ("hl1_breakdown.json", parse_hl1(valid_ids)),
        ("hl2_breakdown.json", parse_hl2(doc2_lines, valid_ids)),
        ("hl2_lost_coast_breakdown.json", parse_lost_coast(doc2_lines, valid_ids)),
        ("hl2_downfall_breakdown.json", parse_downfall(doc2_lines, valid_ids)),
        ("black_mesa_breakdown.json", parse_black_mesa(doc2_lines, valid_ids)),
    ]

    for filename, payload in outputs:
        validate_breakdown(payload, valid_ids)
        out_path = DATA_DIR / filename
        with out_path.open("w", encoding="utf-8") as fh:
            json.dump(payload, fh, ensure_ascii=False, indent=2)
            fh.write("\n")

        entries = payload["entries"]
        assert isinstance(entries, list)
        print(
            f"[OK] {filename}: {len(entries)} entries, "
            f"duration={format_time_str(int(payload['duration_sec']))} "
            f"({payload['duration_sec']}s)"
        )
        print(f"     first: {entries[0]}")
        print(f"     last:  {entries[-1]}")


if __name__ == "__main__":
    main()
