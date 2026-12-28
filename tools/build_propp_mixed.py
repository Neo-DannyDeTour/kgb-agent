#!/usr/bin/env python3
"""Build data/propp_tales_mixed.json by monotonically aligning Propp beats to full tales.

Reads:
  - data/propp_data.json (worked_examples + functions/subtypes/phases)
  - data/propp_tales_full.json (53 EN+RU public-domain Afanasyev tales)

Writes:
  - data/propp_tales_mixed.json

Invariant asserted for all 53 EN and 53 RU tales:
  Every verbatim paragraph from propp_tales_full.json appears in exact original
  order across the output blocks with ZERO dropped, duplicated, or modified text.
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parent.parent
PROPP_DATA_PATH = ROOT / "data" / "propp_data.json"
FULL_TALES_PATH = ROOT / "data" / "propp_tales_full.json"
OUT_PATH = ROOT / "data" / "propp_tales_mixed.json"

SUP_TO_ASCII = str.maketrans("⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻", "0123456789+-")
ROMAN_MAP = {
    "i": "1",
    "ii": "2",
    "iii": "3",
    "iv": "4",
    "v": "5",
    "vi": "6",
    "vii": "7",
    "viii": "8",
    "ix": "9",
    "x": "10",
    "xi": "11",
    "xii": "12",
    "xiii": "13",
    "xiv": "14",
    "xv": "15",
    "xvi": "16",
    "xvii": "17",
    "xviii": "18",
    "xix": "19",
    "xx": "20",
}

# Common stop words for lightweight lexical overlap scoring (EN + RU).
STOP_WORDS = {
    "the", "and", "that", "with", "from", "this", "they", "them", "their", "there",
    "then", "when", "what", "were", "have", "been", "into", "over", "back", "will",
    "would", "said", "very", "once", "upon", "time", "only", "some", "more", "out",
    "for", "was", "his", "her", "him", "she", "had", "not", "but", "all", "are",
    "you", "your", "one", "two", "three", "who", "did", "down", "came", "went",
    "что", "как", "это", "его", "она", "они", "так", "вот", "уже", "или", "для",
    "при", "под", "над", "без", "про", "был", "была", "были", "было", "стала",
    "стал", "стали", "говорит", "сказал", "сказала", "пошел", "пошла", "пошёл",
    "пошла", "только", "очень", "все", "всё", "свой", "свою", "своей", "своих",
}

WORD_RE = re.compile(r"[A-Za-zА-Яа-яЁё0-9]+")

# Hand-verified exact paragraph ranges for flagship Appendix III tale #93 EN (27 paras).
# Tuple: (start_idx, end_idx_exclusive, token, phase, header_en)
WITCH_93_EN_BLOCKS: list[tuple[int, int, str, str, str]] = [
    (
        0,
        1,
        "α",
        "Setup",
        "(α) Initial Situation",
    ),
    (
        1,
        2,
        "A^xvii",
        "Complication",
        "(A^xvii) Villainy or Lack (A / a): Threat of cannibalism by a relative",
    ),
    (
        2,
        3,
        "B³ ↑",
        "Complication",
        "(B³) Mediation / Connective Incident: Release / departure allowed + (↑) Departure",
    ),
    (
        3,
        9,
        "d⁷ E_neg⁷ F_neg",
        "Donor Sequence",
        "(d⁷) First Function of the Donor: Helpless donors + (E_neg⁷ / F_neg) No gift yet",
    ),
    (
        9,
        16,
        "a⁶ B³ F¹ ↑",
        "Donor Sequence",
        "(a⁶) Lack: Homesickness + (B³) Release + (F¹) Magical gifts + (↑) Departure",
    ),
    (
        16,
        19,
        "d⁷ E_pos⁷ F_pos¹",
        "Donor Sequence",
        "(d⁷) First Function of the Donor: Helpless donors + (E_pos⁷) Service + (F_pos¹) Reward",
    ),
    (
        19,
        21,
        "A^xvii",
        "Complication",
        "(A^xvii) Villainy or Lack (A / a): Renewed threat of cannibalism by witch-sister",
    ),
    (
        21,
        25,
        "↑ Pr¹ Rs²",
        "Return & Pursuit",
        "(↑) Flight + (Pr¹) Pursuit / Chase + (Rs²) Rescue by throwing obstacles",
    ),
    (
        25,
        27,
        "H⁴ I⁴ w*",
        "Climax Move I",
        "(H⁴) Struggle: Weighing + (I⁴) Victory: Loses at weighing + (w*) Rudimentary Marriage",
    ),
]

# Hand-verified exact paragraph ranges for flagship Appendix III tale #93 RU (7 paras).
WITCH_93_RU_BLOCKS: list[tuple[int, int, str, str, str]] = [
    (
        0,
        1,
        "α A^xvii B³ ↑",
        "Complication",
        "(α) Исходная ситуация + (A^xvii) Угроза людоедства + (B³ ↑) Отпуск и отправка",
    ),
    (
        1,
        2,
        "d⁷ E_neg⁷ F_neg",
        "Donor Sequence",
        "(d⁷) Просьба беспомощных дарителей + (E_neg⁷ / F_neg) Помощь не оказана",
    ),
    (
        2,
        3,
        "a⁶ B³ F¹ ↑",
        "Donor Sequence",
        "(a⁶) Недостача (тоска по дому) + (B³) Отпуск + (F¹) Волшебные дары + (↑) Отправка",
    ),
    (
        3,
        4,
        "d⁷ E_pos⁷ F_pos¹",
        "Donor Sequence",
        "(d⁷) Помощь беспомощным дарителям + (E_pos⁷) Услуга + (F_pos¹) Благодарность",
    ),
    (
        4,
        5,
        "A^xvii",
        "Complication",
        "(A^xvii) Повторная угроза людоедства (сестра-ведьма)",
    ),
    (
        5,
        6,
        "↑ Pr¹ Rs²",
        "Return & Pursuit",
        "(↑) Бегство + (Pr¹) Погоня + (Rs²) Спасение с бросанием преград",
    ),
    (
        6,
        7,
        "H⁴ I⁴ w*",
        "Climax Move I",
        "(H⁴) Борьба: Взвешивание + (I⁴) Победа + (w*) Рудиментарный брак",
    ),
]


def split_paragraphs(raw: str) -> list[str]:
    """Split full tale text into verbatim non-empty paragraphs."""
    return [p.strip() for p in re.split(r"\n\s*\n", raw.strip()) if p.strip()]


def tokenize_text(text: str) -> set[str]:
    """Extract lowercase content tokens (len >= 3, excluding stop words)."""
    tokens: set[str] = set()
    for m in WORD_RE.finditer(text.lower()):
        w = m.group(0)
        if len(w) >= 3 and w not in STOP_WORDS:
            tokens.add(w)
            # Lightweight prefix stem (4 chars) for Russian inflection matching.
            if len(w) >= 5:
                tokens.add(w[:4])
    return tokens


def normalize_subkey(raw: str) -> str:
    """Normalize a subtype key like 'A^xvii', 'A¹⁷', 'a⁶', 'E_neg⁷' to ASCII key."""
    s = raw.strip().translate(SUP_TO_ASCII)
    s = s.replace("_neg", "").replace("_pos", "")
    if "^" in s:
        base, sup = s.split("^", 1)
        sup_low = sup.lower()
        sup_num = ROMAN_MAP.get(sup_low, sup_low)
        return f"{base}{sup_num}"
    return s


def build_decoder(propp_data: dict[str, Any]) -> tuple[dict[str, dict[str, Any]], dict[str, tuple[str, str]]]:
    """Build symbol metadata lookup and subtype description lookups from propp_data.json."""
    funcs: dict[str, dict[str, Any]] = {}
    subtypes: dict[str, tuple[str, str]] = {}

    for fn in propp_data.get("functions", []):
        sym = str(fn.get("symbol", "")).strip()
        if not sym:
            continue
        funcs[sym] = fn
        # Common case aliases
        if sym == "A":
            funcs["a"] = fn
        elif sym == "D":
            funcs["d"] = fn
        elif sym == "W":
            funcs["w"] = fn
        elif sym == "E":
            funcs["e"] = fn
        elif sym == "F":
            funcs["f"] = fn
        elif sym == "H":
            funcs["h"] = fn
        elif sym == "I":
            funcs["i"] = fn

        en_list = fn.get("subtypes", []) or []
        ru_list = fn.get("subtypes_ru", []) or []
        for idx, st_en in enumerate(en_list):
            st_ru = ru_list[idx] if idx < len(ru_list) else ""
            if ":" in st_en:
                code_en, desc_en = st_en.split(":", 1)
                desc_en = desc_en.strip()
            else:
                code_en, desc_en = st_en, ""
            if ":" in st_ru:
                _, desc_ru = st_ru.split(":", 1)
                desc_ru = desc_ru.strip()
            else:
                desc_ru = st_ru.strip()
            norm = normalize_subkey(code_en)
            if norm:
                subtypes[norm] = (desc_en, desc_ru)
                subtypes[norm.lower()] = (desc_en, desc_ru)

    return funcs, subtypes


def base_symbol_of(token: str) -> str:
    """Extract base Propp symbol from a formula token."""
    t = token.strip().replace("_neg", "").replace("_pos", "")
    # Strip leading parentheses/brackets/punctuation
    t = t.lstrip("([{-")
    if not t:
        return ""
    for two in ("Pr", "Rs", "Ex", "Neg", "neg", "pos"):
        if t.startswith(two) and two in ("Pr", "Rs", "Ex"):
            return two
    return t[0]


def decode_atomic_token(
    tok: str,
    funcs: dict[str, dict[str, Any]],
    subtypes: dict[str, tuple[str, str]],
) -> tuple[str, str, str]:
    """Return (phase, header_en, header_ru) for a single Propp token."""
    clean = tok.strip().strip("()")
    if not clean:
        return ("Setup", "", "")

    base = base_symbol_of(clean)
    fn = funcs.get(base) or funcs.get(base.upper()) or funcs.get(base.lower())
    phase = str(fn.get("phase", "Setup")) if fn else "Setup"
    name_en = str(fn.get("name", "")).strip() if fn else ""
    name_ru = str(fn.get("name_ru", name_en)).strip() if fn else ""

    norm = normalize_subkey(clean)
    sub_en, sub_ru = subtypes.get(norm, subtypes.get(norm.lower(), ("", "")))

    # Avoid misleading positive subtype text on negated tokens (e.g., E_neg¹).
    if "_neg" in clean:
        if base in ("E", "e"):
            sub_en, sub_ru = "Negative reaction (fails test)", "Отрицательная реакция (провал испытания)"
        elif base in ("F", "f"):
            sub_en, sub_ru = "No magical agent received", "Волшебное средство не получено"
        else:
            sub_en, sub_ru = "", ""
    elif "W_*^*" in clean or clean in ("w*", "W*"):
        sub_en, sub_ru = "Wedding and accession to throne", "Свадьба и воцарение"

    # Avoid duplicating identical description (e.g. "↑: Physical crossing")
    if clean == "α":
        header_en = "(α) Initial Situation"
        header_ru = "(α) Исходная ситуация"
    elif name_en:
        if sub_en and sub_en.lower() != name_en.lower():
            header_en = f"({clean}) {name_en}: {sub_en}"
        else:
            header_en = f"({clean}) {name_en}"
        if sub_ru and sub_ru.lower() != name_ru.lower():
            header_ru = f"({clean}) {name_ru}: {sub_ru}"
        else:
            header_ru = f"({clean}) {name_ru}"
    else:
        header_en = f"({clean})"
        header_ru = f"({clean})"

    return (phase, header_en, header_ru)


def decode_segment_header(
    seg: dict[str, Any],
    funcs: dict[str, dict[str, Any]],
    subtypes: dict[str, tuple[str, str]],
    lang: str,
) -> tuple[str, str, str]:
    """Return (token, phase, header) for a worked_example segment."""
    raw_tok = str(seg.get("formula_token", "")).strip()
    atomic = [t for t in raw_tok.split() if t and t not in ("+", "→", "—", "–", "-", "/")]
    if not atomic:
        fn_name = str(seg.get("function_name_ru" if lang == "ru" else "function_name", "")).strip()
        return (raw_tok or "α", "Setup", f"({raw_tok}) {fn_name}".strip())

    # Primary phase from first meaningful token (prefer non-Setup if segment has multiple tokens)
    decoded = [decode_atomic_token(t, funcs, subtypes) for t in atomic]
    phase = decoded[0][0]
    if phase == "Setup" and len(decoded) > 1:
        phase = decoded[1][0]

    # Single token -> full crisp header. Multiple tokens -> compact crisp join.
    if len(atomic) == 1:
        header = decoded[0][2 if lang == "ru" else 1]
    else:
        parts = []
        for t, (_, h_en, h_ru) in zip(atomic, decoded):
            h = h_ru if lang == "ru" else h_en
            # Trim long repeated function names inside multi-token headers
            parts.append(h)
        if len(parts) <= 2:
            header = " + ".join(parts)
        else:
            # Use first decoded + compact remaining segment label
            seg_label = str(
                seg.get("function_name_ru" if lang == "ru" else "function_name", "")
            ).strip()
            if seg_label:
                header = f"({raw_tok}) {seg_label}"
            else:
                header = " + ".join(parts[:2])
    return (raw_tok, phase, header)


def align_monotonic_dp(
    paras: list[str],
    segs: list[dict[str, Any]],
    lang: str,
) -> list[tuple[int, int]]:
    """Monotonically partition paras[0..P) across segs[0..S) via DP.

    If P >= S, each segment receives at least 1 contiguous paragraph range [start, end).
    Score combines lexical overlap between segment summary/explanation and paragraphs,
    plus a gentle positional prior so boundaries stay natural.
    """
    p_count = len(paras)
    s_count = len(segs)
    if p_count == 0 or s_count == 0:
        return []
    if p_count <= s_count:
        # Fewer paragraphs than segments: one paragraph per group of segments handled by caller
        return [(i, i + 1) for i in range(p_count)]

    p_toks = [tokenize_text(p) for p in paras]
    seg_toks: list[set[str]] = []
    for seg in segs:
        if lang == "ru":
            txt = f"{seg.get('story_text_ru', seg.get('story_text', ''))} {seg.get('explanation_ru', seg.get('explanation', ''))}"
        else:
            txt = f"{seg.get('story_text', '')} {seg.get('explanation', '')}"
        seg_toks.append(tokenize_text(txt))

    # Prefix cumulative overlap score for O(1) range scoring
    prefix: list[list[float]] = []
    for s_idx in range(s_count):
        st = seg_toks[s_idx]
        arr = [0.0] * (p_count + 1)
        for p_idx in range(p_count):
            overlap = len(st & p_toks[p_idx])
            # Mild positional prior centered on proportional position
            expected = ((s_idx + 0.5) / s_count) * p_count
            dist = abs((p_idx + 0.5) - expected) / max(1.0, p_count)
            pos_score = -1.6 * (dist ** 2)
            arr[p_idx + 1] = arr[p_idx] + float(overlap) * 0.45 + pos_score
        prefix.append(arr)

    neg_inf = -1e18
    dp = [[neg_inf] * (p_count + 1) for _ in range(s_count + 1)]
    parent = [[-1] * (p_count + 1) for _ in range(s_count + 1)]
    dp[0][0] = 0.0

    for s in range(1, s_count + 1):
        p_min = s
        p_max = p_count - (s_count - s)
        pref = prefix[s - 1]
        for end in range(p_min, p_max + 1):
            start_min = s - 1
            start_max = end - 1
            best_val = neg_inf
            best_start = -1
            for start in range(start_min, start_max + 1):
                if dp[s - 1][start] <= neg_inf / 2:
                    continue
                val = dp[s - 1][start] + (pref[end] - pref[start])
                if val > best_val:
                    best_val = val
                    best_start = start
            dp[s][end] = best_val
            parent[s][end] = best_start

    ranges: list[tuple[int, int]] = []
    cur = p_count
    for s in range(s_count, 0, -1):
        prev = parent[s][cur]
        ranges.append((prev, cur))
        cur = prev
    ranges.reverse()
    return ranges


def build_blocks_for_tale_lang(
    title: str,
    raw_text: str,
    segs: list[dict[str, Any]],
    lang: str,
    funcs: dict[str, dict[str, Any]],
    subtypes: dict[str, tuple[str, str]],
) -> list[dict[str, str]]:
    """Build ordered annotated blocks for one tale language."""
    paras = split_paragraphs(raw_text)
    if not paras:
        return []

    # Hand-verified flagship: "The Witch and the Sun's Sister" (#93)
    if "Afanasyev #93 " in title:
        spec = WITCH_93_EN_BLOCKS if lang == "en" else WITCH_93_RU_BLOCKS
        if spec and spec[-1][1] == len(paras):
            return [
                {
                    "token": tok,
                    "phase": phase,
                    "header": header,
                    "text": "\n\n".join(paras[s:e]),
                }
                for s, e, tok, phase, header in spec
            ]

    if len(paras) >= len(segs):
        ranges = align_monotonic_dp(paras, segs, lang)
        blocks: list[dict[str, str]] = []
        for (start, end), seg in zip(ranges, segs):
            tok, phase, header = decode_segment_header(seg, funcs, subtypes, lang)
            blocks.append(
                {
                    "token": tok,
                    "phase": phase,
                    "header": header,
                    "text": "\n\n".join(paras[start:end]),
                }
            )
        return blocks

    # Fewer paragraphs than segments: merge adjacent segment headers evenly onto each paragraph.
    blocks = []
    n_p = len(paras)
    n_s = len(segs)
    for i, para in enumerate(paras):
        s_start = (i * n_s) // n_p
        s_end = ((i + 1) * n_s) // n_p
        if s_end <= s_start:
            s_end = s_start + 1
        chunk = segs[s_start:s_end]
        decoded_chunk = [decode_segment_header(s, funcs, subtypes, lang) for s in chunk]
        tok = " ".join(t for t, _, _ in decoded_chunk if t).strip()
        phase = decoded_chunk[0][1]
        if len(decoded_chunk) == 1:
            header = decoded_chunk[0][2]
        else:
            header = " + ".join(h for _, _, h in decoded_chunk[:2])
        blocks.append(
            {
                "token": tok,
                "phase": phase,
                "header": header,
                "text": para,
            }
        )
    return blocks


def verify_verbatim_retention(
    title: str,
    lang: str,
    orig_raw: str,
    blocks: list[dict[str, str]],
) -> None:
    """Assert 100% verbatim paragraph retention in exact original order."""
    orig_paras = split_paragraphs(orig_raw)
    out_paras: list[str] = []
    for b in blocks:
        out_paras.extend(split_paragraphs(b.get("text", "")))
    if out_paras != orig_paras:
        raise AssertionError(
            f"Verbatim retention FAILED for {title} [{lang}]: "
            f"orig={len(orig_paras)} paras vs out={len(out_paras)} paras"
        )


def main() -> None:
    propp_data = json.loads(PROPP_DATA_PATH.read_text(encoding="utf-8"))
    full_tales = json.loads(FULL_TALES_PATH.read_text(encoding="utf-8"))
    funcs, subtypes = build_decoder(propp_data)

    ex_by_title = {ex["title"]: ex for ex in propp_data.get("worked_examples", [])}
    out: dict[str, dict[str, list[dict[str, str]]]] = {}

    total_en_blocks = 0
    total_ru_blocks = 0

    for title, entry in full_tales.items():
        ex = ex_by_title.get(title)
        if not ex:
            raise KeyError(f"Full tale title missing from worked_examples: {title}")
        segs = ex.get("segments", [])
        en_raw = str(entry.get("en", ""))
        ru_raw = str(entry.get("ru", ""))

        en_blocks = build_blocks_for_tale_lang(title, en_raw, segs, "en", funcs, subtypes)
        ru_blocks = build_blocks_for_tale_lang(title, ru_raw, segs, "ru", funcs, subtypes)

        verify_verbatim_retention(title, "en", en_raw, en_blocks)
        verify_verbatim_retention(title, "ru", ru_raw, ru_blocks)

        out[title] = {"en": en_blocks, "ru": ru_blocks}
        total_en_blocks += len(en_blocks)
        total_ru_blocks += len(ru_blocks)

    OUT_PATH.write_text(
        json.dumps(out, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(
        f"Wrote {OUT_PATH.relative_to(ROOT)}: "
        f"{len(out)} tales | EN blocks={total_en_blocks} | RU blocks={total_ru_blocks} | "
        f"100% verbatim paragraph retention VERIFIED."
    )


if __name__ == "__main__":
    main()
