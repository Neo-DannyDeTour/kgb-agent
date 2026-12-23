#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLIPS_DIR="$PROJECT_DIR/assets/clips"
OUT_DIR="${1:-$PROJECT_DIR/releases}"
ARCHIVE_NAME="KGB_Agent-media-pack-clips.zip"
ARCHIVE_PATH="$OUT_DIR/$ARCHIVE_NAME"

if [[ ! -d "$CLIPS_DIR" ]]; then
	echo "Error: $CLIPS_DIR does not exist." >&2
	exit 1
fi

MP4_COUNT="$(find "$CLIPS_DIR" -maxdepth 1 -type f -name '*.mp4' | wc -l | tr -d ' ')"
if [[ "$MP4_COUNT" -eq 0 ]]; then
	echo "Error: No .mp4 files found in $CLIPS_DIR." >&2
	exit 1
fi

mkdir -p "$OUT_DIR"
rm -f "$ARCHIVE_PATH"

echo "Packaging $MP4_COUNT MP4 clips into $ARCHIVE_PATH..."
(
	cd "$PROJECT_DIR"
	zip -0 -r "$ARCHIVE_PATH" assets/clips -i 'assets/clips/*.mp4'
)

if command -v sha256sum >/dev/null 2>&1; then
	(cd "$OUT_DIR" && sha256sum "$ARCHIVE_NAME" > "${ARCHIVE_NAME}.sha256")
	cat "$OUT_DIR/${ARCHIVE_NAME}.sha256"
elif command -v shasum >/dev/null 2>&1; then
	(cd "$OUT_DIR" && shasum -a 256 "$ARCHIVE_NAME" > "${ARCHIVE_NAME}.sha256")
	cat "$OUT_DIR/${ARCHIVE_NAME}.sha256"
fi

echo "Media pack ready -> $ARCHIVE_PATH"
