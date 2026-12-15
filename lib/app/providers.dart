import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/app_database.dart';
import '../core/platform/media_store_channel.dart';
import '../features/library/data/library_repository.dart';
import '../features/library/data/scan_coordinator.dart';
import '../features/library/domain/track.dart';
import '../features/player/data/music_audio_handler.dart';
import '../features/player/domain/playback_snapshot.dart';
import '../features/playlists/data/playlist_repository.dart';
import '../features/playlists/domain/playlist.dart';

Stream<T> _seededStream<T>(T initial, Stream<T> stream) async* {
  yield initial;
  yield* stream;
}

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

final scanCoordinatorProvider = Provider<ScanCoordinator>((ref) {
  final coordinator = ScanCoordinator(
    mediaStoreClient: ref.watch(mediaStoreClientProvider),
    libraryRepository: ref.watch(libraryRepositoryProvider),
  );
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

final playbackHandlerProvider = Provider<MusicAudioHandler>((ref) {
  throw UnimplementedError(
    'playbackHandlerProvider must be overridden at bootstrap.',
  );
});

final libraryTracksProvider = StreamProvider<List<Track>>((ref) {
  return ref.watch(libraryRepositoryProvider).watchOrderedTracks();
});

final searchTracksProvider = StreamProvider.autoDispose
    .family<List<Track>, String>((ref, query) {
      return ref.watch(libraryRepositoryProvider).watchSearchTracks(query);
    });

final durationFilteredTracksProvider = StreamProvider<List<Track>>((ref) {
  return ref.watch(libraryRepositoryProvider).watchDurationFilteredTracks();
});

final favoriteTrackIdsProvider = StreamProvider<Set<int>>((ref) {
  return ref.watch(playlistRepositoryProvider).watchFavoriteTrackIds();
});

final scanProgressProvider = StreamProvider<ScanProgressState>((ref) {
  final coordinator = ref.watch(scanCoordinatorProvider);
  return _seededStream(coordinator.currentState, coordinator.stateStream);
});

final playlistsProvider = StreamProvider<List<PlaylistSummary>>((ref) {
  return ref.watch(playlistRepositoryProvider).watchPlaylists();
});

final playlistDetailProvider = StreamProvider.autoDispose
    .family<Playlist?, String>((ref, playlistId) {
      return ref.watch(playlistRepositoryProvider).watchPlaylist(playlistId);
    });

final playlistTracksProvider = StreamProvider.autoDispose
    .family<List<PlaylistTrackItem>, String>((ref, playlistId) {
      return ref
          .watch(playlistRepositoryProvider)
          .watchPlaylistTracks(playlistId);
    });

final playbackSnapshotProvider = StreamProvider<NyroPlaybackSnapshot>((ref) {
  final handler = ref.watch(playbackHandlerProvider);
  return _seededStream(handler.currentSnapshot, handler.snapshotStream);
});

final playbackPositionProvider = StreamProvider<Duration>((ref) {
  final handler = ref.watch(playbackHandlerProvider);
  return _seededStream(handler.currentPosition, handler.positionStream);
});

/// Narrow derived state for track lists so playback progress / queue metadata
/// changes do not trigger full list rebuilds.
final activePlaybackTrackProvider = Provider<({int? trackId, bool isPlaying})>((
  ref,
) {
  return ref.watch(
    playbackSnapshotProvider.select(
      (s) => (
        trackId: s.value?.currentTrack?.id,
        isPlaying: s.value?.isPlaying ?? false,
      ),
    ),
  );
});
