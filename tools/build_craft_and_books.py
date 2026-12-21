#!/usr/bin/env python3
"""Build and verify data/craft_lessons.json, data/book_boulevard.json, and assets/book_covers/."""

from __future__ import annotations

import argparse
import concurrent.futures
import io
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
import time
import urllib.parse
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any

import requests
from bs4 import BeautifulSoup
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_XML_PATH = Path("/home/dkd/Downloads/dannydetour.WordPress.2026-12-13.xml")
DEFAULT_GDRIVE_ID = "1Qod9nxVcKbmsHj1SxzlZ-3ufeDPiRdhXNPHFyYTkdCA"
def get_default_cache_dir() -> Path:
    """Return the per-user cache directory for kgb-agent tools."""
    xdg_cache = os.environ.get("XDG_CACHE_HOME", "").strip()
    base = Path(xdg_cache) if xdg_cache else (Path.home() / ".cache")
    return base / "kgb-agent"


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


DEFAULT_GDRIVE_CACHE = get_default_cache_dir() / "gdrive_book_boulevard.html"
CRAFT_JSON_PATH = REPO_ROOT / "data" / "craft_lessons.json"
BOOKS_JSON_PATH = REPO_ROOT / "data" / "book_boulevard.json"
COVERS_DIR = REPO_ROOT / "assets" / "book_covers"

HTTP_TIMEOUT = 8
MAX_WORKERS = 10
MIN_COVER_BYTES = 2048

USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
)

KNOWN_AUTHORS: dict[str, str] = {
    "robert mckee's story": "Robert McKee",
    "snoop": "Sam Gosling",
    "blood, sweat, and pixels": "Jason Schreier",
    "half-life 2: raising the bar": "David Hodgson",
    "reverse design": "Patrick Holleman",
    "проектирование виртуальных миров": "Михаил Кадиков",
    "masters of doom": "David Kushner",
    "poetics": "Aristotle",
    "sid meier's memoir!": "Sid Meier",
    "the power of full engagement": "Jim Loehr & Tony Schwartz",
    "a canticle for leibowitz": "Walter M. Miller Jr.",
    "i am legend": "Richard Matheson",
    "on the beach": "Nevil Shute",
    "infinite jest": "David Foster Wallace",
    "racing the beam": "Nick Montfort & Ian Bogost",
    "alien liaison": "Timothy Good",
    "the kingkiller chronicle": "Patrick Rothfuss",
    "the memory palace of matteo ricci": "Jonathan D. Spence",
    "convergence culture": "Henry Jenkins",
    "skeletons on the zahara": "Dean King",
    "save the cat": "Blake Snyder",
    "the grasshopper: games, life and utopia": "Bernard Suits",
    "composition (eyewitness art)": "Sarah Kent",
    "flow: the psychology of optimal experience": "Mihaly Csikszentmihalyi",
    "reality is broken": "Jane McGonigal",
    "creative visualization": "Shakti Gawain",
    "crucial conversation": "Kerry Patterson et al.",
    "the obstacle is the way": "Ryan Holiday",
    "mindset - the new psychology of success": "Carol S. Dweck",
    "the power of habit": "Charles Duhigg",
    "a game of birds and wolves": "Simon Parkin",
    "devops handbook": "Gene Kim et al.",
    "the phoenix project": "Gene Kim et al.",
    "the theory of constraints": "Eliyahu M. Goldratt",
    "lean software development": "Mary Poppendieck & Tom Poppendieck",
    "good to great": "Jim Collins",
    "super organism": "William J. Broad",
    "the timeless way of building": "Christopher Alexander",
    "difficult conversations": "Douglas Stone et al.",
    "the zen of creativity": "John Daido Loori",
    "the war of art": "Steven Pressfield",
    "the lean startup": "Eric Ries",
    "sprint": "Jake Knapp",
    "never split the difference": "Chris Voss",
    "the strength of weak ties": "Mark Granovetter",
    "blue ocean strategy": "W. Chan Kim & Renée Mauborgne",
    "things fall apart": "Chinua Achebe",
    "mythical man month": "Fred Brooks",
    "rapid development": "Steve McConnell",
    "agile game development with scrum": "Clinton Keith",
    "dynamics of software development": "Jim McCarthy",
    "don't think of an elephant": "George Lakoff",
    "the 7 habits of highly effective people": "Stephen R. Covey",
    "continuous delivery": "Jez Humble & David Farley",
    "the goal": "Eliyahu M. Goldratt",
    "the culture map": "Erin Meyer",
    "agile project management with kanban": "Eric Brechner",
    "zen and the art of motorcycle maintenance": "Robert M. Pirsig",
    "5 dysfunctions of a team": "Patrick Lencioni",
    "creativity inc.": "Ed Catmull",
    "paradox of choice": "Barry Schwartz",
    "video games have always been queer": "Bonnie Ruberg",
    "the no asshole rule": "Robert I. Sutton",
    "user story mapping": "Jeff Patton",
    "the power of moments": "Chip Heath & Dan Heath",
    "antifragile": "Nassim Nicholas Taleb",
    "waltzing with bears": "Tom DeMarco & Timothy Lister",
    "risk up front": "Adam Russell",
    "level up!": "Scott Rogers",
    "designing disney": "John Hench",
    "a theory of fun": "Raph Koster",
    "toxic geek masculinity": "Anastasia Salter & Bridget Blodgett",
    "the toxic meritocracy of videogames": "Christopher A. Paul",
    "12 elements of great managing": "Rodd Wagner & James K. Harter",
    "gaming masculinity": "Nicholas Taylor & Gerald Voorhees",
    "from good to great": "Jim Collins",
    "the advantage": "Patrick Lencioni",
    "information and the nature of reality": "Paul Davies & Niels Henrik Gregersen",
    "design your self": "Karin Hurt",
    "never check e-mail in the morning": "Julie Morgenstern",
    "innumeracy": "John Allen Paulos",
    "advertised mind": "Erik Du Plessis",
}

