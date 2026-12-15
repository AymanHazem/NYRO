import 'package:drift/drift.dart';

import '../../constants/app_constants.dart';
import '../../errors/app_failure.dart';
import '../../utils/formatters.dart';
import '../app_database.dart';
import '../tables/tables.dart';

part 'library_dao.g.dart';

class UpsertTrackInput {
  const UpsertTrackInput({
    required this.volumeName,
    required this.mediaStoreId,
    required this.contentUri,
    this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.mimeType,
    this.sizeBytes,
    this.dateAddedSeconds,
    this.dateModifiedSeconds,
    this.albumId,
    this.relativePath,
  });

  final String volumeName;
  final int mediaStoreId;
  final String contentUri;
  final String? title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final String? mimeType;
  final int? sizeBytes;
  final int? dateAddedSeconds;
  final int? dateModifiedSeconds;
  final int? albumId;
  final String? relativePath;

  String get identityKey => '$volumeName::$mediaStoreId';
}

class TrackWithOrder {
  const TrackWithOrder({required this.track, required this.position});

  final TrackRow track;
  final int position;
}

@DriftAccessor(
  tables: [
    Tracks,
    LibraryOrders,
    ScanStates,
    Playlists,
    PlaylistTracks,
    PlaybackStates,
    AppPreferences,
  ],
)
class LibraryDao extends DatabaseAccessor<AppDatabase> with _$LibraryDaoMixin {
  LibraryDao(super.db);

  Expression<bool> _isLibraryVisibleFilter() {
    return tracks.isAvailable.equals(true) &
        tracks.userHidden.equals(false) &
        (tracks.userIncluded.equals(true) |
            tracks.durationMs.isNull() |
            tracks.durationMs.isBiggerOrEqualValue(
              AppConstants.minAutoIncludeDurationMs,
            ));
  }

  Expression<bool> _isDurationExcludedFilter() {
    return tracks.isAvailable.equals(true) &
        (tracks.userHidden.equals(true) |
            (tracks.userIncluded.equals(false) &
                tracks.durationMs.isNotNull() &
                tracks.durationMs.isSmallerThanValue(
                  AppConstants.minAutoIncludeDurationMs,
                )));
  }

  bool _isTrackRowVisibleInLibrary(TrackRow row) {
    if (!row.isAvailable || row.userHidden) return false;
    if (row.userIncluded) return true;
    final dur = row.durationMs;
    if (dur == null) return true;
    return dur >= AppConstants.minAutoIncludeDurationMs;
  }

