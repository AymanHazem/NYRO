import 'dart:math';

import '../../../core/database/daos/playlist_dao.dart';
import '../domain/playlist.dart';

class PlaylistRepository {
  PlaylistRepository(this._dao, {Random? random})
    : _random = random ?? Random.secure();

  final PlaylistDao _dao;
  final Random _random;

  String _generatePlaylistId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')];
    return '${hex.sublist(0, 4).join()}-${hex.sublist(4, 6).join()}-'
        '${hex.sublist(6, 8).join()}-${hex.sublist(8, 10).join()}-'
        '${hex.sublist(10, 16).join()}';
  }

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
    final row = await _dao.createPlaylist(
      id: _generatePlaylistId(),
      rawName: name,
    );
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
}
