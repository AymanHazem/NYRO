import 'package:drift/drift.dart';

import '../../constants/app_constants.dart';
import '../../errors/app_failure.dart';
import '../../utils/formatters.dart';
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

  Stream<List<PlaylistSummaryRow>> watchPlaylistsWithSummary() {
    final query =
        select(playlists).join([
          leftOuterJoin(
            playlistTracks,
            playlistTracks.playlistId.equalsExp(playlists.id),
          ),
          leftOuterJoin(tracks, tracks.id.equalsExp(playlistTracks.trackId)),
        ])..orderBy([
          OrderingTerm.desc(playlists.updatedAtMs),
          OrderingTerm.asc(playlistTracks.position),
        ]);

    return query.watch().map((rows) {
      final byId = <String, _SummaryAccumulator>{};
      final order = <String>[];

      for (final row in rows) {
        final playlist = row.readTable(playlists);
        final acc = byId.putIfAbsent(playlist.id, () {
          order.add(playlist.id);
          return _SummaryAccumulator(playlist);
        });

        final membership = row.readTableOrNull(playlistTracks);
        final track = row.readTableOrNull(tracks);
        if (membership != null && track != null) {
          acc.count += 1;
          acc.durationMs += track.durationMs ?? 0;
          if (acc.coverContentUri == null && track.isAvailable) {
            acc.coverContentUri = track.contentUri;
            acc.coverAlbumId = track.albumId;
          }
        }
      }

      return [
        for (final id in order)
          PlaylistSummaryRow(
            playlist: byId[id]!.playlist,
            trackCount: byId[id]!.count,
            totalDurationMs: byId[id]!.durationMs,
            coverContentUri: byId[id]!.coverContentUri,
            coverAlbumId: byId[id]!.coverAlbumId,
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

  Stream<List<PlaylistTrackItemRow>> watchPlaylistTracks(String playlistId) {
    final query =
        select(playlistTracks).join([
            innerJoin(tracks, tracks.id.equalsExp(playlistTracks.trackId)),
          ])
          ..where(playlistTracks.playlistId.equals(playlistId))
          ..orderBy([
            OrderingTerm.asc(playlistTracks.position),
            OrderingTerm.asc(playlistTracks.addedAtMs),
          ]);

    return query.watch().map(
      (rows) => rows
          .map(
            (row) => PlaylistTrackItemRow(
              track: row.readTable(tracks),
              position: row.readTable(playlistTracks).position,
              addedAtMs: row.readTable(playlistTracks).addedAtMs,
            ),
          )
          .toList(),
    );
  }

  Future<List<PlaylistTrackItemRow>> getPlaylistTracks(
    String playlistId,
  ) async {
    final query =
        select(playlistTracks).join([
            innerJoin(tracks, tracks.id.equalsExp(playlistTracks.trackId)),
          ])
          ..where(playlistTracks.playlistId.equals(playlistId))
          ..orderBy([
            OrderingTerm.asc(playlistTracks.position),
            OrderingTerm.asc(playlistTracks.addedAtMs),
          ]);

    final rows = await query.get();
    return rows
        .map(
          (row) => PlaylistTrackItemRow(
            track: row.readTable(tracks),
            position: row.readTable(playlistTracks).position,
            addedAtMs: row.readTable(playlistTracks).addedAtMs,
          ),
        )
        .toList();
  }

  Future<PlaylistRow> createPlaylist({
    required String id,
    required String rawName,
    int? nowMs,
  }) async {
    final name = rawName.trim();
    if (name.isEmpty) {
      throw const ValidationFailure('Playlist name cannot be empty.');
    }
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final row = PlaylistRow(
      id: id,
      name: name,
      createdAtMs: timestamp,
      updatedAtMs: timestamp,
    );
    await into(playlists).insert(
      PlaylistsCompanion.insert(
        id: id,
        name: name,
        createdAtMs: timestamp,
        updatedAtMs: timestamp,
      ),
    );
    return row;
  }

  Future<void> renamePlaylist({
    required String playlistId,
    required String rawName,
    int? nowMs,
  }) async {
    final name = rawName.trim();
    if (name.isEmpty) {
      throw const ValidationFailure('Playlist name cannot be empty.');
    }
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    await (update(playlists)..where((p) => p.id.equals(playlistId))).write(
      PlaylistsCompanion(name: Value(name), updatedAtMs: Value(timestamp)),
    );
  }

  /// Deletes playlist and its membership rows (via cascade) without deleting tracks.
  Future<void> deletePlaylist(String playlistId) async {
    await transaction(() async {
      await (delete(
        playlistTracks,
      )..where((pt) => pt.playlistId.equals(playlistId))).go();
      await (delete(playlists)..where((p) => p.id.equals(playlistId))).go();
    });
  }

  /// Adds tracks to a playlist, ignoring duplicates and appending new ones in order.
  Future<int> addTracksToPlaylist({
    required String playlistId,
    required List<int> trackIds,
    int? nowMs,
  }) async {
    if (trackIds.isEmpty) return 0;
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    return transaction(() async {
      final existing = await (select(
        playlistTracks,
      )..where((pt) => pt.playlistId.equals(playlistId))).get();
      final existingIds = existing.map((e) => e.trackId).toSet();
      var nextPosition = existing.isEmpty
          ? 0
          : existing.map((e) => e.position).reduce((a, b) => a > b ? a : b) + 1;

      var added = 0;
      await batch((b) {
        for (final trackId in trackIds) {
          if (existingIds.add(trackId)) {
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
            added++;
          }
        }
      });

      if (added > 0) {
        await (update(playlists)..where((p) => p.id.equals(playlistId))).write(
          PlaylistsCompanion(updatedAtMs: Value(timestamp)),
        );
      }

      return added;
    });
  }

  /// Removes tracks from one playlist only, re-normalizing its remaining positions.
  Future<void> removeTracksFromPlaylist({
    required String playlistId,
    required List<int> trackIds,
    int? nowMs,
  }) async {
    if (trackIds.isEmpty) return;
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    await transaction(() async {
      await (delete(playlistTracks)..where(
            (pt) =>
                pt.playlistId.equals(playlistId) & pt.trackId.isIn(trackIds),
          ))
          .go();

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

      final reorderedIds = reorderList(
        rows.map((e) => e.trackId).toList(),
        oldIndex,
        newIndex,
      );

      await batch((b) {
        for (var pos = 0; pos < reorderedIds.length; pos++) {
          b.update(
            playlistTracks,
            PlaylistTracksCompanion(position: Value(pos)),
            where: (tbl) =>
                tbl.playlistId.equals(playlistId) &
                tbl.trackId.equals(reorderedIds[pos]),
          );
        }
      });

      await (update(playlists)..where((p) => p.id.equals(playlistId))).write(
        PlaylistsCompanion(updatedAtMs: Value(timestamp)),
      );
    });
  }

  /// Watches track IDs currently in the built-in Favorites playlist.
  Stream<Set<int>> watchFavoriteTrackIds() {
    final query = select(playlistTracks)
      ..where((pt) => pt.playlistId.equals(AppConstants.favoritesPlaylistId));
    return query.watch().map((rows) => {for (final r in rows) r.trackId});
  }

  /// Toggles membership of [trackId] in the persistent Favorites playlist,
  /// creating the Favorites playlist automatically when needed.
  ///
  /// Returns `true` if the track is now in Favorites, `false` if removed.
  Future<bool> toggleFavoriteTrack(int trackId, {int? nowMs}) async {
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return transaction(() async {
      await _ensureFavoritesPlaylist(timestamp);

      final existing =
          await (select(playlistTracks)..where(
                (pt) =>
                    pt.playlistId.equals(AppConstants.favoritesPlaylistId) &
                    pt.trackId.equals(trackId),
              ))
              .getSingleOrNull();

      if (existing != null) {
        await (delete(playlistTracks)..where(
              (pt) =>
                  pt.playlistId.equals(AppConstants.favoritesPlaylistId) &
                  pt.trackId.equals(trackId),
            ))
            .go();

        final remaining =
            await (select(playlistTracks)
                  ..where(
                    (pt) =>
                        pt.playlistId.equals(AppConstants.favoritesPlaylistId),
                  )
                  ..orderBy([(pt) => OrderingTerm.asc(pt.position)]))
                .get();

        await batch((b) {
          for (var pos = 0; pos < remaining.length; pos++) {
            b.update(
              playlistTracks,
              PlaylistTracksCompanion(position: Value(pos)),
              where: (tbl) =>
                  tbl.playlistId.equals(AppConstants.favoritesPlaylistId) &
                  tbl.trackId.equals(remaining[pos].trackId),
            );
          }
        });

        await (update(playlists)
              ..where((p) => p.id.equals(AppConstants.favoritesPlaylistId)))
            .write(PlaylistsCompanion(updatedAtMs: Value(timestamp)));
        return false;
      }

      final currentRows =
          await (select(playlistTracks)..where(
                (pt) => pt.playlistId.equals(AppConstants.favoritesPlaylistId),
              ))
              .get();
      final nextPosition = currentRows.isEmpty
          ? 0
          : currentRows.map((e) => e.position).reduce((a, b) => a > b ? a : b) +
                1;

      await into(playlistTracks).insert(
        PlaylistTracksCompanion.insert(
          playlistId: AppConstants.favoritesPlaylistId,
          trackId: trackId,
          position: nextPosition,
          addedAtMs: timestamp,
        ),
        mode: InsertMode.insertOrIgnore,
      );
      await (update(playlists)
            ..where((p) => p.id.equals(AppConstants.favoritesPlaylistId)))
          .write(PlaylistsCompanion(updatedAtMs: Value(timestamp)));
      return true;
    });
  }

  /// Adds [trackId] to Favorites without removing it if already present.
  Future<bool> addFavoriteTrack(int trackId, {int? nowMs}) async {
    final timestamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return transaction(() async {
      await _ensureFavoritesPlaylist(timestamp);
      final existing =
          await (select(playlistTracks)..where(
                (pt) =>
                    pt.playlistId.equals(AppConstants.favoritesPlaylistId) &
                    pt.trackId.equals(trackId),
              ))
              .getSingleOrNull();
      if (existing != null) return false;

      final currentRows =
          await (select(playlistTracks)..where(
                (pt) => pt.playlistId.equals(AppConstants.favoritesPlaylistId),
              ))
              .get();
      final nextPosition = currentRows.isEmpty
          ? 0
          : currentRows.map((e) => e.position).reduce((a, b) => a > b ? a : b) +
                1;

      await into(playlistTracks).insert(
        PlaylistTracksCompanion.insert(
          playlistId: AppConstants.favoritesPlaylistId,
          trackId: trackId,
          position: nextPosition,
          addedAtMs: timestamp,
        ),
        mode: InsertMode.insertOrIgnore,
      );
      await (update(playlists)
            ..where((p) => p.id.equals(AppConstants.favoritesPlaylistId)))
          .write(PlaylistsCompanion(updatedAtMs: Value(timestamp)));
      return true;
    });
  }

  Future<void> _ensureFavoritesPlaylist(int timestamp) async {
    final existing =
        await (select(playlists)
              ..where((p) => p.id.equals(AppConstants.favoritesPlaylistId)))
            .getSingleOrNull();
    if (existing == null) {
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
}

class _SummaryAccumulator {
  _SummaryAccumulator(this.playlist);

  final PlaylistRow playlist;
  int count = 0;
  int durationMs = 0;
  String? coverContentUri;
  int? coverAlbumId;
}
