# NYRO

An offline music player for Android that plays local audio files on your device with no accounts, ads, or internet connection.

## Download

Requires Android 8.0 (API 26) or higher.

- **[Download for ARM64 (`NYRO-v1.0.0-arm64.apk`)](https://github.com/AymanHazem/NYRO/releases/download/v1.0.0/NYRO-v1.0.0-arm64.apk)** — smaller file (~23 MB), works on most modern Android phones.
- **[Download Universal (`NYRO-v1.0.0-universal.apk`)](https://github.com/AymanHazem/NYRO/releases/download/v1.0.0/NYRO-v1.0.0-universal.apk)** — larger file (~63 MB), works on any Android device if ARM64 fails to install.

You can also browse previous builds on the [Releases](https://github.com/AymanHazem/NYRO/releases) page.

## Features

- Scans audio files already on your phone without copying or modifying them.
- Drag-and-drop custom ordering for your library that stays intact when you rescan.
- Playlists with their own independent track order, plus multi-select to add or remove tracks quickly.
- Full playback controls: seek bar with 10-second step-seek, playback speed (0.5x to 2.0x), repeat (off, all, one), shuffle, and live queue reordering.
- Saves your playback position per track and resumes where you left off when you reopen the app.
- Background playback with notification, lock-screen, and Bluetooth/headset controls.
- Instant offline search across titles, artists, and albums.

## How to Install

### Directly on your phone

1. Download either the ARM64 or Universal APK from the links above.
2. Open the downloaded `.apk` file from your notifications or file manager.
3. If Android prompts you, allow your browser or file manager to install unknown apps.
4. Open NYRO and grant audio/storage permission when asked so it can read your local music.

### Over USB (ADB)

If you have Developer Options and USB Debugging enabled on your phone:

```bash
adb install -r NYRO-v1.0.0-arm64.apk
```

The `-r` flag updates an existing install without wiping your playlists, custom order, or saved positions.

## Building from Source

Built with Flutter, Drift (SQLite), `just_audio`, `audio_service`, and a Kotlin MediaStore bridge.

Requirements:
- Flutter SDK (tested with Flutter 3.50.3 / Dart 3.14.3)
- Android SDK (minSdk 26) and Java 17+

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter build apk --release
```

To build separate per-ABI APKs (including ARM64):

```bash
flutter build apk --release --split-per-abi
```

Output APKs are written to `build/app/outputs/flutter-apk/`.

### Release signing

Release builds fall back to debug signing if `android/key.properties` is not present. To sign your own builds so future updates install cleanly over older ones:

1. Create a local keystore (do not commit it):
   ```bash
   keytool -genkey -v -keystore nyro-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias nyro
   ```
2. Create `android/key.properties`:
   ```properties
   storePassword=<store-password>
   keyPassword=<key-password>
   keyAlias=nyro
   storeFile=/absolute/path/to/nyro-release.jks
   ```
3. Run `flutter build apk --release`.

## Notes

- **Supported formats:** MP3, M4A/AAC, WAV, FLAC, OGG, and OPUS are supported via Android's built-in decoders. AMR support varies by device.
- **Background audio:** Some phone brands aggressively kill background apps. If music stops when the screen turns off, disable battery optimization for NYRO in Android settings.
- **Local data only:** Playlists, manual ordering, and resume positions are stored only on your device. Uninstalling the app or clearing its data removes them.
