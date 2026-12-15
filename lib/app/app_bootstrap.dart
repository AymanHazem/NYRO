import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/constants/app_constants.dart';
import '../core/database/app_database.dart';
import '../core/logging/app_logger.dart';
import '../core/platform/media_store_channel.dart';
import '../core/theme/nyro_theme.dart';
import '../core/theme/nyro_tokens.dart';
import '../features/library/data/library_repository.dart';
import '../features/library/data/scan_coordinator.dart';
import '../features/library/presentation/library_controller.dart';
import '../features/player/data/music_audio_handler.dart';
import '../features/player/data/playback_repository.dart';
import '../features/player/domain/playback_controller_contract.dart';
import '../features/playlists/data/playlist_repository.dart';

class BootstrapResult {
  const BootstrapResult({
    required this.database,
    required this.mediaStoreClient,
    required this.playbackHandler,
    required this.scanCoordinator,
    required this.initialLibrarySortMode,
  });

  final AppDatabase database;
  final MediaStoreClient mediaStoreClient;
  final PlaybackControllerContract playbackHandler;
  final ScanCoordinator scanCoordinator;
  final LibrarySortMode initialLibrarySortMode;
}

Future<BootstrapResult> bootstrapNyro() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(NyroTheme.systemOverlayStyle);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final database = AppDatabase.defaults();
  final mediaStoreClient = MethodChannelMediaStoreClient();
  final libraryRepository = LibraryRepository(database.libraryDao);
  final playlistRepository = PlaylistRepository(database.playlistDao);
  final playbackRepository = PlaybackRepository(database.playbackStateDao);

  // Configure Android audio focus/session for music once at startup.
  try {
    final session = await AudioSession.instance.timeout(
      const Duration(seconds: 3),
    );
    await session
        .configure(const AudioSessionConfiguration.music())
        .timeout(const Duration(seconds: 3));
  } catch (e) {
    AppLogger.error('Bootstrap', 'AudioSession configuration failed', e);
  }

  late final MusicAudioHandler audioHandler;
  try {
    audioHandler = await AudioService.init<MusicAudioHandler>(
      builder: () => MusicAudioHandler(
        playbackRepository: playbackRepository,
        libraryRepository: libraryRepository,
        playlistRepository: playlistRepository,
        mediaStoreClient: mediaStoreClient,
      ),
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
    ).timeout(const Duration(seconds: 5));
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
    audioHandler = MusicAudioHandler(
      playbackRepository: playbackRepository,
      libraryRepository: libraryRepository,
      playlistRepository: playlistRepository,
      mediaStoreClient: mediaStoreClient,
    );
  }

  final scanCoordinator = ScanCoordinator(
    mediaStoreClient: mediaStoreClient,
    libraryRepository: libraryRepository,
  )..startObservingChanges();

  String? savedSortModeName;
  try {
    savedSortModeName = await libraryRepository
        .getLibrarySortModeName()
        .timeout(const Duration(seconds: 3));
  } catch (e) {
    AppLogger.error('Bootstrap', 'Failed to read saved library sort mode', e);
  }
  final initialLibrarySortMode =
      LibrarySortMode.tryParse(savedSortModeName) ??
      LibrarySortMode.recentlyAdded;

  // Restore last track & position in paused state (never autoplays).
  unawaited(audioHandler.restoreSavedState());

  return BootstrapResult(
    database: database,
    mediaStoreClient: mediaStoreClient,
    playbackHandler: audioHandler,
    scanCoordinator: scanCoordinator,
    initialLibrarySortMode: initialLibrarySortMode,
  );
}
