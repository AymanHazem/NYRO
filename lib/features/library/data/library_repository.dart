import '../../../core/database/daos/library_dao.dart';
import '../domain/library_sort_mode.dart';
import '../domain/track.dart';

class LibraryRepository {
  LibraryRepository(this._dao);

  final LibraryDao _dao;

  static const String librarySortModePreferenceKey = 'library_sort_mode';

  Stream<List<Track>> watchOrderedTracks() {
    return _dao.watchAvailableTracksOrdered().map(
      (rows) => [for (final row in rows) Track.fromRow(row)],
    );
  }

  Future<List<Track>> getOrderedTracks() async {
    final rows = await _dao.getAvailableTracksOrdered();
    return [for (final row in rows) Track.fromRow(row)];
  }

  Future<bool> hasAnyVisibleTrack() => _dao.hasAnyVisibleTrack();

  Stream<List<Track>> watchSearchTracks(String query) {
    return _dao
        .watchSearchTracks(query)
        .map((rows) => [for (final row in rows) Track.fromRow(row)]);
  }

  Future<Track?> getTrackById(int id) async {
    final row = await _dao.getTrackById(id);
    return row == null ? null : Track.fromRow(row);
  }

  Future<List<int>> upsertScannedBatch(
    List<UpsertTrackInput> items, {
    int? nowMs,
  }) {
    return _dao.upsertScannedBatch(items, nowMs: nowMs);
  }

  Future<int> reconcileUnavailableTracks(Set<int> observedIds, {int? nowMs}) {
    return _dao.reconcileUnavailableTracks(observedIds, nowMs: nowMs);
  }

  Future<void> reorderLibrary(int oldIndex, int newIndex) {
    return _dao.reorderAvailableLibrary(oldIndex, newIndex);
  }

  Future<void> setAvailableLibraryOrder(List<int> orderedVisibleIds) {
    return _dao.setAvailableLibraryOrder(orderedVisibleIds);
  }

  Stream<List<Track>> watchDurationFilteredTracks() {
    return _dao.watchDurationFilteredTracks().map(
      (rows) => [for (final row in rows) Track.fromRow(row)],
    );
  }

  Future<void> setTrackUserIncluded(int trackId, bool included) {
    return _dao.setTrackUserIncluded(trackId, included);
  }

  Future<Track?> renameTrack(int trackId, String newTitle) async {
    final row = await _dao.renameTrack(trackId: trackId, rawTitle: newTitle);
    return row == null ? null : Track.fromRow(row);
  }

  Future<void> deleteTrackFromLibrary(int trackId) {
    return _dao.deleteTrackFromLibrary(trackId);
  }

  Future<void> deleteTrackPermanently(int trackId) {
    return _dao.deleteTrackPermanently(trackId);
  }

  Future<LibrarySortMode?> getLibrarySortMode() async {
    final raw = await _dao.getPreference(librarySortModePreferenceKey);
    return LibrarySortMode.tryParse(raw);
  }

  Future<void> setLibrarySortMode(LibrarySortMode mode) {
    return _dao.setPreference(librarySortModePreferenceKey, mode.name);
  }

  Future<bool> hasCompletedInitialScan() async {
    final state = await _dao.getScanState();
    return state?.lastSuccessfulScanAtMs != null;
  }
}