NON_BOOK_TITLES = {
    "goodreads already has a shelf",
    "community",
    "production",
    "game production",
    "business",
    "marketing",
    "postmortems",
    "the image of the city",
    "architecture and detail",
    "mirriam bellard",
    "website",
    "more books can be found on her website",
    "subreddit where people collect design documents and other info",
    "presskit example",
    "pitch decks",
    "game docs",
    "leveldesignbook",
    "world design",
    "библиотека левел дизайнера",
    "библиотека левел-дизайнера",
    "gamedev библиотека - более 150 книг для разработчиков игр",
    "pitch-deck template by rami ismail",
    "how to pitch your indie game",
    "level design compendium",
    "все (ну почти) полезные ссылки для игрового сценариста",
    "60 game marketing mistakes",
    "one page gdd",
    "полезные ссылки для левел-дизайнера",
    "инструменты гейм-дизайнера",
    "one beat sheet",
    "7 must-read books for game designers",
    "3 books all producers should read",
    "9 must-read psychology books for everyone working in games",
    "10 best books for game analysts",
    "how to write games for the internet without embarrassing yourself",
    "150 gd books to read",
    "scrum guide",
    "lean",
    "devops",
    "waterfall",
    "kaizen",
    "triz/ariz",
    "theory of constraints",
    "muda of mine",
    "killzone mercenary presentation by pete ellies",
    "25:47 , 48:19",
    "54:06",
    "the bible",
    "leading teams",
}

GDD_KEYWORDS = (
    "gdd",
    "bible",
    "design document",
    "design documents",
    "vision statement",
    "pitch",
    "script",
    "grand game plan",
    "race'n'chase",
    "high-level design",
    "valve handbook",
    "paleblood hunt",
    "beat sheet",
)


def slugify(text: str) -> str:
    """Return a clean lowercase filesystem slug."""
    s = text.lower().strip()
    translit = {
        "а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "yo",
        "ж": "zh", "з": "z", "и": "i", "й": "y", "к": "k", "л": "l", "м": "m",
        "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u",
        "ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch",
        "ъ": "", "ы": "y", "ь": "", "э": "e", "ю": "yu", "я": "ya",
    }
    out = []
    for ch in s:
        if ch in translit:
            out.append(translit[ch])
        elif ch.isalnum():
            out.append(ch)
        else:
            out.append("-")
    slug = re.sub(r"-+", "-", "".join(out)).strip("-")
    return slug[:64] or "entry"


def unwrap_google_url(href: str) -> str:
    """Unwrap Google Docs redirect links if present."""
    href = href.strip()
    if "google.com/url?" in href:
        parsed = urllib.parse.urlparse(href)
        qs = urllib.parse.parse_qs(parsed.query)
        if "q" in qs and qs["q"]:
            return qs["q"][0].strip()
    return href


def load_wp_item_html(xml_path: Path, post_id: str = "703") -> str:
    """Extract content:encoded HTML for WordPress item [202] (post_id 703)."""
    tree = ET.parse(xml_path)
    root = tree.getroot()
    ns = {
        "wp": "http://wordpress.org/export/1.2/",
        "content": "http://purl.org/rss/1.0/modules/content/",
    }
    for item in root.findall("./channel/item"):
        pid = item.findtext("wp:post_id", "", ns)
        title = item.findtext("title", "")
        if pid == post_id or "Book Boulevard" in title:
            return item.findtext("content:encoded", "", ns)
    raise RuntimeError(f"Post {post_id} not found in {xml_path}")


