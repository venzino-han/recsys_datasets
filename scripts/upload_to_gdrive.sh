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
  ./scripts/upload_to_gdrive.sh \
    --local-dir ./data \
    --remote-folder <FOLDER_ID_OR_URL> \
    [--auth service_account|oauth|adc] \
    [--service-account-json /path/to/service-account.json] \
    [--oauth-client-secrets-json /path/to/client_secret.json] \
    [--oauth-token-json ./oauth_token.json] \
    [--overwrite]

Notes:
  - --remote-folder can be a folder ID or a URL like:
      https://drive.google.com/drive/folders/<FOLDER_ID>?...
  - --overwrite updates files when the same name exists in the target folder.
  - Default auth 선택(기본값/환경):
      - OAUTH_CLIENT_SECRETS_JSON이 있으면 `oauth`
      - SERVICE_ACCOUNT_JSON이 있으면 `service_account`
      - 둘 다 없으면 `adc`(Application Default Credentials)
EOF
}

UPLOAD_AUTH="${UPLOAD_AUTH:-}"
SERVICE_ACCOUNT_JSON="${SERVICE_ACCOUNT_JSON:-}"
OAUTH_CLIENT_SECRETS_JSON="${OAUTH_CLIENT_SECRETS_JSON:-}"
OAUTH_TOKEN_JSON="${OAUTH_TOKEN_JSON:-./oauth_token.json}"

LOCAL_DIR="${LOCAL_DIR:-}"
REMOTE_FOLDER="${REMOTE_FOLDER:-}"
OVERWRITE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --auth)
      UPLOAD_AUTH="${2:-}"; shift 2;;
    --service-account-json)
      SERVICE_ACCOUNT_JSON="${2:-}"; shift 2;;
    --oauth-client-secrets-json)
      OAUTH_CLIENT_SECRETS_JSON="${2:-}"; shift 2;;
    --oauth-token-json)
      OAUTH_TOKEN_JSON="${2:-}"; shift 2;;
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

ARGS=(--local-dir "$LOCAL_DIR" --remote-folder "$REMOTE_FOLDER")
if [[ -n "${UPLOAD_AUTH:-}" ]]; then
  ARGS+=(--auth "$UPLOAD_AUTH")
fi

if [[ "${UPLOAD_AUTH:-}" == "oauth" || (-n "${OAUTH_CLIENT_SECRETS_JSON:-}" && -z "${UPLOAD_AUTH:-}") ]]; then
  # oauth mode (explicit or inferred)
  if [[ -z "${OAUTH_CLIENT_SECRETS_JSON:-}" ]]; then
    echo "OAuth selected but OAUTH_CLIENT_SECRETS_JSON (or --oauth-client-secrets-json) is missing." >&2
    exit 1
  fi
  ARGS+=(--oauth-client-secrets-json "$OAUTH_CLIENT_SECRETS_JSON" --oauth-token-json "$OAUTH_TOKEN_JSON")
elif [[ "${UPLOAD_AUTH:-}" == "service_account" || (-n "${SERVICE_ACCOUNT_JSON:-}" && -z "${UPLOAD_AUTH:-}") ]]; then
  if [[ -z "${SERVICE_ACCOUNT_JSON:-}" ]]; then
    echo "Service account selected but SERVICE_ACCOUNT_JSON (or --service-account-json) is missing." >&2
    exit 1
  fi
  ARGS+=(--service-account-json "$SERVICE_ACCOUNT_JSON")
fi

if [[ "$OVERWRITE" -eq 1 ]]; then
  ARGS+=(--overwrite)
fi

python3 scripts/upload_to_gdrive.py "${ARGS[@]}"

