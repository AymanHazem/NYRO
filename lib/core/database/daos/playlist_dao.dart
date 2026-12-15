import 'package:drift/drift.dart';

import '../../constants/app_constants.dart';
import '../../errors/app_failure.dart';
import '../../utils/list_reorder.dart';
import '../app_database.dart';
import '../tables/tables.dart';

part 'playlist_dao.g.dart';

class PlaylistSummaryRow {
  const PlaylistSummaryRow({
    required this.playlist,
    required this.trackCount,
    required this.totalDurationMs,
    this.coverContentUri,
    this.coverAlbumId,
  });

  final PlaylistRow playlist;
  final int trackCount;
  final int totalDurationMs;
  final String? coverContentUri;
  final int? coverAlbumId;
}

class PlaylistTrackItemRow {
  const PlaylistTrackItemRow({
    required this.track,
    required this.position,
    required this.addedAtMs,
  });

  final TrackRow track;
  final int position;
  final int addedAtMs;
}

@DriftAccessor(tables: [Playlists, PlaylistTracks, Tracks])
class PlaylistDao extends DatabaseAccessor<AppDatabase>
    with _$PlaylistDaoMixin {
  PlaylistDao(super.db);

  String _requirePlaylistName(String rawName) {
    final name = rawName.trim();
    if (name.isEmpty) {
      throw const ValidationFailure('Playlist name cannot be empty.');
    }
    return name;
  }

  Stream<List<PlaylistSummaryRow>> watchPlaylistsWithSummary() {
    final query = selectOnly(playlists)
      ..addColumns([
        playlists.id,
        playlists.name,
        playlists.createdAtMs,
        playlists.updatedAtMs,
        tracks.id,
        tracks.durationMs,
        tracks.isAvailable,
        tracks.contentUri,
        tracks.albumId,
      ])
      ..join([
        leftOuterJoin(
          playlistTracks,
          playlistTracks.playlistId.equalsExp(playlists.id),
        ),
        leftOuterJoin(tracks, tracks.id.equalsExp(playlistTracks.trackId)),
      ])
      ..orderBy([
        OrderingTerm.desc(playlists.updatedAtMs),
        OrderingTerm.asc(playlistTracks.position),
      ]);

    return query.watch().map((rows) {
      final byId = <String, _SummaryAccumulator>{};

      for (final row in rows) {
        final playlistId = row.read(playlists.id)!;
        final acc = byId.putIfAbsent(
          playlistId,
          () => _SummaryAccumulator(
            PlaylistRow(
              id: playlistId,
              name: row.read(playlists.name)!,
              createdAtMs: row.read(playlists.createdAtMs)!,
              updatedAtMs: row.read(playlists.updatedAtMs)!,
            ),
          ),
        );

        final trackId = row.read(tracks.id);
        if (trackId != null) {
          acc.count += 1;
          acc.durationMs += row.read(tracks.durationMs) ?? 0;
          if (acc.coverContentUri == null &&
              (row.read(tracks.isAvailable) ?? false)) {
            acc.coverContentUri = row.read(tracks.contentUri);
            acc.coverAlbumId = row.read(tracks.albumId);
          }
        }
      }

      return [
        for (final acc in byId.values)
          PlaylistSummaryRow(
            playlist: acc.playlist,
            trackCount: acc.count,
            totalDurationMs: acc.durationMs,
            coverContentUri: acc.coverContentUri,
            coverAlbumId: acc.coverAlbumId,
          ),
      ];
    });
  }

  Stream<PlaylistRow?> watchPlaylist(String playlistId) {
    return (select(
      playlists,
    )..where((p) => p.id.equals(playlistId))).watchSingleOrNull();
  }

  Future<PlaylistRow?> getPlaylist(String playlistId) {
    return (select(
      playlists,
    )..where((p) => p.id.equals(playlistId))).getSingleOrNull();
  }

  JoinedSelectStatement<HasResultSet, dynamic> _playlistTracksQuery(
    String playlistId,
  ) {
    return select(playlistTracks)
        .join([innerJoin(tracks, tracks.id.equalsExp(playlistTracks.trackId))])
      ..where(playlistTracks.playlistId.equals(playlistId))
      ..orderBy([
        OrderingTerm.asc(playlistTracks.position),
        OrderingTerm.asc(playlistTracks.addedAtMs),
      ]);
  }

  List<PlaylistTrackItemRow> _mapPlaylistTrackRows(List<TypedResult> rows) {
    return rows.map((row) {
      final membership = row.readTable(playlistTracks);
      return PlaylistTrackItemRow(
        track: row.readTable(tracks),
        position: membership.position,
        addedAtMs: membership.addedAtMs,
      );
    }).toList();
  }

  Stream<List<PlaylistTrackItemRow>> watchPlaylistTracks(String playlistId) {
    return _playlistTracksQuery(playlistId).watch().map(_mapPlaylistTrackRows);
  }

  Future<List<PlaylistTrackItemRow>> getPlaylistTracks(
    String playlistId,
  ) async {
    return _mapPlaylistTrackRows(await _playlistTracksQuery(playlistId).get());
  }

  Future<PlaylistRow> createPlaylist({
    required String id,
    required String rawName,
    int? nowMs,
  }) async {
    final name = _requirePlaylistName(rawName);
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await into(playlists).insert(
      PlaylistsCompanion.insert(
        id: id,
        name: name,
        createdAtMs: timestamp,
        updatedAtMs: timestamp,
      ),
    );
    return PlaylistRow(
      id: id,
      name: name,
      createdAtMs: timestamp,
      updatedAtMs: timestamp,
    );
  }

  Future<void> renamePlaylist({
    required String playlistId,
    required String rawName,
    int? nowMs,
  }) async {
    final name = _requirePlaylistName(rawName);
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await (update(playlists)..where((p) => p.id.equals(playlistId))).write(
      PlaylistsCompanion(name: Value(name), updatedAtMs: Value(timestamp)),
    );
  }

  /// Deletes playlist and its membership rows (via foreign-key cascade)
  /// without touching tracks.
  Future<void> deletePlaylist(String playlistId) async {
    await (delete(playlists)..where((p) => p.id.equals(playlistId))).go();
  }

  /// Adds tracks to a playlist, ignoring duplicates and appending new ones in order.
  Future<int> addTracksToPlaylist({
    required String playlistId,
    required List<int> trackIds,
    int? nowMs,
  }) async {
    if (trackIds.isEmpty) return 0;
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return transaction(() => _addTracksInTx(playlistId, trackIds, timestamp));
  }

  /// Removes tracks from one playlist only, re-normalizing its remaining positions.
  Future<int> removeTracksFromPlaylist({
    required String playlistId,
    required List<int> trackIds,
    int? nowMs,
  }) async {
    if (trackIds.isEmpty) return 0;
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    return transaction(() async {
      var deletedCount = 0;
      for (final chunk in chunked(trackIds, AppConstants.sqlInChunkSize)) {
        deletedCount +=
            await (delete(playlistTracks)..where(
                  (pt) =>
                      pt.playlistId.equals(playlistId) & pt.trackId.isIn(chunk),
                ))
                .go();
      }
      if (deletedCount > 0) {
        await renormalizeAndTouch(playlistId, timestamp);
      }
      return deletedCount;
    });
  }

  /// Reorders ONLY the specified playlist inside a single transaction.
  Future<void> reorderPlaylist({
    required String playlistId,
    required int oldIndex,
    required int newIndex,
    int? nowMs,
  }) async {
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    await transaction(() async {
      final rows =
          await (select(playlistTracks)
                ..where((pt) => pt.playlistId.equals(playlistId))
                ..orderBy([
                  (pt) => OrderingTerm.asc(pt.position),
                  (pt) => OrderingTerm.asc(pt.addedAtMs),
                ]))
              .get();

      if (rows.isEmpty) return;

      final currentPositions = {
        for (final row in rows) row.trackId: row.position,
      };
      final reorderedIds = reorderList(
        [for (final row in rows) row.trackId],
        oldIndex,
        newIndex,
      );

      await _writePlaylistPositionsAndTouch(
        playlistId: playlistId,
        orderedTrackIds: reorderedIds,
        currentPositions: currentPositions,
        timestamp: timestamp,
      );
    });
  }

  /// Watches track IDs currently in the built-in Favorites playlist.
  Stream<Set<int>> watchFavoriteTrackIds() {
    final query = selectOnly(playlistTracks)
      ..addColumns([playlistTracks.trackId])
      ..where(
        playlistTracks.playlistId.equals(AppConstants.favoritesPlaylistId),
      );
    return query.watch().map(
      (rows) => {for (final r in rows) ?r.read(playlistTracks.trackId)},
    );
  }

  /// Toggles membership of [trackId] in the persistent Favorites playlist,
  /// creating the Favorites playlist automatically when needed.
  ///
  /// Returns `true` if the track is now in Favorites, `false` if removed.
  Future<bool> toggleFavoriteTrack(int trackId, {int? nowMs}) async {
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return transaction(() async {
      await _ensureFavoritesPlaylist(timestamp);

      final removed =
          await (delete(playlistTracks)..where(
                (pt) =>
                    pt.playlistId.equals(AppConstants.favoritesPlaylistId) &
                    pt.trackId.equals(trackId),
              ))
              .go();

      if (removed > 0) {
        await renormalizeAndTouch(AppConstants.favoritesPlaylistId, timestamp);
        return false;
      }

      final nextPosition = await _nextPosition(
        AppConstants.favoritesPlaylistId,
      );
      await into(playlistTracks).insert(
        PlaylistTracksCompanion.insert(
          playlistId: AppConstants.favoritesPlaylistId,
          trackId: trackId,
          position: nextPosition,
          addedAtMs: timestamp,
        ),
        mode: InsertMode.insertOrIgnore,
      );
      await _touchPlaylist(AppConstants.favoritesPlaylistId, timestamp);
      return true;
    });
  }

  /// Compacts contiguous 0..N-1 positions for [playlistId] and updates its
  /// `updatedAtMs` timestamp. Safe to call inside an outer Drift transaction.
  Future<void> renormalizeAndTouch(String playlistId, int timestamp) async {
    final remaining =
        await (select(playlistTracks)
              ..where((pt) => pt.playlistId.equals(playlistId))
              ..orderBy([(pt) => OrderingTerm.asc(pt.position)]))
            .get();

    await _writePlaylistPositionsAndTouch(
      playlistId: playlistId,
      orderedTrackIds: [for (final row in remaining) row.trackId],
      currentPositions: {
        for (final row in remaining) row.trackId: row.position,
      },
      timestamp: timestamp,
    );
  }

  Future<int> _nextPosition(String playlistId) async {
    final maxPosExp = playlistTracks.position.max();
    final row =
        await (selectOnly(playlistTracks)
              ..addColumns([maxPosExp])
              ..where(playlistTracks.playlistId.equals(playlistId)))
            .getSingleOrNull();
    return (row?.read(maxPosExp) ?? -1) + 1;
  }

  Future<int> _addTracksInTx(
    String playlistId,
    List<int> trackIds,
    int timestamp,
  ) async {
    final toInsert = trackIds.toSet();
    for (final chunk in chunked(
      toInsert.toList(),
      AppConstants.sqlInChunkSize,
    )) {
      final rows =
          await (selectOnly(playlistTracks)
                ..addColumns([playlistTracks.trackId])
                ..where(
                  playlistTracks.playlistId.equals(playlistId) &
                      playlistTracks.trackId.isIn(chunk),
                ))
              .get();
      for (final row in rows) {
        final id = row.read(playlistTracks.trackId);
        if (id != null) toInsert.remove(id);
      }
    }
    if (toInsert.isEmpty) return 0;

    var nextPosition = await _nextPosition(playlistId);
    await batch((b) {
      for (final trackId in toInsert) {
        b.insert(
          playlistTracks,
          PlaylistTracksCompanion.insert(
            playlistId: playlistId,
            trackId: trackId,
            position: nextPosition++,
            addedAtMs: timestamp,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }
    });

    await _touchPlaylist(playlistId, timestamp);
    return toInsert.length;
  }

  Future<void> _writePlaylistPositionsAndTouch({
    required String playlistId,
    required List<int> orderedTrackIds,
    required Map<int, int> currentPositions,
    required int timestamp,
  }) async {
    final updates = <(int, int)>[
      for (var pos = 0; pos < orderedTrackIds.length; pos++)
        if (currentPositions[orderedTrackIds[pos]] != pos)
          (orderedTrackIds[pos], pos),
    ];
    if (updates.isNotEmpty) {
      await batch((b) {
        for (final (trackId, pos) in updates) {
          b.update(
            playlistTracks,
            PlaylistTracksCompanion(position: Value(pos)),
            where: (tbl) =>
                tbl.playlistId.equals(playlistId) & tbl.trackId.equals(trackId),
          );
        }
      });
    }
    await _touchPlaylist(playlistId, timestamp);
  }

  Future<void> _touchPlaylist(String playlistId, int timestamp) {
    return (update(playlists)..where((p) => p.id.equals(playlistId))).write(
      PlaylistsCompanion(updatedAtMs: Value(timestamp)),
    );
  }

  Future<void> _ensureFavoritesPlaylist(int timestamp) async {
    await into(playlists).insert(
      PlaylistsCompanion.insert(
        id: AppConstants.favoritesPlaylistId,
        name: AppConstants.favoritesPlaylistName,
        createdAtMs: timestamp,
        updatedAtMs: timestamp,
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }
}

class _SummaryAccumulator {
  _SummaryAccumulator(this.playlist);

  final PlaylistRow playlist;
  int count = 0;
  int durationMs = 0;
  String? coverContentUri;
  int? coverAlbumId;
}
