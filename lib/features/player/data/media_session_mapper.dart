import 'package:audio_service/audio_service.dart';

import '../../../core/constants/app_constants.dart';
import '../../library/domain/track.dart';
import '../domain/audio_engine.dart';
import '../domain/playback_context.dart';
import '../domain/playback_queue.dart';
import '../domain/playback_snapshot.dart';

/// Pure translation helpers between NYRO playback state and Android's
/// `audio_service` MediaSession / notification model.
abstract final class MediaSessionMapper {
  static const String customActionToggleFavorite = 'toggle_favorite';
  static const String customActionCycleRepeat = 'cycle_repeat';

  static const int _maxPublishedQueueItems = 200;
  static const int _windowLookbehind = 50;
  static const List<int> _compactActionIndices = [0, 1, 2];

  static const Set<MediaAction> _systemActions = {
    MediaAction.seek,
    MediaAction.seekForward,
    MediaAction.seekBackward,
    MediaAction.setSpeed,
    MediaAction.setRepeatMode,
    MediaAction.setShuffleMode,
  };

  static const MediaControl _pauseControl = MediaControl(
    androidIcon: 'drawable/ic_media_pause',
    label: 'Pause',
    action: MediaAction.playPause,
  );

  static const MediaControl _playControl = MediaControl(
    androidIcon: 'drawable/ic_media_play',
    label: 'Play',
    action: MediaAction.playPause,
  );

  static MediaItem toMediaItem(
    Track track, {
    Duration? resolvedDuration,
    Uri? cachedArtUri,
  }) {
    final resolvedArtUri =
        cachedArtUri ?? Uri.tryParse(track.contentUri) ?? track.artworkUri;
    final extras = <String, Object?>{
      'trackId': track.id,
      'volumeName': track.volumeName,
      'mediaStoreId': track.mediaStoreId,
      if (resolvedArtUri?.scheme == 'content')
        'loadThumbnailUri': track.contentUri,
    };
    return MediaItem(
      id: track.contentUri,
      title: track.displayTitle,
      album: track.displayAlbum,
      duration: resolvedDuration ?? track.duration,
      artUri: resolvedArtUri,
      extras: extras,
    );
  }

  /// Publishes up to 200 items around the current index to keep Android IPC
  /// lightweight on large local libraries.
  static ({int startIndex, List<MediaItem> items}) buildQueueWindow(
    PlaybackQueue queue, {
    required Uri? Function(int trackId) cachedArtUriFor,
  }) {
    final tracks = queue.tracks;
    if (tracks.isEmpty) return (startIndex: 0, items: const []);

    final int start;
    final List<Track> slice;
    if (tracks.length <= _maxPublishedQueueItems) {
      start = 0;
      slice = tracks;
    } else {
      start = (queue.currentIndex - _windowLookbehind).clamp(
        0,
        tracks.length - _maxPublishedQueueItems,
      );
      final end = (start + _maxPublishedQueueItems).clamp(0, tracks.length);
      slice = tracks.sublist(start, end);
    }

    return (
      startIndex: start,
      items: [
        for (final track in slice)
          toMediaItem(track, cachedArtUri: cachedArtUriFor(track.id)),
      ],
    );
  }

  static PlaybackState idleState(PlaybackState current, Duration position) {
    return current.copyWith(
      controls: const [],
      systemActions: const {},
      androidCompactActionIndices: const [],
      processingState: AudioProcessingState.idle,
      playing: false,
      updatePosition: position,
      bufferedPosition: Duration.zero,
      speed: AppConstants.defaultPlaybackSpeed,
    );
  }

  static PlaybackState activeState({
    required NyroPlaybackSnapshot snapshot,
    required bool playing,
    required AudioEngineProcessingState engineProcessingState,
    required Duration position,
    required Duration bufferedPosition,
    required bool isFavorite,
    required int? queueIndex,
  }) {
    final processingState = switch (engineProcessingState) {
      AudioEngineProcessingState.idle =>
        snapshot.hasTrack
            ? AudioProcessingState.ready
            : AudioProcessingState.idle,
      AudioEngineProcessingState.loading => AudioProcessingState.loading,
      AudioEngineProcessingState.buffering => AudioProcessingState.buffering,
      AudioEngineProcessingState.ready => AudioProcessingState.ready,
      AudioEngineProcessingState.completed => AudioProcessingState.completed,
    };

    final favoriteControl = MediaControl.custom(
      androidIcon: isFavorite
          ? 'drawable/ic_media_favorite'
          : 'drawable/ic_media_favorite_border',
      label: isFavorite ? 'Remove from Favorites' : 'Add to Favorites',
      name: customActionToggleFavorite,
    );

    final (repeatIcon, repeatMode) = switch (snapshot.repeatMode) {
      PlaybackRepeatMode.off => (
        'drawable/ic_media_repeat_off',
        AudioServiceRepeatMode.none,
      ),
      PlaybackRepeatMode.all => (
        'drawable/ic_media_repeat_all',
        AudioServiceRepeatMode.all,
      ),
      PlaybackRepeatMode.one => (
        'drawable/ic_media_repeat_one',
        AudioServiceRepeatMode.one,
      ),
    };
    final repeatControl = MediaControl.custom(
      androidIcon: repeatIcon,
      label: snapshot.repeatMode.label,
      name: customActionCycleRepeat,
    );

    // Use MediaAction.playPause on the notification play/pause control so
    // audio_service emits KEYCODE_MEDIA_PLAY_PAUSE (85) instead of
    // KEYCODE_MUTE (91), which Android 14/15 MediaController drops on lock screen.
    final isExternal = snapshot.currentTrack?.isExternal ?? false;
    final controls = <MediaControl>[
      MediaControl.skipToPrevious.copyWith(
        androidIcon: 'drawable/ic_media_prev',
      ),
      playing ? _pauseControl : _playControl,
      MediaControl.skipToNext.copyWith(androidIcon: 'drawable/ic_media_next'),
      if (!isExternal) favoriteControl,
      repeatControl,
    ];

    return PlaybackState(
      controls: controls,
      systemActions: _systemActions,
      androidCompactActionIndices: _compactActionIndices,
      processingState: processingState,
      playing: playing,
      updatePosition: position,
      bufferedPosition: bufferedPosition,
      speed: snapshot.speed,
      queueIndex: queueIndex,
      repeatMode: repeatMode,
      shuffleMode: snapshot.isShuffled
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
    );
  }

  static PlaybackRepeatMode mapRepeatMode(AudioServiceRepeatMode mode) {
    return switch (mode) {
      AudioServiceRepeatMode.one => PlaybackRepeatMode.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group => PlaybackRepeatMode.all,
      AudioServiceRepeatMode.none => PlaybackRepeatMode.off,
    };
  }

  static String friendlyErrorMessage(Object error) {
    final raw = error.toString().toLowerCase();
    if (raw.contains('permission') || raw.contains('securityexception')) {
      return 'Audio permission was revoked. Re-grant permission and refresh your library.';
    }
    if (raw.contains('filenotfound') ||
        raw.contains('enoent') ||
        raw.contains('404') ||
        raw.contains('invalid uri')) {
      return 'This audio file is no longer available on the device. Refresh your library.';
    }
    if (raw.contains('unrecognized') ||
        raw.contains('decoder') ||
        raw.contains('codec') ||
        raw.contains('format')) {
      return 'This audio format or codec is not supported on this Android device.';
    }
    return 'Unable to play this track. Check that the file is still on your device.';
  }
}
