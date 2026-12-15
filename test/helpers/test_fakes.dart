import 'dart:async';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:nyro/core/constants/app_constants.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/errors/app_failure.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/features/library/domain/track.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/player/domain/playback_controller_contract.dart';
import 'package:nyro/features/player/domain/playback_queue.dart';

AppDatabase createTestDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

class FakeMediaStoreClient implements MediaStoreClient {
  FakeMediaStoreClient({
    this.permissionStatus = AudioPermissionStatus.granted,
    Map<String, List<MediaStoreTrackDto>>? tracksByVolume,
  }) : tracksByVolume = tracksByVolume ?? {'external_primary': []};

  AudioPermissionStatus permissionStatus;
  AudioPermissionStatus? nextRequestResult;
  Map<String, List<MediaStoreTrackDto>> tracksByVolume;
  int? failOnPageCall;
  Object? pageError;
  int pageCallCount = 0;
  bool openedSettings = false;
  bool nextOpenExternalUrlResult = true;
  bool nextShareResult = true;
  RingtoneResult nextRingtoneResult = RingtoneResult.success;
  DeviceDeleteResult nextDeviceDeleteResult = DeviceDeleteResult.deleted;
  final List<String> openedUrls = [];
  final List<String> sharedUris = [];
  final List<String> ringtoneUris = [];
  final List<String> deletedDeviceUris = [];

  final StreamController<void> _changes = StreamController<void>.broadcast();

  void emitChange() {
    if (!_changes.isClosed) _changes.add(null);
  }

  @override
  Future<AudioPermissionStatus> getAudioPermissionStatus() async =>
      permissionStatus;

  @override
  Future<AudioPermissionStatus> requestAudioPermission() async {
    if (nextRequestResult != null) {
      permissionStatus = nextRequestResult!;
    }
    return permissionStatus;
  }

  @override
  Future<bool> requestNotificationPermission({
    bool onlyIfNotAskedBefore = true,
  }) async => true;

  @override
  Future<bool> openAppSettings() async {
    openedSettings = true;
    return true;
  }

  @override
  Future<bool> openExternalUrl(String url) async {
    openedUrls.add(url);
    return nextOpenExternalUrlResult;
  }

  @override
  Future<List<String>> getExternalAudioVolumes() async {
    if (!permissionStatus.isGranted) {
      throw const PermissionFailure('Permission denied');
    }
    return tracksByVolume.keys.toList()..sort();
  }

  @override
  Future<MediaStorePageResult> getAudioTracksPage({
    required String volumeName,
    required int afterId,
    int limit = AppConstants.mediaStorePageSize,
  }) async {
    pageCallCount++;
    if (failOnPageCall != null && pageCallCount == failOnPageCall) {
      throw pageError ?? const MediaStoreFailure('Simulated mid-scan error');
    }
    final all = List<MediaStoreTrackDto>.of(
      tracksByVolume[volumeName] ?? const [],
    )..sort((a, b) => a.mediaStoreId.compareTo(b.mediaStoreId));
    final matching = all.where((e) => e.mediaStoreId > afterId).toList();
    final hasMore = matching.length > limit;
    final page = hasMore ? matching.sublist(0, limit) : matching;
    final nextAfterId = page.isEmpty ? afterId : page.last.mediaStoreId;

    return MediaStorePageResult(
      items: page,
      nextAfterId: nextAfterId,
      hasMore: hasMore,
    );
  }

  @override
  Uint8List? peekCachedAlbumArt({
    required String contentUri,
    int? albumId,
    int size = 256,
  }) => null;

  @override
  Future<Uint8List?> loadAlbumArt({
    required String contentUri,
    int? albumId,
    int size = 256,
  }) async => null;

  @override
  Future<String?> resolveMediaArtworkFile({
    required String contentUri,
    int? albumId,
    int size = 512,
  }) async => null;

  @override
  Future<bool> shareAudioTrack({
    required String contentUri,
    String? title,
    String? mimeType,
  }) async {
    sharedUris.add(contentUri);
    return nextShareResult;
  }

  @override
  Future<RingtoneResult> setAsRingtone({
    required String contentUri,
    String? title,
    String? mimeType,
  }) async {
    ringtoneUris.add(contentUri);
    return nextRingtoneResult;
  }

  @override
  Future<DeviceDeleteResult> deleteTrackFromDevice({
    required String contentUri,
  }) async {
    deletedDeviceUris.add(contentUri);
    return nextDeviceDeleteResult;
  }

  @override
  Stream<void> watchMediaStoreChanges() => _changes.stream;

  void dispose() {
    _changes.close();
  }
}

class FakePlaybackController implements PlaybackControllerContract {
  FakePlaybackController({NyroPlaybackSnapshot? initialSnapshot})
    : _snapshot =
          initialSnapshot ?? NyroPlaybackSnapshot(queue: PlaybackQueue.empty());

  final StreamController<NyroPlaybackSnapshot> _snapshotController =
      StreamController<NyroPlaybackSnapshot>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();

  NyroPlaybackSnapshot _snapshot;
  Duration _position = Duration.zero;

  @override
  NyroPlaybackSnapshot get currentSnapshot => _snapshot;

  @override
  Stream<NyroPlaybackSnapshot> get snapshotStream => _snapshotController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Duration get currentPosition => _position;

