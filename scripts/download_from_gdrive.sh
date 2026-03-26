#!/usr/bin/env bash
set -euo pipefail

if [[ -f ".env" ]]; then
  # Load environment variables for convenience (e.g., SERVICE_ACCOUNT_JSON, LOCAL_DIR, REMOTE_FOLDER).
  set -a
  source ".env"
  set +a
fi

usage() {
  cat <<'EOF'
Usage:
  ./scripts/download_from_gdrive.sh \
    --remote-folder <FOLDER_ID_OR_URL> \
    --local-dir ./data_downloaded \
    [--overwrite]

Notes:
  - --remote-folder can be a folder ID or a URL like:
      https://drive.google.com/drive/folders/<FOLDER_ID>?...
  - Default: downloads via gdown (no Google API credentials) for folders shared as viewable by link.
  - --overwrite: with gdown, removes --local-dir first, then re-downloads.
  - For a private folder, pass --service-account-json to use the Drive API.
EOF
}

SERVICE_ACCOUNT_JSON="${SERVICE_ACCOUNT_JSON:-}"
LOCAL_DIR="${LOCAL_DIR:-}"
REMOTE_FOLDER="${REMOTE_FOLDER:-}"
OVERWRITE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --service-account-json)
      SERVICE_ACCOUNT_JSON="${2:-}"; shift 2;;
    --local-dir)
      LOCAL_DIR="${2:-}"; shift 2;;
    --remote-folder)
      REMOTE_FOLDER="${2:-}"; shift 2;;
    --overwrite)
      OVERWRITE=1; shift 1;;
    -h|--help)
      usage; exit 0;;
    *)
      echo "Unknown arg: $1" >&2
      usage
      exit 1;;
  esac
done

if [[ -z "${LOCAL_DIR:-}" || -z "${REMOTE_FOLDER:-}" ]]; then
  usage
  exit 1
fi

ARGS=(--remote-folder "$REMOTE_FOLDER" --local-dir "$LOCAL_DIR")
if [[ -n "${SERVICE_ACCOUNT_JSON:-}" ]]; then
  ARGS+=(--service-account-json "$SERVICE_ACCOUNT_JSON")
fi
if [[ "$OVERWRITE" -eq 1 ]]; then
  ARGS+=(--overwrite)
fi

python3 scripts/download_from_gdrive.py "${ARGS[@]}"

