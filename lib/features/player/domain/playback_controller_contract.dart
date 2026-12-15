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
  });

  final PlaybackQueue queue;
  final bool isPlaying;
  final bool isBuffering;
  final double speed;
  final Duration? duration;
  final PlaybackError? error;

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
  }) {
    return NyroPlaybackSnapshot(
      queue: queue ?? this.queue,
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      speed: speed ?? this.speed,
      duration: clearDuration ? null : (duration ?? this.duration),
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Shared playback command and state contract implemented by [MusicAudioHandler]
/// and test doubles.
abstract class PlaybackControllerContract {
  NyroPlaybackSnapshot get currentSnapshot;
  Stream<NyroPlaybackSnapshot> get snapshotStream;
  Stream<Duration> get positionStream;
  Duration get currentPosition;

  Future<void> playFromSource({
    required List<Track> sourceTracks,
    required int startTrackId,
    required PlaybackContext context,
    bool? shuffleOverride,
  });

  Future<void> play();
  Future<void> pause();
  Future<void> togglePlayPause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> skipToNext();
  Future<void> skipToPrevious();
  Future<void> skipToQueueIndex(int index);
  Future<void> setPlaybackSpeed(double speed);
  Future<void> setRepeat(PlaybackRepeatMode mode);
  Future<void> cycleRepeatMode();
  Future<void> setShuffle(bool enabled);
  Future<void> toggleShuffle();
  Future<void> addToQueue(Track track);
  Future<void> addTracksToQueue(List<Track> tracks);
  Future<void> reorderQueue(int oldIndex, int newIndex);
  Future<void> removeFromQueue(int index);
  Future<void> updateTrackMetadata(Track track);
  Future<void> removeTrackById(int trackId);
  Future<void> reconcileActiveSource({
    required PlaybackContextType sourceType,
    String? sourceId,
    required List<Track> updatedTracks,
  });
  Future<void> retryCurrentTrack();
  void dismissError();
  Future<void> persistNow();
  Future<void> restoreSavedState();
}
