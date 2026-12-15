import 'dart:async';
import 'dart:collection';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/media_store_channel.dart';
import '../../library/data/library_repository.dart';
import '../../library/domain/track.dart';
import '../../playlists/data/playlist_repository.dart';
import '../domain/playback_context.dart';
import '../domain/playback_controller_contract.dart';
import '../domain/playback_queue.dart';
import 'media_session_mapper.dart';
import 'playback_repository.dart';

/// Sole owner of NYRO's single [AudioPlayer] instance and Android media session.
class MusicAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler
    implements PlaybackControllerContract {
  static const String customActionToggleFavorite =
      MediaSessionMapper.customActionToggleFavorite;
  static const String customActionCycleRepeat =
      MediaSessionMapper.customActionCycleRepeat;

  static const int _maxResolvedArtUris = 80;

  MusicAudioHandler({
    required this._playbackRepository,
    required this._libraryRepository,
    required this._playlistRepository,
    this._mediaStoreClient,
    AudioPlayer? player,
  }) : _player =
           player ??
           AudioPlayer(
             maxSkipsOnError: 0,
             handleInterruptions: true,
             handleAudioSessionActivation: true,
             androidApplyAudioAttributes: true,
           ) {
    _bindPlayerStreams();
    _bindFavoritesStream();
  }

  final PlaybackRepository _playbackRepository;
  final LibraryRepository _libraryRepository;
  final PlaylistRepository _playlistRepository;
  final MediaStoreClient? _mediaStoreClient;
  final AudioPlayer _player;

  final StreamController<NyroPlaybackSnapshot> _snapshotController =
      StreamController<NyroPlaybackSnapshot>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();

  NyroPlaybackSnapshot _snapshot = NyroPlaybackSnapshot(
    queue: PlaybackQueue.empty(),
  );
  Duration _lastPosition = Duration.zero;
  DateTime _lastPersistedAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isHandlingCompletion = false;
  bool _isRestoredLoaded = false;
  bool _isStopping = false;
  bool _isStopped = false;
  Set<int> _favoriteTrackIds = const {};
  final LinkedHashMap<int, Uri> _resolvedArtUris = LinkedHashMap<int, Uri>();

  late final StreamSubscription<PlaybackEvent> _eventSub;
  late final StreamSubscription<PlayerState> _playerStateSub;
  late final StreamSubscription<Duration> _positionSub;
  late final StreamSubscription<Duration?> _durationSub;
  late final StreamSubscription<PlayerException> _errorSub;
  StreamSubscription<Set<int>>? _favoritesSub;

  @override
  NyroPlaybackSnapshot get currentSnapshot => _snapshot;

  @override
  Stream<NyroPlaybackSnapshot> get snapshotStream => _snapshotController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Duration get currentPosition => _lastPosition;

  void _bindPlayerStreams() {
    _eventSub = _player.playbackEventStream.listen((_) {
      _publishAudioServiceState();
    });

    _playerStateSub = _player.playerStateStream.listen((state) {
      final isBuffering =
          state.processingState == ProcessingState.loading ||
          state.processingState == ProcessingState.buffering;

      _emitSnapshot(
        _snapshot.copyWith(isPlaying: state.playing, isBuffering: isBuffering),
      );
      _publishAudioServiceState();

      if (state.processingState == ProcessingState.completed &&
          !_isHandlingCompletion) {
        unawaited(_handleTrackCompleted());
      }
    });

    _positionSub = _player.positionStream.listen((pos) {
      _emitPosition(pos);

      if (_snapshot.isPlaying && _snapshot.hasTrack) {
        final now = DateTime.now();
        if (now.difference(_lastPersistedAt) >=
            AppConstants.progressPersistInterval) {
          _lastPersistedAt = now;
          unawaited(persistNow());
        }
      }
    });

    _durationSub = _player.durationStream.listen((dur) {
      if (dur != null && dur != _snapshot.duration) {
        _emitSnapshot(_snapshot.copyWith(duration: dur));
        _publishCurrentMediaItem(resolvedDuration: dur);
      }
    });

    _errorSub = _player.errorStream.listen((PlayerException error) {
      AppLogger.error('MusicAudioHandler', 'AudioPlayer errorStream', error);
      _setPlaybackError(MediaSessionMapper.friendlyErrorMessage(error));
    });
  }

  void _bindFavoritesStream() {
    _favoritesSub = _playlistRepository.watchFavoriteTrackIds().listen((ids) {
      final currentId = _snapshot.currentTrack?.id;
      final wasFavorite =
          currentId != null && _favoriteTrackIds.contains(currentId);
      final isFavorite = currentId != null && ids.contains(currentId);
      _favoriteTrackIds = ids;
      if (currentId != null && wasFavorite != isFavorite) {
        _publishAudioServiceState();
      }
    });
  }

  @override
  Future<void> restoreSavedState() async {
    try {
      final saved = await _playbackRepository.loadState();
      if (saved == null) return;

      const speed = AppConstants.defaultPlaybackSpeed;
      await _player.setSpeed(speed);

      final (sourceTracks, context) = await _loadRestoredSource(saved);
      final trackId = saved.currentTrackId;
      if (sourceTracks.isEmpty || trackId == null) {
        _emitSnapshot(
          _snapshot.copyWith(
            queue: PlaybackQueue.empty(
              isShuffled: saved.shuffleEnabled,
              repeatMode: saved.repeatMode,
            ),
            speed: speed,
          ),
        );
        _publishAudioServiceState();
        return;
      }

      final matched = sourceTracks.any((t) => t.id == trackId);
      final targetId = matched ? trackId : sourceTracks.first.id;
      final restoredQueue = PlaybackQueue.fromSource(
        sourceTracks: sourceTracks,
        startTrackId: targetId,
        context: context,
        shuffle: saved.shuffleEnabled,
        repeatMode: saved.repeatMode,
      );

      final track = restoredQueue.currentTrack;
      final restoredPos = _clampRestoredPosition(
        savedPositionMs: saved.positionMs,
        matched: matched,
        trackDurationMs: track?.durationMs,
      );

      _emitSnapshot(
        _snapshot.copyWith(
          queue: restoredQueue,
          isPlaying: false,
          isBuffering: false,
          speed: speed,
          duration: track?.duration,
          clearError: true,
        ),
      );
      _isRestoredLoaded = false;
      _publishQueueMediaItems();
      _publishCurrentMediaItem();
      _publishAudioServiceState();
      _emitPosition(restoredPos);

      // Prepare paused source cleanly on cold launch without ever autoplaying.
      if (track != null) {
        await _prepareCurrentTrack(
          initialPosition: restoredPos,
          autoPlay: false,
        );
      }
    } catch (e, st) {
      AppLogger.error(
        'MusicAudioHandler',
        'Failed to restore saved state',
        e,
        st,
      );
    }
  }

  Future<(List<Track>, PlaybackContext)> _loadRestoredSource(
    PersistedPlaybackState saved,
  ) async {
    if (saved.contextType == PlaybackContextType.playlist &&
        saved.contextId != null) {
      final playlist = await _playlistRepository.getPlaylist(saved.contextId!);
      if (playlist != null) {
        final items = await _playlistRepository.getPlaylistTracks(playlist.id);
        final playable = [
          for (final item in items)
            if (item.track.isAvailable) item.track,
        ];
        if (playable.isNotEmpty) {
          return (
            playable,
            PlaybackContext.playlist(
              playlistId: playlist.id,
              name: playlist.name,
            ),
          );
        }
      }
    }

    final libraryTracks = await _libraryRepository.getOrderedTracks();
    return (libraryTracks, const PlaybackContext.library());
  }

  Duration _clampRestoredPosition({
    required int savedPositionMs,
    required bool matched,
    required int? trackDurationMs,
  }) {
    if (!matched || savedPositionMs <= 0) return Duration.zero;
    if (trackDurationMs != null &&
        trackDurationMs > 0 &&
        savedPositionMs > trackDurationMs) {
      return Duration(milliseconds: trackDurationMs);
    }
    return Duration(milliseconds: savedPositionMs);
  }

  @override
  Future<void> playFromSource({
    required List<Track> sourceTracks,
    required int startTrackId,
    required PlaybackContext context,
    bool? shuffleOverride,
  }) async {
    final nextQueue = PlaybackQueue.fromSource(
      sourceTracks: sourceTracks,
      startTrackId: startTrackId,
      context: context,
      shuffle: shuffleOverride ?? _snapshot.isShuffled,
      repeatMode: _snapshot.repeatMode,
    );

    if (nextQueue.isEmpty) {
      _setPlaybackError('No playable tracks available in this list.');
      return;
    }

    _emitSnapshot(
      _snapshot.copyWith(
        queue: nextQueue,
        speed: AppConstants.defaultPlaybackSpeed,
        duration: nextQueue.currentTrack?.duration,
        clearError: true,
      ),
    );
    _publishQueueMediaItems();
    await _prepareCurrentTrack(initialPosition: Duration.zero, autoPlay: true);
    await persistNow();
  }

  @override
  Future<void> play() async {
    if (!_snapshot.hasTrack) return;
    _isStopped = false;
    if (!_isRestoredLoaded || _player.processingState == ProcessingState.idle) {
      await _prepareCurrentTrack(
        initialPosition: _lastPosition,
        autoPlay: true,
      );
      return;
    }
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    _startPlaybackNonBlocking();
  }

  @override
  Future<void> pause() async {
    try {
      await _player.pause();
    } catch (e) {
      AppLogger.error('MusicAudioHandler', 'Pause error', e);
    }
    await persistNow();
  }

  @override
  Future<void> togglePlayPause() async {
    if (_player.playing || _snapshot.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> click([MediaButton button = MediaButton.media]) async {
    switch (button) {
      case MediaButton.media:
        await togglePlayPause();
      case MediaButton.next:
        await skipToNext();
      case MediaButton.previous:
        await skipToPrevious();
    }
  }

  @override
  Future<void> onTaskRemoved() async {
    await stop();
    await super.onTaskRemoved();
  }

  @override
  Future<void> stop() async {
    if (_isStopping) return;
    _isStopping = true;
    try {
      // Silence audio immediately before persisting so playback stops at once
      // when the user dismisses the notification or clears NYRO from recents.
      try {
        await _player.stop();
        await _player.setSpeed(AppConstants.defaultPlaybackSpeed);
      } catch (e) {
        AppLogger.error('MusicAudioHandler', 'Stop error', e);
      }

      await persistNow();

      _isRestoredLoaded = false;
      _isStopped = true;
      _emitSnapshot(
        _snapshot.copyWith(
          isPlaying: false,
          isBuffering: false,
          speed: AppConstants.defaultPlaybackSpeed,
        ),
      );
    } finally {
      _isStopping = false;
    }

    // Publish an explicit idle state with no active controls so audio_service
    // immediately deactivates the media session, removes the notification, and
    // stops the foreground service.
    playbackState.add(
      MediaSessionMapper.idleState(playbackState.value, _lastPosition),
    );
    await playbackState.firstWhere(
      (state) => state.processingState == AudioProcessingState.idle,
    );
  }

  @override
  Future<void> seek(Duration position) async {
    final safePos = position.isNegative ? Duration.zero : position;
    _emitPosition(safePos);
    if (_isRestoredLoaded) {
      try {
        await _player.seek(safePos);
      } catch (e) {
        AppLogger.error('MusicAudioHandler', 'Seek failed', e);
      }
    }
    _publishAudioServiceState();
    await persistNow();
  }

  @override
  Future<void> skipToNext() async {
    final nextIdx = _snapshot.queue.nextIndex(isAutoAdvance: false);
    if (nextIdx == null) {
      await pause();
      return;
    }
    await _jumpToIndex(nextIdx, autoPlay: true);
  }

  @override
  Future<void> skipToPrevious() async {
    final prevIdx = _snapshot.queue.previousIndex();
    if (prevIdx == null) return;
    await _jumpToIndex(prevIdx, autoPlay: true);
  }

  @override
  Future<void> skipToQueueItem(int index) => skipToQueueIndex(index);

  @override
  Future<void> skipToQueueIndex(int index) async {
    if (index < 0 || index >= _snapshot.queue.length) return;
    await _jumpToIndex(index, autoPlay: true);
  }

  @override
  Future<void> setSpeed(double speed) => setPlaybackSpeed(speed);

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    final normalized = AppConstants.normalizePlaybackSpeed(speed);
    try {
      await _player.setSpeed(normalized);
    } catch (e) {
      AppLogger.error('MusicAudioHandler', 'setSpeed failed', e);
    }
    _emitSnapshot(_snapshot.copyWith(speed: normalized));
    _publishAudioServiceState();
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) {
    return setRepeat(MediaSessionMapper.mapRepeatMode(repeatMode));
  }

  @override
  Future<void> setRepeat(PlaybackRepeatMode mode) async {
    _emitSnapshot(
      _snapshot.copyWith(queue: _snapshot.queue.withRepeatMode(mode)),
    );
    _publishAudioServiceState();
    await persistNow();
  }

  @override
  Future<void> cycleRepeatMode() => setRepeat(_snapshot.repeatMode.next);

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) {
    return setShuffle(shuffleMode != AudioServiceShuffleMode.none);
  }

  @override
  Future<void> setShuffle(bool enabled) async {
    final updatedQueue = _snapshot.queue.withShuffle(enabled);
    _emitSnapshot(_snapshot.copyWith(queue: updatedQueue));
    _publishQueueMediaItems();
    _publishAudioServiceState();
    await persistNow();
  }

  @override
  Future<void> toggleShuffle() => setShuffle(!_snapshot.isShuffled);

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    switch (name) {
      case customActionToggleFavorite:
        final track = _snapshot.currentTrack;
        if (track == null) return null;
        final isNowFavorite = await _playlistRepository.toggleFavoriteTrack(
          track.id,
        );
        final next = Set<int>.of(_favoriteTrackIds);
        if (isNowFavorite) {
          next.add(track.id);
        } else {
          next.remove(track.id);
        }
        _favoriteTrackIds = next;
        _publishAudioServiceState();
        return isNowFavorite;
      case customActionCycleRepeat:
        await cycleRepeatMode();
        return _snapshot.repeatMode.name;
      default:
        return super.customAction(name, extras);
    }
  }

  @override
  Future<void> addToQueue(Track track) => addTracksToQueue([track]);

  @override
  Future<void> addTracksToQueue(List<Track> tracks) async {
    final wasEmpty = _snapshot.queue.isEmpty;
    final updated = _snapshot.queue.appendTracks(tracks);
    if (identical(updated, _snapshot.queue)) return;

    _emitSnapshot(
      _snapshot.copyWith(
        queue: updated,
        speed: wasEmpty ? AppConstants.defaultPlaybackSpeed : null,
      ),
    );
    _publishQueueMediaItems();
    if (wasEmpty) {
      await _prepareCurrentTrack(
        initialPosition: Duration.zero,
        autoPlay: true,
      );
      await persistNow();
    } else {
      _publishAudioServiceState();
    }
  }

  @override
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    final updated = _snapshot.queue.moveItem(oldIndex, newIndex);
    _emitSnapshot(_snapshot.copyWith(queue: updated));
    _publishQueueMediaItems();
    _publishAudioServiceState();
  }

  @override
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _snapshot.queue.length) return;
    final removedCurrent = index == _snapshot.queue.currentIndex;
    final wasPlaying = _snapshot.isPlaying;
    final updated = _snapshot.queue.removeItemAt(index);
    await _applyQueueRemoval(
      updated,
      removedCurrent: removedCurrent,
      wasPlaying: wasPlaying,
    );
  }

  @override
  Future<void> updateTrackMetadata(Track track) async {
    if (_snapshot.queue.isEmpty) return;
    final updated = _snapshot.queue.updateTrackMetadata(track);
    if (identical(updated, _snapshot.queue)) return;
    _emitSnapshot(_snapshot.copyWith(queue: updated));
    _publishQueueMediaItems();
    _publishCurrentMediaItem();
    _publishAudioServiceState();
  }

  @override
  Future<void> removeTrackById(int trackId) async {
    if (_snapshot.queue.isEmpty) return;
    final removedCurrent = _snapshot.currentTrack?.id == trackId;
    final wasPlaying = _snapshot.isPlaying;
    final updated = _snapshot.queue.removeTrackById(trackId);
    if (identical(updated, _snapshot.queue)) return;
    await _applyQueueRemoval(
      updated,
      removedCurrent: removedCurrent,
      wasPlaying: wasPlaying,
    );
  }

  Future<void> _applyQueueRemoval(
    PlaybackQueue updated, {
    required bool removedCurrent,
    required bool wasPlaying,
  }) async {
    _emitSnapshot(
      _snapshot.copyWith(
        queue: updated,
        speed: removedCurrent ? AppConstants.defaultPlaybackSpeed : null,
        clearError: true,
      ),
    );
    _publishQueueMediaItems();

    if (updated.isEmpty) {
      // stop() persists the cleared playback state and transitions to idle.
      await stop();
      return;
    }

    if (removedCurrent) {
      await _prepareCurrentTrack(
        initialPosition: Duration.zero,
        autoPlay: wasPlaying,
      );
      await persistNow();
    } else {
      _publishAudioServiceState();
    }
  }

  @override
  Future<void> reconcileActiveSource({
    required PlaybackContextType sourceType,
    String? sourceId,
    required List<Track> updatedTracks,
  }) async {
    if (_snapshot.queue.isEmpty) return;
    if (!_snapshot.queue.context.matchesSource(sourceType, sourceId)) return;

    final previousCurrentId = _snapshot.currentTrack?.id;
    final reconciled = _snapshot.queue.reconcileWithSourceOrder(updatedTracks);
    final trackChanged = reconciled.currentTrack?.id != previousCurrentId;
    _emitSnapshot(
      _snapshot.copyWith(
        queue: reconciled,
        speed: trackChanged ? AppConstants.defaultPlaybackSpeed : null,
      ),
    );
    _publishQueueMediaItems();
    _publishAudioServiceState();

    // Never abruptly restart the currently playing track if it still exists.
    if (reconciled.isEmpty) {
      await stop();
    } else if (trackChanged) {
      await _prepareCurrentTrack(
        initialPosition: Duration.zero,
        autoPlay: _snapshot.isPlaying,
      );
    }
  }

  @override
  Future<void> retryCurrentTrack() async {
    if (!_snapshot.hasTrack) return;
    _emitSnapshot(_snapshot.copyWith(clearError: true));
    await _prepareCurrentTrack(initialPosition: _lastPosition, autoPlay: true);
  }

  @override
  void dismissError() {
    if (_snapshot.error != null) {
      _emitSnapshot(_snapshot.copyWith(clearError: true));
    }
  }

  @override
  Future<void> persistNow() async {
    try {
      await _playbackRepository.saveState(
        currentTrackId: _snapshot.currentTrack?.id,
        context: _snapshot.queue.context,
        positionMs: _lastPosition.inMilliseconds,
        speed: AppConstants.defaultPlaybackSpeed,
        repeatMode: _snapshot.repeatMode,
        shuffleEnabled: _snapshot.isShuffled,
      );
    } catch (e) {
      AppLogger.error(
        'MusicAudioHandler',
        'Failed to persist playback state',
        e,
      );
    }
  }

  Future<void> _handleTrackCompleted() async {
    _isHandlingCompletion = true;
    try {
      final nextIdx = _snapshot.queue.nextIndex(isAutoAdvance: true);
      if (nextIdx == null) {
        await _player.pause();
        await _player.seek(Duration.zero);
        await _player.setSpeed(AppConstants.defaultPlaybackSpeed);
        _emitPosition(Duration.zero);
        _emitSnapshot(
          _snapshot.copyWith(
            isPlaying: false,
            speed: AppConstants.defaultPlaybackSpeed,
          ),
        );
        _publishAudioServiceState();
        await persistNow();
        return;
      }

      if (nextIdx == _snapshot.queue.currentIndex) {
        await _player.seek(Duration.zero);
        _startPlaybackNonBlocking();
        return;
      }

      await _jumpToIndex(nextIdx, autoPlay: true);
    } finally {
      _isHandlingCompletion = false;
    }
  }

  Future<void> _jumpToIndex(int index, {required bool autoPlay}) async {
    final updatedQueue = _snapshot.queue.withCurrentIndex(index);
    _emitPosition(Duration.zero);
    _emitSnapshot(
      _snapshot.copyWith(
        queue: updatedQueue,
        speed: AppConstants.defaultPlaybackSpeed,
        duration: updatedQueue.currentTrack?.duration,
        clearError: true,
      ),
    );
    await _prepareCurrentTrack(
      initialPosition: Duration.zero,
      autoPlay: autoPlay,
    );
    await persistNow();
  }

  Future<void> _prepareCurrentTrack({
    required Duration initialPosition,
    required bool autoPlay,
  }) async {
    final track = _snapshot.currentTrack;
    if (track == null) return;
    _isStopped = false;

    _publishCurrentMediaItem();
    _emitSnapshot(_snapshot.copyWith(isBuffering: true, clearError: true));
    _publishAudioServiceState();

    try {
      final uri = Uri.parse(track.contentUri);
      final loadedDuration = await _player.setAudioSource(
        AudioSource.uri(
          uri,
          tag: MediaSessionMapper.toMediaItem(
            track,
            cachedArtUri: _resolvedArtUris[track.id],
          ),
        ),
        initialPosition: initialPosition,
        preload: true,
      );
      await _player.setSpeed(_snapshot.speed);
      _isRestoredLoaded = true;
      _emitSnapshot(
        _snapshot.copyWith(
          isBuffering: false,
          duration: loadedDuration ?? track.duration,
          clearError: true,
        ),
      );
      _publishCurrentMediaItem(resolvedDuration: loadedDuration);
      if (autoPlay) {
        _startPlaybackNonBlocking();
      } else {
        await _player.pause();
      }
      _publishAudioServiceState();
    } on PlayerInterruptedException {
      // Another track load superseded this one cleanly; ignore.
    } catch (e, st) {
      _isRestoredLoaded = false;
      AppLogger.error('MusicAudioHandler', 'Track prepare failed', e, st);
      _setPlaybackError(MediaSessionMapper.friendlyErrorMessage(e));
    }
  }

  /// Starts playback without awaiting `_player.play()`, which in `just_audio`
  /// only completes after playback pauses or finishes.
  void _startPlaybackNonBlocking() {
    try {
      unawaited(
        _player.play().catchError((Object e) {
          _setPlaybackError(MediaSessionMapper.friendlyErrorMessage(e));
        }),
      );
    } catch (e) {
      _setPlaybackError(MediaSessionMapper.friendlyErrorMessage(e));
    }
  }

  void _setPlaybackError(String message) {
    _emitSnapshot(
      _snapshot.copyWith(
        isPlaying: false,
        isBuffering: false,
        error: PlaybackError(message: message),
      ),
    );
    _publishAudioServiceState();
  }

  void _publishQueueMediaItems() {
    queue.add(
      MediaSessionMapper.buildQueueWindow(
        _snapshot.queue,
        cachedArtUriFor: (id) => _resolvedArtUris[id],
      ),
    );
  }

  void _publishCurrentMediaItem({Duration? resolvedDuration}) {
    final track = _snapshot.currentTrack;
    if (track == null) {
      mediaItem.add(null);
      return;
    }
    mediaItem.add(
      MediaSessionMapper.toMediaItem(
        track,
        resolvedDuration: resolvedDuration,
        cachedArtUri: _resolvedArtUris[track.id],
      ),
    );
    if (_mediaStoreClient != null && !_resolvedArtUris.containsKey(track.id)) {
      unawaited(
        _resolveAndPublishTrackArtwork(
          track,
          resolvedDuration: resolvedDuration,
        ),
      );
    }
  }

  Future<void> _resolveAndPublishTrackArtwork(
    Track track, {
    Duration? resolvedDuration,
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
    if (_snapshot.currentTrack?.id == track.id) {
      mediaItem.add(
        MediaSessionMapper.toMediaItem(
          track,
          resolvedDuration: resolvedDuration ?? _snapshot.duration,
          cachedArtUri: artUri,
        ),
      );
    }
  }

  void _publishAudioServiceState() {
    if (_isStopping) return;
    if (_isStopped) {
      if (playbackState.value.processingState != AudioProcessingState.idle ||
          playbackState.value.playing) {
        playbackState.add(
          MediaSessionMapper.idleState(playbackState.value, _lastPosition),
        );
      }
      return;
    }

    final currentTrackId = _snapshot.currentTrack?.id;
    playbackState.add(
      MediaSessionMapper.activeState(
        snapshot: _snapshot,
        playing: _player.playing,
        playerProcessingState: _player.processingState,
        position: _lastPosition,
        bufferedPosition: _player.bufferedPosition,
        isFavorite:
            currentTrackId != null &&
            _favoriteTrackIds.contains(currentTrackId),
      ),
    );
  }

  void _emitPosition(Duration position) {
    _lastPosition = position;
    if (!_positionController.isClosed) {
      _positionController.add(position);
    }
  }

  void _emitSnapshot(NyroPlaybackSnapshot next) {
    _snapshot = next;
    if (!_snapshotController.isClosed) {
      _snapshotController.add(next);
    }
  }

  Future<void> disposeHandler() async {
    await Future.wait([
      if (_favoritesSub != null) _favoritesSub!.cancel(),
      _eventSub.cancel(),
      _playerStateSub.cancel(),
      _positionSub.cancel(),
      _durationSub.cancel(),
      _errorSub.cancel(),
    ]);
    await _player.dispose();
    await _snapshotController.close();
    await _positionController.close();
  }
}
