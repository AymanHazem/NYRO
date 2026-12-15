import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/app_database.dart';
import '../core/platform/media_store_channel.dart';
import '../features/library/data/library_repository.dart';
import '../features/library/data/scan_coordinator.dart';
import '../features/library/domain/track.dart';
import '../features/player/data/playback_repository.dart';
import '../features/player/domain/playback_controller_contract.dart';
import '../features/playlists/data/playlist_repository.dart';
import '../features/playlists/domain/playlist.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError(
    'appDatabaseProvider must be overridden at bootstrap.',
  );
});

final mediaStoreClientProvider = Provider<MediaStoreClient>((ref) {
  return MethodChannelMediaStoreClient();
});

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return LibraryRepository(db.libraryDao);
});

final playlistRepositoryProvider = Provider<PlaylistRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return PlaylistRepository(db.playlistDao);
});

final playbackRepositoryProvider = Provider<PlaybackRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return PlaybackRepository(db.playbackStateDao);
});

final scanCoordinatorProvider = Provider<ScanCoordinator>((ref) {
  final coordinator = ScanCoordinator(
    mediaStoreClient: ref.watch(mediaStoreClientProvider),
    libraryRepository: ref.watch(libraryRepositoryProvider),
  );
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

final playbackHandlerProvider = Provider<PlaybackControllerContract>((ref) {
  throw UnimplementedError(
    'playbackHandlerProvider must be overridden at bootstrap.',
  );
});

/// Reactive manual-ordered list of available library tracks.
final libraryTracksProvider = StreamProvider<List<Track>>((ref) {
  return ref.watch(libraryRepositoryProvider).watchOrderedTracks();
});

/// Cached reactive local search stream keyed by normalized query.
final searchTracksProvider = StreamProvider.family<List<Track>, String>((
  ref,
  query,
) {
  return ref.watch(libraryRepositoryProvider).watchSearchTracks(query);
});

final libraryTrackCountProvider = StreamProvider<int>((ref) {
  return ref.watch(libraryRepositoryProvider).watchAvailableTrackCount();
});

final durationFilteredTracksProvider = StreamProvider<List<Track>>((ref) {
  return ref.watch(libraryRepositoryProvider).watchDurationFilteredTracks();
});

final favoriteTrackIdsProvider = StreamProvider<Set<int>>((ref) {
  return ref.watch(playlistRepositoryProvider).watchFavoriteTrackIds();
});

final scanStateDbProvider = StreamProvider<ScanStateRow?>((ref) {
  return ref.watch(libraryRepositoryProvider).watchScanState();
});

final scanProgressProvider = StreamProvider<ScanProgressState>((ref) async* {
  final coordinator = ref.watch(scanCoordinatorProvider);
  yield coordinator.currentState;
  yield* coordinator.stateStream;
});

final playlistsProvider = StreamProvider<List<PlaylistSummary>>((ref) {
  return ref.watch(playlistRepositoryProvider).watchPlaylists();
});

final playlistDetailProvider = StreamProvider.family<Playlist?, String>((
  ref,
  playlistId,
) {
  return ref.watch(playlistRepositoryProvider).watchPlaylist(playlistId);
});

final playlistTracksProvider =
    StreamProvider.family<List<PlaylistTrackItem>, String>((ref, playlistId) {
      return ref
          .watch(playlistRepositoryProvider)
          .watchPlaylistTracks(playlistId);
    });

final playbackSnapshotProvider = StreamProvider<NyroPlaybackSnapshot>((
  ref,
) async* {
  final handler = ref.watch(playbackHandlerProvider);
  yield handler.currentSnapshot;
  yield* handler.snapshotStream;
});

final playbackPositionProvider = StreamProvider<Duration>((ref) async* {
  final handler = ref.watch(playbackHandlerProvider);
  yield handler.currentPosition;
  yield* handler.positionStream;
});
