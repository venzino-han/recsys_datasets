# `run_upload_data_to_gdrive.sh` 사용 방법




프로젝트 루트의 `./data`, `./data_emb` 등을 `tar.gz`로 압축한 뒤, 지정한 **Google Drive 폴더**에 [gdrive CLI](https://github.com/prasmussen/gdrive)로 업로드합니다.  
(로컬에 설치된 `gdrive`가 **3.x**이면 `gdrive files upload` 형식으로 동작합니다.)

## 사전 준비

1. **`gdrive` CLI 설치**  
   예: macOS Homebrew  
   `brew install gdrive`

2. **인증**  
   처음 실행 시 브라우저로 Google 계정 로그인을 요구할 수 있습니다.  
   이후 설정은 보통 홈 디렉터리의 `.gdrive` 등에 저장됩니다.

3. **업로드 대상 Drive 폴더**  
   웹에서 해당 폴더를 연 뒤 주소창의 URL을 복사하거나, 폴더 ID만 알면 됩니다.  
   `--parent`에는 **폴더 URL** 또는 **폴더 ID**를 그대로 넣을 수 있습니다.

## 기본 실행

프로젝트 루트(`data4rec`)에서:

```bash
./run_upload_data_to_gdrive.sh \
  --parent "https://drive.google.com/drive/u/0/folders/<FOLDER_ID>" \
  --overwrite

# Case 1
./run_upload_data_to_gdrive.sh \
  --parent "https://drive.google.com/drive/u/0/folders/1S9iZfphsoywkO29CjjstCARJMt0Nqd4Y" \
  --overwrite \
  --dirs data

```

- **기본으로 압축·업로드하는 경로**: `./data`, `./data_emb`  
- **`--overwrite`**: Drive에 **같은 파일 이름**이 이미 있으면 새 버전으로 **갱신**합니다.  
  (내부적으로 `--update-existing`에 연결됩니다.)

## 옵션 요약

| 옵션 | 설명 |
|------|------|
| `--parent <URL 또는 폴더 ID>` | **필수.** 업로드할 Drive 폴더 |
| `--dirs <경로1,경로2,...>` | 쉼표로 구분. 기본: `./data,./data_emb` |
| `--out-dir <경로>` | 로컬에 만드는 압축 파일 디렉터리. 기본: `./gdrive_archives` |
| `--single-archive` | 여러 경로를 **하나의** `tar.gz`로 묶어 업로드 |
| `--overwrite` | 원격에 동일 파일명이 있으면 **업데이트** |
| `--update-existing` | 위와 유사하게 기존 파일을 찾아 갱신 (`--overwrite`와 함께 쓰는 경우가 많음) |
| `--delete-archive` | 업로드 성공 후 **로컬** `tar.gz` 삭제 |
| `--log-file <경로>` | 업로드한 파일명 + Drive URL 기록. 기본: `./gdrive_upload.log` |
| `--no-log` | 로그 파일을 쓰지 않음 |
| `-h`, `--help` | 도움말 |

## 압축 파일 이름 규칙

- **디렉터리/파일마다 따로 압축**할 때: `./gdrive_archives/<basename>.tar.gz`  
  예: `./data` → `data.tar.gz`, `./requirements.txt` → `requirements.txt.tar.gz`
- **`--single-archive`**: 여러 경로를 한 번에 넣으면, basename을 `_`로 이어 붙인 이름  
  예: `./data` + `./data_emb` → `data_data_emb.tar.gz`

날짜·시간 접두사는 붙이지 않습니다. 같은 이름으로 다시 실행하면 **로컬 압축 파일이 덮어쓰기**됩니다.

## 로그 (`./gdrive_upload.log`)

기본적으로 한 줄씩 다음 형식으로 추가됩니다.

```text
2026-03-26 12:00:00 +0900 | file=data.tar.gz | url=https://drive.google.com/file/d/<FILE_ID>/view
```

## 예시

### 기본(`data` + `data_emb`)만 업로드

```bash
./run_upload_data_to_gdrive.sh --parent "<FOLDER_URL_OR_ID>" --overwrite
```

### 특정 폴더만 지정

```bash
./run_upload_data_to_gdrive.sh \
  --parent "<FOLDER_URL_OR_ID>" \
  --dirs "./data/toys,./data/sports" \
  --overwrite
```

### 두 디렉터리를 하나의 압축으로

```bash
./run_upload_data_to_gdrive.sh \
  --parent "<FOLDER_URL_OR_ID>" \
  --single-archive \
  --overwrite
```

### 로그 경로만 바꾸기

```bash
./run_upload_data_to_gdrive.sh \
  --parent "<FOLDER_URL_OR_ID>" \
  --log-file "./logs/my_uploads.log" \
  --overwrite
```

## 내부에서 호출하는 스크립트

- `scripts/gdrive_upload_archives.sh` — 실제 `tar` 압축 및 `gdrive` 업로드/갱신, 로그 기록

같은 옵션을 쓰려면 래퍼 대신 직접 호출할 수도 있습니다.

```bash
./scripts/gdrive_upload_archives.sh \
  --parent "<FOLDER_URL_OR_ID>" \
  --out-dir ./gdrive_archives \
  --log-file ./gdrive_upload.log \
  ./data ./data_emb
```

## 문제 해결

- **`The subcommand 'upload' wasn't recognized`**: 예전 문법(`gdrive upload`)과 맞지 않는 경우입니다. 이 저장소의 스크립트는 **gdrive 3.x**(`gdrive files upload`)와 구버전을 모두 분기합니다. `gdrive --help`에 `files` 명령이 보이면 3.x입니다.
- **권한 오류**: 업로드하려는 Google 계정에 해당 Drive 폴더에 대한 **편집** 권한이 있는지 확인하세요.