def validate_cache_file(cache_path: Path) -> os.stat_result | None:
    """Validate that cache_path is not a symlink and, if present, is a user-owned regular file."""
    if cache_path.is_symlink():
        raise ValueError(f"Refusing to use symlink cache file: {cache_path}")
    try:
        st = os.lstat(cache_path)
    except FileNotFoundError:
        return None
    if stat.S_ISLNK(st.st_mode):
        raise ValueError(f"Refusing to use symlink cache file: {cache_path}")
    if not stat.S_ISREG(st.st_mode):
        raise ValueError(f"Refusing to use non-regular cache file: {cache_path}")
    if hasattr(os, "getuid") and st.st_uid != os.getuid():
        raise PermissionError(f"Refusing to use cache file not owned by current user: {cache_path}")
    return st


def _read_verified_cache_text(cache_path: Path) -> str:
    """Read cache_path without following symlinks and verify ownership on the open descriptor."""
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
    fd = os.open(cache_path, flags)
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            raise ValueError(f"Refusing to use non-regular cache file: {cache_path}")
        if hasattr(os, "getuid") and st.st_uid != os.getuid():
            raise PermissionError(f"Refusing to use cache file not owned by current user: {cache_path}")
        with os.fdopen(fd, "r", encoding="utf-8", errors="replace") as f:
            fd = -1
            return f.read()
    finally:
        if fd >= 0:
            os.close(fd)


def load_gdrive_html(doc_id: str, cache_path: Path) -> str:
    """Load Google Drive doc HTML from cache or export via gdrive CLI."""
    st = validate_cache_file(cache_path)
    if st is not None and st.st_size > 1000:
        return _read_verified_cache_text(cache_path)

    parent = cache_path.parent
    if parent.is_symlink():
        raise ValueError(f"Refusing to use symlink cache directory: {parent}")
    if not parent.exists() or parent == DEFAULT_GDRIVE_CACHE.parent:
        ensure_private_cache_dir(parent)

    with tempfile.TemporaryDirectory(dir=parent, prefix=".gdrive_export_") as tmp_dir:
        tmp_export = Path(tmp_dir) / "export.html"
        cmd = [
            "gdrive", "readonly", "export", doc_id, str(tmp_export), "--format", "html"
        ]
        res = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if res.returncode != 0 or not tmp_export.exists():
            raise RuntimeError(f"gdrive export failed: {res.stderr.strip()}")
        validate_cache_file(tmp_export)
        try:
            os.chmod(tmp_export, 0o600)
        except OSError:
            pass
        validate_cache_file(cache_path)
        os.replace(tmp_export, cache_path)

    return _read_verified_cache_text(cache_path)


def collect_gdrive_urls(gdrive_html: str) -> set[str]:
    """Collect normalized URLs from the Google Drive HTML export."""
    soup = BeautifulSoup(gdrive_html, "html.parser")
    urls: set[str] = set()
    for a in soup.find_all("a"):
        href = unwrap_google_url(a.get("href", ""))
        if href.startswith("http"):
            urls.add(href)
    return urls


def clean_title_and_author(raw_text: str) -> tuple[str, str, str]:
    """Split raw entry text into (title, author, notes)."""
    text = re.sub(r"\s+", " ", raw_text).strip()
    # Remove trailing raw URLs in parentheses
    text_no_urls = re.sub(r"\(https?://[^)]+\)", "", text)
    text_no_urls = re.sub(r"https?://\S+", "", text_no_urls).strip()
    text_no_urls = re.sub(r"\(\s*\)", "", text_no_urls).strip(" ,;-")

    notes = ""
    # Extract parenthetical note if not part of known book title
    paren_matches = re.findall(r"\(([^)]+)\)", text_no_urls)
    if paren_matches:
        last_paren = paren_matches[-1].strip()
        if last_paren.lower() not in {"eyewitness art", "original fallout 3"}:
            notes = last_paren
            text_no_urls = re.sub(r"\(\s*" + re.escape(last_paren) + r"\s*\)", "", text_no_urls).strip(" .,;-")

    # Clean stray "( #2 )" or "( Internet Archive )" markers
    text_no_urls = re.sub(r"\(\s*(?:#\d+|Internet Archive|Short Version|free on his site|update|Video)\s*\)", "", text_no_urls, flags=re.I)
    text_no_urls = re.sub(r"\s+", " ", text_no_urls).strip(" .,;-")

    title = text_no_urls
    author = ""

    # Pattern: "Title by Author"
    m = re.match(r"^(.+?)\s+by\s+([A-ZА-Я][^()]+)$", title)
    if m and "write games" not in title.lower():
        title = m.group(1).strip()
        author = m.group(2).strip(" .")

    # Pattern: "Author's Title" (e.g. "Robert McKee's Story", "Umberto Eco's Foucault's Pendulum", "Tynan Sylvester's Designing games")
    if not author:
        m2 = re.match(r"^([A-Z][A-Za-z.\s]+?)'s\s+(.+)$", title)
        if m2 and m2.group(1).lower() not in {"sid meier", "scvngr"}:
            author = m2.group(1).strip()
            title = m2.group(2).strip()

    # Pattern: "Title, Author" (e.g. "Science of Fear, Daniel Gardner")
    if not author and "," in title:
        parts = [p.strip() for p in title.rsplit(",", 1)]
        if len(parts) == 2 and len(parts[1].split()) <= 3 and not any(w in parts[1].lower() for w in ("utopia", "substance")):
            if parts[0].lower() in {"science of fear", "innumeracy", "thanks for the feedback"}:
                title, author = parts[0], parts[1]

    # Known author lookup
    lookup_key = title.lower().strip()
    for k, v in KNOWN_AUTHORS.items():
        if lookup_key == k or lookup_key.startswith(k):
            if not author:
                author = v
            break

    if not title and raw_text.strip().startswith("http"):
        title = raw_text.strip()

    return title, author, notes


