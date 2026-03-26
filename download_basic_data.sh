#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/0_download_basic_datasets.sh"
#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  ./download_basic_data.sh [options]

Downloads the basic dataset archive from Google Drive file URL, then extracts it.

Options:
  --url <FILE_URL>           Google Drive file URL (default: preconfigured dataset URL)
  --download-dir <PATH>      Directory for downloaded archive (default: ./gdrive_downloads/basic_data)
  --archive-name <NAME>      Force local archive file name (default: keep remote filename)
  --extract-to <PATH>        Destination directory for extraction (default: .)
  --overwrite                Remove existing archive/extract target conflicts where possible
  --cleanup                  Remove downloaded archive after successful extraction
  -h, --help                 Show this help

Example:
  ./download_basic_data.sh --extract-to .
EOF
}

FILE_URL_DEFAULT="https://drive.google.com/file/d/1Ajl5uUawtSfX0fyrA8ZCE5om08sVkqLE/view?usp=drive_link"
FILE_URL="$FILE_URL_DEFAULT"
DOWNLOAD_DIR="./gdrive_downloads/basic_data"
ARCHIVE_NAME=""
EXTRACT_TO="."
OVERWRITE=0
CLEANUP=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --url)
      FILE_URL="${2:-}"; shift 2;;
    --download-dir)
      DOWNLOAD_DIR="${2:-}"; shift 2;;
    --archive-name)
      ARCHIVE_NAME="${2:-}"; shift 2;;
    --extract-to)
      EXTRACT_TO="${2:-}"; shift 2;;
    --overwrite)
      OVERWRITE=1; shift 1;;
    --cleanup)
      CLEANUP=1; shift 1;;
    -h|--help)
      usage; exit 0;;
    *)
      echo "Unknown arg: $1" >&2
      usage
      exit 1;;
  esac
done

run_gdown() {
  if command -v gdown >/dev/null 2>&1; then
    gdown "$@"
  else
    python3 -m gdown "$@"
  fi
}

mkdir -p "$DOWNLOAD_DIR"

if [[ -n "$ARCHIVE_NAME" ]]; then
  ARCHIVE_PATH="$DOWNLOAD_DIR/$ARCHIVE_NAME"
  if [[ "$OVERWRITE" -eq 1 ]]; then
    rm -f "$ARCHIVE_PATH"
  fi
  echo "Downloading: $FILE_URL"
  run_gdown --fuzzy "$FILE_URL" -O "$ARCHIVE_PATH"
else
  if [[ "$OVERWRITE" -eq 1 ]]; then
    rm -f "$DOWNLOAD_DIR"/*
  fi
  echo "Downloading: $FILE_URL"
  run_gdown --fuzzy "$FILE_URL" -O "$DOWNLOAD_DIR"
  ARCHIVE_PATH="$(ls -t "$DOWNLOAD_DIR" | head -n1)"
  ARCHIVE_PATH="$DOWNLOAD_DIR/$ARCHIVE_PATH"
fi

if [[ ! -f "$ARCHIVE_PATH" ]]; then
  echo "Error: download failed. archive not found: $ARCHIVE_PATH" >&2
  exit 1
fi

mkdir -p "$EXTRACT_TO"
echo "Extracting: $ARCHIVE_PATH"
echo "  into: $EXTRACT_TO"

if [[ "$ARCHIVE_PATH" == *.tar.gz || "$ARCHIVE_PATH" == *.tgz ]]; then
  tar -xzf "$ARCHIVE_PATH" -C "$EXTRACT_TO"
elif [[ "$ARCHIVE_PATH" == *.tar ]]; then
  tar -xf "$ARCHIVE_PATH" -C "$EXTRACT_TO"
elif [[ "$ARCHIVE_PATH" == *.zip ]]; then
  unzip -o "$ARCHIVE_PATH" -d "$EXTRACT_TO"
else
  if tar -tzf "$ARCHIVE_PATH" >/dev/null 2>&1; then
    tar -xzf "$ARCHIVE_PATH" -C "$EXTRACT_TO"
  elif tar -tf "$ARCHIVE_PATH" >/dev/null 2>&1; then
    tar -xf "$ARCHIVE_PATH" -C "$EXTRACT_TO"
  else
    echo "Error: unsupported archive format: $ARCHIVE_PATH" >&2
    echo "Set --archive-name with proper extension or extract manually." >&2
    exit 1
  fi
fi

if [[ "$CLEANUP" -eq 1 ]]; then
  rm -f "$ARCHIVE_PATH"
  echo "Removed: $ARCHIVE_PATH"
fi

echo "Done."
