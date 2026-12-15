enum AudioEngineProcessingState { idle, loading, buffering, ready, completed }

class AudioEngineState {
  const AudioEngineState({
    required this.playing,
    required this.processingState,
    this.bufferedPosition = Duration.zero,
  });

  static const AudioEngineState idle = AudioEngineState(
    playing: false,
    processingState: AudioEngineProcessingState.idle,
  );

  final bool playing;
  final AudioEngineProcessingState processingState;
  final Duration bufferedPosition;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AudioEngineState &&
            other.playing == playing &&
            other.processingState == processingState &&
            other.bufferedPosition == bufferedPosition);
  }

  @override
  int get hashCode => Object.hash(playing, processingState, bufferedPosition);
}

sealed class AudioLoadResult {
  const AudioLoadResult();
}

final class AudioLoadSucceeded extends AudioLoadResult {
  const AudioLoadSucceeded(this.duration);

  final Duration? duration;
}

final class AudioLoadInterrupted extends AudioLoadResult {
  const AudioLoadInterrupted();
}

/// Narrow audio playback seam implemented by `JustAudioEngine` in production
/// and `FakeAudioEngine` in tests.
abstract interface class AudioEngine {
  AudioEngineState get state;
  Stream<AudioEngineState> get stateStream;
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Stream<Object> get errorStream;

  Future<AudioLoadResult> loadUri(
    Uri uri, {
    Duration? initialPosition,
    Object? tag,
  });

  Future<void> setSpeed(double speed);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> dispose();
}
