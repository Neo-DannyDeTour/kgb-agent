#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ $# -lt 1 ]]; then
	echo "Usage: ./tools/run_tests.sh <test-script.gd> [args...]" >&2
	exit 1
fi

TEST_SCRIPT="$1"
shift

if [[ -z "${GODOT_BIN:-}" ]]; then
	GODOT_BIN="$(command -v godot || command -v godot4 || echo "$HOME/.local/bin/godot")"
fi
if [[ ! -x "$GODOT_BIN" ]]; then
	echo "Error: godot binary not found. Install Godot 4.8 or set GODOT_BIN." >&2
	exit 1
fi

TMP_XDG="$(mktemp -d)"
trap 'rm -rf "$TMP_XDG"' EXIT
export XDG_DATA_HOME="$TMP_XDG"

"$GODOT_BIN" --headless --path "$PROJECT_DIR" --script "$TEST_SCRIPT" "$@"