def classify_entry(title: str, url: str, section: str) -> str:
    """Classify entry into book | gdd | playlist | database | article | video."""
    tl = title.lower()
    ul = url.lower()
    sl = section.lower()

    if "playlist?list=" in ul:
        return "playlist"
    if "libraries and databases" in sl:
        return "database"
    if any(k in tl for k in GDD_KEYWORDS) or any(k in ul for k in ("/gdd", "design_doc", "doombible", "gameplan", "bioshock_pitch", "diablo_pitch", "grand-theft-auto.pdf")):
        return "gdd"
    if "youtube.com/watch" in ul or "vimeo.com/" in ul:
        if any(k in tl for k in ("tynan sylvester", "creative visualization", "quiet", "birds and wolves", "drive", "paradox of choice", "advertised mind", "user story mapping", "antifragile", "leading teams", "creativity inc", "zen and the art", "the bible", "the war of art", "the lean startup", "never split the difference", "things fall apart", "7 habits", "continuous delivery", "difficult conversations", "the culture map", "good to great", "super organism")):
            return "book"
        return "video"
    if "gamasutra" in sl or "dtf.ru" in ul or "gdcuffs.com" in ul or "howtomarketagame.com/60mm" in ul:
        return "article"
    if tl in NON_BOOK_TITLES:
        if "dtf.ru" in ul or "gamasutra" in ul:
            return "article"
        return "database" if "database" in tl or "library" in tl or "библиотека" in tl else "article"
    if "amazon." in ul or url == "" or any(k in sl for k in ("fallout", "bellard", "world of level", "killzone", "internet", "gdc picks", "other", "management")):
        if any(k in ul for k in ("scrumguides.org", "projectmanager.com", "ibm.com", "proclib.de", "altshuller.ru", "wikipedia.org", "wordpress.com", "michailolidis.gr")):
            return "article"
        return "book"
    return "article"


def extract_isbn_or_asin(url: str) -> str:
    """Extract ISBN-10 / ISBN-13 / ASIN from Amazon URL."""
    m = re.search(r"/(?:dp|gp/product)/([A-Z0-9]{10,13})(?:[/?]|$)", url)
    return m.group(1) if m else ""


