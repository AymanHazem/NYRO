import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../library/domain/track.dart';
import '../../player/domain/playback_context.dart';
import '../domain/playlist.dart';

class PlaylistCommands {
  PlaylistCommands(this._ref);

  final Ref _ref;

  Future<Playlist> createPlaylist(String name) {
    return _ref.read(playlistRepositoryProvider).createPlaylist(name);
  }

  Future<void> renamePlaylist(String playlistId, String newName) async {
    await _ref
        .read(playlistRepositoryProvider)
        .renamePlaylist(playlistId, newName);
    await _ref
        .read(playbackHandlerProvider)
        .updateActivePlaylistName(playlistId, newName.trim());
  }

  Future<void> deletePlaylist(String playlistId) async {
    await _ref.read(playlistRepositoryProvider).deletePlaylist(playlistId);
    await _ref.read(playbackHandlerProvider).handlePlaylistDeleted(playlistId);
  }

  Future<int> addTracks(String playlistId, List<int> trackIds) async {
    final added = await _ref
        .read(playlistRepositoryProvider)
        .addTracksToPlaylist(playlistId, trackIds);
    if (added > 0) {
      await _reconcileActivePlaylistQueue(playlistId);
    }
    return added;
  }

  Future<int> removeTracks(String playlistId, List<int> trackIds) async {
    final removed = await _ref
        .read(playlistRepositoryProvider)
        .removeTracksFromPlaylist(playlistId, trackIds);
    if (removed > 0) {
      await _reconcileActivePlaylistQueue(playlistId);
    }
    return removed;
  }

  /// Persists ONLY this playlist's independent order and reconciles the active
  /// queue if this playlist is currently playing.
  Future<void> reorderPlaylist(
    String playlistId,
    int oldIndex,
    int newIndex,
  ) async {
    await _ref
        .read(playlistRepositoryProvider)
        .reorderPlaylist(playlistId, oldIndex, newIndex);
    await _reconcileActivePlaylistQueue(playlistId);
  }

  /// Toggles membership in the persistent Favorites playlist.
  Future<bool> toggleFavorite(int trackId) async {
    final added = await _ref
        .read(playlistRepositoryProvider)
        .toggleFavoriteTrack(trackId);
    await _reconcileActivePlaylistQueue(AppConstants.favoritesPlaylistId);
    return added;
  }

  Future<void> playFromPlaylist({
    required Playlist playlist,
    required List<PlaylistTrackItem> items,
    required int startTrackId,
    bool? shuffleOverride,
  }) {
    final playable = [
      for (final item in items)
        if (item.track.isAvailable) item.track,
    ];
    return _ref
        .read(playbackHandlerProvider)
        .playFromSource(
          sourceTracks: playable,
          startTrackId: startTrackId,
          context: PlaybackContext.playlist(
            playlistId: playlist.id,
            name: playlist.name,
          ),
          shuffleOverride: shuffleOverride,
        );
  }

  Future<void> _reconcileActivePlaylistQueue(String playlistId) async {
    final handler = _ref.read(playbackHandlerProvider);
    if (!handler.isActiveSource(PlaybackContextType.playlist, playlistId)) {
      return;
    }
    final updatedItems = await _ref
        .read(playlistRepositoryProvider)
        .getPlaylistTracks(playlistId);
    final tracks = <Track>[for (final item in updatedItems) item.track];
    await handler.reconcileActiveSource(
      sourceType: PlaybackContextType.playlist,
      sourceId: playlistId,
      updatedTracks: tracks,
    );
  }
}

final playlistCommandsProvider = Provider<PlaylistCommands>(
  PlaylistCommands.new,
);
