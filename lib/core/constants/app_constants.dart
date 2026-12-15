abstract final class AppConstants {
  static const String appName = 'NYRO';
  static const String appVersion = '1.0.0';
  static const String applicationId = 'dev.nyro.musicplayer';

  static const String mediaStoreMethodChannel =
      'dev.nyro.musicplayer/media_store';
  static const String mediaStoreEventChannel =
      'dev.nyro.musicplayer/media_store_events';

  static const String audioNotificationChannelId =
      'dev.nyro.musicplayer.channel.playback';
  static const String audioNotificationChannelName = 'NYRO Playback';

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
    final steps = (clamped / playbackSpeedStep).round();
    return (steps * playbackSpeedStep).clamp(
      minPlaybackSpeed,
      maxPlaybackSpeed,
    );
  }

  static const Duration previousRestartThreshold = Duration(seconds: 3);
  static const Duration progressPersistInterval = Duration(seconds: 5);

  static const String favoritesPlaylistId = 'favorites';
  static const String favoritesPlaylistName = 'Favorites';

  // Automatic library duration filter: exclude tracks shorter than 2 minutes
  // unless explicitly included by the user (no upper duration limit).
  static const int minAutoIncludeDurationMs = 2 * 60 * 1000;
}
