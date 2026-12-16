import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';

import '../core/constants/app_constants.dart';
import '../core/database/app_database.dart';
import '../core/logging/app_logger.dart';
import '../core/platform/media_store_channel.dart';
import '../core/theme/nyro_tokens.dart';
import '../features/library/data/library_repository.dart';
import '../features/library/data/scan_coordinator.dart';
import '../features/library/domain/library_sort_mode.dart';
import '../features/player/data/music_audio_handler.dart';
import '../features/player/data/playback_repository.dart';
import '../features/playlists/data/playlist_repository.dart';

class BootstrapResult {
  const BootstrapResult({
    required this.database,
    required this.mediaStoreClient,
    required this.playbackHandler,
    required this.scanCoordinator,
    required this.initialLibrarySortMode,
    this.launchedWithExternalAudio = false,
  });

  final AppDatabase database;
  final MediaStoreClient mediaStoreClient;
  final MusicAudioHandler playbackHandler;
  final ScanCoordinator scanCoordinator;
  final LibrarySortMode initialLibrarySortMode;
  final bool launchedWithExternalAudio;
}

Future<BootstrapResult> bootstrapNyro() async {
  final database = AppDatabase.defaults();
  final mediaStoreClient = MethodChannelMediaStoreClient();
  final libraryRepository = LibraryRepository(database.libraryDao);
  final playlistRepository = PlaylistRepository(database.playlistDao);
  final playbackRepository = PlaybackRepository(database.playbackStateDao);

  // Overlap local SQLite preference load with platform audio initialization.
  final sortModeFuture = libraryRepository.getLibrarySortMode();

  try {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  } catch (e) {
    AppLogger.error('Bootstrap', 'AudioSession configuration failed', e);
  }

  MusicAudioHandler buildHandler() => MusicAudioHandler(
    playbackRepository: playbackRepository,
    libraryRepository: libraryRepository,
    playlistRepository: playlistRepository,
    mediaStoreClient: mediaStoreClient,
  );

  late final MusicAudioHandler audioHandler;
  try {
    audioHandler = await AudioService.init<MusicAudioHandler>(
      builder: buildHandler,
      config: const AudioServiceConfig(
        androidResumeOnClick: false,
        androidNotificationChannelId: AppConstants.audioNotificationChannelId,
        androidNotificationChannelName:
            AppConstants.audioNotificationChannelName,
        androidNotificationChannelDescription:
            'Media playback controls for NYRO',
        androidNotificationOngoing: false,
        androidStopForegroundOnPause: true,
        androidNotificationIcon: 'drawable/ic_stat_nyro',
        notificationColor: NyroColors.accentStrong,
        artDownscaleWidth: 512,
        artDownscaleHeight: 512,
      ),
    );
    AudioService.asyncError.listen((Object error) {
      AppLogger.error('AudioService', 'Async platform error', error);
    });
  } catch (e, st) {
    AppLogger.error(
      'Bootstrap',
      'AudioService.init fell back to direct MusicAudioHandler',
      e,
      st,
    );
    audioHandler = buildHandler();
  }

  final scanCoordinator = ScanCoordinator(
    mediaStoreClient: mediaStoreClient,
    libraryRepository: libraryRepository,
  )..startObservingChanges();

  final initialLibrarySortMode =
      await sortModeFuture ?? LibrarySortMode.recentlyAdded;

  final initialExternalAudio = await mediaStoreClient
      .consumeInitialExternalAudio();
  var launchedWithExternalAudio = false;
  if (initialExternalAudio != null) {
    launchedWithExternalAudio = await audioHandler.playExternalAudio(
      initialExternalAudio,
    );
  }
  if (!launchedWithExternalAudio) {
    // Restore last track & position in paused state (never autoplays).
    unawaited(audioHandler.restoreSavedState());
  }

  return BootstrapResult(
    database: database,
    mediaStoreClient: mediaStoreClient,
    playbackHandler: audioHandler,
    scanCoordinator: scanCoordinator,
    initialLibrarySortMode: initialLibrarySortMode,
    launchedWithExternalAudio: launchedWithExternalAudio,
  );
}