def parse_wp_202(wp_html: str, gdrive_urls: set[str]) -> list[dict[str, Any]]:
    """Parse all entries from WP [202] preserving sections and nested items."""
    soup = BeautifulSoup(wp_html, "html.parser")
    entries: list[dict[str, Any]] = []
    current_section = "Intro & GDC Playlists"
    seen_keys: set[tuple[str, str]] = set()

    def add_entry(raw_text: str, links: list[tuple[str, str]], section: str) -> None:
        nonlocal entries
        # Skip pure timestamp/orphan fragment bullets like "54:06" or "25:47 , 48:19"
        stripped = re.sub(r"\s+", " ", raw_text).strip()
        if not stripped or re.fullmatch(r"[\d:,\s]+", stripped):
            return

        # Filter inline raw URLs if not in <a>
        inline_urls = re.findall(r"https?://[^\s<>()]+", stripped)
        if not links and inline_urls:
            links = [(stripped, u.rstrip(").,")) for u in inline_urls]

        # Pick primary URL (prefer Amazon or book PDF over YouTube GDC talk if both exist)
        primary_url = ""
        secondary: list[dict[str, Any]] = []
        if links:
            amazon_links = [(lbl, u) for lbl, u in links if "amazon." in u.lower()]
            if amazon_links:
                primary_lbl, primary_url = amazon_links[0]
                for lbl, u in links:
                    if u != primary_url:
                        secondary.append({"label": lbl, "original_url": u, "url": u})
            else:
                primary_lbl, primary_url = links[0]
                for lbl, u in links[1:]:
                    if u != primary_url:
                        secondary.append({"label": lbl, "original_url": u, "url": u})

        title, author, notes = clean_title_and_author(stripped)
        if not title:
            return
        # Skip non-item noise like "More books can be found on her website"
        if "more books can be found on her website" in title.lower():
            return

        # Clean specific known titles
        if title.startswith("Creative Visualization"):
            title = "Creative Visualization"
            notes = "GDC library pick (with author's personal commentary)"

        key = (title.lower(), primary_url)
        if key in seen_keys:
            return
        seen_keys.add(key)

        entry_type = classify_entry(title, primary_url, section)
        slug = slugify(title)
        # Ensure unique slug
        existing_slugs = {e["slug"] for e in entries}
        if slug in existing_slugs:
            idx = 2
            while f"{slug}-{idx}" in existing_slugs:
                idx += 1
            slug = f"{slug}-{idx}"

        all_item_urls = ([primary_url] if primary_url else []) + [s["original_url"] for s in secondary]
        in_gd = any(u in gdrive_urls for u in all_item_urls) if all_item_urls else True

        entries.append({
            "id": len(entries) + 1,
            "slug": slug,
            "title": title,
            "author": author,
            "section": section,
            "entry_type": entry_type,
            "notes": notes,
            "original_url": primary_url,
            "url": primary_url,
            "link_status": "no_url" if not primary_url else "pending",
            "http_code": 0,
            "status_detail": "no_url" if not primary_url else "",
            "secondary_urls": secondary,
            "isbn_or_asin": extract_isbn_or_asin(primary_url),
            "cover_path": "",
            "in_wp_202": True,
            "in_gdrive": in_gd,
        })

    # Walk top-level children of WP HTML
    for el in soup.find_all(["h2", "h3", "p", "ul", "ol"], recursive=False):
        pass

    # BeautifulSoup flattens top-level if comments are present; iterate elements in document order
    for el in soup.find_all(["h2", "h3", "p", "li"]):
        if el.name == "p" and el.find_parent("li"):
            continue
        if el.name in ("h2", "h3"):
            sec = el.get_text(" ", strip=True)
            if sec:
                current_section = sec
            continue
        if el.name == "p":
            txt = el.get_text(" ", strip=True)
            if not txt:
                continue
            low = txt.lower()
            if low.startswith("goodread") or "gdc videos" in low:
                current_section = "Intro & GDC Playlists"
                # Add Goodreads + 6 GDC playlists as explicit entries
                for a in el.find_all("a"):
                    lbl = a.get_text(" ", strip=True)
                    href = unwrap_google_url(a.get("href", ""))
                    full_lbl = f"GDC Playlist: {lbl}" if "playlist" in href else f"Goodreads: {lbl}"
                    add_entry(full_lbl, [(full_lbl, href)], current_section)
                continue
            if "mirriam bellard" in low or "miriam bellard" in low:
                current_section = "Recommended by Miriam Bellard"
                for a in el.find_all("a"):
                    add_entry("Miriam Bellard GDC Talk (World Design)", [("Miriam Bellard", unwrap_google_url(a.get("href", "")))], current_section)
                continue
            if txt.strip() == "My Addition":
                current_section = "My Addition (GDDs, Bibles & Books)"
                continue
            if "gamasutra recommends" in low:
                current_section = "Gamasutra Recommends"
                continue
            if "world of level design" in low:
                current_section = "World of Level Design"
                continue
            if "inspired fallout" in low:
                current_section = "Books that Inspired Fallout"
                continue
            if "how to write games for the internet" in low:
                current_section = "How to Write Games for the Internet"
                for a in el.find_all("a"):
                    add_entry(a.get_text(" ", strip=True), [(a.get_text(" ", strip=True), unwrap_google_url(a.get("href", "")))], current_section)
                continue
            if txt.strip() == "OTHER":
                current_section = "Other Picks"
                continue
            if low.startswith("management"):
                current_section = "Management & Production"
                for a in el.find_all("a"):
                    add_entry("Stress-Free Gamedev (GDC)", [(a.get_text(" ", strip=True), unwrap_google_url(a.get("href", "")))], current_section)
                continue
            if "killzone mercenary" in low:
                current_section = "Killzone Mercenary Presentation"
                for a in el.find_all("a"):
                    add_entry(a.get_text(" ", strip=True), [(a.get_text(" ", strip=True), unwrap_google_url(a.get("href", "")))], current_section)
                continue
            continue

        if el.name == "li":
            # Extract only direct text and direct links (not nested <ul>)
            clone = BeautifulSoup(str(el), "html.parser")
            for sub in clone.find_all(["ul", "ol"]):
                sub.decompose()
            direct_links = [
                (a.get_text(" ", strip=True), unwrap_google_url(a.get("href", "")))
                for a in clone.find_all("a")
                if unwrap_google_url(a.get("href", "")).startswith("http")
            ]
            raw_text = clone.get_text(" ", strip=True)
            add_entry(raw_text, direct_links, current_section)

    return entries


