abstract final class AppConstants {
  static const String appName = 'NYRO';
  static const String appVersion = '1.0.0';

  static const String mediaStoreMethodChannel =
      'dev.nyro.musicplayer/media_store';
  static const String mediaStoreEventChannel =
      'dev.nyro.musicplayer/media_store_events';
  static const String externalAudioEventChannel =
      'dev.nyro.musicplayer/external_audio_events';

  static const String audioNotificationChannelId =
      'dev.nyro.musicplayer.channel.playback.v2';
  static const String audioNotificationChannelName = 'NYRO Playback';

  static const int singletonRowId = 1;
  static const int sqlInChunkSize = 400;
  static const int mediaStorePageSize = 300;
  static const Duration mediaObserverDebounce = Duration(milliseconds: 750);
  static const Duration searchDebounce = Duration(milliseconds: 220);

  static const double minPlaybackSpeed = 1.0;
  static const double maxPlaybackSpeed = 3.0;
  static const double defaultPlaybackSpeed = 1.0;
  static const double playbackSpeedStep = 0.25;
  static const List<double> speedPresets = [
    1.0,
    1.25,
    1.5,
    1.75,
    2.0,
    2.25,
    2.5,
    2.75,
    3.0,
  ];

  static double normalizePlaybackSpeed(double speed) {
    final clamped = speed.clamp(minPlaybackSpeed, maxPlaybackSpeed);
    return (clamped / playbackSpeedStep).round() * playbackSpeedStep;
  }

  static bool isDefaultPlaybackSpeed(double speed) {
    return (speed - defaultPlaybackSpeed).abs() < 0.01;
  }

  static const Duration progressPersistInterval = Duration(seconds: 5);
  static const Duration seekStepDuration = Duration(seconds: 10);

  static const String favoritesPlaylistId = 'favorites';
  static const String favoritesPlaylistName = 'Favorites';
  static const String libraryContextWireValue = 'library';

  // Exclude tracks shorter than 2 minutes unless manually included.
  static const int minAutoIncludeDurationMinutes = 2;
  static const int minAutoIncludeDurationMs =
      minAutoIncludeDurationMinutes * 60 * 1000;
}
