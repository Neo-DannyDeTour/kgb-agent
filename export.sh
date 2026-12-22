#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CALLER_PWD="$(pwd)"
HOST_OS="$(uname -s)"

detect_default_target() {
	case "$HOST_OS" in
		Darwin) echo "macos" ;;
		MINGW*|MSYS*|CYGWIN*) echo "windows" ;;
		*) echo "linux" ;;
	esac
}

usage() {
	cat << EOF
Usage: ./export.sh [options] [-- <run-args...>]

Options:
  --target <linux|windows|macos>  Export target platform (default: auto-detected host OS)
  --out-dir <path>                Output directory (default: releases/<target>)
  --no-clips                      Export lightweight core build without copying assets/clips/*.mp4
  --install-desktop               Install Linux .desktop launchers and icon (Linux only)
  --run                           Launch the exported binary after exporting
  -h, --help                      Show this help message

Environment:
  GODOT_BIN                       Path to the Godot 4.8 executable (overrides PATH lookup)
EOF
}

TARGET="$(detect_default_target)"
OUT_DIR=""
COPY_CLIPS=1
INSTALL_DESKTOP=false
RUN_AFTER=false
RUN_ARGS=()

while [[ $# -gt 0 ]]; do
	case "$1" in
		--target)
			if [[ $# -lt 2 ]]; then
				echo "Error: --target requires a value (linux, windows, or macos)." >&2
				exit 1
			fi
			TARGET="$2"
			shift 2
			;;
		--out-dir)
			if [[ $# -lt 2 ]]; then
				echo "Error: --out-dir requires a path." >&2
				exit 1
			fi
			OUT_DIR="$2"
			shift 2
			;;
		--no-clips)
			COPY_CLIPS=0
			shift
			;;
		--install-desktop)
			INSTALL_DESKTOP=true
			shift
			;;
		--run)
			RUN_AFTER=true
			shift
			;;
		-h|--help)
			usage
			exit 0
			;;
		--)
			shift
			RUN_ARGS=("$@")
			break
			;;
		*)
			if [[ "$RUN_AFTER" == true ]]; then
				RUN_ARGS+=("$1")
				shift
			else
				echo "Error: Unknown option '$1'. Use --help for usage." >&2
				exit 1
			fi
			;;
	esac
done

case "$TARGET" in
	linux)
		PRESET_NAME="Linux"
		BIN_NAME="KGB_Agent.x86_64"
		;;
	windows)
		PRESET_NAME="Windows Desktop"
		BIN_NAME="KGB_Agent.exe"
		;;
	macos)
		PRESET_NAME="macOS"
		BIN_NAME="KGB_Agent.zip"
		;;
	*)
		echo "Error: Unsupported target '$TARGET'. Expected one of: linux, windows, macos." >&2
		exit 1
		;;
esac

if [[ -z "$OUT_DIR" ]]; then
	DEST_DIR="$PROJECT_DIR/releases/$TARGET"
elif [[ "$OUT_DIR" == /* ]]; then
	DEST_DIR="$OUT_DIR"
else
	DEST_DIR="$CALLER_PWD/$OUT_DIR"
fi
DEST_BIN="$DEST_DIR/$BIN_NAME"

if [[ -z "${GODOT_BIN:-}" ]]; then
	GODOT_BIN="$(command -v godot || command -v godot4 || echo "$HOME/.local/bin/godot")"
fi
if [[ ! -x "$GODOT_BIN" ]]; then
	echo "Error: godot binary not found. Install Godot 4.8 or set GODOT_BIN." >&2
	exit 1
fi

CLIPS_SRC_DIR="$PROJECT_DIR/assets/clips"
MP4_COUNT=0
if [[ -d "$CLIPS_SRC_DIR" ]]; then
	MP4_COUNT="$(find "$CLIPS_SRC_DIR" -maxdepth 1 -type f -name '*.mp4' | wc -l | tr -d '[:space:]')"
fi
if [[ "$MP4_COUNT" -eq 0 ]]; then
	echo "Warning: assets/clips/ contains 0 .mp4 files. Exported build will not include local reference clips." >&2
	echo "Warning: Copy assets/clips/ from a release archive or run 'python3 tools/extract_clips.py' to generate them." >&2
fi

echo "Exporting KGB Agent ($PRESET_NAME Release) -> $DEST_BIN..."
mkdir -p "$DEST_DIR"

cd "$PROJECT_DIR"
"$GODOT_BIN" --headless --export-release "$PRESET_NAME" "$DEST_BIN"

if [[ "$TARGET" == "linux" ]]; then
	chmod +x "$DEST_BIN"
	if [[ -f "$DEST_DIR/KGB_Agent.sh" ]]; then
		chmod +x "$DEST_DIR/KGB_Agent.sh"
	fi
	cp -f "$PROJECT_DIR/icon.png" "$DEST_DIR/icon.png"
fi

if [[ "$TARGET" == "linux" || "$TARGET" == "windows" ]]; then
	if [[ "$COPY_CLIPS" -eq 1 ]]; then
		if [[ -d "$CLIPS_SRC_DIR" ]]; then
			mkdir -p "$DEST_DIR/assets/clips"
			if command -v rsync >/dev/null 2>&1; then
				rsync -a --delete --include='*.mp4' --exclude='*' "$CLIPS_SRC_DIR/" "$DEST_DIR/assets/clips/"
			else
				rm -rf "$DEST_DIR/assets/clips"
				mkdir -p "$DEST_DIR/assets/clips"
				find "$CLIPS_SRC_DIR" -maxdepth 1 -type f -name '*.mp4' -exec cp -f {} "$DEST_DIR/assets/clips/" \;
			fi
		else
			echo "Note: $CLIPS_SRC_DIR not found; exporting lightweight core build without clips."
		fi
	else
		echo "Skipping assets/clips/*.mp4 (--no-clips lightweight core build)."
		rm -rf "$DEST_DIR/assets/clips"
	fi
fi

if [[ "$INSTALL_DESKTOP" == true ]]; then
	if [[ "$HOST_OS" != "Linux" || "$TARGET" != "linux" ]]; then
		echo "Warning: --install-desktop is only supported when exporting --target linux on Linux; skipping desktop launcher install." >&2
	else
		DESKTOP_FILE="$HOME/Desktop/KGB_Agent.desktop"
		APPLICATIONS_DIR="$HOME/.local/share/applications"
		APP_DESKTOP_FILE="$APPLICATIONS_DIR/kgb-agent.desktop"
		ICON_THEME_DIR="$HOME/.local/share/icons/hicolor/256x256/apps"
		ICON_THEME_FILE="$ICON_THEME_DIR/kgb-agent.png"

		mkdir -p "$ICON_THEME_DIR" "$APPLICATIONS_DIR" "$(dirname "$DESKTOP_FILE")"
		cp -f "$PROJECT_DIR/icon.png" "$ICON_THEME_FILE"

		cat > "$DESKTOP_FILE" << EOF
[Desktop Entry]
Version=1.0
Type=Application
Name=KGB Agent
Comment=Cinematic Gameplay Framework, Propp Lab, & Story Studio
Exec=$DEST_BIN
Path=$DEST_DIR
Icon=$DEST_DIR/icon.png
Terminal=false
Categories=Development;Utility;
StartupNotify=true
StartupWMClass=KGB_Agent
EOF
		chmod +x "$DESKTOP_FILE"
		cp -f "$DESKTOP_FILE" "$APP_DESKTOP_FILE"
		chmod +x "$APP_DESKTOP_FILE"

		if command -v update-desktop-database >/dev/null 2>&1; then
			update-desktop-database "$APPLICATIONS_DIR" 2>/dev/null || true
		fi
		if command -v gio >/dev/null 2>&1; then
			gio set "$DESKTOP_FILE" metadata::trusted true 2>/dev/null || true
		fi
	fi
fi

echo "Export complete -> $DEST_BIN"

if [[ "$RUN_AFTER" == true ]]; then
	if [[ -x "$DEST_BIN" ]]; then
		exec "$DEST_BIN" "${RUN_ARGS[@]}"
	else
		echo "Error: --run cannot execute '$DEST_BIN' (not directly executable on this host)." >&2
		exit 1
	fi
fi