  void emitSnapshot(NyroPlaybackSnapshot snapshot) {
    _snapshot = snapshot;
    if (!_snapshotController.isClosed) _snapshotController.add(snapshot);
  }

  void emitPosition(Duration position) {
    _position = position;
    if (!_positionController.isClosed) _positionController.add(position);
  }

  @override
  Future<void> playFromSource({
    required List<Track> sourceTracks,
    required int startTrackId,
    required PlaybackContext context,
    bool? shuffleOverride,
  }) async {
    final queue = PlaybackQueue.fromSource(
      sourceTracks: sourceTracks,
      startTrackId: startTrackId,
      context: context,
      shuffle: shuffleOverride ?? _snapshot.isShuffled,
      repeatMode: _snapshot.repeatMode,
    );
    emitPosition(Duration.zero);
    emitSnapshot(
      _snapshot.copyWith(
        queue: queue,
        isPlaying: queue.isNotEmpty,
        speed: AppConstants.defaultPlaybackSpeed,
        duration: queue.currentTrack?.duration,
        clearError: true,
      ),
    );
  }

  @override
  Future<void> play() async {
    if (_snapshot.hasTrack) {
      emitSnapshot(_snapshot.copyWith(isPlaying: true));
    }
  }

  @override
  Future<void> pause() async {
    emitSnapshot(_snapshot.copyWith(isPlaying: false));
  }

  @override
  Future<void> togglePlayPause() async {
    if (_snapshot.isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> stop() async {
    emitSnapshot(
      _snapshot.copyWith(
        isPlaying: false,
        speed: AppConstants.defaultPlaybackSpeed,
      ),
    );
  }

  @override
  Future<void> seek(Duration position) async {
    emitPosition(position);
  }

  void _jumpToIndex(int index) {
    final updatedQueue = _snapshot.queue.withCurrentIndex(index);
    emitPosition(Duration.zero);
    emitSnapshot(
      _snapshot.copyWith(
        queue: updatedQueue,
        speed: AppConstants.defaultPlaybackSpeed,
        duration: updatedQueue.currentTrack?.duration,
      ),
    );
  }

  @override
  Future<void> skipToNext() async {
    final nextIdx = _snapshot.queue.nextIndex();
    if (nextIdx != null) _jumpToIndex(nextIdx);
  }

  @override
  Future<void> skipToPrevious() async {
    final prevIdx = _snapshot.queue.previousIndex();
    if (prevIdx != null) _jumpToIndex(prevIdx);
  }

  @override
  Future<void> skipToQueueIndex(int index) async {
    _jumpToIndex(index);
  }

  @override
  Future<void> setPlaybackSpeed(double speed) async {
    emitSnapshot(
      _snapshot.copyWith(speed: AppConstants.normalizePlaybackSpeed(speed)),
    );
  }

  @override
  Future<void> setRepeat(PlaybackRepeatMode mode) async {
    emitSnapshot(
      _snapshot.copyWith(queue: _snapshot.queue.withRepeatMode(mode)),
    );
  }

  @override
  Future<void> cycleRepeatMode() => setRepeat(_snapshot.repeatMode.next);

  @override
  Future<void> setShuffle(bool enabled) async {
    emitSnapshot(
      _snapshot.copyWith(queue: _snapshot.queue.withShuffle(enabled)),
    );
  }

  @override
  Future<void> toggleShuffle() => setShuffle(!_snapshot.isShuffled);

  @override
  Future<void> addToQueue(Track track) => addTracksToQueue([track]);

  @override
  Future<void> addTracksToQueue(List<Track> tracks) async {
    emitSnapshot(
      _snapshot.copyWith(queue: _snapshot.queue.appendTracks(tracks)),
    );
  }

  @override
  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    emitSnapshot(
      _snapshot.copyWith(queue: _snapshot.queue.moveItem(oldIndex, newIndex)),
    );
  }

  @override
  Future<void> removeFromQueue(int index) async {
    emitSnapshot(
      _snapshot.copyWith(queue: _snapshot.queue.removeItemAt(index)),
    );
  }

  @override
  Future<void> updateTrackMetadata(Track track) async {
    emitSnapshot(
      _snapshot.copyWith(queue: _snapshot.queue.updateTrackMetadata(track)),
    );
  }

  @override
  Future<void> removeTrackById(int trackId) async {
    final updated = _snapshot.queue.removeTrackById(trackId);
    emitSnapshot(
      _snapshot.copyWith(
        queue: updated,
        isPlaying: updated.isEmpty ? false : _snapshot.isPlaying,
      ),
    );
  }

  @override
  Future<void> reconcileActiveSource({
    required PlaybackContextType sourceType,
    String? sourceId,
    required List<Track> updatedTracks,
  }) async {
    if (_snapshot.queue.isEmpty) return;
    if (_snapshot.queue.context.matchesSource(sourceType, sourceId)) {
      emitSnapshot(
        _snapshot.copyWith(
          queue: _snapshot.queue.reconcileWithSourceOrder(updatedTracks),
        ),
      );
    }
  }

  @override
  Future<void> retryCurrentTrack() async {
    emitSnapshot(_snapshot.copyWith(clearError: true, isPlaying: true));
  }

  @override
  void dismissError() {
    emitSnapshot(_snapshot.copyWith(clearError: true));
  }

  @override
  Future<void> persistNow() async {}

  @override
  Future<void> restoreSavedState() async {}

  void dispose() {
    _snapshotController.close();
    _positionController.close();
  }
}
