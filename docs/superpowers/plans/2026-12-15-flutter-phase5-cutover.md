# Flutter Phase 5: Cutover

**Goal:** The Flutter app in `mobile/` replaces the Capacitor app for Android and iOS. A user of Kasku+ 1.0.x updates by installing the new APK over the old one, without uninstalling and without losing synced data. The web app (React, `src/`) stays as it is, minus the Capacitor glue.

## What changes

| Area | Change |
|---|---|
| Identity | The Flutter Android app already used `applicationId com.kasku.plus`, and the iOS bundle id was already `com.kasku.plus`. The release build is now signed with the **same keystore** as the Capacitor releases: `mobile/android/app/build.gradle.kts` reads `KASKU_KEYSTORE_FILE`, `KASKU_KEYSTORE_PASSWORD`, `KASKU_KEY_ALIAS` and `KASKU_KEY_PASSWORD`, as `android/app/build.gradle` did. |
| Version | Same scheme as before: tag `v1.2.3` gives versionName `1.2.3` and versionCode `10203`. The last Capacitor release is 1.0.2 (10002), so the workflow refuses anything at or below it. The first Flutter release is **v1.1.0**. |
| Look | The Capacitor launcher icons (including the adaptive icon) and splash images are copied into `mobile/android/app/src/main/res`. The Android 12+ splash background is ink (#171717). iOS gets the same 1024 px icon and the splash logo on ink. |
| Release | `.github/workflows/release.yml` builds `flutter build apk --release` with the Supabase secrets as `--dart-define`s. It checks that the APK is not debug-signed and has the expected id and version, then publishes it with `.github/release-notes.md` on top of the generated notes. |
| Removed | `android/`, `ios/`, `capacitor.config.json`, `.github/workflows/mobile.yml` (the Capacitor build; `flutter.yml` builds the Flutter APK and iOS), every `@capacitor/*` package and the `cap` npm scripts, `src/native.js` and its uses. The web saves files through the browser's download, the dialogs no longer register with an Android back button, and the quotes code drops the CapacitorHttp branch. |
| Moved | `resources/` (full-size icon and splash sources, written by `scripts/icons.mjs`) is now `mobile/branding/`. |
| Docs | `MOBILE.md` is rewritten for Flutter. The README stack table and folder list are updated. |

## The cutover risk, and how it is handled

The Capacitor app keeps unsent edits and receipt photos in the WebView's storage, which the Flutter app cannot read. Synced data is safe: the Flutter app downloads everything after sign-in.

- Every release page starts with `.github/release-notes.md`, in Indonesian and English. It tells users of 1.0.x to open the old app online once, wait for "Tersinkron" (synced), and export a backup if they want to keep receipt photos. Users read the release page before downloading the APK, so they see it before updating.
- The Flutter app stores its sign-in separately (secure storage), so users sign in once after updating. The release notes say so.

## Steps for the release (done by the maintainer)

1. Merge this PR.
2. Try a debug APK from the Flutter CI run on a phone that has Kasku+ 1.0.2 installed. It will not install over the release-signed app, since the keys differ: use a second phone or the emulator for the debug build.
3. Push the tag `v1.1.0`. The workflow builds, verifies and publishes the release.
4. Install `kasku-plus-1.1.0.apk` over 1.0.2 and check:
   - It installs as an update.
   - Sign-in works and the data syncs down.
   - A backup made in 1.0.2 restores its receipt photos.
