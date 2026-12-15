import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../domain/audio_engine.dart';

/// Production [AudioEngine] adapter backed by NYRO's single `just_audio`
/// [AudioPlayer] instance.
class JustAudioEngine implements AudioEngine {
  JustAudioEngine({AudioPlayer? player})
    : _player =
          player ??
          AudioPlayer(
            maxSkipsOnError: 0,
            handleInterruptions: true,
            handleAudioSessionActivation: true,
            androidApplyAudioAttributes: true,
          ) {
    _playerStateSub = _player.playerStateStream.listen((_) => _emitState());
    _playbackEventSub = _player.playbackEventStream.listen((_) => _emitState());
  }

  final AudioPlayer _player;
  final StreamController<AudioEngineState> _stateController =
      StreamController<AudioEngineState>.broadcast();
  late final StreamSubscription<PlayerState> _playerStateSub;
  late final StreamSubscription<PlaybackEvent> _playbackEventSub;
  AudioEngineState? _lastEmittedState;

  @override
  AudioEngineState get state => _currentState();

  @override
  Stream<AudioEngineState> get stateStream => _stateController.stream;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<Object> get errorStream => _player.errorStream;

  @override
  Future<AudioLoadResult> loadUri(
    Uri uri, {
    Duration? initialPosition,
    Object? tag,
  }) async {
    try {
      final duration = await _player.setAudioSource(
        AudioSource.uri(uri, tag: tag),
        initialPosition: initialPosition,
        preload: true,
      );
      return AudioLoadSucceeded(duration);
    } on PlayerInterruptedException {
      return const AudioLoadInterrupted();
    }
  }

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> dispose() async {
    await Future.wait([_playerStateSub.cancel(), _playbackEventSub.cancel()]);
    await _stateController.close();
    await _player.dispose();
  }

  AudioEngineState _currentState() {
    return AudioEngineState(
      playing: _player.playing,
      processingState: _mapProcessingState(_player.processingState),
      bufferedPosition: _player.bufferedPosition,
    );
  }

  void _emitState() {
    if (_stateController.isClosed) return;
    final next = _currentState();
    if (next == _lastEmittedState) return;
    _lastEmittedState = next;
    _stateController.add(next);
  }

  static AudioEngineProcessingState _mapProcessingState(ProcessingState state) {
    return switch (state) {
      ProcessingState.idle => AudioEngineProcessingState.idle,
      ProcessingState.loading => AudioEngineProcessingState.loading,
      ProcessingState.buffering => AudioEngineProcessingState.buffering,
      ProcessingState.ready => AudioEngineProcessingState.ready,
      ProcessingState.completed => AudioEngineProcessingState.completed,
    };
  }
}
