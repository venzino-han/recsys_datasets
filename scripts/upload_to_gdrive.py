import argparse
import os
from pathlib import Path

from gdrive_utils import (
    SCOPES,
    build_drive_service,
    build_drive_service_default,
    get_or_create_folder,
    parse_folder_id,
    upload_or_update_file,
)


def build_drive_service_oauth(
    oauth_client_secrets_json_path: str,
    oauth_token_json_path: str,
):
    """
    OAuth(개인 계정 로그인) 인증을 사용해서 Drive service를 생성합니다.

    - 처음 실행 시 브라우저로 로그인/동의가 필요합니다.
    - 이후에는 token_json_path에 저장된 토큰을 재사용합니다.
    """
    # Imported here to avoid forcing OAuth deps if not used.
    from google.auth.transport.requests import Request
    from google.oauth2.credentials import Credentials as UserCredentials
    from google_auth_oauthlib.flow import InstalledAppFlow
    from googleapiclient.discovery import build

    if not os.path.exists(oauth_client_secrets_json_path):
        raise FileNotFoundError(f"oauth client secrets json not found: {oauth_client_secrets_json_path}")

    creds = None
    if oauth_token_json_path and os.path.exists(oauth_token_json_path):
        creds = UserCredentials.from_authorized_user_file(oauth_token_json_path, SCOPES)

    if creds and creds.valid:
        pass
    else:
        if creds and creds.expired and creds.refresh_token:
            creds.refresh(Request())
        else:
            flow = InstalledAppFlow.from_client_secrets_file(oauth_client_secrets_json_path, SCOPES)
            # port=0 lets the library pick an available local port.
            creds = flow.run_local_server(port=0)

    if oauth_token_json_path:
        os.makedirs(os.path.dirname(os.path.abspath(oauth_token_json_path)), exist_ok=True)
        with open(oauth_token_json_path, "w", encoding="utf-8") as f:
            f.write(creds.to_json())

    return build("drive", "v3", credentials=creds, cache_discovery=False)


def upload_directory(service, local_dir: Path, remote_root_folder_id: str, overwrite: bool, dry_run: bool):
    """
    Recursively upload `local_dir` into `remote_root_folder_id`,
    mirroring the local directory structure.
    """
    local_dir = local_dir.resolve()

    for root, dirs, files in os.walk(local_dir):
        root_path = Path(root)
        rel_dir = root_path.relative_to(local_dir)

        # Ensure remote folder for this local folder exists.
        remote_parent_id = remote_root_folder_id
        if str(rel_dir) != ".":
            for part in rel_dir.parts:
                remote_parent_id = get_or_create_folder(service, remote_parent_id, part)

        for file_name in files:
            local_path = root_path / file_name
            # Store same relative file under the mirrored remote folder.
            print(f"Uploading: {local_path} -> parent={remote_parent_id}")
            upload_or_update_file(
                service=service,
                local_path=str(local_path),
                remote_parent_id=remote_parent_id,
                overwrite=overwrite,
                dry_run=dry_run,
            )


def main():
    parser = argparse.ArgumentParser(description="Upload a local directory to Google Drive.")
    parser.add_argument(
        "--auth",
        choices=["service_account", "oauth", "adc"],
        default=None,
        help="Authentication method. If omitted, script chooses based on provided args/env.",
    )
    parser.add_argument("--service-account-json", required=False, default=None, help="Path to service account JSON file.")
    parser.add_argument("--oauth-client-secrets-json", required=False, default=None, help="OAuth client secrets JSON (client_secret).")
    parser.add_argument("--oauth-token-json", required=False, default=None, help="Path to token JSON file to store refresh token.")
    parser.add_argument("--local-dir", required=True, help="Local directory to upload (e.g. ./data).")
    parser.add_argument("--remote-folder", required=True, help="Remote Google Drive folder id or URL.")
    parser.add_argument("--overwrite", action="store_true", help="Overwrite files with same name (in same folder).")
    parser.add_argument("--dry-run", action="store_true", help="Do not create/update remote files.")
    args = parser.parse_args()

    # Choose auth method:
    # - CLI --auth takes precedence
    # - Otherwise, infer:
    #   - if oauth-client-secrets-json exists => oauth
    #   - else if service-account-json exists => service_account
    #   - else => adc
    auth = args.auth or os.environ.get("UPLOAD_AUTH") or None

    if not auth:
        if args.oauth_client_secrets_json or os.environ.get("OAUTH_CLIENT_SECRETS_JSON"):
            auth = "oauth"
        elif args.service_account_json or os.environ.get("SERVICE_ACCOUNT_JSON"):
            auth = "service_account"
        else:
            auth = "adc"

    if auth == "service_account":
        service_account_json = args.service_account_json or os.environ.get("SERVICE_ACCOUNT_JSON")
        if not service_account_json:
            raise ValueError("service account auth selected but --service-account-json (or SERVICE_ACCOUNT_JSON) is missing.")
        service = build_drive_service(service_account_json)
    elif auth == "oauth":
        oauth_client_secrets_json = args.oauth_client_secrets_json or os.environ.get("OAUTH_CLIENT_SECRETS_JSON")
        oauth_token_json = args.oauth_token_json or os.environ.get("OAUTH_TOKEN_JSON") or "./oauth_token.json"
        if not oauth_client_secrets_json:
            raise ValueError("oauth auth selected but --oauth-client-secrets-json (or OAUTH_CLIENT_SECRETS_JSON) is missing.")
        service = build_drive_service_oauth(oauth_client_secrets_json, oauth_token_json)
    elif auth == "adc":
        service = build_drive_service_default()
    else:
        raise ValueError(f"Unknown auth: {auth}")

    remote_folder_id = parse_folder_id(args.remote_folder)
    upload_directory(
        service=service,
        local_dir=Path(args.local_dir),
        remote_root_folder_id=remote_folder_id,
        overwrite=bool(args.overwrite),
        dry_run=bool(args.dry_run),
    )


if __name__ == "__main__":
    main()

