import 'package:drift/drift.dart';

import '../../constants/app_constants.dart';
import '../../errors/app_failure.dart';
import '../../platform/media_store_channel.dart';
import '../../utils/list_reorder.dart';
import '../app_database.dart';
import '../tables/tables.dart';

part 'library_dao.g.dart';

typedef UpsertTrackInput = MediaStoreTrackDto;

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

  Expression<bool> _isEligibleForLibrary() {
    return tracks.userHidden.equals(false) &
        (tracks.userIncluded.equals(true) |
            tracks.durationMs.isNull() |
            tracks.durationMs.isBiggerOrEqualValue(
              AppConstants.minAutoIncludeDurationMs,
            ));
  }

  Expression<bool> _isLibraryVisibleFilter() {
    return tracks.isAvailable.equals(true) & _isEligibleForLibrary();
  }

  Expression<bool> _isDurationExcludedFilter() {
    return tracks.isAvailable.equals(true) & _isEligibleForLibrary().not();
  }

  bool _isTrackRowVisibleInLibrary(TrackRow row) {
    if (!row.isAvailable || row.userHidden) return false;
    if (row.userIncluded) return true;
    final dur = row.durationMs;
    return dur == null || dur >= AppConstants.minAutoIncludeDurationMs;
  }

  JoinedSelectStatement<HasResultSet, dynamic> _availableTracksOrderedQuery({
    Expression<bool>? extraWhere,
  }) {
    final whereExpr = extraWhere == null
        ? _isLibraryVisibleFilter()
        : (_isLibraryVisibleFilter() & extraWhere);
    return select(tracks).join([
        innerJoin(libraryOrders, libraryOrders.trackId.equalsExp(tracks.id)),
      ])
      ..where(whereExpr)
      ..orderBy([
        OrderingTerm.asc(libraryOrders.position),
        OrderingTerm.asc(tracks.id),
      ]);
  }

  Future<int> _nextLibraryOrderPosition() async {
    final maxPosExp = libraryOrders.position.max();
    final maxPosRow = await (selectOnly(
      libraryOrders,
    )..addColumns([maxPosExp])).getSingleOrNull();
    return (maxPosRow?.read(maxPosExp) ?? -1) + 1;
  }

  Stream<List<TrackRow>> watchAvailableTracksOrdered() {
    return _availableTracksOrderedQuery().watch().map(
      (rows) => [for (final row in rows) row.readTable(tracks)],
    );
  }

  Future<List<TrackRow>> getAvailableTracksOrdered() async {
    final rows = await _availableTracksOrderedQuery().get();
    return [for (final row in rows) row.readTable(tracks)];
  }

  /// Lightweight O(1) check used during startup to decide whether an initial
  /// scan is needed without loading every track row into memory.
  Future<bool> hasAnyVisibleTrack() async {
    final query = selectOnly(tracks)
      ..addColumns([tracks.id])
      ..where(_isLibraryVisibleFilter())
      ..limit(1);
    return (await query.getSingleOrNull()) != null;
  }

  /// Watches tracks excluded from Library — either shorter than the auto-include
  /// duration threshold or removed from Library by the user.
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
        final existingOrder =
            await (selectOnly(libraryOrders)
                  ..addColumns([libraryOrders.trackId])
                  ..where(libraryOrders.trackId.equals(trackId)))
                .getSingleOrNull();
        if (existingOrder == null) {
          final nextPosition = await _nextLibraryOrderPosition();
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
    return _availableTracksOrderedQuery(
      extraWhere:
          tracks.title.lower().like(pattern, escapeChar: r'\') |
          tracks.artist.lower().like(pattern, escapeChar: r'\') |
          tracks.album.lower().like(pattern, escapeChar: r'\'),
    ).watch().map((rows) => [for (final row in rows) row.readTable(tracks)]);
  }

  Future<TrackRow?> getTrackById(int trackId) {
    return (select(
      tracks,
    )..where((t) => t.id.equals(trackId))).getSingleOrNull();
  }

  Future<TrackRow?> getAvailableTrackByContentUri(String contentUri) {
    return (select(tracks)
          ..where(
            (t) => t.contentUri.equals(contentUri) & t.isAvailable.equals(true),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  /// Resolves an incoming external audio URI back to an existing available
  /// library track by exact URI, MediaStore ID, or unique file fingerprint.
  Future<TrackRow?> findMatchingAvailableTrack({
    required String contentUri,
    int? mediaStoreId,
    String? title,
    String? displayName,
    int? sizeBytes,
    int? durationMs,
  }) async {
    final byUri = await getAvailableTrackByContentUri(contentUri);
    if (byUri != null) return byUri;

    if (mediaStoreId != null && mediaStoreId > 0) {
      final byMediaId =
          await (select(tracks)
                ..where(
                  (t) =>
                      t.mediaStoreId.equals(mediaStoreId) &
                      t.isAvailable.equals(true),
                )
                ..limit(1))
              .getSingleOrNull();
      if (byMediaId != null) return byMediaId;
    }

    if (sizeBytes != null && sizeBytes > 0) {
      final candidates =
          await (select(tracks)..where(
                (t) =>
                    t.sizeBytes.equals(sizeBytes) & t.isAvailable.equals(true),
              ))
              .get();
      if (candidates.isNotEmpty) {
        final normalizedTitles = <String>{
          if (title != null && title.trim().isNotEmpty)
            title.trim().toLowerCase(),
          if (displayName != null && displayName.trim().isNotEmpty)
            displayName.trim().toLowerCase(),
        };
        if (normalizedTitles.isNotEmpty) {
          final titleMatches = candidates
              .where(
                (row) =>
                    row.title != null &&
                    normalizedTitles.contains(row.title!.trim().toLowerCase()),
              )
              .toList();
          if (titleMatches.length == 1) return titleMatches.first;
        }
        if (durationMs != null && durationMs > 0) {
          final durationMatches = candidates
              .where(
                (row) =>
                    row.durationMs != null &&
                    (row.durationMs! - durationMs).abs() <= 2000,
              )
              .toList();
          if (durationMatches.length == 1) return durationMatches.first;
        }
      }
    }

    return null;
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

    // Deduplicate intra-batch collisions on (volumeName, mediaStoreId) so
    // duplicate scanner rows never trigger a UNIQUE constraint violation.
    final dedupedByKey = <(String, int), UpsertTrackInput>{
      for (final item in items) (item.volumeName, item.mediaStoreId): item,
    };

    return transaction(() async {
      final existingByKey = await _fetchExistingTrackKeys(dedupedByKey.values);
      final seenTrackIds = <int>[];
      final existingSeenIds = <int>[];
      final existingUpdates = <(int, TracksCompanion)>[];
      final newItems = <UpsertTrackInput>[];

      for (final item in dedupedByKey.values) {
        final existing = existingByKey[(item.volumeName, item.mediaStoreId)];
        if (existing != null) {
          existingUpdates.add((
            existing.id,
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
          ));
          seenTrackIds.add(existing.id);
          existingSeenIds.add(existing.id);
        } else {
          newItems.add(item);
        }
      }

      if (existingUpdates.isNotEmpty) {
        await batch((b) {
          for (final (trackId, companion) in existingUpdates) {
            b.update(tracks, companion, where: (t) => t.id.equals(trackId));
          }
        });
      }

      final newTrackCandidates = <({int id, String title, String artist})>[];
      if (newItems.isNotEmpty) {
        await batch((b) {
          b.insertAll(tracks, [
            for (final item in newItems)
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
          ]);
        });

        final insertedByKey = await _fetchExistingTrackKeys(newItems);
        for (final item in newItems) {
          final inserted = insertedByKey[(item.volumeName, item.mediaStoreId)];
          if (inserted == null) continue;
          seenTrackIds.add(inserted.id);
          newTrackCandidates.add((
            id: inserted.id,
            title: (item.title ?? '').toLowerCase(),
            artist: (item.artist ?? '').toLowerCase(),
          ));
        }
      }

      // Build the combined list of track IDs that need new library_order rows:
      // deterministically sorted new tracks first, plus any self-healed existing rows.
      final orderIdsToInsert = <int>[];
      if (newTrackCandidates.isNotEmpty) {
        newTrackCandidates.sort((a, b) {
          final titleCmp = a.title.compareTo(b.title);
          if (titleCmp != 0) return titleCmp;
          final artistCmp = a.artist.compareTo(b.artist);
          if (artistCmp != 0) return artistCmp;
          return a.id.compareTo(b.id);
        });
        for (final candidate in newTrackCandidates) {
          orderIdsToInsert.add(candidate.id);
        }
      }

      if (existingSeenIds.isNotEmpty) {
        final orderedIds = <int>{};
        for (final chunk in chunked(
          existingSeenIds,
          AppConstants.sqlInChunkSize,
        )) {
          final existingOrders =
              await (selectOnly(libraryOrders)
                    ..addColumns([libraryOrders.trackId])
                    ..where(libraryOrders.trackId.isIn(chunk)))
                  .get();
          for (final row in existingOrders) {
            final id = row.read(libraryOrders.trackId);
            if (id != null) orderedIds.add(id);
          }
        }
        for (final id in existingSeenIds) {
          if (!orderedIds.contains(id)) {
            orderIdsToInsert.add(id);
          }
        }
      }

      if (orderIdsToInsert.isNotEmpty) {
        var nextPosition = await _nextLibraryOrderPosition();
        await batch((b) {
          for (final id in orderIdsToInsert) {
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

  /// Queries `(id, hasCustomTitle)` keyed by `(volumeName, mediaStoreId)` using
  /// the `UNIQUE(volume_name, media_store_id)` index.
  Future<Map<(String, int), ({int id, bool hasCustomTitle})>>
  _fetchExistingTrackKeys(Iterable<UpsertTrackInput> items) async {
    final idsByVolume = <String, Set<int>>{};
    for (final item in items) {
      idsByVolume
          .putIfAbsent(item.volumeName, () => <int>{})
          .add(item.mediaStoreId);
    }

    final result = <(String, int), ({int id, bool hasCustomTitle})>{};
    for (final entry in idsByVolume.entries) {
      final volume = entry.key;
      final mediaIds = entry.value.toList();
      for (final chunk in chunked(mediaIds, AppConstants.sqlInChunkSize)) {
        final rows =
            await (selectOnly(tracks)
                  ..addColumns([
                    tracks.id,
                    tracks.mediaStoreId,
                    tracks.hasCustomTitle,
                  ])
                  ..where(
                    tracks.volumeName.equals(volume) &
                        tracks.mediaStoreId.isIn(chunk),
                  ))
                .get();
        for (final row in rows) {
          final id = row.read(tracks.id);
          final mediaStoreId = row.read(tracks.mediaStoreId);
          if (id != null && mediaStoreId != null) {
            result[(volume, mediaStoreId)] = (
              id: id,
              hasCustomTitle: row.read(tracks.hasCustomTitle) ?? false,
            );
          }
        }
      }
    }
    return result;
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
      final availableRows =
          await (selectOnly(tracks)
                ..addColumns([tracks.id])
                ..where(tracks.isAvailable.equals(true)))
              .get();
      final missingIds = <int>[];
      for (final row in availableRows) {
        final id = row.read(tracks.id);
        if (id != null && !observedTrackIds.contains(id)) {
          missingIds.add(id);
        }
      }

      var updatedCount = 0;
      for (final chunk in chunked(missingIds, AppConstants.sqlInChunkSize)) {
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
          id: const Value(AppConstants.singletonRowId),
          lastSuccessfulScanAtMs: Value(timestamp),
          lastFullReconciliationAtMs: Value(timestamp),
        ),
      );
      return updatedCount;
    });
  }

  /// Persists a manual library reorder transactionally while preserving the
  /// positions of unavailable tracks and leaving every playlist untouched.
  Future<void> reorderAvailableLibrary(int oldIndex, int newIndex) {
    return _updateVisibleLibraryOrder(
      (visibleIds) => reorderList(visibleIds, oldIndex, newIndex),
    );
  }

  /// Replaces the manual library order for currently visible tracks with
  /// [orderedVisibleIds] while preserving unavailable/hidden track slots and
  /// leaving every playlist untouched.
  Future<void> setAvailableLibraryOrder(List<int> orderedVisibleIds) async {
    if (orderedVisibleIds.isEmpty) return;
    await _updateVisibleLibraryOrder((visibleIds) {
      final visibleSet = visibleIds.toSet();
      final next = <int>[];
      final placed = <int>{};
      for (final id in orderedVisibleIds) {
        if (visibleSet.contains(id) && placed.add(id)) {
          next.add(id);
        }
      }
      for (final id in visibleIds) {
        if (placed.add(id)) {
          next.add(id);
        }
      }
      return next;
    });
  }

  Future<void> _updateVisibleLibraryOrder(
    List<int> Function(List<int> visibleIds) transform,
  ) async {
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
      final currentPositions = <int, int>{};
      final visibleSlots = <int>[];
      final visibleIds = <int>[];

      for (var i = 0; i < joined.length; i++) {
        final orderRow = joined[i].readTable(libraryOrders);
        final trackRow = joined[i].readTable(tracks);
        fullIds.add(orderRow.trackId);
        currentPositions[orderRow.trackId] = orderRow.position;
        if (_isTrackRowVisibleInLibrary(trackRow)) {
          visibleSlots.add(i);
          visibleIds.add(orderRow.trackId);
        }
      }

      if (visibleIds.isEmpty) return;

      final reordered = transform(visibleIds);
      for (var i = 0; i < visibleSlots.length; i++) {
        fullIds[visibleSlots[i]] = reordered[i];
      }

      final updates = <(int, int)>[
        for (var pos = 0; pos < fullIds.length; pos++)
          if (currentPositions[fullIds[pos]] != pos) (fullIds[pos], pos),
      ];
      if (updates.isEmpty) return;

      await batch((b) {
        for (final (trackId, pos) in updates) {
          b.update(
            libraryOrders,
            LibraryOrdersCompanion(position: Value(pos)),
            where: (tbl) => tbl.trackId.equals(trackId),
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
    final updated = await (update(tracks)..where((t) => t.id.equals(trackId)))
        .writeReturning(
          TracksCompanion(
            title: Value(trimmed),
            hasCustomTitle: const Value(true),
            updatedAtMs: Value(timestamp),
          ),
        );
    return updated.isEmpty ? null : updated.first;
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
                ps.contextType.equals(AppConstants.libraryContextWireValue),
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
      final affectedMemberships =
          await (selectOnly(playlistTracks)
                ..addColumns([playlistTracks.playlistId])
                ..where(playlistTracks.trackId.equals(trackId)))
              .get();
      final affectedPlaylistIds = {
        for (final row in affectedMemberships)
          ?row.read(playlistTracks.playlistId),
      };

      await (update(
        playbackStates,
      )..where((ps) => ps.currentTrackId.equals(trackId))).write(
        PlaybackStatesCompanion(
          currentTrackId: const Value(null),
          updatedAtMs: Value(timestamp),
        ),
      );
      // Foreign-key ON DELETE CASCADE removes playlist_tracks & library_order rows.
      await (delete(tracks)..where((t) => t.id.equals(trackId))).go();

      for (final playlistId in affectedPlaylistIds) {
        await attachedDatabase.playlistDao.renormalizeAndTouch(
          playlistId,
          timestamp,
        );
      }
    });
  }

  Future<ScanStateRow?> getScanState() {
    return (select(scanStates)
          ..where((s) => s.id.equals(AppConstants.singletonRowId)))
        .getSingleOrNull();
  }

  String _escapeLike(String input) {
    return input
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
  }
}