def check_single_url(session: requests.Session, url: str) -> tuple[str, int, str, str]:
    """Verify URL via HEAD/GET (timeout 8s, follow redirects); repair or Wayback-archive if dead."""
    if not url:
        return "no_url", 0, "", "no_url"

    def probe(target: str) -> tuple[int, str, str]:
        try:
            resp = session.head(target, timeout=HTTP_TIMEOUT, allow_redirects=True)
            code = resp.status_code
            final_url = resp.url
            if code in (400, 403, 405, 501) or code >= 500:
                resp.close()
                resp_g = session.get(target, timeout=HTTP_TIMEOUT, allow_redirects=True, stream=True)
                code = resp_g.status_code
                final_url = resp_g.url
                resp_g.close()
            return code, final_url, "ok"
        except requests.Timeout:
            return 0, target, "timeout"
        except requests.RequestException as exc:
            return 0, target, f"error:{type(exc).__name__}"

    # 1. Check original URL
    code, final_url, detail = probe(url)
    if 200 <= code < 400:
        if "gamasutra.com" in url.lower() and final_url.rstrip("/").endswith("/keyword/blogs"):
            return "unreachable", code, final_url, "redirected_to_generic_archive_index"
        status_detail = "redirected" if final_url != url else "ok"
        return "verified", code, final_url, status_detail

    # Distinguish Amazon bot-503 explicitly (never bypass bot gates)
    if "amazon." in url.lower() and code in (503, 403, 500):
        return "unreachable", code, final_url, "amazon_bot_503"

    # 2. Repair obvious encoding / known domain moves
    candidates: list[tuple[str, str]] = []
    if "%2525" in url or "%2520" in url:
        fixed = urllib.parse.unquote(urllib.parse.unquote(url))
        candidates.append((fixed, "repaired_double_encoding"))
    if "gamasutra.com" in url.lower():
        gd_url = re.sub(r"https?://(?:www\.)?gamasutra\.com", "https://www.gamedeveloper.com", url, flags=re.I)
        candidates.append((gd_url, "repaired_gamasutra_domain"))
    if url.startswith("http://"):
        candidates.append(("https://" + url[len("http://"):], "repaired_https"))

    for cand, repair_reason in candidates:
        c_code, c_final, _ = probe(cand)
        if 200 <= c_code < 400:
            return "repaired", c_code, c_final, repair_reason

    # 3. Wayback Machine availability API fallback for dead URLs (fast 4s timeout)
    try:
        wb_api = "https://archive.org/wayback/available"
        wb_resp = session.get(wb_api, params={"url": url}, timeout=4)
        if wb_resp.status_code == 200:
            data = wb_resp.json()
            closest = data.get("archived_snapshots", {}).get("closest", {})
            wb_url = closest.get("url", "")
            if closest.get("available") and wb_url:
                w_code, w_final, _ = probe(wb_url)
                if 200 <= w_code < 400:
                    return "archived", w_code, w_final, "wayback_archived"
    except requests.RequestException:
        pass

    return "unreachable", code, final_url, (f"http_{code}" if code else detail)


def validate_image_bytes(data: bytes) -> bytes | None:
    """Verify downloaded image is >2KB, non-placeholder, and readable as JPEG."""
    if len(data) < MIN_COVER_BYTES:
        return None
    try:
        img = Image.open(io.BytesIO(data))
        w, h = img.size
        if w < 80 or h < 100:
            return None
        rgb = img.convert("RGB")
        # Reject single-color blank placeholder tiles
        extrema = rgb.getextrema()
        if all(lo == hi for lo, hi in extrema):
            return None
        out = io.BytesIO()
        rgb.save(out, format="JPEG", quality=88)
        jpg_bytes = out.getvalue()
        if len(jpg_bytes) < MIN_COVER_BYTES:
            return None
        return jpg_bytes
    except Exception:
        return None


