import 'package:uuid/uuid.dart';

import '../../../core/database/daos/playlist_dao.dart';
import '../domain/playlist.dart';

class PlaylistRepository {
  PlaylistRepository(this._dao, {Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final PlaylistDao _dao;
  final Uuid _uuid;

  Stream<List<PlaylistSummary>> watchPlaylists() {
    return _dao.watchPlaylistsWithSummary().map(
      (rows) => rows.map(PlaylistSummary.fromRow).toList(),
    );
  }

  Stream<Playlist?> watchPlaylist(String playlistId) {
    return _dao
        .watchPlaylist(playlistId)
        .map((row) => row == null ? null : Playlist.fromRow(row));
  }

  Future<Playlist?> getPlaylist(String playlistId) async {
    final row = await _dao.getPlaylist(playlistId);
    return row == null ? null : Playlist.fromRow(row);
  }

  Stream<List<PlaylistTrackItem>> watchPlaylistTracks(String playlistId) {
    return _dao
        .watchPlaylistTracks(playlistId)
        .map((rows) => rows.map(PlaylistTrackItem.fromRow).toList());
  }

  Future<List<PlaylistTrackItem>> getPlaylistTracks(String playlistId) async {
    final rows = await _dao.getPlaylistTracks(playlistId);
    return rows.map(PlaylistTrackItem.fromRow).toList();
  }

  Future<Playlist> createPlaylist(String name) async {
    final row = await _dao.createPlaylist(id: _uuid.v4(), rawName: name);
    return Playlist.fromRow(row);
  }

  Future<void> renamePlaylist(String playlistId, String newName) {
    return _dao.renamePlaylist(playlistId: playlistId, rawName: newName);
  }

  Future<void> deletePlaylist(String playlistId) {
    return _dao.deletePlaylist(playlistId);
  }

  Future<int> addTracksToPlaylist(String playlistId, List<int> trackIds) {
    return _dao.addTracksToPlaylist(playlistId: playlistId, trackIds: trackIds);
  }

  Future<void> removeTracksFromPlaylist(String playlistId, List<int> trackIds) {
    return _dao.removeTracksFromPlaylist(
      playlistId: playlistId,
      trackIds: trackIds,
    );
  }

  Future<void> reorderPlaylist(String playlistId, int oldIndex, int newIndex) {
    return _dao.reorderPlaylist(
      playlistId: playlistId,
      oldIndex: oldIndex,
      newIndex: newIndex,
    );
  }

  Stream<Set<int>> watchFavoriteTrackIds() => _dao.watchFavoriteTrackIds();

  Future<bool> toggleFavoriteTrack(int trackId) =>
      _dao.toggleFavoriteTrack(trackId);

  Future<bool> addFavoriteTrack(int trackId) => _dao.addFavoriteTrack(trackId);
}