  /// Watches all available tracks visible in the library, ordered by persistent
  /// manual [LibraryOrders.position].
  Stream<List<TrackRow>> watchAvailableTracksOrdered() {
    final query =
        select(tracks).join([
            innerJoin(
              libraryOrders,
              libraryOrders.trackId.equalsExp(tracks.id),
            ),
          ])
          ..where(_isLibraryVisibleFilter())
          ..orderBy([
            OrderingTerm.asc(libraryOrders.position),
            OrderingTerm.asc(tracks.id),
          ]);

    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(tracks)).toList(),
    );
  }

  Future<List<TrackRow>> getAvailableTracksOrdered() async {
    final query =
        select(tracks).join([
            innerJoin(
              libraryOrders,
              libraryOrders.trackId.equalsExp(tracks.id),
            ),
          ])
          ..where(_isLibraryVisibleFilter())
          ..orderBy([
            OrderingTerm.asc(libraryOrders.position),
            OrderingTerm.asc(tracks.id),
          ]);

    final rows = await query.get();
    return rows.map((row) => row.readTable(tracks)).toList();
  }

  /// Watches tracks excluded from Library — either shorter than 2 minutes or
  /// removed from Library by the user.
  Stream<List<TrackRow>> watchDurationFilteredTracks() {
    final query = select(tracks)
      ..where((_) => _isDurationExcludedFilter())
      ..orderBy([
        (t) => OrderingTerm.desc(t.updatedAtMs),
        (t) => OrderingTerm.asc(t.title),
      ]);
    return query.watch();
  }

  /// Marks a track as manually included (restoring it to Library if hidden)
  /// or returns a short track to automatic filtering.
  Future<void> setTrackUserIncluded(int trackId, bool included) async {
    await transaction(() async {
      await (update(tracks)..where((t) => t.id.equals(trackId))).write(
        TracksCompanion(
          userIncluded: Value(included),
          userHidden: included ? const Value(false) : const Value.absent(),
        ),
      );
      if (included) {
        final existingOrder = await (select(
          libraryOrders,
        )..where((o) => o.trackId.equals(trackId))).getSingleOrNull();
        if (existingOrder == null) {
          final maxPosExp = libraryOrders.position.max();
          final maxPosRow = await (selectOnly(
            libraryOrders,
          )..addColumns([maxPosExp])).getSingleOrNull();
          final nextPosition = (maxPosRow?.read(maxPosExp) ?? -1) + 1;
          await into(libraryOrders).insert(
            LibraryOrdersCompanion.insert(
              trackId: Value(trackId),
              position: nextPosition,
            ),
            mode: InsertMode.insertOrIgnore,
          );
        }
      }
    });
  }

  /// SQL-backed local search across title, artist, and album within library tracks.
  Stream<List<TrackRow>> watchSearchTracks(String rawQuery) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      return watchAvailableTracksOrdered();
    }
    final pattern = '%${_escapeLike(trimmed.toLowerCase())}%';
    final query =
        select(tracks).join([
            innerJoin(
              libraryOrders,
              libraryOrders.trackId.equalsExp(tracks.id),
            ),
          ])
          ..where(
            _isLibraryVisibleFilter() &
                (tracks.title.lower().like(pattern) |
                    tracks.artist.lower().like(pattern) |
                    tracks.album.lower().like(pattern)),
          )
          ..orderBy([
            OrderingTerm.asc(libraryOrders.position),
            OrderingTerm.asc(tracks.id),
          ]);

    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(tracks)).toList(),
    );
  }

  Future<TrackRow?> getTrackById(int trackId) {
    return (select(
      tracks,
    )..where((t) => t.id.equals(trackId))).getSingleOrNull();
  }

  Future<List<TrackRow>> getTracksByIds(List<int> trackIds) async {
    if (trackIds.isEmpty) return const [];
    final rows = await (select(
      tracks,
    )..where((t) => t.id.isIn(trackIds))).get();
    final map = {for (final row in rows) row.id: row};
    return [
      for (final id in trackIds)
        if (map[id] != null) map[id]!,
    ];
  }

  /// Upserts a batch of MediaStore items transactionally.
  ///
  /// Existing rows preserve their [LibraryOrders] position; genuinely new rows
  /// are sorted deterministically and appended to the end.
  Future<List<int>> upsertScannedBatch(
    List<UpsertTrackInput> items, {
    int? nowMs,
  }) async {
    if (items.isEmpty) return const [];
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    return transaction(() async {
      final seenTrackIds = <int>[];
      final newTrackCandidates = <_NewTrackCandidate>[];

      // Fetch existing rows matching this batch's mediaStoreIds for fast lookup.
      final mediaIds = items.map((e) => e.mediaStoreId).toSet().toList();
      final existingRows = await (select(
        tracks,
      )..where((t) => t.mediaStoreId.isIn(mediaIds))).get();
      final existingByKey = <String, TrackRow>{
        for (final row in existingRows)
          '${row.volumeName}::${row.mediaStoreId}': row,
      };

      for (final item in items) {
        final existing = existingByKey[item.identityKey];
        if (existing != null) {
          await (update(tracks)..where((t) => t.id.equals(existing.id))).write(
            TracksCompanion(
              contentUri: Value(item.contentUri),
              title: existing.hasCustomTitle
                  ? const Value.absent()
                  : Value(item.title),
              artist: Value(item.artist),
              album: Value(item.album),
              durationMs: Value(item.durationMs),
              mimeType: Value(item.mimeType),
              sizeBytes: Value(item.sizeBytes),
              dateAddedSeconds: Value(item.dateAddedSeconds),
              dateModifiedSeconds: Value(item.dateModifiedSeconds),
              albumId: Value(item.albumId),
              relativePath: Value(item.relativePath),
              isAvailable: const Value(true),
              updatedAtMs: Value(timestamp),
            ),
          );
          seenTrackIds.add(existing.id);
        } else {
          final insertedId = await into(tracks).insert(
            TracksCompanion.insert(
              volumeName: item.volumeName,
              mediaStoreId: item.mediaStoreId,
              contentUri: item.contentUri,
              title: Value(item.title),
              artist: Value(item.artist),
              album: Value(item.album),
              durationMs: Value(item.durationMs),
              mimeType: Value(item.mimeType),
              sizeBytes: Value(item.sizeBytes),
              dateAddedSeconds: Value(item.dateAddedSeconds),
              dateModifiedSeconds: Value(item.dateModifiedSeconds),
              albumId: Value(item.albumId),
              relativePath: Value(item.relativePath),
              isAvailable: const Value(true),
              createdAtMs: timestamp,
              updatedAtMs: timestamp,
            ),
          );
          seenTrackIds.add(insertedId);
          newTrackCandidates.add(
            _NewTrackCandidate(
              id: insertedId,
              title: (item.title ?? '').toLowerCase(),
              artist: (item.artist ?? '').toLowerCase(),
            ),
          );
        }
      }

      if (newTrackCandidates.isNotEmpty) {
        // Deterministic initial/append order: title ASC, artist ASC, id ASC.
        newTrackCandidates.sort((a, b) {
          final titleCmp = a.title.compareTo(b.title);
          if (titleCmp != 0) return titleCmp;
          final artistCmp = a.artist.compareTo(b.artist);
          if (artistCmp != 0) return artistCmp;
          return a.id.compareTo(b.id);
        });

        final maxPosExp = libraryOrders.position.max();
        final maxPosRow = await (selectOnly(
          libraryOrders,
        )..addColumns([maxPosExp])).getSingleOrNull();
        var nextPosition = (maxPosRow?.read(maxPosExp) ?? -1) + 1;

        await batch((b) {
          for (final candidate in newTrackCandidates) {
            b.insert(
              libraryOrders,
              LibraryOrdersCompanion.insert(
                trackId: Value(candidate.id),
                position: nextPosition++,
              ),
              mode: InsertMode.insertOrIgnore,
            );
          }
        });
      }

      // Ensure every seen track has a library_order row (defensive repair).
      final existingOrders = await (select(
        libraryOrders,
      )..where((o) => o.trackId.isIn(seenTrackIds))).get();
      final orderedIds = existingOrders.map((e) => e.trackId).toSet();
      final missingOrderIds = seenTrackIds
          .where((id) => !orderedIds.contains(id))
          .toList();
      if (missingOrderIds.isNotEmpty) {
        final maxPosExp = libraryOrders.position.max();
        final maxPosRow = await (selectOnly(
          libraryOrders,
        )..addColumns([maxPosExp])).getSingleOrNull();
        var nextPosition = (maxPosRow?.read(maxPosExp) ?? -1) + 1;
        await batch((b) {
          for (final id in missingOrderIds) {
            b.insert(
              libraryOrders,
              LibraryOrdersCompanion.insert(
                trackId: Value(id),
                position: nextPosition++,
              ),
              mode: InsertMode.insertOrIgnore,
            );
          }
        });
      }

      return seenTrackIds;
    });
  }

  /// Marks formerly available tracks not observed in a completed full scan as unavailable.
  ///
  /// Must ONLY be called after all volumes and pages finished without error.
  Future<int> reconcileUnavailableTracks(
    Set<int> observedTrackIds, {
    int? nowMs,
  }) async {
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return transaction(() async {
      final availableRows = await (select(
        tracks,
      )..where((t) => t.isAvailable.equals(true))).get();
      final missingIds = [
        for (final row in availableRows)
          if (!observedTrackIds.contains(row.id)) row.id,
      ];

      var updatedCount = 0;
      const chunkSize = 400;
      for (var i = 0; i < missingIds.length; i += chunkSize) {
        final chunk = missingIds.sublist(
          i,
          (i + chunkSize).clamp(0, missingIds.length),
        );
        updatedCount += await (update(tracks)..where((t) => t.id.isIn(chunk)))
            .write(
              TracksCompanion(
                isAvailable: const Value(false),
                updatedAtMs: Value(timestamp),
              ),
            );
      }

      await into(scanStates).insertOnConflictUpdate(
        ScanStatesCompanion.insert(
          id: const Value(1),
          lastSuccessfulScanAtMs: Value(timestamp),
          lastFullReconciliationAtMs: Value(timestamp),
        ),
      );
      return updatedCount;
    });
  }

  /// Persists a manual library reorder transactionally while preserving the
  /// positions of unavailable tracks and leaving every playlist untouched.
  Future<void> reorderAvailableLibrary(int oldIndex, int newIndex) async {
    await transaction(() async {
      final joined =
          await (select(libraryOrders).join([
                innerJoin(tracks, tracks.id.equalsExp(libraryOrders.trackId)),
              ])..orderBy([
                OrderingTerm.asc(libraryOrders.position),
                OrderingTerm.asc(libraryOrders.trackId),
              ]))
              .get();

      final fullIds = <int>[];
      final availableSlotIndexes = <int>[];
      final availableIds = <int>[];

      for (var i = 0; i < joined.length; i++) {
        final orderRow = joined[i].readTable(libraryOrders);
        final trackRow = joined[i].readTable(tracks);
        fullIds.add(orderRow.trackId);
        if (_isTrackRowVisibleInLibrary(trackRow)) {
          availableSlotIndexes.add(i);
          availableIds.add(orderRow.trackId);
        }
      }

      if (availableIds.isEmpty) return;

      final reorderedAvailable = reorderList(availableIds, oldIndex, newIndex);
      for (var i = 0; i < availableSlotIndexes.length; i++) {
        fullIds[availableSlotIndexes[i]] = reorderedAvailable[i];
      }

      await batch((b) {
        for (var pos = 0; pos < fullIds.length; pos++) {
          b.update(
            libraryOrders,
            LibraryOrdersCompanion(position: Value(pos)),
            where: (tbl) => tbl.trackId.equals(fullIds[pos]),
          );
        }
      });
    });
  }

  /// Replaces the manual library order for currently visible tracks with
  /// [orderedVisibleIds] while preserving unavailable/hidden track slots and
  /// leaving every playlist untouched.
  Future<void> setAvailableLibraryOrder(List<int> orderedVisibleIds) async {
    if (orderedVisibleIds.isEmpty) return;
    await transaction(() async {
      final joined =
          await (select(libraryOrders).join([
                innerJoin(tracks, tracks.id.equalsExp(libraryOrders.trackId)),
              ])..orderBy([
                OrderingTerm.asc(libraryOrders.position),
                OrderingTerm.asc(libraryOrders.trackId),
              ]))
              .get();

      final fullIds = <int>[];
      final availableSlotIndexes = <int>[];
      final availableIdSet = <int>{};

      for (var i = 0; i < joined.length; i++) {
        final orderRow = joined[i].readTable(libraryOrders);
        final trackRow = joined[i].readTable(tracks);
        fullIds.add(orderRow.trackId);
        if (_isTrackRowVisibleInLibrary(trackRow)) {
          availableSlotIndexes.add(i);
          availableIdSet.add(orderRow.trackId);
        }
      }

      if (availableSlotIndexes.isEmpty) return;

      final nextAvailable = <int>[];
      final placed = <int>{};
      for (final id in orderedVisibleIds) {
        if (availableIdSet.contains(id) && placed.add(id)) {
          nextAvailable.add(id);
        }
      }
      for (final slotIdx in availableSlotIndexes) {
        final id = fullIds[slotIdx];
        if (placed.add(id)) {
          nextAvailable.add(id);
        }
      }

      for (var i = 0; i < availableSlotIndexes.length; i++) {
        fullIds[availableSlotIndexes[i]] = nextAvailable[i];
      }

      await batch((b) {
        for (var pos = 0; pos < fullIds.length; pos++) {
          b.update(
            libraryOrders,
            LibraryOrdersCompanion(position: Value(pos)),
            where: (tbl) => tbl.trackId.equals(fullIds[pos]),
          );
        }
      });
    });
  }

  /// Renames a song's display title inside NYRO's library and protects it from
  /// being overwritten by future MediaStore rescans.
  Future<TrackRow?> renameTrack({
    required int trackId,
    required String rawTitle,
    int? nowMs,
  }) async {
    final trimmed = rawTitle.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure('Song name cannot be empty.');
    }
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await (update(tracks)..where((t) => t.id.equals(trackId))).write(
      TracksCompanion(
        title: Value(trimmed),
        hasCustomTitle: const Value(true),
        updatedAtMs: Value(timestamp),
      ),
    );
    return getTrackById(trackId);
  }

  /// Hides a track from NYRO's main library while keeping it in any playlists
  /// it belongs to and leaving the underlying audio file untouched on device
  /// storage. Future rescans keep it hidden from the main library.
  Future<void> deleteTrackFromLibrary(int trackId, {int? nowMs}) async {
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      await (update(tracks)..where((t) => t.id.equals(trackId))).write(
        TracksCompanion(
          userHidden: const Value(true),
          userIncluded: const Value(false),
          updatedAtMs: Value(timestamp),
        ),
      );

      await (update(playbackStates)..where(
            (ps) =>
                ps.currentTrackId.equals(trackId) &
                ps.contextType.equals('library'),
          ))
          .write(
            PlaybackStatesCompanion(
              currentTrackId: const Value(null),
              updatedAtMs: Value(timestamp),
            ),
          );
    });
  }

  Future<String?> getPreference(String key) async {
    final row = await (select(
      appPreferences,
    )..where((p) => p.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setPreference(String key, String value) async {
    await into(appPreferences).insertOnConflictUpdate(
      AppPreferencesCompanion.insert(key: key, value: value),
    );
  }

  /// Permanently deletes a track row from NYRO's database after its file has
  /// been deleted from device storage.
  Future<void> deleteTrackPermanently(int trackId, {int? nowMs}) async {
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      final affectedMemberships = await (select(
        playlistTracks,
      )..where((pt) => pt.trackId.equals(trackId))).get();
      final affectedPlaylistIds = {
        for (final row in affectedMemberships) row.playlistId,
      };

      await (delete(
        playlistTracks,
      )..where((pt) => pt.trackId.equals(trackId))).go();
      await (delete(
        libraryOrders,
      )..where((o) => o.trackId.equals(trackId))).go();
      await (update(
        playbackStates,
      )..where((ps) => ps.currentTrackId.equals(trackId))).write(
        PlaybackStatesCompanion(
          currentTrackId: const Value(null),
          updatedAtMs: Value(timestamp),
        ),
      );
      await (delete(tracks)..where((t) => t.id.equals(trackId))).go();

      await _renormalizePlaylists(affectedPlaylistIds, timestamp);
    });
  }

  Future<void> _renormalizePlaylists(
    Set<String> playlistIds,
    int timestamp,
  ) async {
    for (final playlistId in playlistIds) {
      final remaining =
          await (select(playlistTracks)
                ..where((pt) => pt.playlistId.equals(playlistId))
                ..orderBy([(pt) => OrderingTerm.asc(pt.position)]))
              .get();

      await batch((b) {
        for (var pos = 0; pos < remaining.length; pos++) {
          b.update(
            playlistTracks,
            PlaylistTracksCompanion(position: Value(pos)),
            where: (tbl) =>
                tbl.playlistId.equals(playlistId) &
                tbl.trackId.equals(remaining[pos].trackId),
          );
        }
      });

      await (update(playlists)..where((p) => p.id.equals(playlistId))).write(
        PlaylistsCompanion(updatedAtMs: Value(timestamp)),
      );
    }
  }

  Stream<ScanStateRow?> watchScanState() {
    return (select(
      scanStates,
    )..where((s) => s.id.equals(1))).watchSingleOrNull();
  }

  Future<ScanStateRow?> getScanState() {
    return (select(scanStates)..where((s) => s.id.equals(1))).getSingleOrNull();
  }

  Stream<int> watchAvailableTrackCount() {
    final countExp = tracks.id.count();
    final query = selectOnly(tracks)
      ..addColumns([countExp])
      ..where(_isLibraryVisibleFilter());
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  String _escapeLike(String input) {
    return input
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
  }
}

class _NewTrackCandidate {
  const _NewTrackCandidate({
    required this.id,
    required this.title,
    required this.artist,
  });

  final int id;
  final String title;
  final String artist;
}
