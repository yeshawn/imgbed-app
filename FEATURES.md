# ImgBed web features → API map

Source of truth: upstream `MarSeventh/CloudFlare-ImgBed`, `functions/`
cloned 2026-12-10, plus the official docs at https://cfbed.sanyue.de/.
All paths are relative to the ImgBed base URL
(default `https://cf-imgbed-8i5.pages.dev/`).

Auth: admin calls use the HttpOnly `admin_session` cookie from
`POST /api/auth/adminLogin`. Guest/user calls use `user_session` from
`POST /api/auth/login`. Passwords are PBKDF2-hashed server-side; the app
never stores a password in the repo.

## 1. Auth / login

| Web feature | API |
|---|---|
| Admin login (`/adminLogin`) | `POST /api/auth/adminLogin` JSON `{username, password}` → `{success:true}` + `Set-Cookie: admin_session` (401 on bad login; 200 + session when no admin is configured) |
| User login (upload auth code) | `POST /api/auth/login` JSON `{authCode}` / password → `user_session` |
| Check session | `GET /api/auth/sessionCheck` |
| Logout | `POST /api/auth/logout` |
| Forgot password / reset | `GET /api/auth/resetAuth?key=<RESET_KEY>` — requires the `RESET_KEY` env var on the Pages project + redeploy; clears auth, keeps other security settings. (Used 2026-12-10 to recover the admin account.) |

Note: changing the admin password destroys all admin sessions, so the app
must re-login after a password change.

## 2. Upload

Base: `POST /upload` (multipart/form-data, field `file`). Auth: user or
admin session (per `fetchUploadConfig` / upload auth setting).

Query params (from `functions/upload/index.js`):

| Param | Values / notes |
|---|---|
| `uploadChannel` | `telegram` (default, → `TelegramNew`), `cfr2` (Cloudflare R2), `s3`, `discord`, `huggingface`, `webdav`, `external` |
| `channelName` | specific configured channel name within the type, e.g. the Telegram channel name |
| `uploadFolder` | target directory, sanitised, e.g. `/images` |
| `returnFormat` | `default` (JSON `{src}`), also `markdown` / `html` / `bbcode` variants the web UI uses when copying links |
| `autoRetry` | `false` disables auto channel-switch on failure (default true — a failed Telegram upload can silently fall back to another channel) |
| `serverCompress` | `false` skips server-side image compression (useful for Telegram) |
| `expiry` | file expiry, resolved by `resolveUploadExpiry` |

Response: JSON with the file link (`src`), file id and metadata.
Served link format: `<base>/file/<timestamp>_<filename>`.

| Web feature | How the app does it |
|---|---|
| Single upload | `POST /upload` + one file part |
| Multi upload | one `POST /upload` per file, parallel with per-file progress |
| Paste upload | paste image bytes from clipboard → same multipart call |
| URL upload (external channel) | `POST /upload?uploadChannel=external` with form field `url` — the server only stores the URL in KV; `/file/<id>` 302-redirects to it (or fetches it once when image transform is requested) |
| Large file / chunked upload | `POST /upload?initChunked=true` → session, then `POST /upload?chunked=true` per chunk (`uploadId`, chunk index), then `POST /upload?chunked=true&merge=true`; `?cleanup=true&uploadId=…&totalChunks=…` on abort. Chunk params also accept `uploadChannel`/`channelName`. Telegram single file max 20 MB (recommended 16 MB chunks — Bot `getFile` limit); Pages request body max 100 MB. |
| Upload progress | `dio` `onSendProgress` for normal uploads; per-chunk progress for chunked |

## 3. File list / search / filter / preview

| Web feature | API |
|---|---|
| File list (admin) | `GET /api/manage/list?start=0&count=50&dir=&search=&channel=&channelName=&listType=&accessStatus=&fileType=&label=&includeTags=&excludeTags=&recursive=true` — `fileType`: `image`/`video`/`audio`/`other`; `listType`/`accessStatus`: normal / blocked / whitelisted; also returns trend stats (`trendMaxPoints`, `trendStartDate`, `trendEndDate`, `timezoneOffset`) when `sum=true` |
| Public gallery list | `GET /api/public/list?dir=&search=&type=&recursive=&start=&count=` |
| Directory tree | `GET /api/directoryTree?cacheTime=60` |
| File metadata | `PATCH /api/manage/metadata/<fileId>` (body = metadata fields) |
| Serve / preview a file | `GET /file/<fileId>` — per-channel fetch (Telegram `getFile` → `api.telegram.org/file/bot…`, R2, S3, WebDAV, HuggingFace, External redirect). `?from=admin` for admin preview. Image transform: same URL with transform params (see `functions/file/imageTransform.js`) |
| Random image | `GET /random?content=<image\|video>&orientation=&dir=&type=&form=` (also `/random/adaptive`) |

File record fields (from the list API): id/timestamp, `FileName`, `FileType`,
`FileSize`/`FileSizeBytes`, `Channel` (`TelegramNew`, `CloudflareR2`, `S3`,
`Discord`, `HuggingFace`, `WebDAV`, `External`), `ChannelName`, `Directory`,
`Width`/`Height` (images), `TgFileId` / `S3FileKey` / `HfFilePath` /
`WebDAVFilePath` / `ExternalLink`, `TimeStamp`, `Label`, `Tags[]`,
`ListType`, `UploadIP`.

