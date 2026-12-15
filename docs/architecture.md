# NYRO Architecture Notes

## Boundaries

- **Presentation (`lib/features/*/presentation`, `lib/shared/widgets`)**: Dark-only Material 3 UI using NYRO theme tokens (`lib/core/theme/nyro_tokens.dart`, `nyro_theme.dart`) and bundled Manrope font. Widgets observe Riverpod streams and invoke controllers/commands without touching SQL or `MethodChannel`.
- **Domain (`lib/features/*/domain`)**: Pure Dart models (`Track`, `Playlist`, `PlaybackContext`, `PlaybackQueue`) and `PlaybackControllerContract`. `PlaybackQueue` handles repeat modes, 3-second previous restart threshold, in-memory shuffle/unshuffle, source reconciliation, and session queue edits without mutating database order.
- **Data (`lib/core/database`, `lib/features/*/data`)**: Drift SQLite database (`nyro_music_db`, schema v1, `PRAGMA foreign_keys = ON`) with `Tracks`, `LibraryOrders`, `Playlists`, `PlaylistTracks`, `PlaybackStates`, and `ScanStates`.
- **Playback (`lib/features/player/data/music_audio_handler.dart`)**: Single `MusicAudioHandler` extending `BaseAudioHandler` owns the sole `just_audio.AudioPlayer` (`maxSkipsOnError: 0`, `handleInterruptions: true`). `AudioSessionConfiguration.music()` is configured once at bootstrap (`lib/app/app_bootstrap.dart`) so audio focus and headphone-unplug events have one clear owner.
- **Android Kotlin bridge (`android/app/src/main/kotlin/dev/nyro/musicplayer/`)**:
  - `MainActivity.kt`: extends `AudioServiceActivity` so `audio_service` shares the Flutter engine.
  - `AudioPermissionHandler.kt`: API 33+ `READ_MEDIA_AUDIO` / API <=32 `READ_EXTERNAL_STORAGE` status, request, and App Settings launcher.
  - `MediaStoreQuery.kt`: volume-aware paginated `MediaStore.Audio.Media` queries (`_ID > ?`, `_ID ASC`, bounded page size) and bounded local thumbnail loader.
  - `MediaStoreBridge.kt`: `MethodChannel` (`dev.nyro.musicplayer/media_store`) and `EventChannel` (`dev.nyro.musicplayer/media_store_events`) executing queries on a background worker thread and observing MediaStore changes via `ContentObserver`.

## Ordering independence

- `library_order` stores global manual positions independently of `playlist_tracks`.
- `playlist_tracks` stores composite `(playlistId, trackId)` membership and per-playlist `position`.
- Reordering the library updates only `library_order` (preserving unavailable track slots).
- Reordering a playlist updates only that playlist's rows in `playlist_tracks`.
- Toggling shuffle modifies only the in-memory `PlaybackQueue` snapshot and never writes to `library_order` or `playlist_tracks`.
