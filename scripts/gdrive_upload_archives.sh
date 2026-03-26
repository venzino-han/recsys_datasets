#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  ./scripts/gdrive_upload_archives.sh --parent <DRIVE_FOLDER_ID_OR_URL> [options] <dir1> <dir2> ...

Options:
  --parent <DRIVE_FOLDER_ID_OR_URL>   Target Drive folder id or folder URL (required)
  --out-dir <PATH>             Directory to write archives (default: ./gdrive_archives)
  --single-archive             Create one tar.gz containing all given directories
  --update-existing           If an archive with same name exists in target folder, update it
  --delete-archive            Delete local archive after successful upload
  --log-file <PATH>           Append upload filename + Drive URL here (default: ./gdrive_upload.log)
  --no-log                    Do not write a log file
  -h, --help                   Show help

Examples:
  # data/와 data_emb/를 각각 압축해서 업로드
  ./scripts/gdrive_upload_archives.sh --parent "<FOLDER_ID>" ./data ./data_emb

  # 한 파일로 묶어서 업로드
  ./scripts/gdrive_upload_archives.sh --parent "<FOLDER_ID>" --single-archive ./data ./data_emb
EOF
}

if ! command -v gdrive >/dev/null 2>&1; then
  echo "Error: 'gdrive' CLI not found. Install it first." >&2
  echo "See: https://github.com/prasmussen/gdrive" >&2
  exit 1
fi

# Support both:
# - prasmussen/gdrive (legacy): `gdrive upload`, `gdrive list`, ...
# - gdrive 3.x (new):          `gdrive files upload`, `gdrive files list`, ...
is_gdrive_v3() {
  local help_text
  help_text="$(gdrive --help 2>/dev/null || true)"
  [[ "$help_text" == *"files        Commands for managing files"* ]]
}

PARENT_ID=""
OUT_DIR="./gdrive_archives"
SINGLE_ARCHIVE=0
UPDATE_EXISTING=0
DELETE_ARCHIVE=0
LOG_FILE="./gdrive_upload.log"
NO_LOG=0
DIRS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --parent)
      PARENT_ID="${2:-}"; shift 2;;
    --out-dir)
      OUT_DIR="${2:-}"; shift 2;;
    --single-archive)
      SINGLE_ARCHIVE=1; shift 1;;
    --update-existing)
      UPDATE_EXISTING=1; shift 1;;
    --delete-archive)
      DELETE_ARCHIVE=1; shift 1;;
    --log-file)
      LOG_FILE="${2:-}"; shift 2;;
    --no-log)
      NO_LOG=1; shift 1;;
    -h|--help)
      usage; exit 0;;
    *)
      DIRS+=("$1"); shift 1;;
  esac
done

parse_drive_folder_id() {
  local input="$1"
  # Accept:
  # - folder id (e.g. 1AbC...xyz)
  # - folder URL containing /folders/<ID>...
  # - open?id=<ID>
  if [[ "$input" =~ /folders/([a-zA-Z0-9_-]+) ]]; then
    echo "${BASH_REMATCH[1]}"
    return 0
  fi
  if [[ "$input" =~ \?id=([a-zA-Z0-9_-]+) ]]; then
    echo "${BASH_REMATCH[1]}"
    return 0
  fi
  if [[ "$input" =~ \&id=([a-zA-Z0-9_-]+) ]]; then
    echo "${BASH_REMATCH[1]}"
    return 0
  fi
  if [[ "$input" =~ ^[a-zA-Z0-9_-]{10,}$ ]]; then
    echo "$input"
    return 0
  fi
  echo "Error: could not parse Drive folder id from --parent: $input" >&2
  return 1
}