def fetch_book_cover(session: requests.Session, entry: dict[str, Any], covers_dir: Path) -> str:
    """Download a verified book cover into assets/book_covers/<slug>.jpg or return ''."""
    if entry.get("entry_type") != "book":
        return ""

    slug = entry["slug"]
    target_path = covers_dir / f"{slug}.jpg"
    res_path = f"res://assets/book_covers/{slug}.jpg"

    # Re-verify cached cover if already downloaded cleanly
    if target_path.exists() and target_path.stat().st_size >= MIN_COVER_BYTES:
        if validate_image_bytes(target_path.read_bytes()) is not None:
            return res_path

    def try_download(img_url: str, timeout: int = 6) -> bytes | None:
        if not img_url:
            return None
        if img_url.startswith("http://books.google.com"):
            img_url = img_url.replace("http://", "https://", 1)
        try:
            r = session.get(img_url, timeout=timeout)
            if r.status_code == 200:
                return validate_image_bytes(r.content)
        except requests.RequestException:
            pass
        return None

    def save_cover(jpg: bytes) -> str:
        target_path.write_bytes(jpg)
        return res_path

    isbn_or_asin = entry.get("isbn_or_asin", "")
    title = entry.get("title", "")
    author = entry.get("author", "")

    # 1. Direct ISBN / ASIN cover lookup (fast CDN + Open Library fallback)
    if isbn_or_asin:
        jpg = try_download(
            f"https://images-na.ssl-images-amazon.com/images/P/{isbn_or_asin}.01.LZZZZZZZ.jpg"
        )
        if jpg:
            return save_cover(jpg)

    is_isbn = bool(re.fullmatch(r"(?:\d{9}[\dX]|97[89]\d{10})", isbn_or_asin))
    if is_isbn:
        jpg = try_download(
            f"https://covers.openlibrary.org/b/isbn/{isbn_or_asin}-L.jpg?default=false",
            timeout=5,
        )
        if jpg:
            return save_cover(jpg)

    # 2. Apple Books (iTunes Search API) by title + author (fast, high-res covers)
    try:
        term = f"{title} {author}".strip()
        it_resp = session.get(
            "https://itunes.apple.com/search",
            params={"term": term, "media": "ebook", "limit": 3},
            timeout=6,
        )
        if it_resp.status_code == 200:
            for item in it_resp.json().get("results", []):
                art = item.get("artworkUrl100", "")
                if art:
                    hi_res = art.replace("100x100bb", "600x600bb")
                    jpg = try_download(hi_res) or try_download(art)
                    if jpg:
                        return save_cover(jpg)
    except requests.RequestException:
        pass

    # 3. Open Library Search by title + author -> ISBN / cover_i
    try:
        ol_params: dict[str, Any] = {"title": title, "limit": 3}
        if author:
            ol_params["author"] = author
        ol = session.get("https://openlibrary.org/search.json", params=ol_params, timeout=6)
        if ol.status_code == 200:
            for doc in ol.json().get("docs", []):
                for alt_isbn in (doc.get("isbn") or [])[:2]:
                    if len(alt_isbn) == 10:
                        jpg = try_download(
                            f"https://images-na.ssl-images-amazon.com/images/P/{alt_isbn}.01.LZZZZZZZ.jpg"
                        )
                        if jpg:
                            return save_cover(jpg)
                cover_i = doc.get("cover_i")
                if cover_i:
                    jpg = try_download(
                        f"https://covers.openlibrary.org/b/id/{cover_i}-L.jpg?default=false",
                        timeout=5,
                    )
                    if jpg:
                        return save_cover(jpg)
    except requests.RequestException:
        pass

    # 4. Google Books Search fallback by ISBN or title + author
    gb_queries: list[str] = []
    if is_isbn:
        gb_queries.append(f"isbn:{isbn_or_asin}")
    if author:
        gb_queries.append(f'intitle:"{title}" inauthor:"{author}"')
    else:
        gb_queries.append(f'intitle:"{title}"')

    for q in gb_queries:
        try:
            gb = session.get(
                "https://www.googleapis.com/books/v1/volumes",
                params={"q": q, "maxResults": 2},
                timeout=6,
            )
            if gb.status_code == 429:
                break
            if gb.status_code == 200:
                for item in gb.json().get("items", []):
                    links = item.get("volumeInfo", {}).get("imageLinks", {})
                    for key in ("thumbnail", "smallThumbnail"):
                        jpg = try_download(links.get(key, ""))
                        if jpg:
                            return save_cover(jpg)
        except requests.RequestException:
            pass

    return ""


