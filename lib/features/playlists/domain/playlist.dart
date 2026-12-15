import '../../../core/database/app_database.dart';
import '../../../core/database/daos/playlist_dao.dart';
import '../../library/domain/track.dart';

class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  factory Playlist.fromRow(PlaylistRow row) {
    return Playlist(
      id: row.id,
      name: row.name,
      createdAtMs: row.createdAtMs,
      updatedAtMs: row.updatedAtMs,
    );
  }

  final String id;
  final String name;
  final int createdAtMs;
  final int updatedAtMs;
}

class PlaylistSummary {
  const PlaylistSummary({
    required this.playlist,
    required this.trackCount,
    required this.totalDurationMs,
    this.coverContentUri,
    this.coverAlbumId,
  });

  factory PlaylistSummary.fromRow(PlaylistSummaryRow row) {
    return PlaylistSummary(
      playlist: Playlist.fromRow(row.playlist),
      trackCount: row.trackCount,
      totalDurationMs: row.totalDurationMs,
      coverContentUri: row.coverContentUri,
      coverAlbumId: row.coverAlbumId,
    );
  }

  final Playlist playlist;
  final int trackCount;
  final int totalDurationMs;
  final String? coverContentUri;
  final int? coverAlbumId;
}

class PlaylistTrackItem {
  const PlaylistTrackItem({
    required this.track,
    required this.position,
    required this.addedAtMs,
  });

  factory PlaylistTrackItem.fromRow(PlaylistTrackItemRow row) {
    return PlaylistTrackItem(
      track: Track.fromRow(row.track),
      position: row.position,
      addedAtMs: row.addedAtMs,
    );
  }

  final Track track;
  final int position;
  final int addedAtMs;
}
