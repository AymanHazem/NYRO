import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';

class Track {
  static const String externalVolumeName = '__external__';

  const Track({
    required this.id,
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
    required this.isAvailable,
    this.userIncluded = false,
    this.userHidden = false,
    this.hasCustomTitle = false,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  factory Track.fromRow(TrackRow row) {
    return Track(
      id: row.id,
      volumeName: row.volumeName,
      mediaStoreId: row.mediaStoreId,
      contentUri: row.contentUri,
      title: row.title,
      artist: row.artist,
      album: row.album,
      durationMs: row.durationMs,
      mimeType: row.mimeType,
      sizeBytes: row.sizeBytes,
      dateAddedSeconds: row.dateAddedSeconds,
      dateModifiedSeconds: row.dateModifiedSeconds,
      albumId: row.albumId,
      relativePath: row.relativePath,
      isAvailable: row.isAvailable,
      userIncluded: row.userIncluded,
      userHidden: row.userHidden,
      hasCustomTitle: row.hasCustomTitle,
      createdAtMs: row.createdAtMs,
      updatedAtMs: row.updatedAtMs,
    );
  }

  factory Track.external({
    required int id,
    required String contentUri,
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    String? mimeType,
    int? sizeBytes,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return Track(
      id: id < 0 ? id : -id.abs() - 1,
      volumeName: externalVolumeName,
      mediaStoreId: 0,
      contentUri: contentUri,
      title: title,
      artist: artist,
      album: album,
      durationMs: durationMs,
      mimeType: mimeType,
      sizeBytes: sizeBytes,
      isAvailable: true,
      createdAtMs: nowMs,
      updatedAtMs: nowMs,
    );
  }

  final int id;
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
  final bool isAvailable;
  final bool userIncluded;
  final bool userHidden;
  final bool hasCustomTitle;
  final int createdAtMs;
  final int updatedAtMs;

  bool get isExternal => id < 0 || volumeName == externalVolumeName;

  bool get isTooShort {
    final ms = durationMs;
    return ms != null && ms < AppConstants.minAutoIncludeDurationMs;
  }

  bool get hasDuration => duration != null;

  String get displayTitle {
    final t = title?.trim();
    if (t != null && t.isNotEmpty) return t;
    return 'Untitled Track';
  }

  String get displayAlbum {
    final al = album?.trim();
    if (al != null && al.isNotEmpty) return al;
    return 'Unknown Album';
  }

  Duration? get duration {
    final ms = durationMs;
    if (ms == null || ms <= 0) return null;
    return Duration(milliseconds: ms);
  }

  Uri? get artworkUri {
    final id = albumId;
    if (id == null || id <= 0) return null;
    return Uri.parse('content://media/external/audio/albumart/$id');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Track &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          volumeName == other.volumeName &&
          mediaStoreId == other.mediaStoreId &&
          contentUri == other.contentUri &&
          title == other.title &&
          artist == other.artist &&
          album == other.album &&
          durationMs == other.durationMs &&
          mimeType == other.mimeType &&
          sizeBytes == other.sizeBytes &&
          dateAddedSeconds == other.dateAddedSeconds &&
          dateModifiedSeconds == other.dateModifiedSeconds &&
          albumId == other.albumId &&
          relativePath == other.relativePath &&
          isAvailable == other.isAvailable &&
          userIncluded == other.userIncluded &&
          userHidden == other.userHidden &&
          hasCustomTitle == other.hasCustomTitle &&
          createdAtMs == other.createdAtMs &&
          updatedAtMs == other.updatedAtMs;

  @override
  int get hashCode => Object.hash(
    id,
    volumeName,
    mediaStoreId,
    contentUri,
    title,
    artist,
    album,
    durationMs,
    mimeType,
    sizeBytes,
    dateAddedSeconds,
    dateModifiedSeconds,
    albumId,
    relativePath,
    isAvailable,
    userIncluded,
    userHidden,
    hasCustomTitle,
    createdAtMs,
    updatedAtMs,
  );
}
