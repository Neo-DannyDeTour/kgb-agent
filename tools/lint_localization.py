#!/usr/bin/env python3
"""Dependency-free lint check for KGB Agent EN/RU localization dictionaries.

Parses `STRINGS` in `scripts/ui/loc.gd` and `STRINGS_V2` in `scripts/ui/loc_v2.gd`,
failing if:
  1. Any key is duplicated within a single dictionary.
  2. Any key appears in both `Loc.STRINGS` and `LocV2.STRINGS_V2` (shadowing).
  3. Any entry is missing a non-empty `"en"` or `"ru"` translation string.
"""

from __future__ import annotations

import argparse
import ast
from dataclasses import dataclass, field
from pathlib import Path
import re
import sys
from typing import Sequence

REQUIRED_LANGS: tuple[str, ...] = ("en", "ru")
REPO_ROOT = Path(__file__).resolve().parent.parent


@dataclass(frozen=True)
class Token:
    """Single lexical token from a GDScript dictionary literal."""

    kind: str  # "LBRACE", "RBRACE", "COLON", "COMMA", "LPAREN", "RPAREN", "PLUS", "STRING", "EOF"
    value: str
    line: int


@dataclass
class ParsedTable:
    """Parsed GDScript localization dictionary and any parse/duplicate errors."""

    entries: dict[str, dict[str, str]] = field(default_factory=dict)
    key_lines: dict[str, int] = field(default_factory=dict)
    errors: list[str] = field(default_factory=list)


@dataclass
class LintResult:
    """Combined lint outcome for `loc.gd` and `loc_v2.gd`."""

    loc_table: ParsedTable
    loc_v2_table: ParsedTable
    errors: list[str] = field(default_factory=list)

    @property
    def ok(self) -> bool:
        return not self.errors


def _tokenize_from(text: str, start_idx: int, start_line: int) -> list[Token]:
    """Tokenizes a GDScript dictionary literal starting at the opening `{`."""
    tokens: list[Token] = []
    idx = start_idx
    line = start_line
    length = len(text)
    depth = 0
    single_char_tokens = {
        "{": "LBRACE",
        "}": "RBRACE",
        ":": "COLON",
        ",": "COMMA",
        "(": "LPAREN",
        ")": "RPAREN",
        "+": "PLUS",
    }

    while idx < length:
        ch = text[idx]
        if ch in " \t\r":
            idx += 1
            continue
        if ch == "\n":
            line += 1
            idx += 1
            continue
        if ch == "#":
            while idx < length and text[idx] != "\n":
                idx += 1
            continue
        if ch in ('"', "'"):
            quote = ch
            str_start = idx
            str_line = line
            idx += 1
            escaped = False
            while idx < length:
                cur = text[idx]
                if cur == "\n":
                    line += 1
                if escaped:
                    escaped = False
                elif cur == "\\":
                    escaped = True
                elif cur == quote:
                    idx += 1
                    break
                idx += 1
            else:
                raise ValueError(f"Unterminated string literal at line {str_line}")
            raw_literal = text[str_start:idx]
            try:
                decoded = ast.literal_eval(raw_literal)
            except (SyntaxError, ValueError) as exc:
                raise ValueError(f"Invalid string literal at line {str_line}: {exc}") from exc
            if not isinstance(decoded, str):
                raise ValueError(f"Expected string literal at line {str_line}")
            tokens.append(Token("STRING", decoded, str_line))
            continue
        if ch in single_char_tokens:
            kind = single_char_tokens[ch]
            tokens.append(Token(kind, ch, line))
            idx += 1
            if kind == "LBRACE":
                depth += 1
            elif kind == "RBRACE":
                depth -= 1
                if depth == 0:
                    break
            continue
        raise ValueError(f"Unexpected character {ch!r} at line {line}")

    tokens.append(Token("EOF", "", line))
    return tokens


class _DictParser:
    """Recursive-descent parser for `{ key: { lang: str_expr } }` GDScript constants."""

    def __init__(self, tokens: list[Token], source_label: str) -> None:
        self._tokens = tokens
        self._pos = 0
        self._source_label = source_label

    def _peek(self) -> Token:
        return self._tokens[self._pos]

    def _advance(self) -> Token:
        tok = self._tokens[self._pos]
        self._pos += 1
        return tok

    def _expect(self, kind: str) -> Token:
        tok = self._peek()
        if tok.kind != kind:
            raise ValueError(
                f"{self._source_label}:{tok.line}: expected {kind}, got {tok.kind} ({tok.value!r})"
            )
        return self._advance()

    def _parse_string_expr(self) -> str:
        """Parses a string literal or `+`-concatenated / parenthesized string expression."""
        parts: list[str] = [self._parse_string_atom()]
        while self._peek().kind == "PLUS":
            self._advance()
            parts.append(self._parse_string_atom())
        return "".join(parts)

    def _parse_string_atom(self) -> str:
        tok = self._peek()
        if tok.kind == "STRING":
            self._advance()
            return tok.value
        if tok.kind == "LPAREN":
            self._advance()
            val = self._parse_string_expr()
            self._expect("RPAREN")
            return val
        raise ValueError(
            f"{self._source_label}:{tok.line}: expected STRING or '(', got {tok.kind}"
        )

    def _parse_inner_dict(self, outer_key: str, errors: list[str]) -> dict[str, str]:
        self._expect("LBRACE")
        lang_map: dict[str, str] = {}
        while self._peek().kind != "RBRACE":
            lang_tok = self._expect("STRING")
            self._expect("COLON")
            val = self._parse_string_expr()
            if lang_tok.value in lang_map:
                errors.append(
                    f"{self._source_label}:{lang_tok.line}: duplicate language key "
                    f"{lang_tok.value!r} in entry {outer_key!r}"
                )
            lang_map[lang_tok.value] = val
            if self._peek().kind == "COMMA":
                self._advance()
            elif self._peek().kind != "RBRACE":
                bad = self._peek()
                raise ValueError(
                    f"{self._source_label}:{bad.line}: expected ',' or '}}', got {bad.kind}"
                )
        self._expect("RBRACE")
        return lang_map

    def parse_top_level(self) -> ParsedTable:
        result = ParsedTable()
        self._expect("LBRACE")
        while self._peek().kind != "RBRACE":
            key_tok = self._expect("STRING")
            self._expect("COLON")
            inner = self._parse_inner_dict(key_tok.value, result.errors)
            if key_tok.value in result.entries:
                prev_line = result.key_lines[key_tok.value]
                result.errors.append(
                    f"{self._source_label}:{key_tok.line}: duplicate key {key_tok.value!r} "
                    f"(previously defined at line {prev_line})"
                )
            else:
                result.key_lines[key_tok.value] = key_tok.line
            result.entries[key_tok.value] = inner
            if self._peek().kind == "COMMA":
                self._advance()
            elif self._peek().kind != "RBRACE":
                bad = self._peek()
                raise ValueError(
                    f"{self._source_label}:{bad.line}: expected ',' or '}}', got {bad.kind}"
                )
        self._expect("RBRACE")
        return result