if [[ -z "$PARENT_ID" || ${#DIRS[@]} -eq 0 ]]; then
  usage
  exit 1
fi

PARENT_ID="$(parse_drive_folder_id "$PARENT_ID")"

ROOT_DIR="$(pwd)"
mkdir -p "$OUT_DIR"

to_rel_under_root() {
  # Convert absolute paths under ROOT_DIR into ROOT-relative paths.
  local p="$1"
  if [[ "$p" == /* ]]; then
    if [[ "$p" != "$ROOT_DIR/"* ]]; then
      echo "Error: '$p' is not inside $ROOT_DIR. Pass paths relative to the repo root or run from that root." >&2
      exit 1
    fi
    echo "${p#$ROOT_DIR/}"
  else
    echo "$p"
  fi
}

drive_file_view_url() {
  local file_id="$1"
  echo "https://drive.google.com/file/d/${file_id}/view"
}

append_upload_log() {
  local archive_name="$1"
  local file_id="$2"
  local url
  local when
  [[ "$NO_LOG" -eq 1 ]] && return 0
  [[ -z "${LOG_FILE:-}" ]] && return 0
  [[ -z "${file_id:-}" ]] && return 0
  url="$(drive_file_view_url "$file_id")"
  when="$(date +"%Y-%m-%d %H:%M:%S %z")"
  mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
  {
    echo "${when} | file=${archive_name} | url=${url}"
  } >> "$LOG_FILE"
}

legacy_upload_capture_id() {
  # prasmussen/gdrive: "Uploaded <id> at ..."
  local out="$1"
  echo "$out" | awk '/Uploaded/{print $2; exit}'
}

upload_one() {
  local archive_path="$1"
  local archive_name
  local file_id=""
  local upload_out
  archive_name="$(basename "$archive_path")"

  if [[ "$UPDATE_EXISTING" -eq 1 ]]; then
    # Query exact name in the target folder and take the first match.
    # Drive query literal strings must be wrapped with single quotes.
    local query="name = '${archive_name}' and '${PARENT_ID}' in parents and trashed=false"
    local existing_id

    if is_gdrive_v3; then
      existing_id="$(
        gdrive files list --skip-header --max 1 --query "$query" --field-separator $'\t' 2>/dev/null | awk -F'\t' 'NR==1{print $1}' || true
      )"
    else
      existing_id="$(
        gdrive list --no-header -m 1 --query "$query" 2>/dev/null | awk '{print $1}' || true
      )"
    fi

    if [[ -n "${existing_id:-}" ]]; then
      echo "Updating existing: $archive_name (fileId=$existing_id)"
      if is_gdrive_v3; then
        gdrive files update "$existing_id" "$archive_path"
      else
        upload_out="$(gdrive update "$existing_id" "$archive_path" 2>&1)" || { echo "$upload_out" >&2; return 1; }
        echo "$upload_out"
        file_id="$(legacy_upload_capture_id "$upload_out")"
        [[ -z "$file_id" ]] && file_id="$existing_id"
      fi
      [[ -z "$file_id" ]] && file_id="$existing_id"
      append_upload_log "$archive_name" "$file_id"
    else
      echo "Uploading (new): $archive_name"
      if is_gdrive_v3; then
        file_id="$(gdrive files upload --parent "$PARENT_ID" --print-only-id "$archive_path")"
        file_id="$(echo "$file_id" | tr -d '\r\n' | tail -n1)"
      else
        upload_out="$(gdrive upload --parent "$PARENT_ID" "$archive_path" 2>&1)" || { echo "$upload_out" >&2; return 1; }
        echo "$upload_out"
        file_id="$(legacy_upload_capture_id "$upload_out")"
      fi
      append_upload_log "$archive_name" "$file_id"
    fi
  else
    echo "Uploading: $archive_name"
    if is_gdrive_v3; then
      file_id="$(gdrive files upload --parent "$PARENT_ID" --print-only-id "$archive_path")"
      file_id="$(echo "$file_id" | tr -d '\r\n' | tail -n1)"
    else
      upload_out="$(gdrive upload --parent "$PARENT_ID" "$archive_path" 2>&1)" || { echo "$upload_out" >&2; return 1; }
      echo "$upload_out"
      file_id="$(legacy_upload_capture_id "$upload_out")"
    fi
    append_upload_log "$archive_name" "$file_id"
  fi

  if [[ "$DELETE_ARCHIVE" -eq 1 ]]; then
    rm -f "$archive_path"
  fi
}

if [[ "$SINGLE_ARCHIVE" -eq 1 ]]; then
  # One archive containing all selected directories (under root).
  # Filename: basename only; multiple paths -> basenames joined with "_".
  RELS=()
  for d in "${DIRS[@]}"; do
    RELS+=("$(to_rel_under_root "$d")")
  done
  if [[ ${#RELS[@]} -eq 1 ]]; then
    combined_name="$(basename "${RELS[0]}")"
  else
    parts=()
    for r in "${RELS[@]}"; do parts+=("$(basename "$r")"); done
    combined_name="$(IFS=_; echo "${parts[*]}")"
  fi
  archive_path="${OUT_DIR}/${combined_name}.tar.gz"
  echo "Creating: $archive_path"
  tar -czf "$archive_path" -C "$ROOT_DIR" "${RELS[@]}"
  upload_one "$archive_path"
else
  # Each directory -> its own archive: <basename>.tar.gz
  for d in "${DIRS[@]}"; do
    rel="$(to_rel_under_root "$d")"
    base="$(basename "$rel")"
    archive_path="${OUT_DIR}/${base}.tar.gz"
    echo "Creating: $archive_path"
    tar -czf "$archive_path" -C "$ROOT_DIR" "$rel"
    upload_one "$archive_path"
  done
fi

