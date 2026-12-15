import '../../../core/constants/app_constants.dart';
import '../../library/domain/track.dart';
import 'playback_context.dart';
import 'playback_queue.dart';

class PlaybackError {
  const PlaybackError({required this.message});

  final String message;
}

class NyroPlaybackSnapshot {
  const NyroPlaybackSnapshot({
    required this.queue,
    this.isPlaying = false,
    this.isBuffering = false,
    this.speed = AppConstants.defaultPlaybackSpeed,
    this.duration,
    this.error,
    this.resumePositionEnabled = false,
  });

  final PlaybackQueue queue;
  final bool isPlaying;
  final bool isBuffering;
  final double speed;
  final Duration? duration;
  final PlaybackError? error;
  final bool resumePositionEnabled;

  Track? get currentTrack => queue.currentTrack;
  bool get hasTrack => queue.currentTrack != null;
  PlaybackRepeatMode get repeatMode => queue.repeatMode;
  bool get isShuffled => queue.isShuffled;

  Duration get effectiveDuration {
    if (duration != null && duration! > Duration.zero) {
      return duration!;
    }
    return currentTrack?.duration ?? Duration.zero;
  }

  NyroPlaybackSnapshot copyWith({
    PlaybackQueue? queue,
    bool? isPlaying,
    bool? isBuffering,
    double? speed,
    Duration? duration,
    bool clearDuration = false,
    PlaybackError? error,
    bool clearError = false,
    bool? resumePositionEnabled,
  }) {
    return NyroPlaybackSnapshot(
      queue: queue ?? this.queue,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      speed: speed ?? this.speed,
      duration: clearDuration ? null : (duration ?? this.duration),
      error: clearError ? null : (error ?? this.error),
      resumePositionEnabled:
          resumePositionEnabled ?? this.resumePositionEnabled,
    );
  }
}
