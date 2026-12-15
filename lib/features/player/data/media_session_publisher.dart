import 'dart:async';
import 'dart:collection';

import 'package:audio_service/audio_service.dart';

import '../../../core/platform/media_store_channel.dart';
import '../../library/domain/track.dart';
import '../domain/playback_queue.dart';
import 'media_session_mapper.dart';

/// Owns the bounded MediaSession artwork URI cache and sliding queue window
/// published to Android's `audio_service`.
class MediaSessionPublisher {
  MediaSessionPublisher({
    required this._mediaStoreClient,
    required this._onPublishQueue,
    required this._onPublishMediaItem,
  });

  static const int _maxResolvedArtUris = 80;
  static const int _windowEdgeMargin = 10;

  final MediaStoreClient? _mediaStoreClient;
  final void Function(List<MediaItem> items) _onPublishQueue;
  final void Function(MediaItem? item) _onPublishMediaItem;

  final LinkedHashMap<int, Uri> _resolvedArtUris = LinkedHashMap<int, Uri>();
  int _windowStart = 0;
  int _windowLength = 0;

  Uri? cachedArtUriFor(int trackId) => _resolvedArtUris[trackId];

  int? resolveWindowItemIndex(int windowIndex) {
    if (windowIndex < 0 || windowIndex >= _windowLength) return null;
    return _windowStart + windowIndex;
  }

  int? windowRelativeIndex(int queueIndex) {
    if (queueIndex < _windowStart ||
        queueIndex >= _windowStart + _windowLength) {
      return null;
    }
    return queueIndex - _windowStart;
  }

  bool needsWindowRefresh(PlaybackQueue queue) {
    if (queue.length <= _windowLength) return false;
    final idx = queue.currentIndex;
    final windowEnd = _windowStart + _windowLength;
    final nearStart =
        _windowStart > 0 && idx < _windowStart + _windowEdgeMargin;
    final nearEnd =
        windowEnd < queue.length && idx >= windowEnd - _windowEdgeMargin;
    return idx < _windowStart || idx >= windowEnd || nearStart || nearEnd;
  }

  void publishQueue(PlaybackQueue queue) {
    final window = MediaSessionMapper.buildQueueWindow(
      queue,
      cachedArtUriFor: cachedArtUriFor,
    );
    _windowStart = window.startIndex;
    _windowLength = window.items.length;
    _onPublishQueue(window.items);
  }

  void publishCurrentTrack(
    Track? track, {
    Duration? resolvedDuration,
    required int? Function() currentTrackId,
    required Duration? Function() currentDuration,
  }) {
    if (track == null) {
      _onPublishMediaItem(null);
      return;
    }
    _onPublishMediaItem(
      MediaSessionMapper.toMediaItem(
        track,
        resolvedDuration: resolvedDuration,
        cachedArtUri: _resolvedArtUris[track.id],
      ),
    );
    if (_mediaStoreClient != null && !_resolvedArtUris.containsKey(track.id)) {
      unawaited(
        _resolveAndRepublishArtwork(
          track,
          resolvedDuration: resolvedDuration,
          currentTrackId: currentTrackId,
          currentDuration: currentDuration,
        ),
      );
    }
  }

  Future<void> _resolveAndRepublishArtwork(
    Track track, {
    Duration? resolvedDuration,
    required int? Function() currentTrackId,
    required Duration? Function() currentDuration,
  }) async {
    final client = _mediaStoreClient;
    if (client == null) return;
    final path = await client.resolveMediaArtworkFile(
      contentUri: track.contentUri,
      albumId: track.albumId,
      size: 512,
    );
    if (path == null || path.isEmpty) return;

    final artUri = Uri.file(path);
    _resolvedArtUris.remove(track.id);
    _resolvedArtUris[track.id] = artUri;
    while (_resolvedArtUris.length > _maxResolvedArtUris) {
      _resolvedArtUris.remove(_resolvedArtUris.keys.first);
    }
    if (currentTrackId() == track.id) {
      _onPublishMediaItem(
        MediaSessionMapper.toMediaItem(
          track,
          resolvedDuration: resolvedDuration ?? currentDuration(),
          cachedArtUri: artUri,
        ),
      );
    }
  }
}
