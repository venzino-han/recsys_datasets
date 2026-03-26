#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  ./scripts/run_upload_data_to_gdrive.sh --parent <DRIVE_FOLDER_ID_OR_URL> [options]

Default:
  Compress and upload: ./data and ./data_emb

Options:
  --parent <DRIVE_FOLDER_ID_OR_URL>   Target Drive folder id or folder URL (required)
  --out-dir <PATH>             Output directory for archives (default: ./gdrive_archives)
  --single-archive            Create one tar.gz containing both directories
  --overwrite                  Overwrite when same archive name exists
  --delete-archive            Delete local archive after successful upload
  --update-existing           Update existing remote archive when same name exists
  --dirs <dir1,dir2,...>      Comma-separated directories to upload (default: ./data,./data_emb)
  --log-file <PATH>           Log uploaded filename + Drive URL (default: ./gdrive_upload.log)
  --no-log                    Do not write log file
  -h, --help                   Show this help

Example:
  ./scripts/run_upload_data_to_gdrive.sh --parent "YOUR_FOLDER_ID_OR_URL" --overwrite
EOF
}

PARENT_ID=""
OUT_DIR="./gdrive_archives"
SINGLE_ARCHIVE=0
OVERWRITE=0
DELETE_ARCHIVE=0
UPDATE_EXISTING=0
LOG_FILE="./gdrive_upload.log"
NO_LOG=0
DIRS_STR="./data,./data_emb"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --parent)
      PARENT_ID="${2:-}"; shift 2;;
    --out-dir)
      OUT_DIR="${2:-}"; shift 2;;
    --single-archive)
      SINGLE_ARCHIVE=1; shift 1;;
    --overwrite)
      OVERWRITE=1; shift 1;;
    --delete-archive)
      DELETE_ARCHIVE=1; shift 1;;
    --update-existing)
      UPDATE_EXISTING=1; shift 1;;
    --dirs)
      DIRS_STR="${2:-}"; shift 2;;
    --log-file)
      LOG_FILE="${2:-}"; shift 2;;
    --no-log)
      NO_LOG=1; shift 1;;
    -h|--help)
      usage; exit 0;;
    *)
      echo "Unknown arg: $1" >&2
      usage
      exit 1;;
  esac
done

if [[ -z "${PARENT_ID:-}" ]]; then
  usage
  exit 1
fi

IFS=',' read -r -a DIRS <<< "$DIRS_STR"

ARGS=(--parent "$PARENT_ID" --out-dir "$OUT_DIR")
if [[ "$SINGLE_ARCHIVE" -eq 1 ]]; then
  ARGS+=(--single-archive)
fi
if [[ "$UPDATE_EXISTING" -eq 1 ]]; then
  ARGS+=(--update-existing)
fi
if [[ "$DELETE_ARCHIVE" -eq 1 ]]; then
  ARGS+=(--delete-archive)
fi

# `gdrive` update/upload behavior: overwrite is implemented as update-existing by name.
if [[ "$OVERWRITE" -eq 1 ]]; then
  ARGS+=(--update-existing)
fi
if [[ "$NO_LOG" -eq 1 ]]; then
  ARGS+=(--no-log)
else
  ARGS+=(--log-file "$LOG_FILE")
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

"$SCRIPT_DIR/gdrive_upload_archives.sh" "${ARGS[@]}" "${DIRS[@]}"

