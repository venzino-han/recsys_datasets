import os
import re
from dataclasses import dataclass
from typing import Optional

from googleapiclient.discovery import build
from googleapiclient.http import MediaFileUpload, MediaIoBaseDownload
from googleapiclient.errors import HttpError
from google.oauth2.service_account import Credentials
from google.auth import default as google_auth_default

SCOPES = ["https://www.googleapis.com/auth/drive"]


def build_drive_service(service_account_json_path: str):
    if not os.path.exists(service_account_json_path):
        raise FileNotFoundError(f"service account json not found: {service_account_json_path}")
    creds = Credentials.from_service_account_file(service_account_json_path, scopes=SCOPES)
    return build("drive", "v3", credentials=creds, cache_discovery=False)


def build_drive_service_default():
    """
    Build Drive service using Application Default Credentials (ADC).

    This allows running without passing a service-account JSON file explicitly, as long as
    your environment is already authenticated (e.g., `GOOGLE_APPLICATION_CREDENTIALS`,
    `gcloud auth application-default login`, etc.).
    """
    creds, _project_id = google_auth_default(scopes=SCOPES)
    return build("drive", "v3", credentials=creds, cache_discovery=False)


def parse_folder_id(remote_folder: str) -> str:
    """
    Accepts:
      - folder id (e.g. 1AbC...xyz)
      - folder url containing /folders/<id> or id=<id>
    """
    remote_folder = remote_folder.strip()
    if not remote_folder:
        raise ValueError("remote_folder is empty")

    # Common patterns:
    # https://drive.google.com/drive/folders/<ID>?...
    # https://drive.google.com/open?id=<ID>
    m = re.search(r"/folders/([a-zA-Z0-9_-]+)", remote_folder)
    if m:
        return m.group(1)
    m = re.search(r"[?&]id=([a-zA-Z0-9_-]+)", remote_folder)
    if m:
        return m.group(1)

    # Fallback: assume it is already an id.
    # Drive IDs are typically 25+ chars; enforce a minimal length to avoid typos.
    if re.fullmatch(r"[a-zA-Z0-9_-]{10,}", remote_folder) is None:
        raise ValueError(f"Could not parse folder id from: {remote_folder}")
    return remote_folder


def _query_for_child_folder(service, parent_id: str, folder_name: str) -> Optional[str]:
    # 'trashed=false' avoids items in the trash.
    q = (
        "mimeType='application/vnd.google-apps.folder' "
        "and trashed=false "
        f"and name={escape_drive_string(folder_name)} "
        f"and '{parent_id}' in parents"
    )
    res = service.files().list(q=q, spaces="drive", fields="files(id,name)", pageSize=10).execute()
    files = res.get("files", [])
    if not files:
        return None
    # Name collisions are unlikely but if they happen, pick the first.
    return files[0]["id"]


def get_or_create_folder(service, parent_id: str, folder_name: str) -> str:
    existing_id = _query_for_child_folder(service, parent_id, folder_name)
    if existing_id:
        return existing_id
    metadata = {
        "name": folder_name,
        "mimeType": "application/vnd.google-apps.folder",
        "parents": [parent_id],
    }
    created = service.files().create(body=metadata, fields="id").execute()
    return created["id"]


def escape_drive_string(s: str) -> str:
    # Escape single quotes for Drive query literals.
    return "'" + s.replace("'", "\\'") + "'"


def _query_for_child_file(service, parent_id: str, file_name: str) -> Optional[str]:
    q = (
        "trashed=false "
        "and mimeType!='application/vnd.google-apps.folder' "
        f"and name={escape_drive_string(file_name)} "
        f"and '{parent_id}' in parents"
    )
    res = service.files().list(q=q, spaces="drive", fields="files(id,name)", pageSize=10).execute()
    files = res.get("files", [])
    if not files:
        return None
    return files[0]["id"]


def upload_or_update_file(
    service,
    local_path: str,
    remote_parent_id: str,
    overwrite: bool,
    dry_run: bool = False,
) -> str:
    """
    Upload file into remote_parent_id with the same base name.
    If overwrite=True and a file with same name exists, update it.
    Returns remote file id.
    """
    file_name = os.path.basename(local_path)
    existing_id = _query_for_child_file(service, remote_parent_id, file_name)

    if existing_id and not overwrite:
        return existing_id

    media = MediaFileUpload(local_path, resumable=True)
    if existing_id and overwrite:
        if dry_run:
            return existing_id
        service.files().update(fileId=existing_id, media_body=media).execute()
        return existing_id

    metadata = {"name": file_name, "parents": [remote_parent_id]}
    if dry_run:
        # Create no remote file id in dry-run; caller can ignore.
        return "DRY_RUN"
    created = service.files().create(body=metadata, media_body=media, fields="id").execute()
    return created["id"]


def download_file(service, file_id: str, local_path: str, overwrite: bool, dry_run: bool = False) -> str:
    if os.path.exists(local_path) and not overwrite:
        return "SKIP"
    if dry_run:
        return "DRY_RUN"

    os.makedirs(os.path.dirname(local_path), exist_ok=True)
    request = service.files().get_media(fileId=file_id)
    with open(local_path, "wb") as f:
        downloader = MediaIoBaseDownload(f, request)
        done = False
        while not done:
            _, done = downloader.next_chunk()
    return "DOWNLOADED"


@dataclass
class DriveItem:
    id: str
    name: str
    mime_type: str


def list_children(service, folder_id: str):
    """
    Yields DriveItem for all direct children of folder_id.
    """
    page_token = None
    while True:
        q = f"'{folder_id}' in parents and trashed=false"
        res = (
            service.files()
            .list(
                q=q,
                spaces="drive",
                fields="nextPageToken, files(id,name,mimeType)",
                pageToken=page_token,
                pageSize=1000,
            )
            .execute()
        )
        for f in res.get("files", []):
            yield DriveItem(id=f["id"], name=f["name"], mime_type=f["mimeType"])
        page_token = res.get("nextPageToken")
        if not page_token:
            break

