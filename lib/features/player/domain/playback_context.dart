import '../../../core/constants/app_constants.dart';

enum PlaybackContextType {
  library(AppConstants.libraryContextWireValue),
  playlist('playlist'),
  search('search'),
  external('external');

  const PlaybackContextType(this.wireValue);
  final String wireValue;

  static PlaybackContextType? fromWire(String? raw) {
    return switch (raw) {
      AppConstants.libraryContextWireValue => PlaybackContextType.library,
      'playlist' => PlaybackContextType.playlist,
      'search' => PlaybackContextType.search,
      'external' => PlaybackContextType.external,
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
      label = 'Search results';

  const PlaybackContext.external()
    : type = PlaybackContextType.external,
      id = null,
      label = 'External file';

  final PlaybackContextType type;
  final String? id;
  final String? label;

  String get displayLabel => switch (type) {
    PlaybackContextType.library => 'Library',
    PlaybackContextType.playlist => label ?? 'Playlist',
    PlaybackContextType.search => 'Search results',
    PlaybackContextType.external => label ?? 'External file',
  };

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
          id == other.id &&
          label == other.label;

  @override
  int get hashCode => Object.hash(type, id, label);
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

  final int? currentTrackId;
  final PlaybackContextType? contextType;
  final String? contextId;
  final int positionMs;
  final double speed;
  final PlaybackRepeatMode repeatMode;
  final bool shuffleEnabled;
  final int updatedAtMs;
}
