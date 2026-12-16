import 'dart:async';

import 'package:audio_service/audio_service.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/media_store_channel.dart';
import '../../library/data/library_repository.dart';
import '../../library/domain/library_sort_mode.dart';
import '../../library/domain/track.dart';
import '../../playlists/data/playlist_repository.dart';
import '../domain/audio_engine.dart';
import '../domain/playback_context.dart';
import '../domain/playback_queue.dart';
import '../domain/playback_snapshot.dart';
import 'just_audio_engine.dart';
import 'media_session_mapper.dart';
import 'media_session_publisher.dart';
import 'playback_repository.dart';
import 'resume_position_store.dart';

/// Sole owner of NYRO's single [AudioEngine] instance and Android media session.
class MusicAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  static const String customActionToggleFavorite =
      MediaSessionMapper.customActionToggleFavorite;
  static const String customActionCycleRepeat =
      MediaSessionMapper.customActionCycleRepeat;

  MusicAudioHandler({
    required this._playbackRepository,
    required this._libraryRepository,
    required this._playlistRepository,
    MediaStoreClient? mediaStoreClient,
    AudioEngine? engine,
  }) : _engine = engine ?? JustAudioEngine(),
       _resumeStore = ResumePositionStore(_libraryRepository) {
    _sessionPublisher = MediaSessionPublisher(
      mediaStoreClient: mediaStoreClient,
      onPublishQueue: queue.add,
      onPublishMediaItem: mediaItem.add,
    );
    _bindEngineStreams();
    _bindFavoritesStream();
  }

  final PlaybackRepository _playbackRepository;
  final LibraryRepository _libraryRepository;
  final PlaylistRepository _playlistRepository;
  final AudioEngine _engine;
  final ResumePositionStore _resumeStore;
  late final MediaSessionPublisher _sessionPublisher;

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
  int _playbackEpoch = 0;
  int _nextExternalTrackId = -1;
  Set<int> _favoriteTrackIds = const {};

  late final StreamSubscription<AudioEngineState> _engineStateSub;
  late final StreamSubscription<Duration> _positionSub;
  late final StreamSubscription<Duration?> _durationSub;
  late final StreamSubscription<Object> _errorSub;
  StreamSubscription<Set<int>>? _favoritesSub;

  NyroPlaybackSnapshot get currentSnapshot => _snapshot;

  Stream<NyroPlaybackSnapshot> get snapshotStream => _snapshotController.stream;

  Stream<Duration> get positionStream => _positionController.stream;

  Duration get currentPosition => _lastPosition;

  bool isActiveSource(PlaybackContextType sourceType, [String? sourceId]) {
    return _snapshot.queue.isNotEmpty &&
        _snapshot.queue.context.matchesSource(sourceType, sourceId);
  }

  void _bindEngineStreams() {
    _engineStateSub = _engine.stateStream.listen((state) {
      final isBuffering =
          state.processingState == AudioEngineProcessingState.loading ||
          state.processingState == AudioEngineProcessingState.buffering;

      _emitSnapshot(
        _snapshot.copyWith(isPlaying: state.playing, isBuffering: isBuffering),
      );
      _publishAudioServiceState();

      if (state.processingState == AudioEngineProcessingState.completed &&
          !_isHandlingCompletion) {
        unawaited(_handleTrackCompleted());
      }
    });

    _positionSub = _engine.positionStream.listen((pos) {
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

    _durationSub = _engine.durationStream.listen((dur) {
      if (dur != null && dur != _snapshot.duration) {
        _emitSnapshot(_snapshot.copyWith(duration: dur));
        _publishCurrentMediaItem(resolvedDuration: dur);
      }
    });

    _errorSub = _engine.errorStream.listen((Object error) {
      AppLogger.error('MusicAudioHandler', 'AudioEngine errorStream', error);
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

  Future<void> restoreSavedState() async {
    final restoreEpoch = _playbackEpoch;
    try {
      final saved = await _playbackRepository.loadState();
      if (saved == null || _playbackEpoch != restoreEpoch) return;
      await _resumeStore.ensureLoaded();
      if (_playbackEpoch != restoreEpoch) return;

      const speed = AppConstants.defaultPlaybackSpeed;
      await _engine.setSpeed(speed);
      if (_playbackEpoch != restoreEpoch) return;

      final (sourceTracks, context) = await _loadRestoredSource(saved);
      if (_playbackEpoch != restoreEpoch) return;
      final trackId = saved.currentTrackId;
      if (sourceTracks.isEmpty || trackId == null) {
        _emitSnapshot(
          _snapshot.copyWith(
            queue: PlaybackQueue.empty(
              isShuffled: saved.shuffleEnabled,
              repeatMode: saved.repeatMode,
            ),
            speed: speed,
            resumePositionEnabled: false,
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
      // Default to beginning unless user marked this track to resume where it stopped.
      final resume = _resumeStore.infoFor(track);

      _emitSnapshot(
        _snapshot.copyWith(
          queue: restoredQueue,
          isPlaying: false,
          isBuffering: false,
          speed: speed,
          duration: track?.duration,
          clearError: true,
          resumePositionEnabled: resume.enabled,
        ),
      );
      _isRestoredLoaded = false;
      _sessionPublisher.publishQueue(_snapshot.queue);
      _publishCurrentMediaItem();
      _publishAudioServiceState();
      _emitPosition(resume.position);

      // Prepare paused source cleanly on cold launch without ever autoplaying.
      if (track != null) {
        await _prepareCurrentTrack(
          initialPosition: resume.position,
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
    final sortMode =
        await _libraryRepository.getLibrarySortMode() ??
        LibrarySortMode.recentlyAdded;
    return (
      sortLibraryTracks(libraryTracks, sortMode),
      const PlaybackContext.library(),
    );
  }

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

    final callEpoch = ++_playbackEpoch;
    _saveCurrentResumePositionIfEnabled();
    await _resumeStore.ensureLoaded();
    if (_playbackEpoch != callEpoch) return;

    final resume = _resumeStore.infoFor(nextQueue.currentTrack);
    _emitPosition(resume.position);
    _emitSnapshot(
      _snapshot.copyWith(
        queue: nextQueue,
        speed: AppConstants.defaultPlaybackSpeed,
        duration: nextQueue.currentTrack?.duration,
        clearError: true,
        resumePositionEnabled: resume.enabled,
      ),
    );
    _sessionPublisher.publishQueue(_snapshot.queue);
    await _prepareCurrentTrack(
      initialPosition: resume.position,
      autoPlay: true,
    );
    await persistNow();
  }

  /// Plays an audio file received from an external Android `ACTION_VIEW` intent
  /// without inserting temporary files into the permanent library database.
  Future<bool> playExternalAudio(ExternalAudioRequest request) async {
    final uri = Uri.tryParse(request.contentUri);
    final scheme = uri?.scheme.toLowerCase();
    if (uri == null || (scheme != 'content' && scheme != 'file')) {
      _setPlaybackError('This audio link or file cannot be opened by NYRO.');
      return false;
    }

    if (request.error != null) {
      _setPlaybackError(request.error!);
      return false;
    }

    final callEpoch = ++_playbackEpoch;
    _saveCurrentResumePositionIfEnabled();

    Track? matchedLibraryTrack;
    try {
      matchedLibraryTrack = await _libraryRepository.findMatchingAvailableTrack(
        contentUri: request.contentUri,
        mediaStoreId: request.mediaStoreId,
        title: request.title,
        displayName: request.displayName,
        sizeBytes: request.sizeBytes,
        durationMs: request.durationMs,
      );
    } catch (e) {
      AppLogger.debug(
        'MusicAudioHandler',
        'External track library lookup skipped: $e',
      );
    }
    if (_playbackEpoch != callEpoch) return false;

    if (matchedLibraryTrack != null) {
      final libraryTracks = await _libraryRepository.getOrderedTracks();
      if (_playbackEpoch != callEpoch) return false;
      final sortMode =
          await _libraryRepository.getLibrarySortMode() ??
          LibrarySortMode.recentlyAdded;
      if (_playbackEpoch != callEpoch) return false;
      final sortedLibrary = sortLibraryTracks(libraryTracks, sortMode);
      final sourceTracks =
          sortedLibrary.any((t) => t.id == matchedLibraryTrack!.id)
          ? sortedLibrary
          : [matchedLibraryTrack];
      await playFromSource(
        sourceTracks: sourceTracks,
        startTrackId: matchedLibraryTrack.id,
        context: const PlaybackContext.library(),
      );
      return true;
    }

    final track = Track.external(
      id: _nextExternalTrackId--,
      contentUri: request.contentUri,
      title: request.title,
      artist: request.artist,
      album: request.album,
      durationMs: request.durationMs,
      mimeType: request.mimeType,
      sizeBytes: request.sizeBytes,
    );

    final nextQueue = PlaybackQueue.fromSource(
      sourceTracks: [track],
      startTrackId: track.id,
      context: const PlaybackContext.external(),
      shuffle: _snapshot.isShuffled,
      repeatMode: _snapshot.repeatMode,
    );

    _emitPosition(Duration.zero);
    _emitSnapshot(
      _snapshot.copyWith(
        queue: nextQueue,
        speed: AppConstants.defaultPlaybackSpeed,
        duration: track.duration,
        clearError: true,
        resumePositionEnabled: false,
      ),
    );
    _sessionPublisher.publishQueue(_snapshot.queue);
    await _prepareCurrentTrack(initialPosition: Duration.zero, autoPlay: true);
    return true;
  }

  @override
  Future<void> play() async {
    if (!_snapshot.hasTrack) return;
    _playbackEpoch++;
    _isStopped = false;
    final engineState = _engine.state;
    if (!_isRestoredLoaded ||
        engineState.processingState == AudioEngineProcessingState.idle) {
      await _prepareCurrentTrack(
        initialPosition: _lastPosition,
        autoPlay: true,
      );
      return;
    }
    if (engineState.processingState == AudioEngineProcessingState.completed) {
      await _engine.seek(Duration.zero);
    }
    _startPlaybackNonBlocking();
  }

  @override
  Future<void> pause() async {
    try {
      await _engine.pause();
    } catch (e) {
      AppLogger.error('MusicAudioHandler', 'Pause error', e);
    }
    await persistNow();
  }

  Future<void> togglePlayPause() async {
    if (_engine.state.playing || _snapshot.isPlaying) {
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
    _playbackEpoch++;
    _isStopping = true;
    try {
      // Silence audio immediately before persisting so playback stops at once
      // when the user dismisses the notification or clears NYRO from recents.
      try {
        await _engine.stop();
        await _engine.setSpeed(AppConstants.defaultPlaybackSpeed);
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
        await _engine.seek(safePos);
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
  Future<void> skipToQueueItem(int index) {
    final resolved = _sessionPublisher.resolveWindowItemIndex(index);
    if (resolved == null) return Future<void>.value();
    return skipToQueueIndex(resolved);
  }

  Future<void> skipToQueueIndex(int index) async {
    if (index < 0 || index >= _snapshot.queue.length) return;
    await _jumpToIndex(index, autoPlay: true);
  }

  @override
  Future<void> setSpeed(double speed) => setPlaybackSpeed(speed);

  Future<void> setPlaybackSpeed(double speed) async {
    final normalized = AppConstants.normalizePlaybackSpeed(speed);
    try {
      await _engine.setSpeed(normalized);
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

  Future<void> setRepeat(PlaybackRepeatMode mode) async {
    _emitSnapshot(
      _snapshot.copyWith(queue: _snapshot.queue.withRepeatMode(mode)),
    );
    _publishAudioServiceState();
    await persistNow();
  }

  Future<void> cycleRepeatMode() => setRepeat(_snapshot.repeatMode.next);

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) {
    return setShuffle(shuffleMode != AudioServiceShuffleMode.none);
  }

  Future<void> setShuffle(bool enabled) async {
    final updatedQueue = _snapshot.queue.withShuffle(enabled);
    _emitSnapshot(_snapshot.copyWith(queue: updatedQueue));
    _sessionPublisher.publishQueue(_snapshot.queue);
    _publishAudioServiceState();
    await persistNow();
  }

  Future<void> toggleShuffle() => setShuffle(!_snapshot.isShuffled);

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    switch (name) {
      case customActionToggleFavorite:
        final track = _snapshot.currentTrack;
        if (track == null || track.isExternal) return false;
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

  Future<void> addToQueue(Track track) => addTracksToQueue([track]);

  Future<void> addTracksToQueue(List<Track> tracks) async {
    final wasEmpty = _snapshot.queue.isEmpty;
    final updated = _snapshot.queue.appendTracks(tracks);
    if (identical(updated, _snapshot.queue)) return;

    var initialPos = Duration.zero;
    var resumeEnabled = _snapshot.resumePositionEnabled;
    if (wasEmpty) {
      final callEpoch = ++_playbackEpoch;
      await _resumeStore.ensureLoaded();
      if (_playbackEpoch != callEpoch) return;
      final resume = _resumeStore.infoFor(updated.currentTrack);
      initialPos = resume.position;
      resumeEnabled = resume.enabled;
      _emitPosition(initialPos);
    }

    _emitSnapshot(
      _snapshot.copyWith(
        queue: updated,
        speed: wasEmpty ? AppConstants.defaultPlaybackSpeed : null,
        resumePositionEnabled: resumeEnabled,
      ),
    );
    _sessionPublisher.publishQueue(_snapshot.queue);
    if (wasEmpty) {
      await _prepareCurrentTrack(initialPosition: initialPos, autoPlay: true);
      await persistNow();
    } else {
      _publishAudioServiceState();
    }
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    final updated = _snapshot.queue.moveItem(oldIndex, newIndex);
    _emitSnapshot(_snapshot.copyWith(queue: updated));
    _sessionPublisher.publishQueue(_snapshot.queue);
    _publishAudioServiceState();
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _snapshot.queue.length) return;
    final removedCurrent = index == _snapshot.queue.currentIndex;
    final wasPlaying = _snapshot.isPlaying;
    final updated = _snapshot.queue.removeItemAt(index);
    await _applyQueueTransition(
      updated,
      trackChanged: removedCurrent,
      autoPlay: wasPlaying,
      clearError: true,
      persistAfterPrepare: true,
    );
  }

  Future<void> updateTrackMetadata(Track track) async {
    if (_snapshot.queue.isEmpty) return;
    final updated = _snapshot.queue.updateTrackMetadata(track);
    if (identical(updated, _snapshot.queue)) return;
    _emitSnapshot(_snapshot.copyWith(queue: updated));
    _sessionPublisher.publishQueue(_snapshot.queue);
    _publishCurrentMediaItem();
    _publishAudioServiceState();
  }

  Future<void> updateActivePlaylistName(
    String playlistId,
    String newName,
  ) async {
    if (!isActiveSource(PlaybackContextType.playlist, playlistId)) return;
    final updatedQueue = _snapshot.queue.withContext(
      PlaybackContext.playlist(playlistId: playlistId, name: newName),
    );
    _emitSnapshot(_snapshot.copyWith(queue: updatedQueue));
  }

  Future<void> handlePlaylistDeleted(String playlistId) async {
    if (!isActiveSource(PlaybackContextType.playlist, playlistId)) return;
    final updatedQueue = _snapshot.queue.withContext(
      const PlaybackContext.library(),
    );
    _emitSnapshot(_snapshot.copyWith(queue: updatedQueue));
    await persistNow();
  }

  Future<void> removeTrackById(int trackId) async {
    if (_resumeStore.remove(trackId)) {
      _resumeStore.persistInBackground();
    }
    if (_snapshot.queue.isEmpty) return;
    final removedCurrent = _snapshot.currentTrack?.id == trackId;
    final wasPlaying = _snapshot.isPlaying;
    final updated = _snapshot.queue.removeTrackById(trackId);
    if (identical(updated, _snapshot.queue)) return;
    await _applyQueueTransition(
      updated,
      trackChanged: removedCurrent,
      autoPlay: wasPlaying,
      clearError: true,
      persistAfterPrepare: true,
    );
  }

  Future<void> reconcileActiveSource({
    required PlaybackContextType sourceType,
    String? sourceId,
    required List<Track> updatedTracks,
  }) async {
    if (!isActiveSource(sourceType, sourceId)) return;

    final previousCurrentId = _snapshot.currentTrack?.id;
    final reconciled = _snapshot.queue.reconcileWithSourceOrder(updatedTracks);
    final trackChanged = reconciled.currentTrack?.id != previousCurrentId;
    await _applyQueueTransition(
      reconciled,
      trackChanged: trackChanged,
      autoPlay: _snapshot.isPlaying,
      clearError: false,
      persistAfterPrepare: false,
    );
  }

  Future<void> _applyQueueTransition(
    PlaybackQueue updated, {
    required bool trackChanged,
    required bool autoPlay,
    required bool clearError,
    required bool persistAfterPrepare,
  }) async {
    if (trackChanged || updated.isEmpty) {
      _saveCurrentResumePositionIfEnabled();
    }
    final resume = trackChanged || updated.isEmpty
        ? _resumeStore.infoFor(updated.currentTrack)
        : (enabled: _snapshot.resumePositionEnabled, position: _lastPosition);
    if (trackChanged) {
      _emitPosition(resume.position);
    }
    _emitSnapshot(
      _snapshot.copyWith(
        queue: updated,
        speed: trackChanged ? AppConstants.defaultPlaybackSpeed : null,
        clearError: clearError,
        resumePositionEnabled: resume.enabled,
      ),
    );
    _sessionPublisher.publishQueue(_snapshot.queue);

    if (updated.isEmpty) {
      await stop();
      return;
    }

    if (trackChanged) {
      _playbackEpoch++;
      await _prepareCurrentTrack(
        initialPosition: resume.position,
        autoPlay: autoPlay,
      );
      if (persistAfterPrepare) {
        await persistNow();
      }
    } else {
      _publishAudioServiceState();
    }
  }

  Future<void> retryCurrentTrack() async {
    if (!_snapshot.hasTrack) return;
    _playbackEpoch++;
    _emitSnapshot(_snapshot.copyWith(clearError: true));
    await _prepareCurrentTrack(initialPosition: _lastPosition, autoPlay: true);
  }

  void dismissError() {
    if (_snapshot.error != null) {
      _emitSnapshot(_snapshot.copyWith(clearError: true));
    }
  }

  Future<bool> toggleResumePosition() async {
    final track = _snapshot.currentTrack;
    if (track == null || track.isExternal) return false;
    final trackId = track.id;
    await _resumeStore.ensureLoaded();
    if (_snapshot.currentTrack?.id != trackId) return false;

    final enabled = _resumeStore.toggle(trackId, _lastPosition);
    _emitSnapshot(_snapshot.copyWith(resumePositionEnabled: enabled));
    await _resumeStore.persist();
    if (enabled) {
      await persistNow();
    }
    return enabled;
  }

  void _saveCurrentResumePositionIfEnabled({int? overridePositionMs}) {
    final track = _snapshot.currentTrack;
    if (track == null || track.isExternal) return;
    final posMs = overridePositionMs ?? _lastPosition.inMilliseconds;
    if (_resumeStore.recordIfEnabled(track.id, posMs)) {
      _resumeStore.persistInBackground();
    }
  }

  Future<void> persistNow() async {
    final currentTrack = _snapshot.currentTrack;
    if (currentTrack?.isExternal == true ||
        _snapshot.queue.context.type == PlaybackContextType.external) {
      return;
    }
    final currentId = currentTrack?.id;
    if (_resumeStore.recordIfEnabled(currentId, _lastPosition.inMilliseconds)) {
      await _resumeStore.persist();
    }
    try {
      await _playbackRepository.saveState(
        currentTrackId: currentId,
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
      // Reset completed track's saved resume position to 0 while keeping bookmark active.
      _saveCurrentResumePositionIfEnabled(overridePositionMs: 0);

      final nextIdx = _snapshot.queue.nextIndex(isAutoAdvance: true);
      if (nextIdx == null) {
        await _engine.pause();
        await _engine.seek(Duration.zero);
        await _engine.setSpeed(AppConstants.defaultPlaybackSpeed);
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
        await _engine.seek(Duration.zero);
        _startPlaybackNonBlocking();
        return;
      }

      await _jumpToIndex(nextIdx, autoPlay: true, saveOutgoingPosition: false);
    } finally {
      _isHandlingCompletion = false;
    }
  }

  Future<void> _jumpToIndex(
    int index, {
    required bool autoPlay,
    bool saveOutgoingPosition = true,
  }) async {
    final callEpoch = ++_playbackEpoch;
    if (saveOutgoingPosition) {
      _saveCurrentResumePositionIfEnabled();
    }
    await _resumeStore.ensureLoaded();
    if (_playbackEpoch != callEpoch) return;

    final updatedQueue = _snapshot.queue.withCurrentIndex(index);
    final resume = _resumeStore.infoFor(updatedQueue.currentTrack);
    _emitPosition(resume.position);
    _emitSnapshot(
      _snapshot.copyWith(
        queue: updatedQueue,
        speed: AppConstants.defaultPlaybackSpeed,
        duration: updatedQueue.currentTrack?.duration,
        clearError: true,
        resumePositionEnabled: resume.enabled,
      ),
    );
    if (_sessionPublisher.needsWindowRefresh(updatedQueue)) {
      _sessionPublisher.publishQueue(updatedQueue);
    }
    await _prepareCurrentTrack(
      initialPosition: resume.position,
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
    final loadEpoch = _playbackEpoch;
    _isStopped = false;

    _publishCurrentMediaItem();
    _emitSnapshot(_snapshot.copyWith(isBuffering: true, clearError: true));
    _publishAudioServiceState();

    try {
      final uri = Uri.parse(track.contentUri);
      final result = await _engine.loadUri(
        uri,
        initialPosition: initialPosition,
        tag: MediaSessionMapper.toMediaItem(
          track,
          cachedArtUri: _sessionPublisher.cachedArtUriFor(track.id),
        ),
      );
      if (_playbackEpoch != loadEpoch) return;
      final Duration? loadedDuration;
      switch (result) {
        case AudioLoadInterrupted():
          return;
        case AudioLoadSucceeded(:final duration):
          loadedDuration = duration;
      }
      await _engine.setSpeed(_snapshot.speed);
      if (_playbackEpoch != loadEpoch) return;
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
        await _engine.pause();
      }
      _publishAudioServiceState();
    } catch (e, st) {
      if (_playbackEpoch != loadEpoch) return;
      _isRestoredLoaded = false;
      AppLogger.error('MusicAudioHandler', 'Track prepare failed', e, st);
      _setPlaybackError(MediaSessionMapper.friendlyErrorMessage(e));
    }
  }

  /// Starts playback without awaiting `_engine.play()`, which in `just_audio`
  /// only completes after playback pauses or finishes.
  void _startPlaybackNonBlocking() {
    try {
      unawaited(
        _engine.play().catchError((Object e) {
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

  void _publishCurrentMediaItem({Duration? resolvedDuration}) {
    _sessionPublisher.publishCurrentTrack(
      _snapshot.currentTrack,
      resolvedDuration: resolvedDuration,
      currentTrackId: () => _snapshot.currentTrack?.id,
      currentDuration: () => _snapshot.duration,
    );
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
    final engineState = _engine.state;
    playbackState.add(
      MediaSessionMapper.activeState(
        snapshot: _snapshot,
        playing: engineState.playing,
        engineProcessingState: engineState.processingState,
        position: _lastPosition,
        bufferedPosition: engineState.bufferedPosition,
        isFavorite:
            currentTrackId != null &&
            _favoriteTrackIds.contains(currentTrackId),
        queueIndex: _sessionPublisher.windowRelativeIndex(
          _snapshot.queue.currentIndex,
        ),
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
      _engineStateSub.cancel(),
      _positionSub.cancel(),
      _durationSub.cancel(),
      _errorSub.cancel(),
    ]);
    await _engine.dispose();
    await _snapshotController.close();
    await _positionController.close();
  }
}
