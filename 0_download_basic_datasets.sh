#!/usr/bin/env bash
set -euo pipefail

# Fixed dataset link and fixed output file.
URL="https://drive.google.com/file/d/1Ajl5uUawtSfX0fyrA8ZCE5om08sVkqLE/view?usp=drive_link"
ARCHIVE="./data.tar.gz"
EXTRACT_TO="."

run_gdown() {
  if command -v gdown >/dev/null 2>&1; then
    gdown --fuzzy "$URL" -O "$ARCHIVE"
  else
    python3 -m gdown --fuzzy "$URL" -O "$ARCHIVE"
  fi
}

echo "Downloading fixed dataset..."
run_gdown

if [ ! -f "$ARCHIVE" ]; then
  echo "Error: download failed: $ARCHIVE" >&2
  exit 1
fi

echo "Extracting: $ARCHIVE -> $EXTRACT_TO"
tar -xzf "$ARCHIVE" -C "$EXTRACT_TO"
echo "Done."
