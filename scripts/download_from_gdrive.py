import argparse
import os
import shutil
from pathlib import Path

import gdown

from gdrive_utils import build_drive_service, download_file, list_children, parse_folder_id


def download_folder_via_api(
    service,
    remote_folder_id: str,
    local_root_dir: Path,
    overwrite: bool,
    dry_run: bool,
):
    local_root_dir = local_root_dir.resolve()
    os.makedirs(local_root_dir, exist_ok=True)

    def _recurse(folder_id: str, local_dir: Path):
        os.makedirs(local_dir, exist_ok=True)
        for item in list_children(service, folder_id):
            # Folders in Drive have mimeType application/vnd.google-apps.folder
            if item.mime_type == "application/vnd.google-apps.folder":
                _recurse(item.id, local_dir / item.name)
                continue

            local_path = local_dir / item.name
            print(f"Downloading: {item.name} -> {local_path}")
            download_file(
                service=service,
                file_id=item.id,
                local_path=str(local_path),
                overwrite=overwrite,
                dry_run=dry_run,
            )

    _recurse(remote_folder_id, local_root_dir)


def download_folder_public(
    remote_folder_id: str,
    local_root_dir: Path,
    overwrite: bool,
    dry_run: bool,
):
    """
    Download a folder shared as "Anyone with the link can view" using gdown (no Google API credentials).
    """
    local_root_dir = local_root_dir.resolve()
    if overwrite and local_root_dir.exists():
        shutil.rmtree(local_root_dir)
    os.makedirs(local_root_dir, exist_ok=True)

    url = f"https://drive.google.com/drive/folders/{remote_folder_id}"
    print(f"Downloading (public / gdown): {url}")
    print(f"  -> {local_root_dir}")
    gdown.download_folder(
        url=url,
        output=str(local_root_dir),
        quiet=False,
        skip_download=dry_run,
    )


def main():
    parser = argparse.ArgumentParser(
        description=(
            "Download a Google Drive folder to a local directory. "
            "By default uses gdown (no Google credentials) for folders shared as viewable by link. "
            "Pass --service-account-json to use the Drive API for private folders."
        )
    )
    parser.add_argument(
        "--service-account-json",
        required=False,
        default="",
        help="If set, use Google Drive API with this service account (for non-public folders).",
    )
    parser.add_argument("--remote-folder", required=True, help="Remote Google Drive folder id or URL.")
    parser.add_argument("--local-dir", required=True, help="Local output directory (e.g. ./data_downloaded).")
    parser.add_argument("--overwrite", action="store_true", help="Overwrite: with gdown, removes --local-dir first.")
    parser.add_argument("--dry-run", action="store_true", help="Do not download file contents.")
    args = parser.parse_args()

    remote_folder_id = parse_folder_id(args.remote_folder)
    local_path = Path(args.local_dir)

    if args.service_account_json:
        service = build_drive_service(args.service_account_json)
        download_folder_via_api(
            service=service,
            remote_folder_id=remote_folder_id,
            local_root_dir=local_path,
            overwrite=bool(args.overwrite),
            dry_run=bool(args.dry_run),
        )
    else:
        download_folder_public(
            remote_folder_id=remote_folder_id,
            local_root_dir=local_path,
            overwrite=bool(args.overwrite),
            dry_run=bool(args.dry_run),
        )


if __name__ == "__main__":
    main()

