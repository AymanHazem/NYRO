# NYRO

NYRO is a personal, offline, dark-only Android music player built with Flutter, Drift (SQLite), `just_audio`, `audio_service`, and a Kotlin Android MediaStore bridge.

## Features

- **Android MediaStore discovery**: Uses `ContentResolver` and `MediaStore.Audio` with bounded pagination (300 rows/page) across external volumes. Plays audio via `content://` URIs without copying or modifying source files.
- **Granular runtime permissions**: Requests `READ_MEDIA_AUDIO` on Android 13+ (API 33+) and `READ_EXTERNAL_STORAGE` (capped at API 32) on older Android versions. Re-checks permission on app resume.
- **Persistent global manual library ordering**: Drag-and-drop library order is stored in SQLite (`library_order`). Re-scans append newly discovered tracks without resetting manual order.
- **Independent per-playlist ordering**: Create, rename, and delete playlists; add and remove tracks without touching device audio files. Each playlist persists its own independent track order in `playlist_tracks`.
- **Full playback engine**: Single `just_audio` `AudioPlayer` owned by one `MusicAudioHandler` (`audio_service`), with play/pause/resume, seek, next/previous (3-second restart threshold), playback speed (0.5x to 2.0x), repeat (off/all/one), non-destructive in-memory shuffle, session queue reordering, and paused cold-start resume.
- **Background playback & controls**: Foreground media service (`mediaPlayback`), Android notification controls, lock-screen controls, headset/Bluetooth media buttons, and `audio_session` music focus/interruption handling.
- **Offline local search**: SQL-backed search across track titles, artists, and albums.

## Prerequisites

- Flutter SDK (tested with Flutter 3.50.3 / Dart 3.14.3)
- Android SDK (API 26+ minimum, compiled against Android SDK 36)
- Java 17+ / Gradle 9.5 (configured in `android/gradle/wrapper`)
- ADB (`adb`) for USB installation onto an Android phone

## Build and test commands

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build apk --release
```

Output release APK:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## Installing on an Android phone

### Over USB (ADB)

1. Enable Developer Options and USB Debugging on your phone.
2. Connect the phone and run:

```bash
adb devices
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Using `-r` preserves local playlists, manual order, and playback state as long as the application ID (`dev.nyro.musicplayer`) and signing certificate match.

### Personal release signing

By default, release builds fall back to debug signing when `android/key.properties` is absent. For durable long-term updates on your personal phone:

1. Generate a private keystore locally (never commit it):
   ```bash
   keytool -genkey -v -keystore nyro-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias nyro
   ```
2. Create `android/key.properties` (excluded from Git):
   ```properties
   storePassword=<your-store-password>
   keyPassword=<your-key-password>
   keyAlias=nyro
   storeFile=/absolute/path/to/nyro-release.jks
   ```
3. Rebuild with `flutter build apk --release`.

## Known limitations

- **Device-dependent codecs**: MP3, M4A/AAC, WAV, FLAC, OGG, and OPUS are supported via Android's Media3/ExoPlayer decoders; AMR is best-effort and depends on the specific device/ROM.
- **Vendor battery optimization**: Aggressive OEM background-process killers can stop background audio if battery optimization is enforced; exempting NYRO in Android battery settings may be needed on some phones.
- **Local-only storage**: Uninstalling NYRO or clearing app data removes local playlists and manual ordering; no cloud sync or backup/restore is included in this version.
- **Application ID note**: Uses lowercase `dev.nyro.musicplayer` to conform to Android/Kotlin package naming standards.