## 4. Copy links

The app builds these locally from the returned file URL (same formats the
web UI offers; `returnFormat` on upload can also ask the server):

- Plain: `<base>/file/<id>`
- Markdown: `![<filename>](<url>)`
- HTML: `<img src="<url>" alt="<filename>">`
- BBCode: `[img]<url>[/img]`

## 5. File actions

| Web feature | API |
|---|---|
| Delete one file | `DELETE /api/manage/delete/<fileId>?folder=<dir>` (also deletes the remote object: Telegram message, R2 object, etc. — Telegram/External only delete the ImgBed record, the remote file is NOT deleted) |
| Delete batch | `POST /api/manage/delete/batch` JSON `{ids:[…]}` |
| Rename | `POST /api/manage/rename/<fileId>` |
| Move to folder | `POST /api/manage/move/<fileId>?dist=<folder>&folder=<current>` |
| Blacklist | `POST /api/manage/block/<fileId>` (and `GET` to check) |
| Whitelist | `POST /api/manage/white/<fileId>` |
| Set expiry / clean expired | `GET|POST /api/manage/expiry` (POST runs cleanup) |
| Batch index rebuild / restore | `POST /api/manage/batch/index/*`, `/api/manage/batch/list`, `/api/manage/batch/restore/chunk`, `/api/manage/batch/settings` |
| Dedup scan | `POST /api/manage/dedup/scan` |

## 6. Tags

| Web feature | API |
|---|---|
| Get / set file tags | `GET|POST /api/manage/tags/<fileId>` |
| Batch tags | `POST /api/manage/tags/batch`, `POST /api/manage/tags/apply` |
| Tag autocomplete | `GET /api/manage/tags/autocomplete` |
| AI auto-tag after upload | `POST /api/manage/ai/tags`, `POST /api/manage/ai/test` (see §9) |

## 7. Channels (upload channel management)

| Web feature | API |
|---|---|
| List channels (incl. disabled) | `GET /api/channels?includeDisabled=true` |
| Channel config (CRUD) | `GET|POST /api/manage/sysConfig/upload` — channels live in the upload config; Telegram = bot token + chat id, R2 = bucket binding `img_r2`, S3, Discord, HuggingFace, WebDAV |
| Quota / usage per channel | `GET|POST /api/manage/quota` |

Known behaviour on this deployment (verified 2026-12-09): the upload page
shows **no channel selector** and there is no "let uploaders choose"
switch; the default channel setting alone did not take effect while R2 was
enabled — uploads went to R2. Disabling the R2 channel (`R2_env`) made
uploads go to Telegram. The app therefore sends `uploadChannel` +
`channelName` explicitly on every upload instead of relying on the default.

## 8. Security / password / users

| Web feature | API |
|---|---|
| Security settings (read/save) | `GET|POST /api/manage/sysConfig/security` — `auth.admin.{adminUsername, adminPassword}`, `auth.user.authCode`, `_clear` flag to clear, empty password = keep existing; passwords are hashed server-side; response masks passwords (`_hasPassword`) |
| API tokens | `GET|POST /api/manage/apiTokens` |
| IP block / allow lists | `GET|POST /api/manage/cusConfig/blockip`, `blockipList`, `whiteip`, `GET /api/manage/cusConfig/list`, `GET /api/manage/cusConfig/files` |
| User-facing config | `GET /api/userConfig` |

## 9. Page / AI / other settings

| Web feature | API |
|---|---|
| Page settings (title, theme, default channel type/name, default upload dir, client settings) | `GET|POST /api/manage/sysConfig/page` |
| Upload settings | `GET|POST /api/manage/sysConfig/upload` |
| AI settings (providers, auto-tag prompt) | `GET|POST /api/manage/sysConfig/ai` |
| Other settings | `GET|POST /api/manage/sysConfig/others` |
| Bing wallpaper (random page background) | `GET /api/bing/wallpaper` |
| WebDAV access | `dav/[[path]]` endpoints (PROPFIND/GET/PUT/DELETE, token auth) |

## 10. Stats

`GET /api/manage/list?sum=true` trend data; `GET /api/manage/quota`
per-channel usage. The web dashboard's charts are built from these two.

## What the app implements (v0.1)

- [x] Login (admin + user), session check, logout — `lib/services/api_client.dart`
- [x] Upload single/multi, gallery/camera/file picker, URL upload, channel pick — `lib/screens/home_screen.dart`
- [x] File list, search, filter by type/channel, folders, preview — `lib/screens/files_screen.dart`
- [x] File detail: copy links (4 formats), rename, move, tags, delete, blacklist/whitelist — `lib/screens/file_detail_screen.dart`
- [x] Settings: channels, security/password, users/API tokens, page, stats, AI — `lib/screens/settings_screen.dart` (AI screen is a stub calling the mapped endpoints)
- [ ] Chunked upload progress UI (API mapped, UI partial)
- [ ] Offline cache of file list (planned, not in v0.1)
