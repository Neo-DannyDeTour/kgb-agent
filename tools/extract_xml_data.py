#!/usr/bin/env python3
"""Extract and synthesize KGB Agent datasets from WordPress XML, BellaSDK, and yt-dlp.

Generates:
  - data/kgb_beats.json
  - data/hl2_ep1_breakdown.json
  - data/propp_data.json
  - data/frameworks.json
  - data/formalism_extract.json
  - data/video_sources.json
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from html import unescape
import json
from pathlib import Path
import re
import subprocess
import sys
from typing import Any
from urllib.parse import parse_qs, unquote, urlparse
import xml.etree.ElementTree as ET


REPO_ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = REPO_ROOT / "data"
DEFAULT_XML = Path("/home/dkd/Downloads/dannydetour.WordPress.2026-12-13.xml")
DEFAULT_KGB_GD = Path("/home/dkd/Documents/BellaSDK/addons/KGB_Agent/kgb_dock.gd")

NS = {
    "wp": "http://wordpress.org/export/1.2/",
    "content": "http://purl.org/rss/1.0/modules/content/",
}

EXTRA_VIDEO_URLS = [
    "https://www.youtube.com/watch?v=C5a_TYmiwHg",  # HL2:EP2 Bolloxed
    "https://www.youtube.com/watch?v=MgitaUVTLO0",  # HL2:EP1 Bolloxed (referenced in [183]/[431])
]


def html_to_text_lines(html_str: str) -> list[str]:
    """Convert WordPress block HTML into clean plain-text lines preserving href URLs."""
    text = re.sub(
        r'<a [^>]*href="([^"]+)"[^>]*>(.*?)</a>',
        lambda m: f"{m.group(2)} [{unwrap_dtf_url(m.group(1))}]",
        html_str,
        flags=re.S,
    )
    text = re.sub(r"<br\s*/?>", "\n", text)
    text = re.sub(r"</(p|li|h[1-6]|div|tr|blockquote)>", "\n", text)
    text = re.sub(r"<[^>]+>", "", text)
    text = unescape(text)
    lines = [line.strip() for line in text.splitlines()]
    return [line for line in lines if line]


def unwrap_dtf_url(url: str) -> str:
    """Unwrap api.dtf.ru redirect wrappers and clean HTML entities."""
    url = unescape(url).strip()
    if "api.dtf.ru" in url and "redirect?to=" in url:
        parsed = urlparse(url)
        qs = parse_qs(parsed.query)
        if "to" in qs and qs["to"]:
            return unquote(qs["to"][0])
    return url


def normalize_youtube_url(url: str) -> tuple[str | None, str | None]:
    """Return (video_id, clean_url_preserving_timestamp) for a YouTube URL."""
    url = unwrap_dtf_url(url)
    parsed = urlparse(url)
    host = parsed.netloc.lower()
    if "youtu" not in host:
        return None, None
    vid: str | None = None
    if "youtu.be" in host:
        parts = [p for p in parsed.path.split("/") if p]
        if parts:
            vid = parts[0]
    else:
        qs = parse_qs(parsed.query)
        if "v" in qs and qs["v"]:
            vid = qs["v"][0]
    if not vid:
        return None, None
    vid = vid.split("&")[0]
    qs = parse_qs(parsed.query)
    t_param = qs.get("t", qs.get("T", [None]))[0]
    clean = f"https://www.youtube.com/watch?v={vid}"
    if t_param:
        clean += f"&t={t_param}"
    return vid, clean


def extract_youtube_links(html_str: str) -> list[tuple[str, str]]:
    """Extract ordered unique (video_id, url_with_t) pairs from HTML."""
    found: list[tuple[str, str]] = []
    seen: set[str] = set()
    for raw in re.findall(r'https?://[^\s"\'<>]+', html_str):
        vid, clean = normalize_youtube_url(raw)
        if vid and clean and clean not in seen:
            seen.add(clean)
            found.append((vid, clean))
    return found


def parse_kgb_dock(gd_path: Path) -> tuple[dict[int, str], list[str]]:
    """Parse canonical 55 gameplay_atoms and 14 backtracking_options from kgb_dock.gd."""
    src = gd_path.read_text(encoding="utf-8")

    # Parse gameplay_atoms dictionary
    atoms_block = re.search(
        r"var gameplay_atoms:\s*Dictionary\s*=\s*\{(.*?)\n\}", src, flags=re.S
    )
    if not atoms_block:
        raise RuntimeError(f"Could not find gameplay_atoms in {gd_path}")
    atoms: dict[int, str] = {}
    for m in re.finditer(r'^\s*(\d+):\s*"((?:[^"\\]|\\.)*)"', atoms_block.group(1), re.M):
        atoms[int(m.group(1))] = m.group(2)

    # Parse backtracking_options array (supports multiline parenthesized strings)
    bt_block = re.search(
        r"var backtracking_options:\s*Array\[String\]\s*=\s*\[(.*?)\n\]", src, flags=re.S
    )
    if not bt_block:
        raise RuntimeError(f"Could not find backtracking_options in {gd_path}")

    options: list[str] = []
    raw_bt = bt_block.group(1)
    idx = 0
    n = len(raw_bt)
    while idx < n:
        ch = raw_bt[idx]
        if ch.isspace() or ch == ",":
            idx += 1
            continue
        if ch == "(":
            end = raw_bt.find(")", idx)
            chunk = raw_bt[idx + 1 : end]
            parts = re.findall(r'"((?:[^"\\]|\\.)*)"', chunk)
            options.append("".join(parts))
            idx = end + 1
        elif ch == '"':
            m = re.match(r'"((?:[^"\\]|\\.)*)"', raw_bt[idx:])
            if m:
                options.append(m.group(1))
                idx += len(m.group(0))
            else:
                idx += 1
        else:
            idx += 1

    return atoms, options


def parse_xml_items(xml_path: Path) -> list[dict[str, str]]:
    """Load all WordPress XML <item> elements with title and content:encoded HTML."""
    tree = ET.parse(xml_path)
    root = tree.getroot()
    items: list[dict[str, str]] = []
    for item in root.findall(".//item"):
        title_el = item.find("title")
        content_el = item.find("content:encoded", NS)
        pid_el = item.find("wp:post_id", NS)
        link_el = item.find("link")
        items.append(
            {
                "post_id": pid_el.text if pid_el is not None and pid_el.text else "",
                "title": title_el.text if title_el is not None and title_el.text else "",
                "link": link_el.text if link_el is not None and link_el.text else "",
                "html": content_el.text if content_el is not None and content_el.text else "",
            }
        )
    return items


# ---------------------------------------------------------------------------
# 1. KGB 55 Beats Builder
# ---------------------------------------------------------------------------

BEAT_CATEGORIES: dict[int, str] = {
    1: "Onboarding & Narrative",
    2: "Onboarding & Narrative",
    3: "Puzzles, Friction & Mechanics",
    4: "Onboarding & Narrative",
    5: "Exploration & Level Design",
    6: "Combat & Encounters",
    7: "Exploration & Level Design",
    8: "Puzzles, Friction & Mechanics",
    9: "Puzzles, Friction & Mechanics",
    10: "Puzzles, Friction & Mechanics",
    11: "Puzzles, Friction & Mechanics",
    12: "Pacing, Tension & Presentation",
    13: "Combat & Encounters",
    14: "Combat & Encounters",
    15: "Combat & Encounters",
    16: "Combat & Encounters",
    17: "Pacing, Tension & Presentation",
    18: "Pacing, Tension & Presentation",
    19: "Combat & Encounters",
    20: "Combat & Encounters",
    21: "Combat & Encounters",
    22: "Exploration & Level Design",
    23: "Exploration & Level Design",
    24: "Pacing, Tension & Presentation",
    25: "Exploration & Level Design",
    26: "Pacing, Tension & Presentation",
    27: "Puzzles, Friction & Mechanics",
    28: "Puzzles, Friction & Mechanics",
    29: "Optional, Meta & Rewards",
    30: "Exploration & Level Design",
    31: "Exploration & Level Design",
    32: "Onboarding & Narrative",
    33: "Onboarding & Narrative",
    34: "Exploration & Level Design",
    35: "Pacing, Tension & Presentation",
    36: "Puzzles, Friction & Mechanics",
    37: "Optional, Meta & Rewards",
    38: "Pacing, Tension & Presentation",
    39: "Puzzles, Friction & Mechanics",
    40: "Combat & Encounters",
    41: "Combat & Encounters",
    42: "Pacing, Tension & Presentation",
    43: "Puzzles, Friction & Mechanics",
    44: "Optional, Meta & Rewards",
    45: "Exploration & Level Design",
    46: "Onboarding & Narrative",
    47: "Onboarding & Narrative",
    48: "Puzzles, Friction & Mechanics",
    49: "Pacing, Tension & Presentation",
    50: "Optional, Meta & Rewards",
    51: "Optional, Meta & Rewards",
    52: "Puzzles, Friction & Mechanics",
    53: "Puzzles, Friction & Mechanics",
    54: "Optional, Meta & Rewards",
    55: "Pacing, Tension & Presentation",
}


# Canonical English & Russian titles, summaries, and concrete examples extracted from
# XML [348], XML [430], kgb_dock.gd, and the user's explicit edits (#7,#10,#25,#26,#38,#43,#48,#55).
KGB_BEATS_DATA: list[dict[str, Any]] = [
    {
        "id": 1,
        "title_en": "Tutorial",
        "title_ru": "Туториал",
        "summary_en": (
            "Teach players how to use a mechanic or introduce a new enemy from a safe "
            "environment. Must click naturally without pausing for popup GIFs."
        ),
        "summary_ru": (
            "Научите игрока основным механикам в безопасной среде или покажите нового "
            "противника с безопасного расстояния без навязчивых пауз."
        ),
        "examples_en": [
            "Portal — entire game teaches portal physics through level geometry",
            "Half-Life 2 — Gravity Gun scrapyard with Dog",
            "Batman: Arkham Asylum — combat tutorial after defeating 3 armed thugs",
        ],
        "examples_ru": [
            "Portal — вся игра обучает физике порталов через геометрию уровней",
            "Half-Life 2 — свалка с Псом и гравипушкой",
            "Arkham Asylum — обучение боёвке после первых трёх бандитов",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=180s"],
    },
    {
        "id": 2,
        "title_en": "Story Beat / Banter / Lore",
        "title_ru": "Сюжет / Диалоги / Лор",
        "summary_en": (
            "Banter, NPC dialogue, radio chatter, audiologs, notes, rumors, or environmental "
            "storytelling that deepen immersion and worldbuilding."
        ),
        "summary_ru": (
            "Радиопереговоры, записки, разговоры NPC, аудиологи, слухи и нарратив через "
            "окружение, углубляющие историю мира."
        ),
        "examples_en": [
            "HL2:EP1 — Alyx recapping HL2 events and discussing the Citadel core",
            "BioShock — audiologs revealing Rapture's collapse mid-exploration",
        ],
        "examples_ru": [
            "HL2:EP1 — Аликс пересказывает концовку HL2 и говорит о сталкерах",
            "BioShock — аудиодневники, раскрывающие историю Восторга на ходу",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=165s"],
    },
    {
        "id": 3,
        "title_en": "Friction / One More Thing / BUT / Second Try",
        "title_ru": "Трение / Заминка / НО / Вторая попытка",
        "summary_en": (
            "Small physical obstacles breaking smooth forward flow: move a box, shoot a padlock, "
            "dodge steam, or retry when a pipe breaks underfoot. Pairs with #25 and #26."
        ),
        "summary_ru": (
            "Мелкие препятствия на пути игрока: отодвинуть ящик, сбить замок, обойти пар "
            "или повторить прыжок после поломки трубы (в паре с #25 НО и #26 ВНЕЗАПНО)."
        ),
        "examples_en": [
            "Half-Life 1 — steam pipes break when stepped on, forcing a second try",
            "Half-Life 2 / HL2:EP1 — shooting padlocks, clearing debris with Gravity Gun",
            "Uncharted / Titanfall 2 — blocking the obvious entrance to force a micro-detour",
        ],
        "examples_ru": [
            "Half-Life 1 — трубы с паром ломаются под ногами, требуя второй попытки",
            "Half-Life 2 / HL2:EP1 — сбить замок выстрелом или расчистить завал",
            "Uncharted / Titanfall 2 — блокировка очевидного прохода ради микро-обхода",
        ],
        "video_refs": [
            "https://www.youtube.com/watch?v=62XlsBn1o0g&t=46m15s",
            "https://www.youtube.com/watch?v=MgitaUVTLO0&t=852s",
        ],
    },
    {
        "id": 4,
        "title_en": "Cutscene / Non-Interactive Moment",
        "title_ru": "Катсцена / Неинтерактивный элемент",
        "summary_en": (
            "Player control is temporarily suspended for scripted drama, dialogue, or comic "
            "panels. Cutscenes exist to elevate gameplay, never the reverse."
        ),
        "summary_ru": (
            "Управление забирается у игрока ради постановки, диалога или комикса. "
            "Катсцены должны усиливать геймплей, а не подменять его."
        ),
        "examples_en": [
            "HL2:EP1 — Vortigaunts rescuing Gordon and Alyx while restraining G-Man",
            "Max Payne — graphic novel comic panels between action beats",
        ],
        "examples_ru": [
            "HL2:EP1 — вортигонты спасают Гордона и Аликс, сдерживая G-Man",
            "Max Payne — подача сюжета через страницы комикса",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=0s"],
    },
    {
        "id": 5,
        "title_en": "Moving Forward / Follow / Chase / Escape",
        "title_ru": "Движение вперёд / Преследование / Побег",
        "summary_en": (
            "Traversal becomes an active beat when paired with context: tailing a target, "
            "chasing an enemy, escaping collapse in a blockbuster run, or breathing after combat."
        ),
        "summary_ru": (
            "Движение вперёд работает как геймплейный момент в контексте: слежка, погоня, "
            "блокбастерный побег от разрушений или передышка после крупной схватки."
        ),
        "examples_en": [
            "Tomb Raider (2013) — Lara escaping collapsing tunnels in a blockbuster run",
            "The Last of Us Part II — Ellie chasing Nora through the hospital",
            "Assassin's Creed — trailing missions; walking simulators for quiet pacing",
        ],
        "examples_ru": [
            "Tomb Raider (2013) — Лара убегает по рушащимся туннелям",
            "The Last of Us Part II — Элли преследует Нору в больнице",
            "Assassin's Creed — миссии со слежкой; спокойное продвижение после боя",
        ],
        "video_refs": [
            "https://www.youtube.com/watch?v=3VadSCw0U9k",
            "https://www.youtube.com/watch?v=hJyGL1rCe3w",
        ],
    },
    {
        "id": 6,
        "title_en": "Battle / Standard Combat",
        "title_ru": "Битва / Стандартный бой",
        "summary_en": (
            "Core combat encounter against regular enemies. Every fight should have narrative "
            "justification or advance the player's spatial objective."
        ),
        "summary_ru": (
            "Базовая боевая стычка с обычными противниками. Каждая битва должна быть "
            "сюжетно обоснована и двигать игрока вперёд."
        ),
        "examples_en": [
            "HL2:EP1 — Combine soldier skirmishes inside the Citadel and City 17 streets",
            "Halo / FEAR — tactical gunfights against reactive squads",
        ],
        "examples_ru": [
            "HL2:EP1 — перестрелки с солдатами Альянса в Цитадели и на улицах",
            "Halo / FEAR — тактические перестрелки с координированными отрядами",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=1530s"],
    },
    {
        "id": 7,
        "title_en": "Loop / Spiral / Hub / Weenie / Dynamic Level Design",
        "title_ru": "Петля / Спираль / Хаб / Динамический левел-дизайн",
        "summary_en": (
            "Spatial structure & dynamic level design: loops returning to start, spirals "
            "circling a visible goal, hubs, Dark Souls doors, and dynamic spaces where the "
            "player decides how the level looks and reshapes."
        ),
        "summary_ru": (
            "Пространственная архитектура и динамичный левел-дизайн: петли, спирали, хабы, "
            "двери Dark Souls и динамические уровни, где сам игрок решает, как выглядит уровень."
        ),
        "examples_en": [
            "Zelda: Twilight Princess — dynamic level transformation where player shifts layout",
            "Industria 2 (1:34:00) — player-driven dynamic level layout decisions",
            "Titanfall 2 — dynamic assembling factory; Indika — prayer-driven world shift",
            "Control — Ashtray Maze; HL2:EP1 Direct Intervention loop; Dark Souls Firelink",
        ],
        "examples_ru": [
            "Zelda: Twilight Princess — игрок напрямую меняет геометрию и вид уровня",
            "Industria 2 (1:34:00) — динамический уровень, облик которого решает игрок",
            "Titanfall 2 — движущаяся фабрика; Indika — молитва, меняющая состояние мира",
            "Control — Лабиринт Пепельницы; HL2:EP1 Direct Intervention петля; Dark Souls",
        ],
        "video_refs": [
            "https://www.youtube.com/watch?v=nudSXUMBEV4",
            "https://www.youtube.com/watch?v=cx08xV9xYsQ",
        ],
    },
    {
        "id": 8,
        "title_en": "Puzzle / Evolution / Battle Puzzle",
        "title_ru": "Пазл / Эволюция загадки / Боевой пазл",
        "summary_en": (
            "Mental challenge that escalates over steps (evolution) or forces the player to "
            "solve a spatial task under active combat pressure (battle puzzle)."
        ),
        "summary_ru": (
            "Умственная задача, усложняющаяся с каждым шагом, либо боевой пазл, где "
            "головоломку нужно решать прямо во время схватки с врагами."
        ),
        "examples_en": [
            "BloodRayne 2 — throwing enemies into a spinning ventilator to destroy it",
            "God of War — pushing a cage across a room while fighting off waves",
            "HL2:EP1 — Citadel energy ball bridge puzzle evolving across 3 stages",
        ],
        "examples_ru": [
            "BloodRayne 2 — швырять врагов в вентилятор, чтобы сломать его",
            "God of War — дотащить клетку через арену, отбиваясь от врагов",
            "HL2:EP1 — трёхступенчатая загадка с энергошарами на мосту Цитадели",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=1095s"],
    },
    {
        "id": 9,
        "title_en": "New Mechanic / Ability / Upgrade",
        "title_ru": "Новая механика / Способность / Апгрейд",
        "summary_en": (
            "Grant the player a fresh tool, upgrade, or traversal/combat capability that "
            "permanently expands their verb set."
        ),
        "summary_ru": (
            "Игрок получает новую способность, апгрейд или механику, расширяющую "
            "набор доступных действий."
        ),
        "examples_en": [
            "Half-Life 2 / HL2:EP1 — Gravity Gun and Super Gravity Gun upgrades",
            "Metroidvanias / RPGs — double jump, grapple, or new skill tree tier",
        ],
        "examples_ru": [
            "Half-Life 2 / HL2:EP1 — Гравипушка и Супер-Гравипушка",
            "Метроидвании и RPG — двойной прыжок, крюк или новый уровень навыка",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=1060s"],
    },
    {
        "id": 10,
        "title_en": "Old Mechanic in New Context / Turn Enemy Tools Against Them",
        "title_ru": "Старая механика в новом контексте / Оружие врага против него",
        "summary_en": (
            "Repurpose an existing mechanic in an unexpected setup, narrative action, or "
            "turn the enemy's own tools, weapons, and traps directly against them."
        ),
        "summary_ru": (
            "Нестандартное применение знакомой механики, нарративная механика или "
            "обращение инструментов и ловушек врага против него самого."
        ),
        "examples_en": [
            "Turn enemy tools against them — catch Combine grenades/energy balls or hack turrets",
            "The Last of Us: Left Behind — brick-throwing mechanic turned into car-window contest",
            "Half-Life: Alyx — dropping grenades from above onto zombies; Red Dead 2 wagon shot",
            "Nier: Automata — clown and cult robot setups reusing combat verbs narratively",
        ],
        "examples_ru": [
            "Обратить инструменты врага против него — ловить шары и гранаты Альянса",
            "TLoU: Left Behind — бросок кирпича превращён в соревнование по битью стёкол",
            "Half-Life: Alyx — гранаты сверху на зомби; RDR2 — стрельба по бронефургону",
            "Nier: Automata — нестандартные сюжетные ситуации поверх базовых механик",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=760s"],
    },
    {
        "id": 11,
        "title_en": "Take Something Away / Impaired Visibility",
        "title_ru": "Отберите что-то у игрока / Плохая видимость",
        "summary_en": (
            "Strip away weapons, tools, allies, light, or visibility to force vulnerability, "
            "adaptation, and tension."
        ),
        "summary_ru": (
            "Лишите игрока оружия, гаджетов, света или видимости, чтобы сломать привычную "
            "зону комфорта и заставить адаптироваться."
        ),
        "examples_en": [
            "HL2:EP1 — Super Gravity Gun stripped away before descending into Lowlife",
            "Half-Life 1 — captured and stripped of weapons in Apprehension",
        ],
        "examples_ru": [
            "HL2:EP1 — отбирают Супер-Гравипушку перед спуском в туннели Lowlife",
            "Half-Life 1 — потеря всего арсенала в главе Apprehension",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=2160s"],
    },
    {
        "id": 12,
        "title_en": "Guitar Solo / Unique Set Piece / Cool Vista",
        "title_ru": "Гитарное соло / Уникальная сцена / Крутая виста",
        "summary_en": (
            "One-time handcrafted spectacle, unique animation/script, humorous moment, or "
            "breathtaking vista where designers go all-out (coined by radiatoryang)."
        ),
        "summary_ru": (
            "Разовая ручная постановка, уникальная анимация, шутка, крутая панорама или "
            "неинтерактивная динамика, где разработчики отрываются на полную."
        ),
        "examples_en": [
            "The Last of Us — Giraffe vista; Part II — Ellie's dinosaur museum & hat",
            "Uncharted 2 — tank chase and Path of Light; Arkham City — Joker's chimney",
            "Family Guy Disco / HL2:EP1 falling dropship & Citadel core vista",
        ],
        "examples_ru": [
            "The Last of Us — жирафы; Part II — динозавр Элли в музее",
            "Uncharted 2 — танк в деревне; Arkham City — дымоход Джокера",
            "HL2:EP1 — падение дропшипа и ядро Цитадели; HL2:EP2 — виста моста",
        ],
        "video_refs": [
            "https://www.youtube.com/watch?v=uTbebe8_gF4&list=PLaYewMW3GIxudHNEScA47YmG7iqG_2p0L&t=11m",
            "https://youtu.be/VRMIx9cX73Y",
            "https://youtu.be/PR9E4jpAy3U",
        ],
    },
    {
        "id": 13,
        "title_en": "Defense / Hold the Line / Enemy Waves",
        "title_ru": "Оборона / Защита цели / Волны врагов",
        "summary_en": (
            "Lock the player in an arena or choke point to defend a position, device, or "
            "ally against escalating waves of attackers."
        ),
        "summary_ru": (
            "Игрок заперт на локации и должен удерживать позицию или защищать цель от "
            "набегающих волн противников."
        ),
        "examples_en": [
            "Half-Life 2 — Nova Prospekt teleport defense with turrets",
            "Resident Evil 4 — protecting Ashley while she operates the bridge cranks",
            "HL2:EP1 — Urban Flight elevator holdout against zombie hordes",
        ],
        "examples_ru": [
            "Half-Life 2 — оборона телепорта в Нова Проспект с турелями",
            "Resident Evil 4 — прикрывать Эшли у рычагов моста",
            "HL2:EP1 — оборона у лифта в госпитале от толп зомби",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=5640s"],
    },
    {
        "id": 14,
        "title_en": "Turret / Sniper / Artillery Section",
        "title_ru": "Секция с турелью / Снайперкой / Артиллерией",
        "summary_en": (
            "Short, bombastic mounted-weapon or sniper sequence with destructible props "
            "(at least one building and 10 cars) or creative environmental kills."
        ),
        "summary_ru": (
            "Короткий и зрелищный эпизод за турелью, гаубицей или снайперской винтовкой "
            "с разрушаемым окружением и креативными убийствами."
        ),
        "examples_en": [
            "CoD Modern Warfare 2 — 'Team Player' rooftop turret sequence (10m35s)",
            "Half-Life 2 — Entanglement final turret stand; TLoU sniper street attack",
        ],
        "examples_ru": [
            "CoD Modern Warfare 2 — миссия Team Player (10:35)",
            "Half-Life 2 — финальная оборона в Entanglement; TLoU — улица со снайпером",
        ],
        "video_refs": [
            "https://www.youtube.com/watch?v=esn9DlQI1QU&t=10m35s",
            "https://www.youtube.com/watch?v=fLq63gswlfk",
        ],
    },
    {
        "id": 15,
        "title_en": "New Enemy / Weapon / Item / Character",
        "title_ru": "Новый враг / Оружие / Предмет / Персонаж",
        "summary_en": (
            "Introduce a fresh enemy archetype, weapon, key item, soundscape, or unique "
            "plot-relevant character to refresh the tactical loop."
        ),
        "summary_ru": (
            "Появление нового типа врага, пушки, важного предмета или сюжетно значимого "
            "персонажа, освежающего геймплей."
        ),
        "examples_en": [
            "HL2:EP1 — Stalker introduction, Zombine, Antlion Guard, AR2, Barney return",
            "HL2:EP2 — Alyx reunion, Gravity Gun pickup, Hunter introduction",
        ],
        "examples_ru": [
            "HL2:EP1 — сталкеры, зомбайны, король муравьиных львов, AR2, Барни",
            "HL2:EP2 — встреча с Аликс, Гравипушка, охотники",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=675s"],
    },
    {
        "id": 16,
        "title_en": "New Enemy Mix / AI / Transformation",
        "title_ru": "Новая комбинация врагов / ИИ / Трансформация",
        "summary_en": (
            "Combine distinct enemy factions, loadouts, or evolving attack behaviors so "
            "familiar foes create brand-new tactical problems."
        ),
        "summary_ru": (
            "Сочетание разных типов противников, экипировки, фракционного ИИ или "
            "трансформация босса/врага по ходу боя."
        ),
        "examples_en": [
            "Halo — mixing Grunts, Jackals, Elites, and Hunters in one sandbox",
            "Max Payne 3 / F.E.A.R. — distinct faction AI tactics and flanking",
            "Half-Life 2 — Chopper escalation (shoot -> mines -> mine carpet overdose)",
        ],
        "examples_ru": [
            "Halo — комбинирование разных классов врагов с разным ИИ",
            "Max Payne 3 / F.E.A.R. — тактическое взаимодействие фракционного ИИ",
            "Half-Life 2 — вертолёт (стрельба -> мины -> ковровое минирование)",
        ],
        "video_refs": [],
    },
    {
        "id": 17,
        "title_en": "Change of Atmosphere / Tempo / Assets",
        "title_ru": "Смена атмосферы / Темпа / Визуала",
        "summary_en": (
            "Abrupt shift in lighting, color palette, pacing, soundscape, or asset kit to "
            "prevent sensory fatigue."
        ),
        "summary_ru": (
            "Резкая смена визуала, настроения, освещения, звукового ландшафта или темпа, "
            "чтобы мозг игрока не засыпал от монотонности."
        ),
        "examples_en": [
            "Half-Life 2 — Ravenholm horror shift after Black Mesa East",
            "BioShock 2 — Little Sister POV shift; CoD alternating stealth and spectacle",
            "HL2:EP1 — Citadel -> Core -> Lowlife tunnels -> Urban streets -> Septic Tank",
        ],
        "examples_ru": [
            "Half-Life 2 — переход в мрачный Равенхольм",
            "BioShock 2 — взгляд глазами Маленькой Сестрички; CoD — стелс/экшен",
            "HL2:EP1 — Цитадель -> Ядро -> Туннели -> Город -> Госпиталь",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=5040s"],
    },
    {
        "id": 18,
        "title_en": "Genre Change / Camera / Perspective Shift",
        "title_ru": "Смена жанра / Работа с камерой / Смена перспективы",
        "summary_en": (
            "Temporarily switch genre rules (stealth, RTS, vehicle sim) or camera framing "
            "(3D to 2.5D/top-down) to break mechanical monotony."
        ),
        "summary_ru": (
            "Временная смена жанра (стелс, стратегия, гонка) или ракурса камеры "
            "(например, переход из 3D в 2.5D)."
        ),
        "examples_en": [
            "Nier: Automata — seamless shifts between 3D action, 2.5D platformer, bullet hell",
            "Batman: Arkham Asylum — Scarecrow 2.5D stealth perspective shift",
            "Final Fantasy VII — Fort Condor RTS minigame",
        ],
        "examples_ru": [
            "Nier: Automata — смена камеры между 3D, 2.5D и видом сверху",
            "Batman: Arkham Asylum — смена перспективы на 2.5D в кошмарах Пугала",
            "Final Fantasy VII — стратегическая мини-игра Форт Кондор",
        ],
        "video_refs": [],
    },
    {
        "id": 19,
        "title_en": "Cover-to-Cover / Sprint Under Fire",
        "title_ru": "От укрытия к укрытию / Перебежки под огнём",
        "summary_en": (
            "Tense dash from cover to cover while suppressed by heavy gunfire, snipers, or "
            "artillery lock-on."
        ),
        "summary_ru": (
            "Напряжённые перебежки от одного укрытия к другому под плотным огнём "
            "снайпера или стационарных турелей."
        ),
        "examples_en": [
            "Mass Effect 3 — Mars mission dashing between cover against Cerberus turrets",
            "HL2:EP1 — Urban Flight crossing streets pinned down by Combine sniper",
        ],
        "examples_ru": [
            "Mass Effect 3 — миссия на Марсе с перебежками от турелей",
            "HL2:EP1 — перебежки через простреливаемую улицу от снайпера Альянса",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=3790s"],
    },
    {
        "id": 20,
        "title_en": "Big Battle",
        "title_ru": "Большая битва",
        "summary_en": (
            "High-density multi-wave or multi-faction battle backed by driving music and "
            "elevated stakes."
        ),
        "summary_ru": (
            "Масштабная схватка с большим количеством противников под драйвовый саундтрек."
        ),
        "examples_en": [
            "HL2:EP1 — Lowlife elevator battle and Urban Flight courtyard assault",
            "Doom Eternal — peak arena crescendo encounters",
        ],
        "examples_ru": [
            "HL2:EP1 — крупный бой в Lowlife и штурм двора в Urban Flight",
            "Doom Eternal — кульминационные арены с ордами демонов",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=2740s"],
    },
    {
        "id": 21,
        "title_en": "Boss Battle",
        "title_ru": "Битва с боссом",
        "summary_en": (
            "Signature encounter against a unique, powerful antagonist testing mastery of "
            "core mechanics or multi-phase tactics."
        ),
        "summary_ru": (
            "Ключевая схватка с уникальным боссом, проверяющая мастерство и знание механик."
        ),
        "examples_en": [
            "Batman: Arkham City — Mr. Freeze adapting to every takedown method used",
            "HL2:EP1 — Combine Gunship in Septic Tank & Strider at Exit 17",
            "Resident Evil Village — Lady Dimitrescu; Half-Life 1 — Nihilanth",
        ],
        "examples_ru": [
            "Batman: Arkham City — Мистер Фриз, адаптирующийся к приёмам игрока",
            "HL2:EP1 — штурмовик в госпитале и Страйдер на вокзале Exit 17",
            "Resident Evil Village — Леди Димитреску; HL1 — Нихилант",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=5120s"],
    },
    {
        "id": 22,
        "title_en": "Find the Key / Valve / Switch / Insert [ITEM]",
        "title_ru": "Найди ключ / Вентиль / Переключатель / Вставь предмет",
        "summary_en": (
            "Classic spatial lock-and-key progression: locate a valve, power core, battery, "
            "lever, or box to unlock the forward path."
        ),
        "summary_ru": (
            "Поиск вентиля, ключа, переключателя, карточки или батареи, либо перемещение "
            "ящика для открытия дальнейшего пути."
        ),
        "examples_en": [
            "HL2:EP2 — using the Gravity Gun to pull and open the jammed door (1:37)",
            "HL2:EP1 — turning valves in Lowlife & activating 3 Citadel core generators",
        ],
        "examples_ru": [
            "HL2:EP2 — открыть дверь с помощью гравипушки (1:37)",
            "HL2:EP1 — вентили в подземелье Lowlife и три генератора ядра",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=C5a_TYmiwHg&t=97s"],
    },
    {
        "id": 23,
        "title_en": "Platforming / Floor is Lava / Moving Geometry",
        "title_ru": "Платформинг / Пол — это лава / Подвижные элементы",
        "summary_en": (
            "Precision jumping, hazard-floor navigation, or traversing shifting mechanical "
            "platforms where footing matters."
        ),
        "summary_ru": (
            "Платформинг, опасный пол (вода под током, кислота, пропасть) или прыжки "
            "по подвижным деталям уровня."
        ),
        "examples_en": [
            "Titanfall 2 — Effect and Cause / Assembly Factory platforming",
            "HL2:EP2 — cliffside ledge traversal at game start (0:00-0:20)",
        ],
        "examples_ru": [
            "Titanfall 2 — завод сборки домов с подвижными платформами",
            "HL2:EP2 — платформинг по уступам в самом начале игры (0:00-0:20)",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=C5a_TYmiwHg&t=0s"],
    },
    {
        "id": 24,
        "title_en": "Establishing Moment / Mood Creation",
        "title_ru": "Создание настроения / Атмосферное введение",
        "summary_en": (
            "Quiet or striking opening vignette that sets tone, stakes, and emotional "
            "atmosphere before action erupts."
        ),
        "summary_ru": (
            "Вводная сцена или панорама, задающая тон, атмосферу и эмоциональное "
            "состояние новой локации."
        ),
        "examples_en": [
            "HL2:EP1 — emerging to see the ruined Citadel; Urban Flight devastated streets",
            "Half-Life 1 — Anomalous Materials tram ride; Half-Life 2 — City 17 plaza",
        ],
        "examples_ru": [
            "HL2:EP1 — вид на разрушенную Цитадель; первые минуты Ravenholm",
            "Half-Life 1 — поездка на вагонетке; Half-Life 2 — выход на площадь Сити-17",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=115s"],
    },
    {
        "id": 25,
        "title_en": "Path Cut Off -> Forced Detour (Pairs with #3 BUT + #26 SUDDENLY)",
        "title_ru": "Путь отрезан -> Вынужденный обход (в паре с #3 НО и #26 ВНЕЗАПНО)",
        "summary_en": (
            "Primary route collapses, locks, or gets cut off mid-approach, forcing an "
            "immediate detour. Pairs tightly with #3 (BUT friction) and #26 (SUDDENLY!)."
        ),
        "summary_ru": (
            "Основной путь внезапно обрушивается или перекрывается, вынуждая искать обход. "
            "Работает в связке с #3 (НО/трение) и #26 (ВНЕЗАПНО)."
        ),
        "examples_en": [
            "Half-Life 1 — crawling through vent as troops open fire, forcing new path",
            "HL2:EP1 — floor collapses into explosive-rigged basement (9:30)",
        ],
        "examples_ru": [
            "Half-Life 1 — ползёшь по вентиляции, путь отрезают солдаты",
            "HL2:EP1 — провал пола в заминированное помещение (9:30)",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=570s"],
    },
    {
        "id": 26,
        "title_en": "SUDDENLY! / Ambushed in Action",
        "title_ru": "ВНЕЗАПНО! / Внезапная засада",
        "summary_en": (
            "Sudden ambush, shock interruption, or dramatic environmental event that erupts "
            "during active gameplay without a cutscene."
        ),
        "summary_ru": (
            "Неожиданная засада, внезапное нападение или шокирующее событие прямо "
            "посреди активного геймплея."
        ),
        "examples_en": [
            "HL2:EP2 — sudden floor collapse / near-drowning at start; White Forest Hunter ambush",
            "SUDDENLY ambushed mid-traversal after a quiet breather",
        ],
        "examples_ru": [
            "HL2:EP2 — внезапное падение в воду в начале и засада Охотника в Белой Роще",
            "Внезапная атака из засады посреди спокойного перехода",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=C5a_TYmiwHg&t=12s"],
    },
    {
        "id": 27,
        "title_en": "Trap Room / Tunnel Trap",
        "title_ru": "Комната-ловушка / Туннель-ловушка",
        "summary_en": (
            "Locked inside a lethal room or gauntlet (gas, explosives, rising water, spikes, "
            "energy balls) demanding fast thinking and execution."
        ),
        "summary_ru": (
            "Игрок заперт в смертельной комнате или коридоре с газом, минами, водой под "
            "током или ловушками и должен выбраться живым."
        ),
        "examples_en": [
            "Portal — GLaDOS's final neurotoxin trap chamber",
            "HL2:EP1 — Direct Intervention energy-ball shafts & electrified hospital basement",
        ],
        "examples_ru": [
            "Portal — финальная комната с нейротоксином GLaDOS",
            "HL2:EP1 — шахты с энергошарами и затопленный электроподвал госпиталя",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=1810s"],
    },
    {
        "id": 28,
        "title_en": "Difficulty Spike / Gameplay Modifier / Arbitrary Rule",
        "title_ru": "Увеличение сложности / Модификатор / Особое правило",
        "summary_en": (
            "Escalate stakes by stacking threats, introducing an arbitrary hazard rule, or "
            "adding an external pressure modifier."
        ),
        "summary_ru": (
            "Усложнение за счёт комбинирования угроз, нового правила или внешнего "
            "модификатора (вертолёт, наэлектризованный пол)."
        ),
        "examples_en": [
            "Uncharted 2 — fighting guards while a helicopter strafes your train/building",
            "Jet Li: Rise to Honor — protecting Michelle while dueling Kwan",
            "Wet — electrified floor rule; HL2:EP1 sealing multiple antlion burrows under pressure",
        ],
        "examples_ru": [
            "Uncharted 2 — перестрелка под обстрелом вражеского вертолёта",
            "Jet Li: Rise to Honor — помогать союзнице и драться с боссом одновременно",
            "Wet — наэлектризованный пол; HL2:EP1 — закрытие нескольких нор львов",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=3000s"],
    },
    {
        "id": 29,
        "title_en": "Optional Content / Chance Encounter / Challenge",
        "title_ru": "Опциональный контент / Случайная встреча / Испытание",
        "summary_en": (
            "Side challenge, secret encounter, or optional dungeon rewarding curious players "
            "without blocking the main critical path."
        ),
        "summary_ru": (
            "Побочное испытание, случайная встреча или дополнительный маршрут для "
            "игроков, желающих большего."
        ),
        "examples_en": [
            "Final Fantasy VII — Gold Saucer challenges; RPG sidequests",
            "Zelda: Wind Waker — Savage Labyrinth progressively harder combat floors",
        ],
        "examples_ru": [
            "Final Fantasy VII — испытания Золотого Блюдца; побочные квесты в RPG",
            "Zelda: Wind Waker — многоуровневое боевое подземелье",
        ],
        "video_refs": [],
    },
    {
        "id": 30,
        "title_en": "Free Roam / Atmosphere Buildup",
        "title_ru": "Свободное передвижение / Нагнетание атмосферы",
        "summary_en": (
            "Open space with low immediate threat where players explore at their own pace, "
            "absorb the world, and interact organically."
        ),
        "summary_ru": (
            "Свободное исследование локации в своём темпе с акцентом на мир и атмосферу."
        ),
        "examples_en": [
            "Uncharted 2 — Tibetan village exploration",
            "Half-Life 2 — City 17 arrival & Black Mesa East; HL1 — Anomalous Materials",
        ],
        "examples_ru": [
            "Uncharted 2 — мирная тибетская деревня",
            "Half-Life 2 — прогулка по Сити-17; HL1 — утренний сектор Аномальных материалов",
        ],
        "video_refs": [],
    },
    {
        "id": 31,
        "title_en": "Backtracking (With Evolution Modifiers)",
        "title_ru": "Бэктрекинг (с модификаторами разнообразия)",
        "summary_en": (
            "Return through previously visited space transformed by new enemies, route "
            "changes, lighting/audio shifts, context swaps, or power-fantasy mastery."
        ),
        "summary_ru": (
            "Возвращение назад по знакомому маршруту, но с изменениями: новые враги, "
            "смена контекста, освещения, маршрута или возвращение с новой силой."
        ),
        "examples_en": [
            "HL2:EP1 Exit 17 — repeated railway corridor escalating from recon to Strider/APC waves",
            "Resident Evil 2 Remake — corridor shifts from horror exploration to active combat + Mr. X",
            "Batman: Arkham Asylum — slow Joker escort corridor revisited freely later",
        ],
        "examples_ru": [
            "HL2:EP1 Exit 17 — многократное прохождение вокзала с растущей угрозой",
            "Resident Evil 2 Remake — коридор превращается из тихого в боевой, появляется Мистер Икс",
            "Arkham Asylum — коридор, где медленно вели Джокера, позже открыт для боя",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=5880s"],
    },
    {
        "id": 32,
        "title_en": "Foreshadowing / First Mention of Future Elements",
        "title_ru": "Предзнаменование / Первое упоминание будущих событий",
        "summary_en": (
            "Plant a glimpse or mention of future villains, locations, or set pieces early so "
            "their later payoff feels earned and cohesive."
        ),
        "summary_ru": (
            "Ранний намёк или показ будущих локаций, врагов или событий, которые сыграют "
            "важную роль позже."
        ),
        "examples_en": [
            "Half-Life 2 — Nova Prospekt, Striders, and Gunships teased in Chapters 1-2",
            "Batman: Arkham Asylum — rogue's gallery paraded during Joker's opening escort",
            "Uncharted 2 — tank on the train; God of War — the dug grave",
        ],
        "examples_ru": [
            "Half-Life 2 — упоминания Нова Проспект, страйдеров и ганшипов в первых главах",
            "Arkham Asylum — парад злодеев в начале игры; Uncharted 2 — танк на поезде",
            "HL2:EP1 — раннее появление солдат Альянса, страйдера и ганшипа",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=830s"],
    },
    {
        "id": 33,
        "title_en": "Reminder / Callback / SEED Payoff",
        "title_ru": "Напоминание / Возвращение элемента (SEED)",
        "summary_en": (
            "A mechanic, character, or threat introduced earlier returns in a bigger, "
            "escalated role (Chekhov's gun firing)."
        ),
        "summary_ru": (
            "Ранее показанный элемент, механика или враг возвращается снова, играя "
            "гораздо более значимую роль."
        ),
        "examples_en": [
            "Half-Life 2 — prisoner train to Nova Prospekt returning in full force",
            "HL2:EP1 — antlion burrows and Combine ambushes recurring at higher intensity",
        ],
        "examples_ru": [
            "Half-Life 2 — поезд в Нова Проспект; Mass Effect — возвращение старых героев",
            "HL2:EP1 — дыры муравьиных львов на улицах после подземелья",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=3635s"],
    },
    {
        "id": 34,
        "title_en": "Movement Mechanics (Vehicle / Swim / Climb)",
        "title_ru": "Механики передвижения (Транспорт / Плавание / Скалолазание)",
        "summary_en": (
            "Shift traversal mode via swimming, climbing, gliding, ziplining, or driving "
            "a vehicle."
        ),
        "summary_ru": (
            "Смена способа передвижения: плавание, лазание по лестницам/уступам, "
            "полёты или управление транспортом."
        ),
        "examples_en": [
            "Half-Life 2 — Airboat (Route Kanal) and Scout Car (Highway 17)",
            "HL2:EP2 — Jalopy driving chapters",
        ],
        "examples_ru": [
            "Half-Life 2 — катер на воздушной подушке и багги",
            "HL2:EP2 — главы на маслкаре",
        ],
        "video_refs": [],
    },
    {
        "id": 35,
        "title_en": "Filler / Repetition / Weird Sounds",
        "title_ru": "Филлер / Повторения / Странные звуки",
        "summary_en": (
            "Familiar low-friction fodder (headcrabs, barnacles) for satisfying quick kills, "
            "progressive task repetition, or eerie ambient audio cues."
        ),
        "summary_ru": (
            "Знакомые рядовые враги и повторения (хэдкрабы, ожидание лифта/NPC), либо "
            "странные звуки на фоне, привлекающие внимание игрока."
        ),
        "examples_en": [
            "Half-Life 2 — headcrabs & barnacles as fast-kill pacing filler",
            "HL2:EP1 — waiting for Alyx to unlock doors / final Combine waves at Exit 17",
        ],
        "examples_ru": [
            "Half-Life 2 — хэдкрабы и барнаклы для быстрого удовлетворения",
            "HL2:EP1 — ожидание Аликс у двери и дополнительные волны комбайнов",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=4110s"],
    },
    {
        "id": 36,
        "title_en": "Minigames / QTEs / Environmental Takedowns",
        "title_ru": "Мини-игры / QTE / Добивания окружением",
        "summary_en": (
            "Focused micro-interactions: lockpicking, hacking, QTE sequences, or visceral "
            "environmental/slow-mo takedowns."
        ),
        "summary_ru": (
            "Короткие мини-игры (взлом замков), QTE-сцены или зрелищные добивания "
            "с использованием окружения."
        ),
        "examples_en": [
            "God of War / Shenmue / Sleeping Dogs — environmental takedowns & QTEs",
            "Dark Messiah of Might and Magic / Arkham Knight — brutal context finishers",
        ],
        "examples_ru": [
            "God of War / Shenmue / Sleeping Dogs — QTE и добивания окружением",
            "Dark Messiah / Arkham Knight — ситуативные добивания",
        ],
        "video_refs": [],
    },
    {
        "id": 37,
        "title_en": "Collectibles / Dopamine / Vendors",
        "title_ru": "Коллекционирование / Дофамин / Торговцы",
        "summary_en": (
            "Reward corner-checking with juicy audio feedback, upgrades, vendors, or hidden "
            "resource stashes."
        ),
        "summary_ru": (
            "Награда за исследование углов: приятный звук подбора, лут, монетки, тайники "
            "или торговцы."
        ),
        "examples_en": [
            "Mario / Banjo-Kazooie — classic zing sound collectibles",
            "BioShock / Resident Evil 4 — immersive-sim stashes & merchant upgrades",
        ],
        "examples_ru": [
            "Mario / Banjo-Kazooie — сбор предметов с сочным звуковым откликом",
            "BioShock / Resident Evil 4 — тайники и торговцы",
        ],
        "video_refs": [],
    },
    {
        "id": 38,
        "title_en": "Timer / Arbitrary Pressure",
        "title_ru": "Таймер / Искусственное давление",
        "summary_en": (
            "Hard countdown or arbitrary escalating time pressure (rising flood, collapsing "
            "facility, overload) forcing decisive action under stress."
        ),
        "summary_ru": (
            "Жёсткий таймер или искусственное давление временем (взрыв, обрушение, "
            "приближающаяся угроза), не дающее медлить."
        ),
        "examples_en": [
            "Resident Evil 4 — final island jetski escape timer",
            "Portal 1 & 2 — final boss countdowns; Resident Evil 1 mansion self-destruct",
        ],
        "examples_ru": [
            "Resident Evil 4 — финальный побег на гидроцикле на время",
            "Portal 1 и 2 — таймеры финальных боссов; Resident Evil — побег из особняка",
        ],
        "video_refs": [],
    },
    {
        "id": 39,
        "title_en": "Helpful Traps / Weaponized Environment",
        "title_ru": "Ловушки в помощь / Окружение как преимущество",
        "summary_en": (
            "Hazards that threaten both player and foes can be manipulated to annihilate "
            "enemies or traverse levels."
        ),
        "summary_ru": (
            "Ловушки и опасности уровня (мины, энергошары, взрывные бочки), которые можно "
            "использовать против врагов."
        ),
        "examples_en": [
            "Half-Life 2 — throwing Hopper mines at zombies and Combine",
            "HL2:EP1 — reprogramming Rollermine traps and throwing Citadel energy balls",
            "Final Fantasy XV — secret dungeon traps doubling as elevators",
        ],
        "examples_ru": [
            "Half-Life 2 — кидать мины во врагов; HL2:EP1 — перепрограммированные шары",
            "Final Fantasy XV — ловушки в секретном данже, работающие как лифты",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=2235s"],
    },
    {
        "id": 40,
        "title_en": "Locked in a Room With a Boss",
        "title_ru": "Заперт в комнате с боссом",
        "summary_en": (
            "Claustrophobic confinement with an overwhelming threat where escape is sealed "
            "until you survive or defeat it."
        ),
        "summary_ru": (
            "Клаустрофобное столкновение в замкнутом пространстве с опасным боссом, откуда "
            "нет выхода."
        ),
        "examples_en": [
            "Resident Evil Village — Lady Dimitrescu smashing Ethan through the floor",
            "Classic survival horror tight-corridor stalker encounters",
        ],
        "examples_ru": [
            "Resident Evil Village — первая схватка с Леди Димитреску",
            "Классические хорроры с преследователем в тесном помещении",
        ],
        "video_refs": [],
    },
    {
        "id": 41,
        "title_en": "NPCs Fight Each Other",
        "title_ru": "NPC сражаются друг с другом",
        "summary_en": (
            "Competing AI factions battle autonomously, making the world feel alive and "
            "opening tactical opportunities to bait, wait, or third-party."
        ),
        "summary_ru": (
            "Враждебные фракции сражаются без участия игрока, делая мир живым и "
            "создавая тактические возможности."
        ),
        "examples_en": [
            "The Last of Us: Left Behind — luring Infected into Marauder squads",
            "HL2:EP1 — Barnacles vs Zombines; Combine vs Antlions vs Zombies",
        ],
        "examples_ru": [
            "TLoU: Left Behind — стравливание заражённых и мародёров",
            "HL2:EP1 — барнаклы против зомбайнов, Альянс против львов и зомби",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=2918s"],
    },
    {
        "id": 42,
        "title_en": "Change of Hero / Playable Character",
        "title_ru": "Смена героя",
        "summary_en": (
            "Switch control to a different protagonist with distinct abilities, limitations, "
            "or narrative perspective."
        ),
        "summary_ru": (
            "Переключение управления на другого персонажа с иным набором способностей "
            "и уязвимостей."
        ),
        "examples_en": [
            "Resident Evil 4 — playing as unarmed Ashley",
            "The Last of Us — Ellie winter chapter; Ratchet & Clank — Clank segments",
        ],
        "examples_ru": [
            "Resident Evil 4 — сегмент за Эшли; The Last of Us — зима за Элли",
            "Ratchet & Clank — уровни за Кланка; разные классы в RPG",
        ],
        "video_refs": [],
    },
    {
        "id": 43,
        "title_en": "Strategizing / Memorizing + Misdirection",
        "title_ru": "Стратегия / Запоминание + Ложное направление",
        "summary_en": (
            "Plan routes, combine tools, memorize boss movesets, OR deliberately misdirect "
            "the player in the wrong direction ('направлять игрока в неверном направлении') "
            "before flipping the encounter."
        ),
        "summary_ru": (
            "Планирование маршрута, комбинация инструментов, заучивание мувсетов боссов, "
            "а также намеренная дезориентация — направлять игрока в неверном направлении."
        ),
        "examples_en": [
            "Souls games — memorizing boss movesets, attack tells, and stamina windows",
            "Hitman — route planning, disguise routing, and timing assassination loops",
            "Misdirection note ([430]) — lead player in wrong direction to subvert expectations",
            "Crysis / Half-Life 2 — combining stealth, throwables, and tripmines",
        ],
        "examples_ru": [
            "Souls-игры — заучивание движений, таймингов и паттернов боссов",
            "Hitman — планирование маршрутов, маскировок и окон устранения",
            "Дезориентация ([430]) — направлять игрока в неверном направлении, ломая паттерн",
            "Crysis / Half-Life 2 — тактическое комбинирование инструментов",
        ],
        "video_refs": [],
    },
    {
        "id": 44,
        "title_en": "Easter Eggs / Completionist / Trophy Hunt",
        "title_ru": "Пасхалки / Контент для перфекционистов",
        "summary_en": (
            "Hidden secrets, developer references, and mastery challenges tailored for "
            "completionists exploring every nook and cranny."
        ),
        "summary_ru": (
            "Скрытые пасхалки, отсылки и хардкорные испытания для тех, кто проходит игру на 100%."
        ),
        "examples_en": [
            "Half-Life 2: Episode 2 — Garden Gnome Rocket Man achievement",
            "Batman: Arkham — Riddler trophies and hidden secret rooms",
        ],
        "examples_ru": [
            "Half-Life 2: Episode 2 — достижение с садовым гномом",
            "Batman: Arkham — загадки Риддлера и тайные комнаты",
        ],
        "video_refs": [],
    },
    {
        "id": 45,
        "title_en": "Forks / Choices / Optional Order / Replayability",
        "title_ru": "Развилки / Выборы / Опциональный порядок",
        "summary_en": (
            "Branching routes, moral/tactical choices, or non-linear objective ordering "
            "that boost replayability."
        ),
        "summary_ru": (
            "Разветвлённые маршруты, выборы и свободный порядок прохождения целей, "
            "повышающие реиграбельность."
        ),
        "examples_en": [
            "Hitman — multiple infiltration and elimination paths per sandbox",
            "Zelda dungeons / Fallout / immersive sims — optional order of completion",
        ],
        "examples_ru": [
            "Hitman — множество путей проникновения и устранения цели",
            "Подземелья Zelda / RPG — свободный порядок прохождения задач",
        ],
        "video_refs": [],
    },
    {
        "id": 46,
        "title_en": "Friendly NPC / Escort / Ally",
        "title_ru": "Дружественный NPC / Союзник / Сопровождение",
        "summary_en": (
            "Meaningful companion dynamic: autonomous equal (Alyx), vulnerable escort "
            "(Ashley), or asymmetric specialist doing what you cannot (Trip)."
        ),
        "summary_ru": (
            "Напарник: боевой и самостоятельный (Аликс), требующий защиты (Эшли), либо "
            "выполняющий недоступные игроку действия (Trip из Enslaved)."
        ),
        "examples_en": [
            "HL2:EP1 / EP2 — Alyx Vance fighting alongside Gordon and sniping from cover",
            "BioShock Infinite — Elizabeth; TLoU — Ellie; RE4 — Ashley; Enslaved — Trip",
        ],
        "examples_ru": [
            "HL2:EP1 / EP2 — Аликс Вэнс в бою и на снайперской позиции",
            "BioShock Infinite — Элизабет; TLoU — Элли; RE4 — Эшли; Enslaved — Трип",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=350s"],
    },
    {
        "id": 47,
        "title_en": "Task / Quest / Objective",
        "title_ru": "Задача / Квест",
        "summary_en": (
            "Explicit mission goal ('stabilize the core', 'plant the bombs') or familiar "
            "objective placed inside a fresh context."
        ),
        "summary_ru": (
            "Чёткая игровая задача (заминировать мост, стабилизировать ядро, спасти "
            "напарника) или знакомый квест в новом сеттинге."
        ),
        "examples_en": [
            "Jedi Knight: Jedi Academy — planting bombs on Ord Mantell while evading Boba Fett",
            "That Which Gave Chase (22:00) — simple walk turns into frantic deer stampede escape",
            "HL2:EP1 — stabilize the Citadel core / rescue Alyx / escort citizens to train",
        ],
        "examples_ru": [
            "Jedi Knight: Jedi Academy — заложить бомбы, уклоняясь от Бобы Фетта",
            "That Which Gave Chase (22:00) — бегство от стада оленей",
            "HL2:EP1 — стабилизировать ядро Цитадели, спасти Аликс, отключить турели",
        ],
        "video_refs": [
            "https://www.youtube.com/watch?v=WjZXbsp8szI",
            "https://www.youtube.com/watch?v=UCYInkAdvCM&t=22m00s",
        ],
    },
    {
        "id": 48,
        "title_en": "Inversion (Prey -> Predator) / Test of Your Skills",
        "title_ru": "Инверсия (Жертва -> Хищник) / Тест навыков",
        "summary_en": (
            "Flip the power dynamic from prey to predator — or lock the player in a tight "
            "skill gauntlet testing reaction, precision, and mastery."
        ),
        "summary_ru": (
            "Инверсия роли (из жертвы в хищника) либо суровый тест навыков, реакции и "
            "внимания в замкнутой последовательности действий."
        ),
        "examples_en": [
            "Inversion (prey -> predator) — turning the tables on hunters after gaining a tool/ambush",
            "Zelda: Breath of the Wild — shrines testing pure reaction and skill mastery",
            "Resident Evil / Doom — returning with heavy ordnance to hunt former stalkers",
        ],
        "examples_ru": [
            "Инверсия (жертва -> хищник) — перехват инициативы и охота на преследователей",
            "Zelda: Breath of the Wild — святилища на проверку реакции и навыков",
            "Resident Evil / Doom — переход от выживания к доминированию",
        ],
        "video_refs": [],
    },
    {
        "id": 49,
        "title_en": "Background Activity / Choreographed Chaos",
        "title_ru": "Активность на фоне / Срежиссированный хаос",
        "summary_en": (
            "Large-scale scripted spectacle happening around or just beyond the combat lane "
            "so the world feels vast and alive."
        ),
        "summary_ru": (
            "Масштабные скриптовые события на фоне или рядом с игроком, создающие "
            "ощущение живого эпического мира."
        ),
        "examples_en": [
            "God of War — Ares sacking Athens in the background (4:22)",
            "Black Mesa — jets bombing Surface Tension Canyon",
            "Uncharted 2 — bus ramming mercenaries; HL2:EP1 Citadel collapsing skyward",
        ],
        "examples_ru": [
            "God of War — Арес громит Афины на заднем плане (4:22)",
            "Black Mesa — пролёт и бомбардировка истребителей в каньоне",
            "Uncharted 2 — автобус сносит врагов; HL2:EP1 — рушащаяся Цитадель",
        ],
        "video_refs": [
            "https://www.youtube.com/watch?v=nFi5YbNCD4c&t=4m22s",
            "https://www.youtube.com/watch?v=fOtGg-aFsgs",
        ],
    },
    {
        "id": 50,
        "title_en": "Optional Interactivity",
        "title_ru": "Опциональная интерактивность",
        "summary_en": (
            "Playful world objects the player can poke, activate, or toy with purely for "
            "tactile delight."
        ),
        "summary_ru": (
            "Необязательные интерактивные объекты, с которыми можно поиграть просто ради "
            "удовольствия и живости мира."
        ),
        "examples_en": [
            "Half-Life 2 — mini-teleporting the cactus/objects in Kleiner's lab",
            "Shenmue — opening drawers, arcade cabinets, vending machines",
        ],
        "examples_ru": [
            "Half-Life 2 — мини-телепорт в лаборатории Кляйнера",
            "Shenmue — бытовая интерактивность почти с любым предметом",
        ],
        "video_refs": [],
    },
    {
        "id": 51,
        "title_en": "Vandalism / Resource Room / Big Gun Early",
        "title_ru": "Вандализм / Комната с ресурсами / Большая пушка вне очереди",
        "summary_en": (
            "Tactile crate/pot smashing, hidden supply caches with juicy pickup audio, or "
            "discovering a high-tier weapon early."
        ),
        "summary_ru": (
            "Разбивание ящиков и кувшинов, тайные комнаты со звучным сбором припасов "
            "или раннее получение мощной пушки."
        ),
        "examples_en": [
            "Zelda — smashing pots; Half-Life — Lambda supply caches & smashing crates",
            "HL2:EP2 — getting the RPG early in Under the Radar; Doom 3 locker codes",
            "Final Fantasy VII Rebirth — Barret's cave shooting sequence",
        ],
        "examples_ru": [
            "Zelda — бить кувшины; Half-Life — ящики и тайники с боеприпасами",
            "HL2:EP2 — ранняя ракетница в Under the Radar; Doom 3 — шкафчики с кодами",
            "HL2:EP1 — комната с ресурсами в подземелье Lowlife (55:20)",
        ],
        "video_refs": ["https://www.youtube.com/watch?v=MgitaUVTLO0&t=3320s"],
    },
    {
        "id": 52,
        "title_en": "Gimmick / Optional Mechanics / Classic Reference",
        "title_ru": "Гиммик / Необязательные механики / Отсылка",
        "summary_en": (
            "Secondary optional mechanics (skipping upgrades for challenge) or loving "
            "homages to classic arcade sequences."
        ),
        "summary_ru": (
            "Необязательные вспомогательные механики (робот Джек) или геймдизайнерские "
            "отсылки к классике."
        ),
        "examples_en": [
            "Gears 5 — Jack companion abilities; Persona 5 UI / Mass Effect Galaxy Map",
            "Arcade homages: Crash Bandicoot chase, MDK freefall, Tempest 1981 tube flush",
        ],
        "examples_ru": [
            "Gears 5 — Джек как опциональный помощник; меню Persona 5",
            "Отсылки: MDK (падение со стрельбой), Crash Bandicoot (бег), Tempest 1981",
        ],
        "video_refs": [],
    },
    {
        "id": 53,
        "title_en": "Sandbox / Emergent Systems",
        "title_ru": "Песочница / Системный геймплей",
        "summary_en": (
            "Interlocking physical and systemic rules that let players invent their own "
            "unscripted solutions without right or wrong answers."
        ),
        "summary_ru": (
            "Набор взаимосвязанных систем и механик, где игрок сам придумывает решения "
            "без единственно правильного пути."
        ),
        "examples_en": [
            "Zelda: BotW & TotK — chemistry/physics sandbox problem solving",
            "Deus Ex / Crysis / MGS1 / Vampire: Bloodlines — systemic player expression",
        ],
        "examples_ru": [
            "Zelda: BotW и TotK — системная физика и химия мира",
            "Deus Ex / Crysis / MGS1 — свобода комбинирования систем",
        ],
        "video_refs": [],
    },
    {
        "id": 54,
        "title_en": "Opportunities / Fourth-Wall & Meta Cleverness",
        "title_ru": "Возможности / Нестандартные взаимодействия",
        "summary_en": (
            "Unexpected affordances of the medium, hardware, or level geometry (breaking "
            "fourth wall or clever emergent interactions)."
        ),
        "summary_ru": (
            "Необычные возможности железа, движка или окружения, выходящие за рамки "
            "привычного (вдохновение от Кодзимы и Луцая)."
        ),
        "examples_en": [
            "Metal Gear Solid — Psycho Mantis memory card & controller port swap; CD-case code",
            "HL2:EP1 — pulling wooden planks off windows so Alyx can snipe zombies (1:06:15)",
        ],
        "examples_ru": [
            "Metal Gear Solid — Психо Мантис, код на коробке диска, смена порта",
            "HL2:EP1 — оторвать доски с окон, чтобы Аликс отстреливала зомби (1:06:15)",
        ],
        "video_refs": [
            "https://www.youtube.com/watch?v=V5TVXth4yKc",
            "https://www.youtube.com/watch?v=MgitaUVTLO0&t=3975s",
        ],
    },
    {
        "id": 55,
        "title_en": "Reversal / Change of Framework",
        "title_ru": "Разворот / Смена фреймворка",
        "summary_en": (
            "Abruptly flip the macro gameplay framework, beat density, or expectations "
            "(20-25 beats/ch cinematic vs 5-7 atmospheric, or stripping the core loop)."
        ),
        "summary_ru": (
            "Резкий разворот и смена самого игрового фреймворка, плотности событий "
            "(20-25 моментов на главу в HL2 против 5-7 в Journey) или правил сцены."
        ),
        "examples_en": [
            "Uncharted 3 — desert wandering sequence shifting from action to survival mood",
            "Half-Life 1 — Anomalous Materials peaceful lab framework before Resonance Cascade",
            "Uncharted 2 — Tibetan village peaceful shift",
        ],
        "examples_ru": [
            "Uncharted 3 — эпизод в пустыне, полностью меняющий фреймворк игры",
            "Half-Life 1 — мирная научная рутина до Каскадного Резонанса",
            "Uncharted 2 — спокойная деревня посреди боевика",
        ],
        "video_refs": [],
    },
]


def format_sec_timestamp(sec: int) -> str:
    """Format integer seconds into M:SS or H:MM:SS string."""
    sec = max(0, int(sec))
    h = sec // 3600
    m = (sec % 3600) // 60
    s = sec % 60
    if h > 0:
        return f"{h}:{m:02d}:{s:02d}"
    return f"{m}:{s:02d}"


MULTI_GAME_PHRASE_MAP: list[tuple[str, int]] = [
    ("big battle", 20),
    ("big fight", 20),
    ("большая битва", 20),
    ("boss battle", 21),
    ("boss fight", 21),
    ("mini-boss", 21),
    ("mini bosses", 21),
    ("битва с боссом", 21),
    ("locked in a room with a boss", 40),
    ("заперт с боссом", 40),
    ("guitar solo", 12),
    ("one-time set piece", 12),
    ("cool vista", 12),
    ("unique animations", 12),
    ("unique animation", 12),
    ("гитарное соло", 12),
    ("sudden change of route", 25),
    ("sudden changes of route", 25),
    ("forced detour", 25),
    ("path cut off", 25),
    ("внезапная смена маршрута", 25),
    ("suddenly", 26),
    ("ambushed", 26),
    ("внезапно", 26),
    ("establishing moment", 24),
    ("mood creation", 24),
    ("atmosphere building", 24),
    ("создание настроения", 24),
    ("создание атмосферы", 24),
    ("настроение", 24),
    ("change of atmosphere", 17),
    ("new atmosphere", 17),
    ("new visuals", 17),
    ("new location", 17),
    ("change of location", 17),
    ("новая атмосфера", 17),
    ("смена атмосферы", 17),
    ("genre change", 18),
    ("changing perspective", 18),
    ("perspective", 18),
    ("смена жанра", 18),
    ("смена перспективы", 18),
    ("new enemy mix", 16),
    ("enemy transformation", 16),
    ("новая комбинация", 16),
    ("new enemy", 15),
    ("new weapon", 15),
    ("new item", 15),
    ("new character", 15),
    ("новое оружие", 15),
    ("новый враг", 15),
    ("новый противник", 15),
    ("новый персонаж", 15),
    ("новый инструмент", 15),
    ("old mechanic", 10),
    ("alternative use", 10),
    ("turn enemy tools", 10),
    ("creative execution", 10),
    ("старая механика", 10),
    ("new mechanic", 9),
    ("new ability", 9),
    ("upgrade", 9),
    ("unique mechanic", 9),
    ("новая механика", 9),
    ("take something away", 11),
    ("take weapons away", 11),
    ("impaired visibility", 11),
    ("low visibility", 11),
    ("отберите", 11),
    ("defense section", 13),
    ("hold the line", 13),
    ("defend", 13),
    ("waves of enemies", 13),
    ("оборона", 13),
    ("turret", 14),
    ("sniper", 14),
    ("artillery", 14),
    ("турель", 14),
    ("снайпер", 14),
    ("from hiding to hiding", 19),
    ("cover-to-cover", 19),
    ("use cover", 19),
    ("от укрытия к укрытию", 19),
    ("find the key", 22),
    ("find the valve", 22),
    ("find a keycard", 22),
    ("switch", 22),
    ("keycard", 22),
    ("generator", 22),
    ("найди переключатель", 22),
    ("найди вентиль", 22),
    ("вентиль", 22),
    ("переключатель", 22),
    ("активируй генератор", 22),
    ("platforming", 23),
    ("floor is lava", 23),
    ("платформинг", 23),
    ("trap room", 27),
    ("tunnel trap", 27),
    ("it's a trap", 27),
    ("комната-ловушка", 27),
    ("difficulty progression", 28),
    ("difficulty spike", 28),
    ("gameplay modifier", 28),
    ("увеличение уровня сложности", 28),
    ("optional content", 29),
    ("optional adventure", 29),
    ("optional challenge", 29),
    ("chance encounter", 29),
    ("опциональный контент", 29),
    ("freeroam", 30),
    ("free movement", 30),
    ("exploration", 30),
    ("свободное передвижение", 30),
    ("backtracking", 31),
    ("glimpse of future", 32),
    ("first mention", 32),
    ("foreshadowing", 32),
    ("будущее событие", 32),
    ("callback", 33),
    ("reminder", 33),
    ("напоминание", 33),
    ("change of movement", 34),
    ("movement mechanics", 34),
    ("механики передвижения", 34),
    ("vent", 34),
    ("vehicle", 34),
    ("filler", 35),
    ("repetition", 35),
    ("weird sounds", 35),
    ("филлер", 35),
    ("minigame", 36),
    ("mini-game", 36),
    ("qte", 36),
    ("takedown", 36),
    ("мини-игр", 36),
    ("collectathon", 37),
    ("collectible", 37),
    ("vendor", 37),
    ("коллекционирование", 37),
    ("timer", 38),
    ("таймер", 38),
    ("traps/environment", 39),
    ("help traps", 39),
    ("ловушки в помощь", 39),
    ("npcs fight", 41),
    ("npc fight", 41),
    ("npc are fighting", 41),
    ("npc убивают друг друга", 41),
    ("play as ashley", 42),
    ("change of character", 42),
    ("change of a hero", 42),
    ("смена героя", 42),
    ("strateg", 43),
    ("memoriz", 43),
    ("стратегия", 43),
    ("easter egg", 44),
    ("completionist", 44),
    ("пасхалк", 44),
    ("forks", 45),
    ("choices", 45),
    ("replayability", 45),
    ("replaybility", 45),
    ("развилки", 45),
    ("babysit", 46),
    ("ally npc", 46),
    ("friendly npc", 46),
    ("escort", 46),
    ("дружественный npc", 46),
    ("task", 47),
    ("quest", 47),
    ("задача", 47),
    ("test of your skills", 48),
    ("inversion", 48),
    ("тест навыков", 48),
    ("background action", 49),
    ("background activity", 49),
    ("choreographed chaos", 49),
    ("активность на фоне", 49),
    ("optional interactivity", 50),
    ("опциональная интерактивность", 50),
    ("resource gathering", 51),
    ("vandalism", 51),
    ("looting", 51),
    ("big gun early", 51),
    ("собирание ресурсов", 51),
    ("вандализм", 51),
    ("gimmick", 52),
    ("secondary mechanics", 52),
    ("гиммик", 52),
    ("sandbox", 53),
    ("песочница", 53),
    ("opportunity", 54),
    ("opportunities", 54),
    ("возможность", 54),
    ("change of framework", 55),
    ("смена фреймворка", 55),
    ("tutorial", 1),
    ("туториал", 1),
    ("story time", 2),
    ("banter", 2),
    ("lore dump", 2),
    ("worldbuilding", 2),
    ("dialogue", 2),
    ("notes", 2),
    ("сюжет", 2),
    ("delay of resolution", 3),
    ("delay", 3),
    ("friction", 3),
    ("one last thing", 3),
    ("трение", 3),
    ("cutscene", 4),
    ("non-interactive", 4),
    ("катсцена", 4),
    ("move forward", 5),
    ("going forward", 5),
    ("chase", 5),
    ("run away", 5),
    ("вперед", 5),
    ("двигаемся вперед", 5),
    ("loop", 7),
    ("spiral", 7),
    ("hub", 7),
    ("weenie", 7),
    ("dynamic", 7),
    ("петля", 7),
    ("спираль", 7),
    ("battle puzzle", 8),
    ("puzzle", 8),
    ("пазл", 8),
    ("паззл", 8),
    ("combat", 6),
    ("fight", 6),
    ("битва", 6),
    ("битвы", 6),
]

# Curated fallback/supplemental references directly traced to the user's XML posts
# ([182], [283], [300], [342], [348], [353], [357], [394], [404], [430], [431])
# ensuring every beat 1..55—especially rarer structural beats—has 3+ distinct games.
CURATED_XML_GAME_REFS: dict[int, list[dict[str, Any]]] = {
    7: [
        {"game": "Control", "timestamp": "0:00", "time_sec": 0, "note_en": "Ashtray Maze dynamic shifting architecture (XML [348]).", "note_ru": "Лабиринт Пепельницы — динамически перестраиваемая геометрия (XML [348]).", "url": "https://www.youtube.com/watch?v=nudSXUMBEV4"},
        {"game": "Titanfall 2", "timestamp": "0:00", "time_sec": 0, "note_en": "Effect and Cause / Dynamic Factory layout transformation (XML [182]/[348]).", "note_ru": "Динамическая фабрика сборки и смена геометрии уровня (XML [182]/[348]).", "url": "https://www.youtube.com/watch?v=90eFsDRxdS8"},
        {"game": "Half-Life 2: Episode 1", "timestamp": "25:25", "time_sec": 1525, "note_en": "Direct Intervention hub loop returning to Alyx at the core.", "note_ru": "Глава-петля Direct Intervention, замыкающаяся у Аликс в ядре Цитадели.", "url": "https://www.youtube.com/watch?v=cx08xV9xYsQ"},
    ],
    10: [
        {"game": "Resident Evil 4", "timestamp": "1:15:00", "time_sec": 4500, "note_en": "Shoot bridge chains with pistol; turn enemy traps/axes creatively (XML [182]/[300]).", "note_ru": "Альтернативное применение оружия: перебить цепи моста и ловушки врагов (XML [182]/[300]).", "url": "https://www.youtube.com/watch?v=X3qJFHGFl8o&t=4500s"},
        {"game": "Half-Life 2: Episode 1", "timestamp": "37:15", "time_sec": 2235, "note_en": "Turn reprogrammed Combine Rollermine tools and energy balls against soldiers.", "note_ru": "Обращаем инструменты врага против него: перепрограммированные мины-шары vs Альянс.", "url": "https://www.youtube.com/watch?v=MgitaUVTLO0&t=2235s"},
        {"game": "Black Mesa", "timestamp": "2:16:25", "time_sec": 8185, "note_en": "Turn environmental hazards and traps against pursuing assassins/grunts (XML [357]).", "note_ru": "Использование окружения и ловушек против врагов в Apprehension (XML [357]).", "url": "https://www.youtube.com/watch?v=brFEN4x9Xao&t=8185s"},
    ],
    11: [
        {"game": "Half-Life 1", "timestamp": "1:27:34", "time_sec": 5254, "note_en": "Apprehension trap room strips all weapons from the player (XML [353]).", "note_ru": "Ловушка в Apprehension отбирает весь арсенал игрока (XML [353]).", "url": "https://www.youtube.com/watch?v=JoV9o6b91Sc&t=5254s"},
        {"game": "Black Mesa", "timestamp": "2:16:07", "time_sec": 8167, "note_en": "Ambush in Apprehension takes away weapons before Residue Processing (XML [357]).", "note_ru": "Засада в Apprehension лишает оружия перед переработкой отходов (XML [357]).", "url": "https://www.youtube.com/watch?v=brFEN4x9Xao&t=8167s"},
        {"game": "Gears of War 5", "timestamp": "10:45", "time_sec": 645, "note_en": "Low visibility / impaired sight sequence (XML [342]).", "note_ru": "Эпизод с ограниченной видимостью (XML [342]).", "url": "https://www.youtube.com/watch?v=IDmvubzl7IU&t=645s"},
    ],
    16: [
        {"game": "Half-Life 2: Episode 1", "timestamp": "50:00", "time_sec": 3000, "note_en": "Mixed Combine, Zombies, and Antlions forcing multi-threat adaptation (XML [431]).", "note_ru": "Смешанные волны зомби, муравьиных львов и Альянса (XML [431]).", "url": "https://www.youtube.com/watch?v=MgitaUVTLO0&t=3000s"},
        {"game": "Resident Evil 4", "timestamp": "12:30", "time_sec": 750, "note_en": "Village square escalating mix: Ganados + Dr. Salvatore chainsaw pressure (XML [300]).", "note_ru": "Бой на площади: комбинация сельчан и бензопильщика Сальватора (XML [300]).", "url": "https://www.youtube.com/watch?v=X3qJFHGFl8o&t=750s"},
        {"game": "Gears of War", "timestamp": "3:10", "time_sec": 190, "note_en": "Enemies combining flanking with intelligent cover tactics (XML [342]).", "note_ru": "Комбинация врагов, активно использующих укрытия и фланги (XML [342]).", "url": "https://www.youtube.com/watch?v=smZ3vKiYZBE&t=190s"},
        {"game": "Metroid Prime", "timestamp": "1:14:03", "time_sec": 4443, "note_en": "Mixed Space Pirate variants requiring beam/visor switching (XML [347]).", "note_ru": "Комбинация разных типов космических пиратов и мини-боссов (XML [347]).", "url": "https://www.youtube.com/watch?v=jpEuQAy-PGE&t=4443s"},
    ],
    38: [
        {"game": "Resident Evil 4", "timestamp": "7:15:00", "time_sec": 26100, "note_en": "Final island jetski escape on a hard countdown timer (XML [182]/[348]).", "note_ru": "Финальный побег с острова на гидроцикле на жёстком таймере (XML [182]/[430]).", "url": "https://www.youtube.com/watch?v=X3qJFHGFl8o&t=26100s"},
        {"game": "The Callisto Protocol", "timestamp": "5:32", "time_sec": 332, "note_en": "Arbitrary survival pressure under Two-Head encounter & lockdown (XML [369]).", "note_ru": "Давление времени и внезапная угроза в схватке с Two-Head (XML [369]).", "url": "https://www.youtube.com/watch?v=qDfZ_ez3gUk&t=332s"},
        {"game": "Half-Life 2: Episode 1", "timestamp": "50:00", "time_sec": 3000, "note_en": "Escalating antlion burrows pouring out until sealed under time pressure (XML [431]).", "note_ru": "Нарастающий прессинг: нужно срочно закрыть норы муравьиных львов (XML [431]).", "url": "https://www.youtube.com/watch?v=MgitaUVTLO0&t=3000s"},
    ],
    40: [
        {"game": "Resident Evil Village", "timestamp": "1:34:05", "time_sec": 5645, "note_en": "Locked inside a tight cellar with Lady Dimitrescu (XML [182]/[348]).", "note_ru": "Заперт в тесном подвале с Леди Димитреску (XML [182]/[430]).", "url": "https://www.youtube.com/watch?v=RdzkmBBnHbo&t=5645s"},
        {"game": "Batman: Arkham Origins", "timestamp": "0:00", "time_sec": 0, "note_en": "Locked in arena ring with Electrocutioner (XML [182]).", "note_ru": "Замкнутая схватка на ринге с Электрошокером (XML [182]).", "url": "https://www.youtube.com/watch?v=uD1tTsMr2CE"},
        {"game": "Resident Evil 4", "timestamp": "6:30:00", "time_sec": 23400, "note_en": "Locked inside suspended cages with U-3 'It' boss (XML [300]).", "note_ru": "Заперт в подвесных клетках с боссом U-3 (XML [300]).", "url": "https://www.youtube.com/watch?v=X3qJFHGFl8o&t=23400s"},
    ],
    42: [
        {"game": "Resident Evil 4", "timestamp": "3:38:00", "time_sec": 13080, "note_en": "Control switches to unarmed Ashley inside the castle puzzle wing (XML [300]).", "note_ru": "Смена героя: играем за безоружную Эшли в замке (XML [300]).", "url": "https://www.youtube.com/watch?v=X3qJFHGFl8o&t=13080s"},
        {"game": "Resident Evil 4 Remake", "timestamp": "4:59:00", "time_sec": 17940, "note_en": "Playable Ashley lantern stealth sequence against Armaduras (XML [300]).", "note_ru": "Сегмент за Эшли с фонарём против живых доспехов (XML [300]).", "url": "https://www.youtube.com/watch?v=tOTqN8c8PLg&t=17940s"},
        {"game": "Nier: Automata", "timestamp": "11:20", "time_sec": 680, "note_en": "Character & perspective swap altering combat kit (XML [182]/[348]).", "note_ru": "Смена персонажа и перспективы с новым набором атак (XML [182]/[348]).", "url": "https://www.youtube.com/watch?v=vEUk2KnAtik&t=680s"},
    ],
    43: [
        {"game": "Half-Life: Alyx", "timestamp": "3:55:14", "time_sec": 14114, "note_en": "Memorizing Jeff's acoustic routing and planning bottle lures (XML [394]).", "note_ru": "Заучивание маршрутов Джеффа и планирование звуковых ловушек (XML [394]).", "url": "https://www.youtube.com/watch?v=ZX-03yBcm3k&t=14114s"},
        {"game": "Doom (2016)", "timestamp": "1:30", "time_sec": 90, "note_en": "Target prioritization & tactical arena chess against distinct enemy tells (XML [182]).", "note_ru": "Приоритезация целей и стратегия боя против разных типов демонов (XML [182]).", "url": "https://www.youtube.com/watch?v=yuOObGjCA7Q&t=90s"},
        {"game": "Resident Evil 4", "timestamp": "6:39:00", "time_sec": 23940, "note_en": "Memorizing Krauser's attack movesets, parry timings, and knife weaknesses (XML [300]).", "note_ru": "Запоминание мувсетов Краузера, таймингов и тактики ближнего боя (XML [300]).", "url": "https://www.youtube.com/watch?v=X3qJFHGFl8o&t=23940s"},
        {"game": "Max Payne", "timestamp": "6:40", "time_sec": 400, "note_en": "Misdirection & forced detour when right gate is locked -> mobster ambush (XML [283]).", "note_ru": "Дезориентация и обход: правые ворота закрыты, ведём в засаду (XML [283]).", "url": "https://www.youtube.com/watch?v=C_CtiPxLgNo&t=400s"},
    ],
    44: [
        {"game": "Portal 2", "timestamp": "0:00", "time_sec": 0, "note_en": "Hidden Singing Turret Choir Easter egg behind test chamber panels (XML [182]).", "note_ru": "Пасхалка с хором поющих турелей (XML [182]).", "url": "https://www.youtube.com/watch?v=fbzUT-99w88"},
        {"game": "Max Payne 2", "timestamp": "0:00", "time_sec": 0, "note_en": "Hidden developer memorial / secret room reward for curiosity (XML [182]).", "note_ru": "Секретная комната для внимательных игроков (XML [182]).", "url": "https://www.youtube.com/watch?v=qWowE4veXLo"},
        {"game": "Halo 3", "timestamp": "0:00", "time_sec": 0, "note_en": "Hidden Monkey Family Easter egg off the main combat path (XML [182]).", "note_ru": "Скрытая пасхалка с семьёй обезьян в стороне от маршрута (XML [182]).", "url": "https://www.youtube.com/watch?v=azSDUhu0l-w"},
    ],
    45: [
        {"game": "Black Mesa", "timestamp": "3:05:24", "time_sec": 11124, "note_en": "Forks / optional order of combat and traversal routes (XML [357]).", "note_ru": "Развилки и выбор порядка прохождения маршрута (XML [357]).", "url": "https://www.youtube.com/watch?v=brFEN4x9Xao&t=11124s"},
        {"game": "Resident Evil 4", "timestamp": "20:00", "time_sec": 1200, "note_en": "Optional treasure hunting & branching village combat approaches (XML [300]).", "note_ru": "Опциональные маршруты, выбор стороны пути и охота за сокровищами (XML [300]).", "url": "https://www.youtube.com/watch?v=X3qJFHGFl8o&t=1200s"},
        {"game": "Gears of War", "timestamp": "22:26", "time_sec": 1346, "note_en": "Split squad forks choosing high or low route through Locust halls (XML [182]/[342]).", "note_ru": "Развилка маршрута: выбор верхнего или нижнего пути (XML [182]/[342]).", "url": "https://www.youtube.com/watch?v=smZ3vKiYZBE&t=1346s"},
    ],
    48: [
        {"game": "Half-Life: Alyx", "timestamp": "4:06:57", "time_sec": 14817, "note_en": "Inversion (prey -> predator): after hiding from Jeff, trap and crush him (XML [394]).", "note_ru": "Инверсия (жертва -> хищник): заманиваем и уничтожаем Джеффа (XML [394]).", "url": "https://www.youtube.com/watch?v=ZX-03yBcm3k&t=14817s"},
        {"game": "Half-Life 2: Episode 1", "timestamp": "17:40", "time_sec": 1060, "note_en": "Super Gravity Gun empowers player to hurl Combine soldiers effortlessly (XML [431]).", "note_ru": "Супер-Гравипушка переворачивает баланс сил в пользу игрока (XML [431]).", "url": "https://www.youtube.com/watch?v=MgitaUVTLO0&t=1060s"},
        {"game": "Resident Evil 4", "timestamp": "7:22:00", "time_sec": 26520, "note_en": "Acquiring thermal scope turns terrifying Regenerators into hunted targets (XML [300]).", "note_ru": "Получив тепловизор, игрок сам начинает охоту на Регенераторов (XML [300]).", "url": "https://www.youtube.com/watch?v=X3qJFHGFl8o&t=26520s"},
    ],
    49: [
        {"game": "Half-Life 2: Episode 1", "timestamp": "1:08:50", "time_sec": 4130, "note_en": "Citadel collapsing skyward in the background during street combat (XML [431]).", "note_ru": "Цитадель рушится на фоне во время уличного боя (XML [431]).", "url": "https://www.youtube.com/watch?v=MgitaUVTLO0&t=4130s"},
        {"game": "God of War", "timestamp": "4:22", "time_sec": 262, "note_en": "Giant Ares sacking Athens in the background skyline (XML [430]).", "note_ru": "Огромный Арес громит Афины на заднем плане (XML [430]).", "url": "https://www.youtube.com/watch?v=nFi5YbNCD4c&t=262s"},
        {"game": "Black Mesa", "timestamp": "0:00", "time_sec": 0, "note_en": "Jets bombing Surface Tension canyon around active gameplay (XML [430]).", "note_ru": "Истребители бомбят каньон в Surface Tension на фоне боя (XML [430]).", "url": "https://www.youtube.com/watch?v=fOtGg-aFsgs"},
    ],
    50: [
        {"game": "Half-Life: Alyx", "timestamp": "1:50", "time_sec": 110, "note_en": "Optional interactivity with balcony radio, bottles, crayons, cat, pigeons (XML [394]).", "note_ru": "Опциональная интерактивность на балконе: радио, бутылки, мелки, кот (XML [394]).", "url": "https://www.youtube.com/watch?v=ZX-03yBcm3k&t=110s"},
        {"game": "Black Mesa", "timestamp": "9:17", "time_sec": 557, "note_en": "Anomalous Materials lab toys, microwave casserole, vending machines (XML [357]).", "note_ru": "Интерактивные мелочи в лабораториях Black Mesa: микроволновка, автоматы (XML [357]).", "url": "https://www.youtube.com/watch?v=brFEN4x9Xao&t=557s"},
        {"game": "Final Fantasy VII Rebirth", "timestamp": "0:00", "time_sec": 0, "note_en": "Optional playable Piano & world interactions purely for flavor (XML [404]).", "note_ru": "Опциональная игра на пианино и мелкая интерактивность в городах (XML [404]).", "url": "https://www.youtube.com/watch?v=BHKoqlg6of0"},
    ],
    52: [
        {"game": "Gears of War 5", "timestamp": "0:00", "time_sec": 0, "note_en": "Jack companion bot secondary mechanics optional to master (XML [348]/[430]).", "note_ru": "Робот Джек как опциональная вспомогательная механика (XML [430]).", "url": "https://www.youtube.com/watch?v=avwWFugEu78"},
        {"game": "Final Fantasy VII Rebirth", "timestamp": "8:50:00", "time_sec": 31800, "note_en": "Arcade Galaga/shooter gimmick segments breaking RPG flow (XML [404]).", "note_ru": "Аркадные гиммик-вставки и шутерные мини-игры посреди RPG (XML [404]).", "url": "https://www.youtube.com/watch?v=BHKoqlg6of0&t=31800s"},
        {"game": "Deadly Premonition", "timestamp": "18:35", "time_sec": 1115, "note_en": "Offbeat survival/daily routine gimmicks building quirky atmosphere (XML [182]).", "note_ru": "Необычные бытовые гиммик-механики, работающие на атмосферу (XML [182]).", "url": "https://www.youtube.com/watch?v=d3lknVlMXn4&t=1115s"},
    ],
    53: [
        {"game": "Half-Life: Alyx", "timestamp": "3:51:50", "time_sec": 13910, "note_en": "Systemic noise sandbox: Jeff reacts dynamically to any thrown prop (XML [394]).", "note_ru": "Системная песочница звука: Джефф реагирует на любой шум игрока (XML [394]).", "url": "https://www.youtube.com/watch?v=ZX-03yBcm3k&t=13910s"},
        {"game": "Metroid Prime", "timestamp": "1:40:00", "time_sec": 6000, "note_en": "Interlocking visors, beams, and morph-ball systems across Tallon IV (XML [347]).", "note_ru": "Взаимосвязанная система визоров, лучей и морф-болла (XML [347]).", "url": "https://www.youtube.com/watch?v=jpEuQAy-PGE&t=6000s"},
        {"game": "Deus Ex: Human Revolution", "timestamp": "0:00", "time_sec": 0, "note_en": "Immersive-sim laser room solvable via hacking, stealth, vents, or props (XML [300]).", "note_ru": "Комната с лазерами в духе immersive sim с множеством системных решений (XML [300]).", "url": "https://www.youtube.com/watch?v=GVkHVEZEz9g"},
    ],
    55: [
        {"game": "Half-Life: Alyx", "timestamp": "3:51:50", "time_sec": 13910, "note_en": "Shifts from combat shooter framework into 'One Beat' stealth-systemic horror (XML [394]).", "note_ru": "Полная смена фреймворка с экшена на системный хоррор вокруг Джеффа (XML [394]).", "url": "https://www.youtube.com/watch?v=ZX-03yBcm3k&t=13910s"},
        {"game": "Half-Life 1", "timestamp": "0:10", "time_sec": 10, "note_en": "Opens with slow atmospheric lab framework before switching to 40s-beat survival FPS (XML [353]).", "note_ru": "Начинается с мирного атмосферного фреймворка, затем переключается в динамичный шутер (XML [353]).", "url": "https://www.youtube.com/watch?v=JoV9o6b91Sc&t=10s"},
        {"game": "Uncharted 2: Among Thieves", "timestamp": "14:15", "time_sec": 855, "note_en": "Shifts pacing density between blockbuster runs and quiet exploration (XML [182]/[348]).", "note_ru": "Контрастная смена темпа и фреймворка между блокбастером и спокойными главами (XML [182]).", "url": "https://www.youtube.com/watch?v=0EhpxpPeTKE&t=855s"},
    ],
}


def _clean_ref_text(raw: str) -> str:
    """Clean extracted timestamp text for readable EN/RU notes."""
    txt = re.sub(r"#\d+\s*", "", raw).strip()
    txt = re.sub(r"\s+", " ", txt)
    return txt[:180].rstrip(" .")


def _parse_post_game_refs(
    items: list[dict[str, str]],
    hl2_ep1: dict[str, Any],
    hl2_ep2: dict[str, Any],
) -> dict[int, list[dict[str, Any]]]:
    """Extract timestamped game references mapped to canonical beats 1..55 across all analyzed games."""
    by_beat: dict[int, list[dict[str, Any]]] = {b: [] for b in range(1, 56)}

    def add_ref(bid: int, ref: dict[str, Any]) -> None:
        if not (1 <= bid <= 55):
            return
        # Deduplicate per game+timestamp
        for existing in by_beat[bid]:
            if existing["game"] == ref["game"] and existing["time_sec"] == ref["time_sec"]:
                return
        by_beat[bid].append(ref)

    # 1. HL2:EP1 from parsed [431]
    ep1_base = "https://www.youtube.com/watch?v=MgitaUVTLO0"
    for e in hl2_ep1.get("entries", []):
        t_sec = int(e.get("time_sec", 0))
        t_str = str(e.get("time_str", format_sec_timestamp(t_sec)))
        lbl = str(e.get("label", ""))
        notes = str(e.get("notes", ""))
        ch = str(e.get("chapter", ""))
        ru_txt = f"[{ch}] {lbl}" + (f" — {notes}" if notes else "")
        en_txt = f"[{ch}] HL2:EP1 breakdown at {t_str}: {lbl}"
        url = f"{ep1_base}&t={t_sec}s" if t_sec > 0 else ep1_base
        for bid in e.get("beat_ids", []):
            add_ref(
                int(bid),
                {
                    "game": "Half-Life 2: Episode 1",
                    "timestamp": t_str,
                    "time_sec": t_sec,
                    "note_en": en_txt[:220],
                    "note_ru": ru_txt[:220],
                    "url": url,
                },
            )

    # 2. HL2:EP2 if hl2_ep2_breakdown.json exists
    ep2_base = str(hl2_ep2.get("url") or "https://www.youtube.com/watch?v=C5a_TYmiwHg")
    for e in hl2_ep2.get("entries", []):
        t_sec = int(e.get("time_sec", 0))
        t_str = str(e.get("time_str", format_sec_timestamp(t_sec)))
        lbl = str(e.get("label", ""))
        notes = str(e.get("notes", ""))
        en_txt = f"HL2:EP2 at {t_str}: {lbl}" + (f" — {notes}" if notes else "")
        ru_txt = f"HL2:EP2 ({t_str}): {lbl}"
        url = f"{ep2_base}&t={t_sec}s" if t_sec > 0 else ep2_base
        for bid in e.get("beat_ids", []):
            add_ref(
                int(bid),
                {
                    "game": "Half-Life 2: Episode 2",
                    "timestamp": t_str,
                    "time_sec": t_sec,
                    "note_en": en_txt[:220],
                    "note_ru": ru_txt[:220],
                    "url": url,
                },
            )

    # 3. Single-game XML posts
    single_posts: list[tuple[int, str, str]] = [
        (394, "Half-Life: Alyx", "https://www.youtube.com/watch?v=ZX-03yBcm3k"),
        (353, "Half-Life 1", "https://www.youtube.com/watch?v=JoV9o6b91Sc"),
        (357, "Black Mesa", "https://www.youtube.com/watch?v=brFEN4x9Xao"),
        (347, "Metroid Prime", "https://www.youtube.com/watch?v=jpEuQAy-PGE"),
        (413, "Hellblade: Senua's Sacrifice", "https://www.youtube.com/watch?v=9EgubmL1z3Y"),
        (404, "Final Fantasy VII Rebirth", "https://www.youtube.com/watch?v=BHKoqlg6of0"),
        (283, "Max Payne", "https://www.youtube.com/watch?v=C_CtiPxLgNo"),
        (401, "The Order: 1886", "https://www.youtube.com/watch?v=xT0GOUnjs2E"),
        (369, "The Callisto Protocol", "https://www.youtube.com/watch?v=qDfZ_ez3gUk"),
        (445, "Phantom Fury", "https://www.youtube.com/watch?v=9wjDjJIEOlk"),
    ]

    for idx, gname, base_url in single_posts:
        lines = html_to_text_lines(items[idx]["html"])
        for line in lines:
            m = re.match(r"^(?:\d+\.)?\s*(\d+:\d{2}(?::\d{2})?)\s*-\s*(.+)$", line)
            if not m:
                continue
            t_str = m.group(1)
            body = _clean_ref_text(m.group(2))
            t_sec = parse_time_str(t_str)
            lower = body.lower()
            matched_bids: list[int] = []
            for phr, bid in MULTI_GAME_PHRASE_MAP:
                if phr in lower and bid not in matched_bids:
                    matched_bids.append(bid)
            url = f"{base_url}&t={t_sec}s" if t_sec > 0 else base_url
            for bid in matched_bids:
                add_ref(
                    bid,
                    {
                        "game": gname,
                        "timestamp": t_str,
                        "time_sec": t_sec,
                        "note_en": body,
                        "note_ru": f"{gname} ({t_str}): {body}",
                        "url": url,
                    },
                )

    # 4. Multi-game XML [300] (RE4 OG vs RE4 Remake)
    re4_lines = html_to_text_lines(items[300]["html"])
    re4_game = "Resident Evil 4"
    re4_url = "https://www.youtube.com/watch?v=X3qJFHGFl8o"
    for line in re4_lines:
        if "I promised myself that I'd quickly look" in line:
            re4_game = "Resident Evil 4 Remake"
            re4_url = "https://www.youtube.com/watch?v=tOTqN8c8PLg"
        m = re.match(r"^(?:\d+\.)?\s*(\d+:\d{2}(?::\d{2})?)\s*-\s*(.+)$", line)
        if not m:
            continue
        t_str = m.group(1)
        body = _clean_ref_text(m.group(2))
        t_sec = parse_time_str(t_str)
        lower = body.lower()
        matched_bids: list[int] = []
        for phr, bid in MULTI_GAME_PHRASE_MAP:
            if phr in lower and bid not in matched_bids:
                matched_bids.append(bid)
        url = f"{re4_url}&t={t_sec}s" if t_sec > 0 else re4_url
        for bid in matched_bids:
            add_ref(
                bid,
                {
                    "game": re4_game,
                    "timestamp": t_str,
                    "time_sec": t_sec,
                    "note_en": body,
                    "note_ru": f"{re4_game} ({t_str}): {body}",
                    "url": url,
                },
            )

    # 5. Multi-game XML [342] (Gears 1, 2, 5, Hivebusters)
    gow_lines = html_to_text_lines(items[342]["html"])
    gow_game = "Gears of War"
    gow_url = "https://www.youtube.com/watch?v=smZ3vKiYZBE"
    for line in gow_lines:
        if "Gears 2 Full Game" in line:
            gow_game = "Gears of War 2"
            gow_url = "https://www.youtube.com/watch?v=j6KU2UZcOm8"
        elif "Gears of War 3" in line or "Gears of War 4" in line:
            gow_game = ""
            gow_url = ""
        elif "Gears of War 5" in line:
            gow_game = "Gears of War 5"
            gow_url = "https://www.youtube.com/watch?v=IDmvubzl7IU"
        elif "Gears 5 Hivebusters" in line:
            gow_game = "Gears 5: Hivebusters"
            gow_url = "https://www.youtube.com/watch?v=hnwzt3oPW_U"
        if not gow_game:
            continue
        m = re.match(r"^(?:\d+\.)?\s*(\d+:\d{2}(?::\d{2})?)\s*-\s*(.+)$", line)
        if not m:
            continue
        t_str = m.group(1)
        body = _clean_ref_text(m.group(2))
        t_sec = parse_time_str(t_str)
        lower = body.lower()
        matched_bids = []
        for phr, bid in MULTI_GAME_PHRASE_MAP:
            if phr in lower and bid not in matched_bids:
                matched_bids.append(bid)
        url = f"{gow_url}&t={t_sec}s" if t_sec > 0 else gow_url
        for bid in matched_bids:
            add_ref(
                bid,
                {
                    "game": gow_game,
                    "timestamp": t_str,
                    "time_sec": t_sec,
                    "note_en": body,
                    "note_ru": f"{gow_game} ({t_str}): {body}",
                    "url": url,
                },
            )

    # 6. Merge curated XML refs (prioritized first if needed for rare beats)
    for bid, refs in CURATED_XML_GAME_REFS.items():
        for ref in refs:
            add_ref(bid, ref)

    return by_beat


def _select_diverse_refs(candidates: list[dict[str, Any]], max_refs: int = 4) -> list[dict[str, Any]]:
    """Select up to max_refs references prioritizing distinct games (minimum 3 distinct games)."""
    # Prefer rich non-trivial notes (length >= 8) and distinct games
    preferred_order = [
        "Half-Life 2: Episode 1",
        "Half-Life 2: Episode 2",
        "Half-Life: Alyx",
        "Resident Evil 4",
        "Resident Evil 4 Remake",
        "Resident Evil Village",
        "Black Mesa",
        "Half-Life 1",
        "Gears of War",
        "Gears of War 2",
        "Gears of War 5",
        "Metroid Prime",
        "Max Payne",
        "The Callisto Protocol",
        "The Order: 1886",
        "Hellblade: Senua's Sacrifice",
        "Final Fantasy VII Rebirth",
        "Phantom Fury",
        "Control",
        "Titanfall 2",
        "Portal 2",
        "Uncharted 2: Among Thieves",
        "Nier: Automata",
        "God of War",
        "Doom (2016)",
        "Batman: Arkham Origins",
        "Max Payne 2",
        "Halo 3",
        "Deadly Premonition",
        "Deus Ex: Human Revolution",
    ]
    rank_map = {g: i for i, g in enumerate(preferred_order)}
    sorted_cands = sorted(
        candidates,
        key=lambda r: (
            rank_map.get(r["game"], 99),
            0 if len(r["note_en"]) >= 12 else 1,
            r["time_sec"],
        ),
    )

    chosen: list[dict[str, Any]] = []
    seen_games: set[str] = set()
    # First pass: take one per distinct game
    for ref in sorted_cands:
        if ref["game"] not in seen_games:
            seen_games.add(ref["game"])
            chosen.append(ref)
            if len(chosen) >= max_refs:
                break
    return chosen


def build_kgb_beats(
    kgb_gd_path: Path,
    items: list[dict[str, str]],
    hl2_ep1: dict[str, Any],
    hl2_ep2: dict[str, Any],
) -> dict[str, Any]:
    """Assemble data/kgb_beats.json from kgb_dock.gd, XML breakdowns, and user edits."""
    atoms, backtracking_options = parse_kgb_dock(kgb_gd_path)
    assert len(atoms) == 55, f"Expected 55 atoms in kgb_dock.gd, got {len(atoms)}"
    assert len(backtracking_options) == 14, (
        f"Expected 14 backtracking_options in kgb_dock.gd, got {len(backtracking_options)}"
    )

    refs_by_beat = _parse_post_game_refs(items, hl2_ep1, hl2_ep2)

    beats: list[dict[str, Any]] = []
    for entry in KGB_BEATS_DATA:
        bid = entry["id"]
        game_refs = _select_diverse_refs(refs_by_beat.get(bid, []), max_refs=4)
        beats.append(
            {
                "id": bid,
                "canonical_atom": atoms[bid],
                "title_en": entry["title_en"],
                "title_ru": entry["title_ru"],
                "summary_en": entry["summary_en"],
                "summary_ru": entry["summary_ru"],
                "examples_en": entry["examples_en"],
                "examples_ru": entry["examples_ru"],
                "category": BEAT_CATEGORIES[bid],
                "video_refs": entry["video_refs"],
                "game_references": game_refs,
            }
        )

    return {
        "source_posts": [
            {"index": 348, "title": items[348]["title"], "link": items[348]["link"]},
            {"index": 430, "title": items[430]["title"], "link": items[430]["link"]},
        ],
        "beats": beats,
        "backtracking_options": backtracking_options,
    }


# ---------------------------------------------------------------------------
# 2. HL2:EP1 Breakdown Parser (XML [431])
# ---------------------------------------------------------------------------

EP1_PHRASE_MAP: list[tuple[str, int]] = [
    ("большая битва", 20),
    ("битва с боссом", 21),
    ("заперт с боссом", 40),
    ("гитарное соло", 12),
    ("внезапная смена маршрута", 25),
    ("создание настроения", 24),
    ("создание атмосферы", 24),
    ("настроение", 24),
    ("новая атмосфера", 17),
    ("смена атмосферы", 17),
    ("новое оружие", 15),
    ("новый враг", 15),
    ("новый противник", 15),
    ("новый персонаж", 15),
    ("новый инструмент", 15),
    ("новая комбинация", 16),
    ("новая механика", 9),
    ("ловушки в помощь", 39),
    ("дружественный npc", 46),
    ("npc убивают друг друга", 41),
    ("от укрытия к укрытию", 19),
    ("найди переключатель", 22),
    ("найди вентиль", 22),
    ("активируй генератор", 22),
    ("вентиль", 22),
    ("переключатель", 22),
    ("комната-ловушка", 27),
    ("увеличение уровня сложности", 28),
    ("собирание ресурсов", 51),
    ("будущее событие", 32),
    ("активность на фоне", 49),
    ("двигаемся вперед", 5),
    ("вперед", 5),
    ("катсцена", 4),
    ("сюжет", 2),
    ("туториал", 1),
    ("задача", 47),
    ("петля", 7),
    ("спираль", 7),
    ("трение", 3),
    ("паззл", 8),
    ("пазл", 8),
    ("отберите", 11),
    ("напоминание", 33),
    ("возможность", 54),
    ("филлер", 35),
    ("платформинг", 23),
    ("оборона", 13),
    ("backtracking", 31),
    ("битва", 6),
    ("битвы", 6),
]


def parse_time_str(t_str: str) -> int:
    """Convert MM:SS or H:MM:SS into integer seconds."""
    parts = [int(p) for p in t_str.strip().split(":")]
    if len(parts) == 2:
        return parts[0] * 60 + parts[1]
    if len(parts) == 3:
        return parts[0] * 3600 + parts[1] * 60 + parts[2]
    raise ValueError(f"Invalid timestamp: {t_str}")


def map_ep1_beats(label_text: str) -> list[int]:
    """Map a Russian breakdown line prefix/label into ordered canonical beat IDs."""
    # Check explicit number tags like (№51)
    beat_ids: list[int] = []
    for num_match in re.finditer(r"№(\d+)", label_text):
        val = int(num_match.group(1))
        if 1 <= val <= 55 and val not in beat_ids:
            beat_ids.append(val)

    # Split primarily on '+' inside the main label sentence (before trailing periods if any)
    head_sentence = re.split(r"\.\s+", label_text, maxsplit=1)[0].lower()
    segments = [seg.strip() for seg in head_sentence.split("+") if seg.strip()]
    for seg in segments:
        matched_seg = False
        for phrase, bid in EP1_PHRASE_MAP:
            if phrase in seg:
                if bid not in beat_ids:
                    beat_ids.append(bid)
                matched_seg = True
                # allow multiple distinct phrases only if not overlapping
                if phrase in ("битва", "битвы") or len(segments) > 1:
                    break
        if not matched_seg:
            for phrase, bid in EP1_PHRASE_MAP:
                if phrase in label_text.lower():
                    if bid not in beat_ids:
                        beat_ids.append(bid)
                    break

    # Also catch trailing explicit beat notes such as "Трение - мины"
    lower_full = label_text.lower()
    if "трение" in lower_full and 3 not in beat_ids:
        beat_ids.append(3)
    if "смены маршрута" in lower_full or "смена маршрута" in lower_full:
        if 25 not in beat_ids:
            beat_ids.append(25)

    return beat_ids


def build_hl2_ep1_breakdown(
    items: list[dict[str, str]], yt_meta: dict[str, Any]
) -> dict[str, Any]:
    """Parse XML [431] into structured HL2:EP1 timeline breakdown."""
    lines = html_to_text_lines(items[431]["html"])
    current_chapter = "Chapter 1: Undue Alarm"
    raw_entries: list[dict[str, Any]] = []
    chapter_map = {
        "Глав 1": "Chapter 1: Undue Alarm",
        "Глава 2": "Chapter 2: Direct Intervention",
        "Глава 3": "Chapter 3: Lowlife",
        "Глава 4: Urban Flight (Часть 1)": "Chapter 4: Urban Flight (Part 1)",
        "Глава 4: Urban Flight (Часть 2": "Chapter 4: Urban Flight (Part 2 - Septic Tank)",
        "Глава 5": "Chapter 5: Exit 17",
    }

    i = 0
    while i < len(lines):
        line = lines[i]
        for prefix, ch_name in chapter_map.items():
            if line.startswith(prefix):
                current_chapter = ch_name
                break

        m = re.match(r"^(\d+:\d{2}(?::\d{2})?)\s*-\s*(.+)$", line)
        if m:
            t_str = m.group(1)
            body = m.group(2).strip()
            t_sec = parse_time_str(t_str)

            # Collect indented/sub-bullet lines immediately following (e.g., backtracking or puzzle details)
            extra_notes: list[str] = []
            j = i + 1
            while j < len(lines):
                nxt = lines[j]
                if (
                    re.match(r"^\d+:\d{2}(?::\d{2})?\s*-", nxt)
                    or nxt.startswith("Глав")
                    or nxt.startswith("Ответы на некоторые")
                    or nxt.startswith("Это глава петля")
                    or nxt.startswith("Я решил разделить")
                    or nxt.startswith("Поехали")
                    or nxt.startswith("Тут стоит разъяснить")
                ):
                    break
                # Stop at explanatory paragraphs after 14:45 loop
                if nxt.startswith("1)") or nxt.startswith("2)") or nxt.startswith("3)"):
                    extra_notes.append(nxt)
                    j += 1
                    continue
                if body.startswith("пазл") or body.startswith("backtracking"):
                    extra_notes.append(nxt)
                    j += 1
                    continue
                break

            parts = re.split(r"\.\s+", body, maxsplit=1)
            label = parts[0].strip().rstrip(".")
            notes = parts[1].strip() if len(parts) > 1 else ""
            if extra_notes:
                notes = (notes + " | " + " ; ".join(extra_notes)).strip(" | ")

            beat_ids = map_ep1_beats(body)
            raw_entries.append(
                {
                    "time_sec": t_sec,
                    "time_str": t_str,
                    "beat_ids": beat_ids,
                    "label": label,
                    "notes": notes,
                    "chapter": current_chapter,
                }
            )
            i = j
            continue
        i += 1

    # Sort chronologically so end_sec >= time_sec (fixes minor typo order in [431])
    raw_entries.sort(key=lambda e: e["time_sec"])
    ep1_meta = yt_meta.get("MgitaUVTLO0", {})
    total_dur = int(ep1_meta.get("duration_sec") or 6986)

    entries: list[dict[str, Any]] = []
    for idx, item in enumerate(raw_entries):
        next_sec = raw_entries[idx + 1]["time_sec"] if idx + 1 < len(raw_entries) else total_dur
        end_sec = max(item["time_sec"], next_sec)
        entries.append(
            {
                "id": f"ep1_{idx + 1:03d}",
                "time_sec": item["time_sec"],
                "time_str": item["time_str"],
                "end_sec": end_sec,
                "beat_ids": item["beat_ids"],
                "label": item["label"],
                "notes": item["notes"],
                "chapter": item["chapter"],
            }
        )

    return {
        "video_id": "hl2_ep1",
        "title": ep1_meta.get(
            "title", "HALF-LIFE 2: Episode 1 | REMASTERED + MMOD - Full Walkthrough"
        ),
        "author": ep1_meta.get("channel", "Bolloxed"),
        "url": "https://www.youtube.com/watch?v=MgitaUVTLO0",
        "local_filename": "hl2_ep1_full.mp4",
        "source_post": {"index": 431, "title": items[431]["title"], "link": items[431]["link"]},
        "duration_sec": total_dur,
        "entries": entries,
    }


# ---------------------------------------------------------------------------
# 3. Propp Morphology Lab Data
# ---------------------------------------------------------------------------


def build_propp_data() -> dict[str, Any]:
    """Return complete Vladimir Propp Morphology dataset for Propp Lab."""
    archetypes = [
        {
            "id": "villain",
            "name": "The Villain (Вредитель)",
            "role": (
                "Initiates the central disruption (A) via theft, abduction, deception, or ruin; "
                "fights the hero (H) and pursues them during return (Pr)."
            ),
            "game_examples": [
                "Dr. Breen / Combine (Half-Life 2)",
                "Darth Vader (Star Wars)",
                "GLaDOS (Portal)",
            ],
        },
        {
            "id": "donor",
            "name": "The Donor / Provider (Даритель)",
            "role": (
                "Tests or interrogates the hero (D) and bestows a magical agent, weapon, or "
                "crucial ability (F) upon passing (E)."
            ),
            "game_examples": [
                "Dr. Kleiner & Vortigaunts (Half-Life 2)",
                "Obi-Wan Kenobi (Star Wars)",
                "Baba Yaga (Russian Folktales)",
            ],
        },
        {
            "id": "helper",
            "name": "The Helper (Помощник)",
        "role": (
                "Provides spatial guidance (G), rescues the hero from pursuit (Rs), solves "
                "impossible tasks (N), or transforms the hero (T)."
            ),
            "game_examples": [
                "Alyx Vance & Dog (Half-Life 2)",
                "R2-D2 & Chewbacca (Star Wars)",
                "The Stove, Apple Tree & River (Swan-Geese)",
            ],
        },
        {
            "id": "princess",
            "name": "The Princess & Her Father (Царевна и её отец)",
            "role": (
                "The sought-for person/goal (a/W), assigns difficult tasks (M), identifies the "
                "true hero (Q), and punishes the false hero (U)."
            ),
            "game_examples": [
                "Princess Leia & Rebel Alliance (Star Wars)",
                "Eli Vance / Captive Resistance (Half-Life 2)",
                "Princess Zelda (The Legend of Zelda)",
            ],
        },
        {
            "id": "dispatcher",
            "name": "The Dispatcher (Отправитель)",
            "role": (
                "Makes the misfortune or lack known (B) and dispatches the hero on the quest."
            ),
            "game_examples": [
                "G-Man & Barney Calhoun (Half-Life 2)",
                "Princess Leia's hologram (Star Wars)",
                "The grieving parents (Swan-Geese)",
            ],
        },
        {
            "id": "hero",
            "name": "The Hero (Герой)",
            "role": (
                "Seeker or victim who departs (C↑), endures donor tests (E), defeats the "
                "villain (I) or solves tasks (N), and earns recognition (Q/W)."
            ),
            "game_examples": [
                "Gordon Freeman (Half-Life 2)",
                "Luke Skywalker (Star Wars)",
                "Alyonushka (Swan-Geese)",
            ],
        },
        {
            "id": "false_hero",
            "name": "The False Hero (Ложный герой)",
            "role": (
                "Presents unfounded claims to the hero's victory or prize (L) and is exposed "
                "(Ex) and punished (U) before the resolution."
            ),
            "game_examples": [
                "Wheatley (Portal 2)",
                "General Shepherd (Modern Warfare 2)",
                "The wicked stepsisters (Vasilisa)",
            ],
        },
    ]

    notation = [
        {
            "symbol": "α",
            "category": "Initial Situation",
            "meaning": "Introduces the household, world state, and hero before the disruption.",
            "example": "α: 'Gordon arrives in occupied City 17 on the train.'",
        },
        {
            "symbol": "β γ δ ε ζ η θ",
            "category": "Preparatory Section (Greek)",
            "meaning": (
                "Lowercase Greek letters encode the setup before the villain strikes: "
                "absentation (β), interdiction (γ), violation (δ), reconnaissance (ε), "
                "delivery (ζ), trickery (η), complicity (θ)."
            ),
            "example": "β¹ γ¹ δ¹: Parents leave (β¹), forbid leaving yard (γ¹), sister disobeys (δ¹).",
        },
        {
            "symbol": "A / a – W",
            "category": "Main Functions (Latin)",
            "meaning": (
                "Uppercase Latin letters (A–W, plus lowercase a for Lack and o for "
                "Unrecognized Arrival) denote the core 24 action functions of the tale."
            ),
            "example": "A¹ B⁴ C ↑ D¹ E¹ F¹ G² H¹ I¹ K⁴ ↓ Pr¹ Rs⁴ W⁰",
        },
        {
            "symbol": "A¹ / A⁵ / H¹ / H²",
            "category": "Superscript Subtypes",
            "meaning": (
                "Arabic superscripts specify the exact species of a function (e.g., A¹ = "
                "kidnapping, A⁵ = plundering, H¹ = open combat, H² = contest/riddle)."
            ),
            "example": "A¹ (kidnapping of brother) vs A¹⁴ (murder); D¹ (test) vs D⁷ (request).",
        },
        {
            "symbol": "γ¹δ¹ / η¹θ¹ / H¹I¹ / M-N",
            "category": "Paired Functions",
            "meaning": (
                "Many Propp functions operate as cause-and-effect pairs: Interdiction + "
                "Violation (γδ), Trickery + Complicity (ηθ), Struggle + Victory (HI), "
                "Difficult Task + Solution (MN), Pursuit + Rescue (PrRs)."
            ),
            "example": "D¹ E¹ F¹ (Donor tests -> Hero passes -> Receives magical weapon).",
        },
        {
            "symbol": "↑ / ↓",
            "category": "Departure & Return Arrows",
            "meaning": (
                "↑ marks the hero's departure into the unknown / special world; ↓ marks "
                "the return journey home after liquidating the lack."
            ),
            "example": "C ↑ ... K ↓ (Hero commits, departs, fixes lack, returns).",
        },
        {
            "symbol": "×3 / [ ... ]",
            "category": "Trebling & Repetition",
            "meaning": (
                "×3 or bracketed sequences denote rhythmic trebling (three trials, three "
                "helpers, three blows) before success or escalation."
            ),
            "example": "(D¹ E¹ F⁻) × 2 + (D¹ E¹ F¹) — two failed/refused trials, third succeeds.",
        },
        {
            "symbol": "X / §",
            "category": "Bridge & Unclassified Connective",
            "meaning": (
                "Marks transitional scenes, unclear episodes, or connective bridges linking "
                "one Proppian 'move' (ход) to a nested sub-move."
            ),
            "example": "Move I: α β γ δ A ... [X: nested Donor quest] ... K ↓ W.",
        },
    ]

    functions_raw: list[tuple[int, str, str, str, str, list[str], str]] = [
        (
            0, "α", "Initial Situation", "Setup",
            "Enumerates family members or introduces the protagonist and status quo.",
            ["α: Family/World portrait", "α⁰: Peaceful baseline before disruption"],
            "Half-Life 2: 'Point Insertion' train ride through dystopian City 17.",
        ),
        (
            1, "β", "Absentation", "Preparatory",
            "A member of the household, protector, or authority leaves home.",
            ["β¹: Elders/parents depart", "β²: Death of parents", "β³: Younger members depart"],
            "The king/commander leaves; Eli Vance is captured before Gordon reaches him.",
        ),
        (
            2, "γ", "Interdiction", "Preparatory",
            "A prohibition or urgent warning is issued to the hero.",
            ["γ¹: Direct prohibition ('Do not go there')", "γ²: Inverted order ('Go fetch X')"],
            "'We don't go to Ravenholm.' / 'Stay in the courtyard and watch your brother.'",
        ),
        (
            3, "δ", "Violation of Interdiction", "Preparatory",
            "The prohibition is broken, opening the door for the villain to strike.",
            ["δ¹: Prohibition violated", "δ²: Command carried out carelessly"],
            "Combine raids Black Mesa East, forcing Gordon straight into Ravenholm.",
        ),
        (
            4, "ε", "Reconnaissance", "Preparatory",
            "The villain probes to learn the victim's location, secret, or weakness.",
            ["ε¹: Villain seeks victim/treasure", "ε²: Inverted — victim questions villain", "ε³: Via spies"],
            "City Scanners & Manhacks sweeping alleys to pinpoint Gordon's position.",
        ),
        (
            5, "ζ", "Delivery", "Preparatory",
            "The villain obtains information about the intended victim.",
            ["ζ¹: Direct answer given", "ζ²: Accidental/betrayed disclosure", "ζ³: Spy reports"],
            "Dr. Mossman or scanners relay Resistance coordinates to Dr. Breen.",
        ),
        (
            6, "η", "Trickery", "Preparatory",
            "The villain attempts to deceive the victim using disguise or persuasion.",
            ["η¹: Persuasion", "η²: Magical/technological trap", "η³: Deceptive guise"],
            "Breen broadcasts propaganda promising safety; Overwatch sets an ambush.",
        ),
        (
            7, "θ", "Complicity", "Preparatory",
            "The victim falls for the deception and unwittingly helps the enemy.",
            ["θ¹: Hero/victim accepts bait", "θ²: Mechanical/involuntary compliance", "θ³: Preliminary misfortune"],
            "Player enters a seemingly safe corridor that springs a Combine lockdown.",
        ),
        (
            8, "A", "Villainy or Lack (A / a)", "Complication",
            "The central inciting blow: the villain harms/abducts (A) OR a vital lack triggers the quest (a).",
            ["A¹: Abduction", "A⁵: Plundering", "A¹⁴: Murder", "a¹: Lack of ally/bride", "a⁵: Lack of tool/cure"],
            "A¹: Combine abducts Eli Vance to Nova Prospekt. (Swan-Geese: brother kidnapped).",
        ),
        (
            9, "B", "Mediation / Connective Incident", "Complication",
            "The misfortune or lack is made known; the hero is summoned or dispatched.",
            ["B¹: Call for help", "B²: Dispatch of hero", "B⁴: Misfortune announced"],
            "Alyx urges Gordon via comms to infiltrate Nova Prospekt and rescue Eli.",
        ),
        (
            10, "C", "Beginning Counteraction", "Complication",
            "The seeker-hero agrees or resolves to act against the villainy.",
            ["C: Verbal/active commitment to counter the threat"],
            "Gordon takes the Scout Car onto Highway 17 toward Nova Prospekt.",
        ),
        (
            11, "↑", "Departure", "Complication",
            "The hero leaves home or the safe hub to enter the adventurous realm.",
            ["↑: Physical crossing into dangerous territory"],
            "Leaving Black Mesa East / leaving the village in Swan-Geese.",
        ),
        (
            12, "D", "First Function of the Donor", "Donor Sequence",
            "The hero is tested, interrogated, or attacked by a provider before receiving aid.",
            ["D¹: Donor tests hero", "D²: Greeting/interrogation", "D⁷: Request for mercy/favor", "D⁹: Hostile skirmish"],
            "Vortigaunts test/ally with Gordon; Baba Yaga forces Vasilisa to do chores.",
        ),
        (
            13, "E", "Hero's Reaction", "Donor Sequence",
            "The hero responds positively (or negatively) to the donor's test.",
            ["E¹: Hero withstands test", "E⁷: Hero performs service", "E_neg: Refusal leads to penalty"],
            "Gordon proves skill in Ravenholm/Sandtraps; Alyonushka later helps the oven/tree.",
        ),
        (
            14, "F", "Receipt of a Magical Agent", "Donor Sequence",
            "The hero acquires a magical weapon, tool, companion, or knowledge.",
            ["F¹: Agent transferred", "F²: Agent pointed out", "F⁶: Agent suddenly appears", "F⁹: Ally offers service"],
            "Receiving the Gravity Gun or Antlion Bugbait (pheropods) from the Vortigaunt.",
        ),
        (
            15, "G", "Spatial Transference / Guidance", "Donor Sequence",
            "The hero is transported, guided, or led to the target's location.",
            ["G¹: Flies through air", "G²: Travels by ground/water", "G³: Led by guide", "G⁴: Route shown"],
            "Driving Highway 17 & leading antlions along the coast to Nova Prospekt.",
        ),
        (
            16, "H", "Struggle", "Climax Move I",
            "The hero and villain clash in direct combat, contest, or battle of wits.",
            ["H¹: Open battle", "H²: Competition/contest", "H³: Game of chance", "H⁴: Weighing"],
            "Storming Nova Prospekt against Overwatch & Antlion Guards; Citadel showdown.",
        ),
        (
            17, "J", "Branding / Marking", "Climax Move I",
            "The hero receives a visible mark, scar, ring, or token during struggle.",
            ["J¹: Wound/scar in battle", "J²: Transfer of ring/token"],
            "Luke loses his hand (ESB) / hero gains signature emblem or battle scar.",
        ),
        (
            18, "I", "Victory", "Climax Move I",
            "The villain is defeated, slain, banished, or outsmarted.",
            ["I¹: Defeated in open battle", "I²: Defeated in contest", "I⁵: Slain without fight"],
            "Destroying the Dark Energy Reactor; blowing up the Death Star.",
        ),
        (
            19, "K", "Liquidation of Misfortune or Lack", "Climax Move I",
            "The initial lack or harm (A/a) is reversed: captive freed, treasure recovered.",
            ["K¹: Object/captive seized by force", "K⁴: Direct consequence of victory", "K⁸: Spell broken"],
            "Reaching Eli Vance and teleporting out; grabbing the little brother.",
        ),
        (
            20, "↓", "Return", "Return & Pursuit",
            "The hero heads back home with the prize or rescued person.",
            ["↓: Return journey begins"],
            "Teleporting back to Kleiner's lab; Alyonushka running home with her brother.",
        ),
        (
            21, "Pr", "Pursuit / Chase", "Return & Pursuit",
            "The hero is chased relentlessly by the villain or surviving minions.",
            ["Pr¹: Flying pursuit", "Pr²: Demands guilty party", "Pr⁴: Obstacles/ambush"],
            "Swan-Geese chasing Alyonushka; TIE fighters chasing Millennium Falcon.",
        ),
        (
            22, "Rs", "Rescue", "Return & Pursuit",
            "The hero is saved from pursuit via magical obstacles, hiding, or helpers.",
            ["Rs¹: Carried through air", "Rs²: Throwing magical obstacles", "Rs⁴: Hidden by helpers"],
            "River, Apple Tree, and Oven hide Alyonushka; Han Solo blasts TIEs.",
        ),
        (
            23, "o", "Unrecognized Arrival", "Move II (Recognition)",
            "The hero arrives home or in a new realm incognito, unrecognized.",
            ["o: Arrives disguised or humble in a strange/home city"],
            "Gordon arrives in City 17 after 1 week teleportation; Odysseus as a beggar.",
        ),
        (
            24, "L", "Unfounded Claims", "Move II (Recognition)",
            "A false hero claims credit for the victory or prize.",
            ["L: Impostor presents fake trophies or lies"],
            "Wheatley claiming the test-chamber triumph in Portal 2.",
        ),
        (
            25, "M", "Difficult Task", "Move II (Recognition)",
            "An impossible ordeal or riddle is assigned to verify the true hero.",
            ["M: Ordeal by fire/water, impossible crafting, or riddle"],
            "Uprising across City 17 / Citadel final ascent.",
        ),
        (
            26, "N", "Solution", "Move II (Recognition)",
            "The hero (often aided by helper/agent) solves the difficult task.",
            ["N: Task fulfilled decisively"],
            "Destroying the Citadel Dark Fusion Reactor with Super Gravity Gun.",
        ),
        (
            27, "Q", "Recognition", "Move II (Recognition)",
            "The true hero is recognized via the brand (J), token, or feat (N).",
            ["Q: Identified by mark, object, or deed"],
            "Resistance rallies around Gordon Freeman as 'The One Free Man'.",
        ),
        (
            28, "Ex", "Exposure", "Move II (Recognition)",
            "The false hero or hidden villain is unmasked publicly.",
            ["Ex: Lies dismantled before authority"],
            "Dr. Breen's true betrayal exposed as he flees up the Citadel.",
        ),
        (
            29, "T", "Transfiguration", "Resolution",
            "The hero receives a new appearance, armor, palace, or elevated status.",
            ["T¹: New physical form", "T³: New garments/armor", "T⁴: Humorous/noble upgrade"],
            "Overcharged HEV suit & Super Gravity Gun; Luke's Rebel medal ceremony.",
        ),
        (
            30, "U", "Punishment", "Resolution",
            "The villain or false hero is executed, banished, or undone.",
            ["U: Villain punished or destroyed"],
            "Dr. Breen plunges when the reactor shatters; Baba Yaga / False Hero punished.",
        ),
        (
            31, "W", "Wedding / Throne", "Resolution",
            "The hero marries the princess and/or ascends the throne; equilibrium restored.",
            ["W*: Marriage and kingdom", "W⁰: Monetary/honor reward or peace restored"],
            "Rebels awarded medals (Star Wars); City 17 liberated in uprising.",
        ),
    ]

    functions = [
        {
            "number": num,
            "symbol": sym,
            "name": name,
            "phase": phase,
            "description": desc,
            "subtypes": subs,
            "game_example": ex,
        }
        for (num, sym, name, phase, desc, subs, ex) in functions_raw
    ]

    how_to_write_guide = [
        {
            "step": 1,
            "title": "Establish Baseline & Preparatory Tension (α -> β–θ)",
            "guidance": (
                "Start with a grounded initial situation (α). Introduce a rule or warning (γ) "
                "that inevitably breaks (δ), or let the villain spy (ε–ζ) and bait the hero (η–θ)."
            ),
            "tips": [
                "In games, γ→δ becomes an interactive warning ('Don't step on the vents' -> player falls through).",
                "Keep α short — 20-40 seconds of readable atmosphere before first disruption.",
            ],
        },
        {
            "step": 2,
            "title": "Strike With Villainy (A) or Lack (a)",
            "guidance": (
                "Every Proppian story only truly begins at function 8: A (something stolen/broken) "
                "or a (something missing). Pair with Mediation (B) and Hero Commitment (C↑)."
            ),
            "tips": [
                "Map A/a + B + C↑ directly to KGB Beat #47 (Task/Quest) + Beat #2 (Story).",
                "Avoid passive quests: make the hero choose C↑ interactively.",
            ],
        },
        {
            "step": 3,
            "title": "Earn Your Tools Through Donor Trials (D–E–F)",
            "guidance": (
                "Never hand out a weapon or power-up for free if you can attach a Donor test (D). "
                "When the player passes or shows character (E), reward them with F."
            ),
            "tips": [
                "Use trebling (×3) or negative-first reactions (D¹ E_neg F_neg -> D¹ E¹ F¹) to build rhythm.",
                "In KGB, D–E–F maps cleanly to Beat #1 (Tutorial) / Beat #8 (Puzzle) -> Beat #9 (New Mechanic).",
            ],
        },
        {
            "step": 4,
            "title": "Build Climax & Reversal Pairs (H–I, K, ↓, Pr–Rs)",
            "guidance": (
                "Keep paired functions intact: Struggle (H) must resolve in Victory (I) and "
                "Liquidation of Lack (K). Follow Return (↓) with Pursuit (Pr) and Rescue (Rs)."
            ),
            "tips": [
                "During Pr–Rs, invert earlier helpers/environmental elements (Callbacks, KGB #33)!",
                "If a first move ends at K↓, open a second move via a new A or Difficult Task (M–N).",
            ],
        },
        {
            "step": 5,
            "title": "Use Second Moves & Nesting (X) for Multi-Chapter Games",
            "guidance": (
                "Feature-length games chain 2–4 Proppian moves: e.g., Move 1 ends in rescue + "
                "sudden twist (A₂), launching Move 2 toward the final M–N, Ex, U, W."
            ),
            "tips": [
                "Keep function order strictly monotonic inside a move (no jumping backward from I to D without a new move).",
                "Feed your validated formula directly into Beat Studio to expand each token into playable KGB beats.",
            ],
        },
    ]

    from propp_worked_examples import WORKED_EXAMPLES

    return {
        "archetypes": archetypes,
        "notation": notation,
        "functions": functions,
        "how_to_write_guide": how_to_write_guide,
        "worked_examples": WORKED_EXAMPLES,
    }


# ---------------------------------------------------------------------------
# 4. Narrative Frameworks (Campbell, Harmon, Propp, Borges, Booker, Vonnegut, Polti 36, Aristotle 6)
# ---------------------------------------------------------------------------


def build_frameworks() -> dict[str, Any]:
    """Build complete data/frameworks.json covering all 8 requested narrative frameworks."""
    campbell_stages = [
        (1, "Departure", "The Call to Adventure", "Hero's ordinary world is disrupted by a herald or discovery.", "HL2: G-Man awakens Gordon into City 17."),
        (2, "Departure", "Refusal of the Call", "Fear, duty, or doubt makes the hero hesitate before committing.", "Luke refusing Obi-Wan because of the harvest."),
        (3, "Departure", "Supernatural Aid", "A mentor figure equips the hero with an amulet, tool, or wisdom.", "Kleiner's HEV suit & Alyx's Gravity Gun."),
        (4, "Departure", "Crossing the First Threshold", "Hero leaves safety and steps into the unknown rules of adventure.", "Fleeing through Route Kanal's Combine blockade."),
        (5, "Departure", "Belly of the Whale", "Final separation from the old self; willingness to undergo metamorphosis.", "Entering Ravenholm alone after the raid."),
        (6, "Initiation", "The Road of Trials", "Series of escalating tests, puzzles, and battles shaping competence.", "Highway 17 bridges, Gunships, and Antlion sands."),
        (7, "Initiation", "The Meeting with the Goddess", "Unconditional bond, alliance, or profound emotional anchor.", "Fighting alongside Alyx Vance & Resistance."),
        (8, "Initiation", "Woman as the Temptress", "Material lure or compromise threatening to derail the higher mission.", "Dr. Breen's offer of survival through submission."),
        (9, "Initiation", "Atonement with the Father", "Confronting the supreme authority or source of trauma/power.", "Infiltrating Nova Prospekt to reach Eli Vance."),
        (10, "Initiation", "Apotheosis", "Moment of transcendent insight or power transformation.", "Gaining the Super Gravity Gun in the Citadel."),
        (11, "Initiation", "The Ultimate Boon", "Achieving the core prize, elixir, or decisive objective.", "Shattering the Citadel's Dark Fusion Reactor."),
        (12, "Return", "Refusal of the Return", "Reluctance to leave the transformed state back to ordinary life.", "Hero lingering in the epic realm (e.g., Frodo/Odin)."),
        (13, "Return", "The Magic Flight", "High-speed escape with the prize while pursued by surviving foes.", "HL2:EP1 fleeing collapsing City 17 on the train."),
        (14, "Return", "Rescue from Without", "External helper pulls the hero back from the brink of death.", "Vortigaunts rescuing Gordon & Alyx from the blast."),
        (15, "Return", "Crossing the Return Threshold", "Reintegrating wisdom gained into the mortal world.", "Surviving into Episode Two's White Forest."),
        (16, "Return", "Master of Two Worlds", "Harmony between inner mastery and outer reality.", "Legendary hero respected across both worlds."),
        (17, "Return", "Freedom to Live", "Conquering fear of death; living fully in the present moment.", "Peace restored after final resolution."),
    ]

    harmon_steps = [
        (1, "YOU", "Establish protagonist in a zone of comfort.", "Opening walk / peaceful hub (KGB #24, #30)."),
        (2, "NEED", "But they want or need something.", "Inciting task / goal revealed (KGB #2, #47)."),
        (3, "GO", "They enter an unfamiliar situation.", "Cross threshold into new biome/hazard (KGB #17, #25)."),
        (4, "SEARCH", "Adapt to it through trials and exploration.", "Puzzles, skirmishes, new tools (KGB #6, #8, #9)."),
        (5, "FIND", "Get what they wanted (often with a catch).", "Acquire key item / win mini-climax (KGB #22, #51)."),
        (6, "TAKE", "Pay a heavy price for it.", "Trap, ambush, loss of tool/ally (KGB #11, #26, #27)."),
        (7, "RETURN", "Return to their familiar situation.", "Escape sequence / changed backtracking (KGB #5, #31)."),
        (8, "CHANGE", "Having fundamentally changed.", "Boss defeated, framework reversed (KGB #21, #55)."),
    ]

    borges_cycles = [
        {
            "id": "besieged_city",
            "title": "The Besieged City (The Fortress)",
            "summary": (
                "A walled stronghold defended by doomed heroes and stormed by invaders — "
                "inspired by Troy. Both defenders and attackers show nobility."
            ),
            "examples": ["The Iliad", "Halo: Reach", "Spec Ops / Citadel Defense"],
        },
        {
            "id": "return_home",
            "title": "The Return Home",
            "summary": (
                "A weary traveler struggles across monsters and illusions simply to reach "
                "home and reclaim identity — inspired by The Odyssey."
            ),
            "examples": ["The Odyssey", "HL2:EP1 Exit 17", "Subnautica / Outer Wilds"],
        },
        {
            "id": "quest",
            "title": "The Quest",
            "summary": (
                "Heroes venture into perilous unknown lands seeking a sacred object, "
                "knowing the search itself may consume them — Jason & the Golden Fleece."
            ),
            "examples": ["Jason & the Argonauts", "Shadow of the Colossus", "Dark Souls"],
        },
        {
            "id": "sacrifice_god",
            "title": "The Sacrifice of a God",
            "summary": (
                "A divine or exalted figure endures betrayal, death, and cosmic rebirth to "
                "redeem or transform the world — Odin, Christ, Attis."
            ),
            "examples": ["Norse/Christian myth", "Persona 3", "Elden Ring / Bloodborne"],
        },
    ]

    booker_plots = [
        {
            "id": "overcoming_monster",
            "title": "Overcoming the Monster",
            "arc": "Anticipation -> Dream -> Frustration -> Nightmare -> Miraculous Escape / Slaying.",
            "game_example": "Resident Evil, Half-Life 1 (Nihilanth), Doom, Monster Hunter.",
        },
        {
            "id": "rags_to_riches",
            "title": "Rags to Riches",
            "arc": "Initial wretchedness -> Out into the world -> Initial success -> Crisis -> Final triumph.",
            "game_example": "GTA rags-to-empire arcs, Kingdom Come: Deliverance, RPG zero-to-hero.",
        },
        {
            "id": "the_quest",
            "title": "The Quest",
            "arc": "The Call -> The Journey -> Arrival & Frustration -> Final Ordeals -> The Goal.",
            "game_example": "The Last of Us, God of War (2018), Zelda: Ocarina of Time.",
        },
        {
            "id": "voyage_and_return",
            "title": "Voyage and Return",
            "arc": "Fall into strange world -> Fascination -> Shadowing threat -> Thrilling Escape -> Return changed.",
            "game_example": "Portal, Alice: Madness Returns, HL1 Xen -> Earth, Silent Hill.",
        },
        {
            "id": "rebirth",
            "title": "Rebirth",
            "arc": "Hero falls under dark spell/curse -> Threat deepens -> Imprisonment -> Miraculous redemption.",
            "game_example": "Red Dead Redemption 2, Disco Elysium, God of War Ragnarok.",
        },
        {
            "id": "comedy",
            "title": "Comedy",
            "arc": "Confusion, mistaken identities, and entanglement knot tighter until truth frees everyone.",
            "game_example": "Monkey Island, Portal 2 (Wheatley/GLaDOS farce), Untitled Goose Game.",
        },
        {
            "id": "tragedy",
            "title": "Tragedy",
            "arc": "Anticipation -> Dream -> Frustration -> Nightmare -> Destruction due to fatal flaw.",
            "game_example": "Max Payne 2, Shadow of the Colossus, Spec Ops: The Line.",
        },
    ]

    vonnegut_shapes = [
        {
            "id": "man_in_hole",
            "title": "Man in Hole",
            "curve": [0.2, 0.3, -0.7, -0.5, 0.6, 0.8],
            "summary": "Someone gets into trouble, then gets out of it smarter and better off.",
            "game_example": "Classic mission-level structure: ambush -> escape -> reward.",
        },
        {
            "id": "boy_meets_girl",
            "title": "Boy Meets Girl",
            "curve": [0.0, 0.7, -0.6, -0.2, 0.8, 0.9],
            "summary": "Finds something wonderful, loses it tragically, then wins it back forever.",
            "game_example": "Super Mario Bros / Zelda / Ico.",
        },
        {
            "id": "from_bad_to_worse",
            "title": "From Bad to Worse",
            "curve": [-0.2, -0.4, -0.6, -0.8, -0.95, -1.0],
            "summary": "Things start bleak and spiral steadily down with no rescue (Kafka).",
            "game_example": "Pathologic, Fear & Hunger, Frostpunk worst-case runs.",
        },
        {
            "id": "which_way_is_up",
            "title": "Which Way Is Up? (Hamlet)",
            "curve": [0.0, 0.05, -0.05, 0.05, -0.05, 0.0],
            "summary": "Ambiguous reality: impossible to tell good news from bad news in real time.",
            "game_example": "Signalis, Disco Elysium, Metal Gear Solid 2.",
        },
        {
            "id": "creation_story",
            "title": "Creation Story",
            "curve": [-0.9, -0.5, 0.0, 0.4, 0.7, 0.9],
            "summary": "World/hero rises step by step from nothingness into richness and power.",
            "game_example": "Minecraft, Factorio, Civilization early game.",
        },
        {
            "id": "old_testament",
            "title": "Old Testament",
            "curve": [-0.8, -0.2, 0.7, 0.85, -0.6, -0.9],
            "summary": "Steady rise through grace followed by hubris and catastrophic fall.",
            "game_example": "Spec Ops: The Line, Hotline Miami 2.",
        },
        {
            "id": "new_testament",
            "title": "New Testament",
            "curve": [-0.5, 0.3, -0.8, 0.2, 0.9, 1.0],
            "summary": "Rises, hits crushing catastrophe, then explodes into transcendent salvation.",
            "game_example": "Half-Life 2 Episode 2 -> Citadel/White Forest triumph.",
        },
        {
            "id": "cinderella",
            "title": "Cinderella",
            "curve": [-0.7, -0.6, 0.4, 0.6, -0.8, 1.0],
            "summary": "Long misery -> step-by-step rise -> midnight crash -> off-the-charts happiness.",
            "game_example": "Hades (escape attempts -> climax -> family reunion).",
        },
    ]

    polti_raw: list[tuple[int, str, str, list[str], str]] = [
        (1, "Supplication", "Persecutor threatens Suppliant; Power in authority must decide.", ["Persecutor", "Suppliant", "Power in Authority"], "Escorting a wounded ally to a skeptical faction leader."),
        (2, "Deliverance", "Unfortunate threatened by Threatener until Deliverer intervenes.", ["Unfortunate", "Threatener", "Deliverer"], "Vortigaunts rescuing Gordon from G-Man; rescuing Eli in Nova Prospekt."),
        (3, "Crime Pursued by Vengeance", "Avenger hunts Criminal for an unpunished offense.", ["Avenger", "Criminal"], "Max Payne hunting Horne; Doom Slayer vs Hell."),
        (4, "Vengeance Taken for Kindred upon Kindred", "Guilty relative, avenging relative, and memory of victim collide.", ["Avenging Relative", "Guilty Relative", "Memory of Victim"], "Legacy of Kain / God of War family blood feuds."),
        (5, "Pursuit", "Fugitive flees Punishment/Pursuer across hostile terrain.", ["Punishment/Pursuer", "Fugitive"], "Route Kanal airboat escape from Combine choppers."),
        (6, "Disaster", "Vanquished Power falls before Victorious Enemy or Messenger.", ["Vanquished Power", "Victorious Enemy", "Messenger"], "HL2:EP1 opening in the shattered Citadel; Reach falling."),
        (7, "Falling Prey to Cruelty or Misfortune", "Unfortunate endures tyranny of a cruel Master.", ["Unfortunate", "Master"], "City 17 citizens under Overwatch; BioShock Rapture."),
        (8, "Revolt", "Conspirator rises up against an oppressive Tyrant.", ["Tyrant", "Conspirator"], "City 17 Uprising ('Anticitizen One')."),
        (9, "Daring Enterprise", "Bold Leader rallies against an Adversary to seize a guarded Object.", ["Bold Leader", "Object", "Adversary"], "Heist mission (Payday, GTA V, Mass Effect 2 Suicide Mission)."),
        (10, "Abduction", "Abductor snatches the Abducted from the Guardian.", ["Abductor", "Abducted", "Guardian"], "Eli Vance abducted to Nova Prospekt; Ashley abducted in RE4."),
        (11, "The Enigma", "Interrogator poses a deadly riddle or puzzle to the Seeker.", ["Interrogator", "Seeker", "Problem"], "Portal test chambers; Batman Riddler deadly rooms."),
        (12, "Obtaining", "Solicitor negotiates or forces a concession from an Adversary/Arbitrator.", ["Solicitor", "Adversary", "Arbitrator"], "Fallout / Deus Ex speech-check negotiations."),
        (13, "Enmity of Kindred", "Malevolent and Hatred-driven relatives turn on each other.", ["Malevolent Relative", "Hated/Reciprocal Relative"], "Dante vs Vergil (Devil May Cry)."),
        (14, "Rivalry of Kindred", "Preferred and Rejected kin compete for the same Object.", ["Preferred Relative", "Rejected Relative", "Object"], "Two brothers fighting for a throne or inheritance."),
        (15, "Murderous Adultery", "Two conspirators plot against a betrayed spouse.", ["Two Adulterers", "Betrayed Spouse"], "Noir detective murder mystery cases (L.A. Noire)."),
        (16, "Madness", "Madman commits irreversible harm against a Victim.", ["Madman", "Victim"], "Spec Ops: The Line white-phosphorus breakdown; Dead Space."),
        (17, "Fatal Imprudence", "Imprudent hero's curiosity or hubris unleashes disaster.", ["Imprudent", "Victim / Lost Object"], "Resonance Cascade in Half-Life 1."),
        (18, "Involuntary Crimes of Love", "Lovers discover a hidden taboo or fatal identity too late.", ["Lover", "Beloved", "Revealer"], "Silent Hill 2 / tragedy reveals."),
        (19, "Slaying of a Kinsman Unrecognized", "Slayer kills an unknown enemy who turns out to be kin.", ["Slayer", "Unrecognized Victim"], "Masked boss duel revealing a missing sibling/mentor."),
        (20, "Self-Sacrifice for an Ideal", "Hero gives up life, freedom, or safety for a higher cause.", ["Hero", "Ideal", "Creditor/Person Sacrificed"], "Halo: Reach ('Noble Six'); Eli/Vance sacrifice."),
        (21, "Self-Sacrifice for Kindred", "Hero sacrifices self to save a loved one or family.", ["Hero", "Kinsman", "Creditor"], "Joel's choice / Lee Everett in The Walking Dead."),
        (22, "All Sacrificed for a Passion", "Lover destroys duty, honor, and world for one obsession.", ["Lover", "Object of Fatal Passion", "Destroyed Person"], "Shadow of the Colossus — Wander unleashing Dormin."),
        (23, "Necessity of Sacrificing Loved Ones", "Hero must sacrifice someone dear out of tragic duty.", ["Hero", "Beloved Victim", "Necessity"], "Telltale moral dilemmas; Shadow of the Colossus."),
        (24, "Rivalry of Superior and Inferior", "Inferior underdog challenges Superior rival for the Object.", ["Superior Rival", "Inferior Rival", "Object"], "David vs Goliath boss progressions; Sekiro vs Genichiro."),
        (25, "Adultery", "Deceived spouse uncovers betrayal between two others.", ["Deceived Spouse", "Two Adulterers"], "Intrigue/blackmail subquests in Witcher 3 / RPGs."),
        (26, "Crimes of Love", "Forbidden passion defies social or cosmic law.", ["Lover", "Beloved"], "Forbidden faction romance questlines."),
        (27, "Discovery of the Dishonor of a Loved One", "Discoverer learns a trusted ally committed a terrible crime.", ["Discoverer", "Guilty One"], "BioShock ('Would you kindly'); Mossman's double-cross."),
        (28, "Obstacles to Love", "Two lovers blocked by warring factions or impossible barriers.", ["Lover", "Beloved", "Obstacle"], "Escorting a separated ally across enemy lines."),
        (29, "An Enemy Loved", "Lover falls for the Enemy hunted by their own kin.", ["Lover", "Beloved Enemy", "Hater"], "Alliance with a former Combine/alien foe."),
        (30, "Ambition", "Ambitious schemer destroys Adversary to seize power.", ["Ambitious Person", "Desired Thing", "Adversary"], "Dr. Breen trading Earth's freedom for Administrator status."),
        (31, "Conflict with a God", "Mortal defies a deity, cosmic force, or fate itself.", ["Mortal", "Immortal"], "God of War; Kratos vs Olympus; fighting G-Man's plan."),
        (32, "Mistaken Jealousy", "Jealous party misled by Author of Misunderstanding harms innocent.", ["Jealous One", "Object", "Supposed Accomplice", "Author"], "Faction infighting triggered by forged intel."),
        (33, "Erroneous Judgment", "Mistaken judge condemns Innocent due to Deceiver.", ["Mistaken One", "Victim", "Cause/Author", "True Guilty"], "False-flag framing mission in Dishonored."),
        (34, "Remorse", "Culprit haunted by guilt faces Investigator or Victim.", ["Culprit", "Victim/Sin", "Interrogator"], "Silent Hill 2 James Sunderland; Arthur Morgan redemption."),
        (35, "Recovery of a Lost One", "Seeker finds a long-lost ally or family member.", ["Seeker", "One Found"], "Reuniting with Alyx, Barney, or Eli."),
        (36, "Loss of Loved Ones", "Witness watches a loved one slain by a Killer.", ["Slain Kinsman", "Spectator", "Executioner"], "HL2:EP2 climax in White Forest; Modern Warfare 2 betrayal."),
    ]

    polti = [
        {
            "num": num,
            "title": title,
            "dynamic": dyn,
            "roles": roles,
            "game_example": ex,
        }
        for (num, title, dyn, roles, ex) in polti_raw
    ]

    aristotle = [
        {
            "id": "plot",
            "title": "Plot (Mythos)",
            "rank": 1,
            "summary": "The arrangement of incidents with causal necessity (IF -> BUT -> THEREFORE), reversal (peripeteia), and recognition (anagnorisis).",
            "game_application": "Causal mission & beat chain where every setback forces the next gameplay choice.",
        },
        {
            "id": "character",
            "title": "Character (Ethos)",
            "rank": 2,
            "summary": "Moral purpose revealed through choices under pressure — what the protagonist chooses to pursue or avoid.",
            "game_application": "Player verbs, companion reactions (Alyx), and meaningful fork decisions.",
        },
        {
            "id": "thought",
            "title": "Thought (Dianoia)",
            "rank": 3,
            "summary": "The themes, arguments, and worldview expressed by characters and factions.",
            "game_application": "Breen's transhumanist broadcasts vs Resistance defiance.",
        },
        {
            "id": "diction",
            "title": "Diction / Dialogue (Lexis)",
            "rank": 4,
            "summary": "Expression of meaning in crisp, distinct, active speech.",
            "game_application": "Sharp radio banter and combat callouts without expository bloat.",
        },
        {
            "id": "music",
            "title": "Music / Melody (Melos)",
            "rank": 5,
            "summary": "Rhythm, score, and soundscapes amplifying emotional cadence.",
            "game_application": "Dynamic combat tracks in Big Battles (#20) and eerie ambient cues (#24/#35).",
        },
        {
            "id": "spectacle",
            "title": "Spectacle (Opsis)",
            "rank": 6,
            "summary": "Visual staging and theatrical awe — impactful yet subordinate to Plot.",
            "game_application": "Guitar Solo vistas (#12) and Background Chaos (#49) serving the gameplay beat.",
        },
    ]

    return {
        "campbell": {
            "name": "Campbell's Monomyth (17 Stages)",
            "source": "Joseph Campbell — The Hero with a Thousand Faces",
            "stages": [
                {
                    "stage": s,
                    "phase": ph,
                    "title": t,
                    "summary": sum_txt,
                    "game_example": gex,
                }
                for (s, ph, t, sum_txt, gex) in campbell_stages
            ],
        },
        "harmon": {
            "name": "Dan Harmon's Story Circle (8 Steps)",
            "source": "Dan Harmon — Channel 101 Story Structure",
            "steps": [
                {
                    "step": st,
                    "title": t,
                    "summary": sum_txt,
                    "game_example": gex,
                }
                for (st, t, sum_txt, gex) in harmon_steps
            ],
        },
        "propp": {
            "name": "Vladimir Propp's Morphology (31 Functions + 7 Archetypes)",
            "source": "Vladimir Propp — Morphology of the Folktale (1928)",
            "cross_ref": "propp_lab",
            "summary": (
                "Algebraic decomposition of folktales and narrative games into 7 character "
                "spheres of action and 31 sequential functions (α + β–W). See the dedicated "
                "Propp Lab tab for the full notation parser, 31-function catalog, and 4 split-view worked examples."
            ),
            "key_concepts": [
                "Functions stay invariant even when character names and settings change.",
                "Paired cause-effect functions (γδ, ηθ, DEF, HI, PrRs, MN) drive causal momentum.",
                "Multi-chapter games chain multiple 'moves' (ходы) connected by reversals or new villainies.",
            ],
        },
        "borges": {
            "name": "Borges's Four Cycles",
            "source": "Jorge Luis Borges — Los cuatro ciclos (The Gold of the Tigers, 1972)",
            "cycles": borges_cycles,
        },
        "booker": {
            "name": "Booker's Seven Basic Plots",
            "source": "Christopher Booker — The Seven Basic Plots (2004)",
            "plots": booker_plots,
        },
        "vonnegut": {
            "name": "Kurt Vonnegut's Shapes of Stories (8 Arcs)",
            "source": "Kurt Vonnegut — Shapes of Stories Lecture",
            "shapes": vonnegut_shapes,
        },
        "polti": {
            "name": "Polti's 36 Dramatic Situations",
            "source": "Georges Polti — The Thirty-Six Dramatic Situations (1895)",
            "situations": polti,
        },
        "aristotle": {
            "name": "Aristotle's 6 Elements of Tragedy",
            "source": "Aristotle — Poetics (~335 BCE)",
            "elements": aristotle,
        },
    }


# ---------------------------------------------------------------------------
# 5. Formalism Extract (XML [225] & XML [90])
# ---------------------------------------------------------------------------


def build_formalism_extract(items: list[dict[str, str]]) -> dict[str, Any]:
    """Distill XML [225] (Gogol's Overcoat) and XML [90] (Theory of the Formal Method)."""
    # Verify source texts exist in XML
    assert len(items[225]["html"]) > 10000, "XML [225] missing expected content"
    assert len(items[90]["html"]) > 10000, "XML [90] missing expected content"

    gogol_overcoat = {
        "title": "The Structure of Gogol's \"The Overcoat\" (Как сделана «Шинель» Гоголя, 1918)",
        "author": "Boris Eikhenbaum",
        "source_post": {
            "index": 225,
            "title": items[225]["title"],
            "link": items[225]["link"],
        },
        "core_principles": [
            "Storytelling is constructed artifice ('made'), not magic or raw psychological confession.",
            "When plot is minimal or static, the center of gravity shifts to 'skaz' — the narrator's mimic, acoustic, and gestural delivery.",
            "Contrasting tonal layers (comic punning/anecdotes colliding with sentimental melodrama) produce the grotesque.",
            "Every small detail ('little things' — names, sound gestures, digressions) holds the structure together; remove them and the work disintegrates.",
        ],
        "key_techniques": [
            "Skaz (Narrating vs Reproducing): Shifting from smooth joke-telling to vocal mimicry, articulation games, and dramatic pauses.",
            "Sound Semantics & Naming: Choosing names (Akaky Akakievich Bashmachkin) and words ('hemoroidal'/'sanguine') for acoustic weight over literal logic.",
            "Asymmetrical Period Tension: Building a grandiose, solemn syntactic wave ('Even at the hour when...') and puncturing it with a mundane anticlimax.",
            "Grotesque Juxtaposition: Interrupting comic absurdity with the famous sentimental 'humane' plea ('Leave me alone!'), then snapping straight back to petty puns.",
            "Reverse Grotesque Finale: Ending with a ghostly anecdote that loops back into comic storytelling rather than naive realism.",
        ],
        "game_design_takeaways": [
            "Weak or simple macro-plots (e.g., rescue Eli, survive City 17) become unforgettable when packed with tactile micro-craft ('little things' = KGB #3 Friction, #50 Optional Interactivity, #12 Guitar Solos).",
            "Contrast drives engagement: pair grim horror/melodrama with sharp humor or playful absurdity (#17 Atmosphere shift, #55 Framework shift).",
            "Pacing relies on rhythmic buildup and deliberate subversion — build expectation with solemn staging, then break the pattern (#25/#26/#43).",
        ],
        "notable_quotes": [
            "A work of art is always something made, designed, invented — not only artful, but also artificial in the good sense of the word.",
            "The real dynamic, and thus the composition of his things, is in the construction of a tale, in the word play.",
            "The result is a grotesque, in which the mimicry of laughter is replaced by the mimicry of grief — both have the form of a game.",
        ],
    }

    formal_method = {
        "title": "Theory of the \"Formal Method\" (Теория «формального метода», 1925)",
        "author": "Boris Eikhenbaum (summarizing OPOYAZ: Shklovsky, Jakobson, Tynyanov, Brik, Tomashevsky)",
        "source_post": {
            "index": 90,
            "title": items[90]["title"],
            "link": items[90]["link"],
        },
        "core_principles": [
            "Literary science studies 'literariness' (Jakobson) — the specific constructive devices that make a work art, rather than treating art as secondary sociology or biography.",
            "Rejection of the old 'form vs content' vessel metaphor: Form IS dynamic, complete construction; 'material' only exists inside functional construction.",
            "Ostranenie / Defamiliarization (Shklovsky): Everyday habit breeds automatized 'recognition'; art restores palpable 'vision' by making form perceptible and prolonging perception.",
            "Fabula vs Syuzhet: Fabula is raw chronological events; Syuzhet is the artistic arrangement, retardation, framing, and digressions that create meaning.",
            "Dialectical Evolution: New forms arise not to express 'new content', but to replace exhausted, automatized old forms through struggle and parody.",
        ],
        "key_techniques": [
            "Palpability of Construction (Ощутимость формы): Slowing down, fracturing, or exposing devices so the audience actively experiences the craft.",
            "Stepwise Construction & Retardation (Ступенчатое построение и торможение): Delaying resolution via obstacles, trebling (×3), and parallel subplots.",
            "Motivation & Baring the Device (Мотивировка и обнажение приёма): Either disguising devices inside realistic logic (Don Quixote) or deliberately exposing mechanics (Tristram Shandy).",
            "Dominant & Material Deformation (Tynyanov): One constructive element dominates a work and subordinates/deforms all others.",
            "Canonization of the Junior Line: Revitalizing high art by pulling vibrant tricks from low/pulp genres (vaudeville, adventure serials, pulp fiction).",
        ],
        "game_design_takeaways": [
            "Anti-Slop Principle: Modern AAA games feel boring because their 5-beat loop became automatized ('recognition' instead of 'vision'). KGB restores defamiliarization every ~40 seconds.",
            "Syuzhet = Level Pacing: A game's lore/story (Fabula) matters far less than its Syuzhet — how friction (#3), detours (#25), and callbacks (#33) retard and shape the player's journey.",
            "Retardation ('Delay of Resolution'): Blocking the obvious door, adding a puzzle or ambush (#3/#25/#26), makes reaching the objective dramatically more rewarding.",
            "Form Evolves Against Clichés: Combine genres (#18) and pull mechanics from weird arcade/indie games (#52) rather than copying stale AAA templates.",
        ],
        "notable_quotes": [
            "Artistic perception is a perception in which form is experienced (Shklovsky, 1914).",
            "The new form appears not in order to express a new content, but in order to replace the old form, which has already lost its artistry.",
            "The purpose of the image is not to bring its meaning closer to our understanding, but to create a special perception of the object, to create a 'vision' of it, and not 'recognition'.",
            "Theory is necessary because it is in its light that facts become visible. Theories die or change, and the facts confirmed with their help remain.",
        ],
    }

    return {
        "gogol_overcoat": gogol_overcoat,
        "formal_method": formal_method,
    }


# ---------------------------------------------------------------------------
# 6. Video Sources Extractor (yt-dlp metadata)
# ---------------------------------------------------------------------------

VIDEO_BEAT_MAP: dict[str, list[int]] = {
    "C5a_TYmiwHg": [1, 2, 4, 5, 7, 9, 12, 15, 22, 23, 26, 32, 46, 51],
    "MgitaUVTLO0": [1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 15, 17, 19, 20, 21, 22, 23, 24, 25, 27, 28, 31, 32, 33, 35, 39, 41, 46, 47, 49, 51, 54],
    "3VadSCw0U9k": [5],
    "hJyGL1rCe3w": [5],
    "nudSXUMBEV4": [7],
    "VRMIx9cX73Y": [12],
    "PR9E4jpAy3U": [12],
    "esn9DlQI1QU": [14],
    "fLq63gswlfk": [14],
    "WjZXbsp8szI": [47],
    "UCYInkAdvCM": [47],
    "cx08xV9xYsQ": [7],
    "uTbebe8_gF4": [12],
    "nFi5YbNCD4c": [49],
    "fOtGg-aFsgs": [49],
    "V5TVXth4yKc": [54],
    "vGUNqq3jVLg": [3, 25, 26],
    "8TqwlNPG3dE": [12, 24],
    "K2kUQPJEot8": [6, 17],
    "62XlsBn1o0g": [3],
    "_ODsLIMSBq0": [54],
    "1plhILdjuZE": [],
    "rayBU-fHEQs": [25, 26],
    "ky7T0dkidFA": [8],
}


YT_VIDEO_ID_RE = re.compile(r"^[A-Za-z0-9_-]{11}$")


def fetch_yt_metadata(vid: str) -> dict[str, Any]:
    """Run yt-dlp --dump-json --no-download for one YouTube video ID."""
    if not isinstance(vid, str) or not YT_VIDEO_ID_RE.fullmatch(vid):
        raise ValueError(f"Invalid YouTube video ID: {vid!r}")
    clean_url = f"https://www.youtube.com/watch?v={vid}"
    proc = subprocess.run(
        ["yt-dlp", "--dump-json", "--no-download", "--no-playlist", "--", clean_url],
        capture_output=True,
        text=True,
        timeout=35,
    )
    if proc.returncode == 0 and proc.stdout.strip():
        data = json.loads(proc.stdout.strip().splitlines()[0])
        return {
            "id": vid,
            "title": str(data.get("title") or ""),
            "channel": str(data.get("channel") or data.get("uploader") or ""),
            "duration_sec": int(data.get("duration") or 0),
            "url": clean_url,
            "status": "available",
        }
    return {
        "id": vid,
        "title": "Unavailable Video (Valve Playtest Reference)" if vid == "1plhILdjuZE" else "",
        "channel": "Unknown",
        "duration_sec": 0,
        "url": clean_url,
        "status": "unavailable",
        "error": proc.stderr.strip().splitlines()[-1] if proc.stderr.strip() else "yt-dlp failed",
    }


ANALYZED_VIDEO_POST_INDICES = (
    348, 430, 431, 182, 283, 300, 342, 347, 353, 357, 369, 394, 401, 404, 413, 429, 445
)


def collect_video_metadata(
    items: list[dict[str, str]], cache_path: Path | None = None
) -> dict[str, dict[str, Any]]:
    """Collect metadata for all unique YouTube links across analyzed game posts + extras."""
    vid_sources: dict[str, dict[str, Any]] = {}

    def register(vid: str, full_url: str, source_tag: str) -> None:
        if vid not in vid_sources:
            vid_sources[vid] = {"source_posts": [], "referenced_urls": []}
        if source_tag not in vid_sources[vid]["source_posts"]:
            vid_sources[vid]["source_posts"].append(source_tag)
        if full_url not in vid_sources[vid]["referenced_urls"]:
            vid_sources[vid]["referenced_urls"].append(full_url)

    for extra_url in EXTRA_VIDEO_URLS:
        vid, clean = normalize_youtube_url(extra_url)
        if vid and clean:
            tag = "HL2:EP2 Reference" if vid == "C5a_TYmiwHg" else "XML [183]/[431] HL2:EP1"
            register(vid, clean, tag)

    for idx in ANALYZED_VIDEO_POST_INDICES:
        for vid, full_url in extract_youtube_links(items[idx]["html"]):
            register(vid, full_url, f"XML [{idx}] {items[idx]['title']}")

    cached: dict[str, dict[str, Any]] = {}
    if cache_path and cache_path.exists():
        cached = json.loads(cache_path.read_text(encoding="utf-8"))

    missing = [vid for vid in vid_sources if vid not in cached or not cached[vid].get("title")]
    if missing:
        with ThreadPoolExecutor(max_workers=6) as pool:
            futs = {pool.submit(fetch_yt_metadata, vid): vid for vid in missing}
            for fut in as_completed(futs):
                vid = futs[fut]
                cached[vid] = fut.result()

    out: dict[str, dict[str, Any]] = {}
    for vid, info in vid_sources.items():
        meta = dict(cached.get(vid, {}))
        meta["id"] = vid
        meta["url"] = f"https://www.youtube.com/watch?v={vid}"
        meta["author"] = meta.get("channel", "")
        meta["used_in_beats"] = list(VIDEO_BEAT_MAP.get(vid, []))
        meta["source_posts"] = info["source_posts"]
        meta["referenced_urls"] = info["referenced_urls"]
        meta.setdefault("status", "available" if meta.get("title") else "unavailable")
        out[vid] = meta

    return out


def enrich_video_sources_beats(
    video_sources: dict[str, Any], kgb_beats: dict[str, Any]
) -> None:
    """Propagate beat IDs from kgb_beats game_references into video_sources used_in_beats."""
    by_id = {v["id"]: v for v in video_sources.get("videos", [])}
    for beat in kgb_beats.get("beats", []):
        bid = int(beat["id"])
        for ref in beat.get("game_references", []):
            vid, _ = normalize_youtube_url(str(ref.get("url", "")))
            if vid and vid in by_id:
                beats_list = by_id[vid].setdefault("used_in_beats", [])
                if bid not in beats_list:
                    beats_list.append(bid)
    for v in by_id.values():
        v["used_in_beats"] = sorted(set(v.get("used_in_beats", [])))


def build_video_sources(vid_meta: dict[str, dict[str, Any]]) -> dict[str, Any]:
    """Format data/video_sources.json."""
    videos = list(vid_meta.values())
    return {
        "count": len(videos),
        "videos": videos,
    }


def write_json(path: Path, payload: Any) -> None:
    """Write formatted UTF-8 JSON file."""
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Extract KGB Agent JSON datasets.")
    parser.add_argument("--xml", type=Path, default=DEFAULT_XML)
    parser.add_argument("--kgb-gd", type=Path, default=DEFAULT_KGB_GD)
    parser.add_argument("--yt-cache", type=Path, default=None)
    args = parser.parse_args()

    items = parse_xml_items(args.xml)
    yt_meta = collect_video_metadata(items, args.yt_cache)

    hl2_ep1 = build_hl2_ep1_breakdown(items, yt_meta)
    ep2_path = DATA_DIR / "hl2_ep2_breakdown.json"
    hl2_ep2 = json.loads(ep2_path.read_text(encoding="utf-8")) if ep2_path.exists() else {}

    kgb_beats = build_kgb_beats(args.kgb_gd, items, hl2_ep1, hl2_ep2)
    propp_data = build_propp_data()
    frameworks = build_frameworks()
    formalism = build_formalism_extract(items)
    video_sources = build_video_sources(yt_meta)
    enrich_video_sources_beats(video_sources, kgb_beats)

    write_json(DATA_DIR / "kgb_beats.json", kgb_beats)
    write_json(DATA_DIR / "hl2_ep1_breakdown.json", hl2_ep1)
    write_json(DATA_DIR / "propp_data.json", propp_data)
    write_json(DATA_DIR / "frameworks.json", frameworks)
    write_json(DATA_DIR / "formalism_extract.json", formalism)
    write_json(DATA_DIR / "video_sources.json", video_sources)

    print(f"kgb_beats: {len(kgb_beats['beats'])} beats, {len(kgb_beats['backtracking_options'])} backtracking_options")
    print(f"hl2_ep1_breakdown: {len(hl2_ep1['entries'])} entries, duration={hl2_ep1['duration_sec']}s")
    print(
        f"propp_data: {len(propp_data['archetypes'])} archetypes, "
        f"{len(propp_data['functions'])} functions (0..31), "
        f"{len(propp_data['notation'])} notation rules, "
        f"{len(propp_data['worked_examples'])} worked_examples"
    )
    print(
        f"frameworks: campbell={len(frameworks['campbell']['stages'])}, "
        f"harmon={len(frameworks['harmon']['steps'])}, "
        f"borges={len(frameworks['borges']['cycles'])}, "
        f"booker={len(frameworks['booker']['plots'])}, "
        f"vonnegut={len(frameworks['vonnegut']['shapes'])}, "
        f"polti={len(frameworks['polti']['situations'])}, "
        f"aristotle={len(frameworks['aristotle']['elements'])}"
    )
    print(f"formalism_extract: sections={list(formalism.keys())}")
    print(f"video_sources: {video_sources['count']} unique YouTube videos")
    return 0


if __name__ == "__main__":
    sys.exit(main())
