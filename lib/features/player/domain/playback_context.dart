import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';

enum PlaybackContextType {
  library('library'),
  playlist('playlist'),
  search('search');

  const PlaybackContextType(this.wireValue);
  final String wireValue;

  static PlaybackContextType? fromWire(String? raw) {
    return switch (raw) {
      'library' => PlaybackContextType.library,
      'playlist' => PlaybackContextType.playlist,
      'search' => PlaybackContextType.search,
      _ => null,
    };
  }
}

enum PlaybackRepeatMode {
  off('off'),
  all('all'),
  one('one');

  const PlaybackRepeatMode(this.wireValue);
  final String wireValue;

  PlaybackRepeatMode get next {
    return switch (this) {
      PlaybackRepeatMode.off => PlaybackRepeatMode.all,
      PlaybackRepeatMode.all => PlaybackRepeatMode.one,
      PlaybackRepeatMode.one => PlaybackRepeatMode.off,
    };
  }

  String get label {
    return switch (this) {
      PlaybackRepeatMode.off => 'Repeat off',
      PlaybackRepeatMode.all => 'Repeat all',
      PlaybackRepeatMode.one => 'Repeat one',
    };
  }

  static PlaybackRepeatMode fromWire(String? raw) {
    return switch (raw) {
      'all' => PlaybackRepeatMode.all,
      'one' => PlaybackRepeatMode.one,
      _ => PlaybackRepeatMode.off,
    };
  }
}

class PlaybackContext {
  const PlaybackContext({required this.type, this.id, this.label});

  const PlaybackContext.library()
    : type = PlaybackContextType.library,
      id = null,
      label = 'Library';

  const PlaybackContext.playlist({required String playlistId, String? name})
    : type = PlaybackContextType.playlist,
      id = playlistId,
      label = name ?? 'Playlist';

  const PlaybackContext.search({String? query})
    : type = PlaybackContextType.search,
      id = query,
      label = 'Search';

  final PlaybackContextType type;
  final String? id;
  final String? label;

  bool matchesSource(PlaybackContextType sourceType, [String? sourceId]) {
    if (type != sourceType) return false;
    if (sourceType == PlaybackContextType.playlist) {
      return id == sourceId;
    }
    return true;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlaybackContext &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          id == other.id;

  @override
  int get hashCode => Object.hash(type, id);
}

class PersistedPlaybackState {
  const PersistedPlaybackState({
    this.currentTrackId,
    this.contextType,
    this.contextId,
    this.positionMs = 0,
    this.speed = AppConstants.defaultPlaybackSpeed,
    this.repeatMode = PlaybackRepeatMode.off,
    this.shuffleEnabled = false,
    this.updatedAtMs = 0,
  });

  factory PersistedPlaybackState.fromRow(PlaybackStateRow row) {
    return PersistedPlaybackState(
      currentTrackId: row.currentTrackId,
      contextType: PlaybackContextType.fromWire(row.contextType),
      contextId: row.contextId,
      positionMs: row.positionMs < 0 ? 0 : row.positionMs,
      speed: AppConstants.normalizePlaybackSpeed(row.speed),
      repeatMode: PlaybackRepeatMode.fromWire(row.repeatMode),
      shuffleEnabled: row.shuffleEnabled,
      updatedAtMs: row.updatedAtMs,
    );
  }

  final int? currentTrackId;
  final PlaybackContextType? contextType;
  final String? contextId;
  final int positionMs;
  final double speed;
  final PlaybackRepeatMode repeatMode;
  final bool shuffleEnabled;
  final int updatedAtMs;
}
