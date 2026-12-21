#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST_DIR="$HOME/Desktop/KGB_Agent"
DEST_BIN="$DEST_DIR/KGB_Agent.x86_64"
DESKTOP_FILE="$HOME/Desktop/KGB_Agent.desktop"
APPLICATIONS_DIR="$HOME/.local/share/applications"
APP_DESKTOP_FILE="$APPLICATIONS_DIR/kgb-agent.desktop"
ICON_THEME_DIR="$HOME/.local/share/icons/hicolor/256x256/apps"
ICON_THEME_FILE="$ICON_THEME_DIR/kgb-agent.png"

COPY_CLIPS=1
RUN_AFTER=0
RUN_ARGS=()

while [[ $# -gt 0 ]]; do
	case "$1" in
		--no-clips)
			COPY_CLIPS=0
			shift
			;;
		--run)
			RUN_AFTER=1
			shift
			;;
		-h|--help)
			cat << 'USAGE'
Usage: ./export.sh [--no-clips] [--run] [-- <app-args...>]

Options:
  --no-clips   Export lightweight core build without copying assets/clips/*.mp4
               (removes any existing clips directory in the destination folder).
  --run        Launch the exported KGB_Agent binary after export completes.
  -h, --help   Show this help message.
USAGE
			exit 0
			;;
		--)
			shift
			RUN_ARGS+=("$@")
			break
			;;
		*)
			RUN_ARGS+=("$1")
			shift
			;;
	esac
done

GODOT_BIN="$(command -v godot || command -v godot4 || echo "$HOME/.local/bin/godot")"
if [[ ! -x "$GODOT_BIN" ]]; then
	echo "Error: godot binary not found." >&2
	exit 1
fi

echo "Exporting KGB Agent (Linux Release)..."
mkdir -p "$DEST_DIR"

cd "$PROJECT_DIR"
"$GODOT_BIN" --headless --export-release "Linux" "$DEST_BIN"

chmod +x "$DEST_BIN"
if [[ -f "$DEST_DIR/KGB_Agent.sh" ]]; then
	chmod +x "$DEST_DIR/KGB_Agent.sh"
fi

if [[ "$COPY_CLIPS" -eq 1 ]]; then
	if [[ -d "$PROJECT_DIR/assets/clips" ]]; then
		mkdir -p "$DEST_DIR/assets/clips"
		if command -v rsync >/dev/null 2>&1; then
			rsync -a --delete --include='*.mp4' --exclude='*' "$PROJECT_DIR/assets/clips/" "$DEST_DIR/assets/clips/"
		else
			rm -rf "$DEST_DIR/assets/clips"
			mkdir -p "$DEST_DIR/assets/clips"
			find "$PROJECT_DIR/assets/clips" -maxdepth 1 -type f -name '*.mp4' -exec cp -f {} "$DEST_DIR/assets/clips/" \;
		fi
	else
		echo "Note: $PROJECT_DIR/assets/clips not found; exporting lightweight core build without clips."
	fi
else
	echo "Skipping assets/clips/*.mp4 (--no-clips lightweight core build)."
	rm -rf "$DEST_DIR/assets/clips"
fi

cp -f "$PROJECT_DIR/icon.png" "$DEST_DIR/icon.png"
mkdir -p "$ICON_THEME_DIR"
cp -f "$PROJECT_DIR/icon.png" "$ICON_THEME_FILE"

mkdir -p "$APPLICATIONS_DIR"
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

update-desktop-database "$APPLICATIONS_DIR" 2>/dev/null || true
gio set "$DESKTOP_FILE" metadata::trusted true 2>/dev/null || true

echo "Export complete -> $DEST_BIN"

if [[ "$RUN_AFTER" -eq 1 ]]; then
	exec "$DEST_BIN" "${RUN_ARGS[@]}"
fi
