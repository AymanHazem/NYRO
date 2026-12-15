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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Playlist &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          createdAtMs == other.createdAtMs &&
          updatedAtMs == other.updatedAtMs;

  @override
  int get hashCode => Object.hash(id, name, createdAtMs, updatedAtMs);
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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlaylistSummary &&
          runtimeType == other.runtimeType &&
          playlist == other.playlist &&
          trackCount == other.trackCount &&
          totalDurationMs == other.totalDurationMs &&
          coverContentUri == other.coverContentUri &&
          coverAlbumId == other.coverAlbumId;

  @override
  int get hashCode => Object.hash(
    playlist,
    trackCount,
    totalDurationMs,
    coverContentUri,
    coverAlbumId,
  );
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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlaylistTrackItem &&
          runtimeType == other.runtimeType &&
          track == other.track &&
          position == other.position &&
          addedAtMs == other.addedAtMs;

  @override
  int get hashCode => Object.hash(track, position, addedAtMs);
}
