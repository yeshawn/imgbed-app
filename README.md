# ImgBed App — README

Native mobile app for the user's CloudFlare-ImgBed
(`https://cf-imgbed-8i5.pages.dev/`, fork `yeshawn/CloudFlare-ImgBed`,
upstream `MarSeventh/CloudFlare-ImgBed`).

Flutter, one codebase. **Android first, iOS later.**
The user wants **all web features in one go**, and a nice app icon.

## Status

Scaffolded 2026-12-10. Screens, API client and feature map are written;
the app has **not** been compiled yet.

- Flutter SDK was **not** installed successfully in this environment.
  The 3.35.7 stable tarball (~1.4 GB) downloaded completely to
  `~/workspace/flutter-sdk/flutter.tar.xz`, but extraction is extremely
  slow on this VM (tens of thousands of small files, plus a flood of
  harmless `Cannot change ownership to uid 1000` tar warnings) and was
  still running through `bin/cache/artifacts/engine/` after ~15 minutes
  when the scaffold was finished. The Dart SDK inside it had not been
  extracted yet, so `flutter`, `dart`, `flutter pub get`,
  `flutter analyze` and `flutter build apk` could **not** be run here —
  the `flutter` binary exists but its Dart SDK does not. The tarball and
  the partial `~/workspace/flutter-sdk/flutter/` tree are left in place;
  retry extraction with `tar --no-same-owner -xf flutter.tar.xz` (much
  faster, skips the chown warnings), or just let GitHub Actions do the
  build as below. Do not claim a build exists.
- The APK must be built in **GitHub Actions** — this machine cannot build
  an APK locally (same as the Monica APK rule: push a workflow, trigger a
  build, download the APK).

## What is in this project

```
lib/
  main.dart                 App entry, theme (purple-blue gradient brand),
                            bottom navigation: Upload / Files / Settings
  models/imgbed_file.dart   File record model (from /api/manage/list)
  services/api_client.dart  All backend calls (see FEATURES.md)
  services/link_formats.dart Markdown / HTML / BBCode / plain link builders
  screens/login_screen.dart     Server URL + admin username/password login
  screens/home_screen.dart      Upload: gallery, camera, files, paste URL
  screens/files_screen.dart     File list, search, filter, folders, preview
  screens/file_detail_screen.dart  Copy links, rename, move, tags, delete
  screens/settings_screen.dart  Channels, security, users, page, stats, AI
assets/icon.png             Launcher icon, 1024x1024 (see below)
FEATURES.md                 Web-feature -> API-call map (source of truth)
.github/workflows/build-apk.yml  GitHub Actions release APK build
```

## App icon

`assets/icon.png` (1024x1024, also kept as the generated `.webp` source in
`assets/`): a soft white cloud on a smooth violet-to-blue gradient
(purple `#7C3AED` → blue `#2563EB`, matching the ImgBed test images),
with a blue mountain range and a small yellow sun inside the cloud — the
classic "photo" symbol, readable at small sizes, no text.
Wired up via `flutter_launcher_icons` in `pubspec.yaml`; the Actions
workflow runs `dart run flutter_launcher_icons` before building.

## Configuration (no secrets in the repo)

- The server URL defaults to `https://cf-imgbed-8i5.pages.dev/` and can be
  changed on the Login screen. It is stored on-device only
  (`shared_preferences`).
- The admin session is a HttpOnly cookie (`admin_session`) returned by
  `POST /api/auth/adminLogin`; the app keeps the cookie in-memory /
  secure storage and sends it with every admin call. The admin username
  and password are entered by the user at login and are **never** written
  into the repo, files, or this README.
- Uploads default to the server's configured default channel. The app lets
  the user pick a channel per upload (`uploadChannel` / `channelName`).

## How to build (Android APK)

1. Push this folder to a GitHub repo (e.g. `yeshawn/imgbed-app`).
2. The workflow `.github/workflows/build-apk.yml` runs on push to `main`:
   `flutter pub get` → `flutter analyze` → launcher icons → `flutter build apk --release`.
3. Download `imgbed-app-release-apk` from the run's Artifacts.
4. Install the APK on an Android phone (sideload) and log in with the
   ImgBed admin account.

iOS: needs a macOS runner + Apple Developer signing ($99/yr for a real
device install). The workflow has a disabled placeholder job; keep it off
until signing is set up. `flutter build ios --release --no-codesign`
produces an unsigned build for testing only.

## What is still missing / TODO

- [ ] Run `flutter pub get`, `flutter analyze`, fix any warnings.
- [ ] First Actions APK build; install on the user's phone; smoke-test
      login → upload → file appears in the Telegram channel → copy link.
- [ ] Chunked upload UI: progress per chunk, resume on failure
      (API is mapped in FEATURES.md, UI wiring is partial).
- [ ] AI tagging UI (`/api/manage/ai/*`) — API mapped, screen is a stub.
- [ ] Push the repo + wire the Actions run; add a release tag `v0.1.0`.
- [ ] iOS signing setup (only when the user wants iOS).
- [ ] App icon: review on a real phone at 48dp; adjust if the cloud
      reads too small (the current icon is intentionally simple).

## Backend reference

API map: see [FEATURES.md](FEATURES.md). Source of truth is the upstream
code in `functions/` (cloned 2026-12-10 from
`MarSeventh/CloudFlare-ImgBed`) and the official docs at
`https://cfbed.sanyue.de/`.
