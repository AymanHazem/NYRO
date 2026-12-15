import '../../../core/database/app_database.dart';
import '../../../core/database/daos/library_dao.dart';
import '../domain/track.dart';

class LibraryRepository {
  LibraryRepository(this._dao);

  final LibraryDao _dao;

  Stream<List<Track>> watchOrderedTracks() {
    return _dao.watchAvailableTracksOrdered().map(
      (rows) => rows.map(Track.fromRow).toList(),
    );
  }

  Future<List<Track>> getOrderedTracks() async {
    final rows = await _dao.getAvailableTracksOrdered();
    return rows.map(Track.fromRow).toList();
  }

  Stream<List<Track>> watchSearchTracks(String query) {
    return _dao
        .watchSearchTracks(query)
        .map((rows) => rows.map(Track.fromRow).toList());
  }

  Future<Track?> getTrackById(int id) async {
    final row = await _dao.getTrackById(id);
    return row == null ? null : Track.fromRow(row);
  }

  Future<List<Track>> getTracksByIds(List<int> ids) async {
    final rows = await _dao.getTracksByIds(ids);
    return rows.map(Track.fromRow).toList();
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
      (rows) => rows.map(Track.fromRow).toList(),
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

  static const String librarySortModePreferenceKey = 'library_sort_mode';

  Future<String?> getLibrarySortModeName() {
    return _dao.getPreference(librarySortModePreferenceKey);
  }

  Future<void> setLibrarySortModeName(String modeName) {
    return _dao.setPreference(librarySortModePreferenceKey, modeName);
  }

  Stream<ScanStateRow?> watchScanState() => _dao.watchScanState();

  Future<ScanStateRow?> getScanState() => _dao.getScanState();

  Stream<int> watchAvailableTrackCount() => _dao.watchAvailableTrackCount();
}
