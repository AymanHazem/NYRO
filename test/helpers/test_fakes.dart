import 'dart:async';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:nyro/core/constants/app_constants.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/errors/app_failure.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/features/player/domain/audio_engine.dart';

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
  String? changeToken;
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
  final StreamController<ExternalAudioRequest> _externalAudioIntents =
      StreamController<ExternalAudioRequest>.broadcast();
  ExternalAudioRequest? initialExternalAudio;

  void emitChange() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void emitExternalAudio(ExternalAudioRequest request) {
    if (!_externalAudioIntents.isClosed) {
      _externalAudioIntents.add(request);
    }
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
  Future<String?> getMediaStoreChangeToken() async => changeToken;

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
  bool isAlbumArtCached({required String contentUri, int size = 256}) => false;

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
  Future<RingtoneResult> setAsRingtone({required String contentUri}) async {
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
  Future<ExternalAudioRequest?> consumeInitialExternalAudio() async {
    final pending = initialExternalAudio;
    initialExternalAudio = null;
    return pending;
  }

  @override
  Stream<ExternalAudioRequest> watchExternalAudioIntents() =>
      _externalAudioIntents.stream;

  @override
  Stream<void> watchMediaStoreChanges() => _changes.stream;

  void dispose() {
    _changes.close();
    _externalAudioIntents.close();
  }
}

/// In-memory [AudioEngine] test adapter that lets unit and widget tests drive
/// the real `MusicAudioHandler` without `just_audio` or `noSuchMethod`.
class FakeAudioEngine implements AudioEngine {
  FakeAudioEngine({this.defaultLoadedDuration});

  final StreamController<AudioEngineState> _stateController =
      StreamController<AudioEngineState>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration?> _durationController =
      StreamController<Duration?>.broadcast();
  final StreamController<Object> _errorController =
      StreamController<Object>.broadcast();

  Duration? defaultLoadedDuration;
  Duration? nextLoadedDuration;
  bool nextLoadInterrupted = false;
  Object? nextLoadError;

  AudioEngineState _state = AudioEngineState.idle;
  double _speed = AppConstants.defaultPlaybackSpeed;
  Duration _position = Duration.zero;
  int stopCallCount = 0;
  final List<Uri> loadedUris = [];

  double get speed => _speed;
  Duration get position => _position;

  @override
  AudioEngineState get state => _state;

  @override
  Stream<AudioEngineState> get stateStream => _stateController.stream;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration?> get durationStream => _durationController.stream;

  @override
  Stream<Object> get errorStream => _errorController.stream;

  @override
  Future<AudioLoadResult> loadUri(
    Uri uri, {
    Duration? initialPosition,
    Object? tag,
  }) async {
    loadedUris.add(uri);
    final error = nextLoadError;
    if (error != null) {
      nextLoadError = null;
      throw error;
    }
    if (nextLoadInterrupted) {
      nextLoadInterrupted = false;
      return const AudioLoadInterrupted();
    }
    _position = initialPosition ?? Duration.zero;
    _setState(
      AudioEngineState(
        playing: _state.playing,
        processingState: AudioEngineProcessingState.ready,
        bufferedPosition: _position,
      ),
    );
    final duration = nextLoadedDuration ?? defaultLoadedDuration;
    nextLoadedDuration = null;
    return AudioLoadSucceeded(duration);
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
  }

  @override
  Future<void> play() async {
    _setState(
      AudioEngineState(
        playing: true,
        processingState: AudioEngineProcessingState.ready,
        bufferedPosition: _position,
      ),
    );
  }

  @override
  Future<void> pause() async {
    _setState(
      AudioEngineState(
        playing: false,
        processingState: _state.processingState,
        bufferedPosition: _position,
      ),
    );
  }

  @override
  Future<void> stop() async {
    stopCallCount++;
    _setState(
      AudioEngineState(
        playing: false,
        processingState: AudioEngineProcessingState.idle,
        bufferedPosition: _position,
      ),
    );
  }

  @override
  Future<void> seek(Duration position) async {
    emitPosition(position);
  }

  void emitPosition(Duration position) {
    _position = position;
    if (!_positionController.isClosed) {
      _positionController.add(position);
    }
  }

  void emitDuration(Duration? duration) {
    if (!_durationController.isClosed) {
      _durationController.add(duration);
    }
  }

  void emitError(Object error) {
    if (!_errorController.isClosed) {
      _errorController.add(error);
    }
  }

  void emitCompleted() {
    _setState(
      AudioEngineState(
        playing: false,
        processingState: AudioEngineProcessingState.completed,
        bufferedPosition: _position,
      ),
    );
  }

  void emitTrailingIdleEvent() {
    if (!_stateController.isClosed) {
      _stateController.add(_state);
    }
  }

  void _setState(AudioEngineState next) {
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  @override
  Future<void> dispose() async {
    await _stateController.close();
    await _positionController.close();
    await _durationController.close();
    await _errorController.close();
  }
}