def validate_craft_lessons(path: Path) -> None:
    """Assert required top-level structure of data/craft_lessons.json."""
    if not path.exists():
        raise FileNotFoundError(f"Missing {path}")
    data = json.loads(path.read_text(encoding="utf-8"))
    required = {"stranger_things", "literature_sites", "shklovsky_screenwriting", "thesis_on_story_notes"}
    missing = required - set(data.keys())
    if missing:
        raise ValueError(f"craft_lessons.json missing keys: {missing}")
    print(
        f"[craft_lessons.json] OK — stranger_things lessons={len(data['stranger_things']['lessons'])}, "
        f"literature_sites={len(data['literature_sites'])}, "
        f"shklovsky_rules={len(data['shklovsky_screenwriting']['rules'])}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xml", type=Path, default=DEFAULT_XML_PATH)
    parser.add_argument("--gdrive-id", default=DEFAULT_GDRIVE_ID)
    parser.add_argument("--gdrive-cache", type=Path, default=DEFAULT_GDRIVE_CACHE)
    parser.add_argument("--skip-links", action="store_true", help="Skip HTTP link verification")
    parser.add_argument("--skip-covers", action="store_true", help="Skip downloading book covers")
    args = parser.parse_args()

    validate_craft_lessons(CRAFT_JSON_PATH)

    COVERS_DIR.mkdir(parents=True, exist_ok=True)
    wp_html = load_wp_item_html(args.xml, post_id="703")
    gdrive_html = load_gdrive_html(args.gdrive_id, args.gdrive_cache)
    gdrive_urls = collect_gdrive_urls(gdrive_html)

    entries = parse_wp_202(wp_html, gdrive_urls)
    wp_urls = {
        u
        for e in entries
        for u in ([e["original_url"]] if e["original_url"] else []) + [s["original_url"] for s in e["secondary_urls"]]
    }

    session = requests.Session()
    session.headers.update({"User-Agent": USER_AGENT, "Accept-Language": "en-US,en;q=0.9"})

    if not args.skip_links:
        unique_urls = sorted(wp_urls)
        print(f"Verifying {len(unique_urls)} unique URLs (timeout={HTTP_TIMEOUT}s)...")
        url_results: dict[str, tuple[str, int, str, str]] = {}
        with concurrent.futures.ThreadPoolExecutor(max_workers=MAX_WORKERS) as pool:
            futs = {pool.submit(check_single_url, session, u): u for u in unique_urls}
            for fut in concurrent.futures.as_completed(futs):
                u = futs[fut]
                url_results[u] = fut.result()

        for e in entries:
            orig = e["original_url"]
            if orig:
                st, code, final_u, detail = url_results[orig]
                e["link_status"] = st
                e["http_code"] = code
                e["url"] = final_u or orig
                e["status_detail"] = detail
            for s in e["secondary_urls"]:
                so = s["original_url"]
                st, code, final_u, detail = url_results[so]
                s["link_status"] = st
                s["http_code"] = code
                s["url"] = final_u or so
                s["status_detail"] = detail

    if not args.skip_covers:
        book_entries = [e for e in entries if e["entry_type"] == "book"]
        print(f"Fetching covers for {len(book_entries)} book entries...")
        with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
            futs = {pool.submit(fetch_book_cover, session, e, COVERS_DIR): e for e in book_entries}
            for fut in concurrent.futures.as_completed(futs):
                e = futs[fut]
                e["cover_path"] = fut.result()

    # Compute summary stats
    status_counts: dict[str, int] = {}
    type_counts: dict[str, int] = {}
    covers_count = 0
    for e in entries:
        st = e["link_status"]
        status_counts[st] = status_counts.get(st, 0) + 1
        et = e["entry_type"]
        type_counts[et] = type_counts.get(et, 0) + 1
        if e["cover_path"]:
            covers_count += 1

    output = {
        "meta": {
            "title": "Bootleg Big Boi Book Boulevard",
            "wp_post_id": 703,
            "gdrive_doc_id": args.gdrive_id,
            "generated_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "total_entries": len(entries),
            "covers_downloaded": covers_count,
            "link_status_counts": status_counts,
            "entry_type_counts": type_counts,
            "source_comparison": {
                "wp_202_unique_urls": len(wp_urls),
                "gdrive_unique_urls": len(gdrive_urls),
                "in_wp_only_count": len(wp_urls - gdrive_urls),
                "in_gdrive_only_count": len(gdrive_urls - wp_urls),
                "in_wp_only_urls": sorted(wp_urls - gdrive_urls),
            },
        },
        "entries": entries,
    }

    BOOKS_JSON_PATH.parent.mkdir(parents=True, exist_ok=True)
    BOOKS_JSON_PATH.write_text(json.dumps(output, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Wrote {BOOKS_JSON_PATH} ({len(entries)} entries, {covers_count} covers)")
    print("Link status counts:", status_counts)
    print("Entry type counts:", type_counts)
    return 0


if __name__ == "__main__":
    sys.exit(main())