def parse_gd_string_table(file_path: Path, const_name: str) -> ParsedTable:
    """Parses `const <const_name>: Dictionary = { ... }` from a GDScript file."""
    label = str(file_path)
    if not file_path.is_file():
        return ParsedTable(errors=[f"{label}: file not found"])
    text = file_path.read_text(encoding="utf-8")
    pattern = re.compile(
        rf"^\s*const\s+{re.escape(const_name)}\b(?:\s*:\s*Dictionary)?\s*=\s*\{{",
        re.MULTILINE,
    )
    match = pattern.search(text)
    if match is None:
        return ParsedTable(
            errors=[f"{label}: could not find `const {const_name}: Dictionary = {{`"]
        )
    brace_idx = match.end() - 1
    start_line = text.count("\n", 0, brace_idx) + 1
    try:
        tokens = _tokenize_from(text, brace_idx, start_line)
        parser = _DictParser(tokens, label)
        return parser.parse_top_level()
    except ValueError as exc:
        return ParsedTable(errors=[str(exc)])


def lint_localization_files(loc_path: Path, loc_v2_path: Path) -> LintResult:
    """Validates `Loc.STRINGS` and `LocV2.STRINGS_V2` for duplicates and missing EN/RU text."""
    loc_table = parse_gd_string_table(loc_path, "STRINGS")
    loc_v2_table = parse_gd_string_table(loc_v2_path, "STRINGS_V2")

    errors: list[str] = []
    errors.extend(loc_table.errors)
    errors.extend(loc_v2_table.errors)

    overlap = sorted(set(loc_table.entries).intersection(loc_v2_table.entries))
    for key in overlap:
        l1 = loc_table.key_lines.get(key, 0)
        l2 = loc_v2_table.key_lines.get(key, 0)
        errors.append(
            f"Duplicate/shadowed key {key!r} defined in both "
            f"{loc_path.name}:{l1} (STRINGS) and {loc_v2_path.name}:{l2} (STRINGS_V2)"
        )

    for table_name, file_path, table in (
        ("STRINGS", loc_path, loc_table),
        ("STRINGS_V2", loc_v2_path, loc_v2_table),
    ):
        for key, langs in table.entries.items():
            line = table.key_lines.get(key, 0)
            for req_lang in REQUIRED_LANGS:
                val = langs.get(req_lang)
                if val is None:
                    errors.append(
                        f"{file_path.name}:{line} ({table_name}): key {key!r} is missing "
                        f"required {req_lang!r} translation"
                    )
                elif not val.strip():
                    errors.append(
                        f"{file_path.name}:{line} ({table_name}): key {key!r} has empty "
                        f"{req_lang!r} translation"
                    )

    return LintResult(loc_table=loc_table, loc_v2_table=loc_v2_table, errors=errors)


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Lint KGB Agent EN/RU localization tables for duplicates and missing text."
    )
    parser.add_argument(
        "--loc",
        type=Path,
        default=REPO_ROOT / "scripts" / "ui" / "loc.gd",
        help="Path to scripts/ui/loc.gd",
    )
    parser.add_argument(
        "--loc-v2",
        type=Path,
        default=REPO_ROOT / "scripts" / "ui" / "loc_v2.gd",
        help="Path to scripts/ui/loc_v2.gd",
    )
    args = parser.parse_args(argv)

    result = lint_localization_files(args.loc, args.loc_v2)
    if not result.ok:
        for err in result.errors:
            print(f"[LOC-LINT ERROR] {err}", file=sys.stderr)
        print(
            f"Localization lint failed with {len(result.errors)} error(s).",
            file=sys.stderr,
        )
        return 1

    print(
        f"Localization lint passed: {len(result.loc_table.entries)} keys in STRINGS, "
        f"{len(result.loc_v2_table.entries)} keys in STRINGS_V2 "
        f"(0 duplicates, 0 missing EN/RU values)."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
