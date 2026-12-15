import 'dart:async';

import '../../../core/logging/app_logger.dart';
import '../../library/data/library_repository.dart';
import '../../library/domain/track.dart';

/// Manages per-track bookmarked resume positions with lazy hydration and
/// durable persistence via [LibraryRepository].
class ResumePositionStore {
  ResumePositionStore(this._libraryRepository);

  final LibraryRepository _libraryRepository;
  final Map<int, int> _positions = {};
  Future<void>? _loadFuture;

  Future<void> ensureLoaded() {
    return _loadFuture ??= () async {
      try {
        final loaded = await _libraryRepository.getResumePositions();
        for (final entry in loaded.entries) {
          _positions.putIfAbsent(entry.key, () => entry.value);
        }
      } catch (e) {
        _loadFuture = null;
        AppLogger.error(
          'ResumePositionStore',
          'Failed to load resume positions',
          e,
        );
      }
    }();
  }

  ({bool enabled, Duration position}) infoFor(Track? track) {
    if (track == null) return (enabled: false, position: Duration.zero);
    final savedMs = _positions[track.id];
    if (savedMs == null) return (enabled: false, position: Duration.zero);
    return (
      enabled: true,
      position: _clampPosition(savedMs, trackDurationMs: track.durationMs),
    );
  }

  bool isEnabled(int trackId) => _positions.containsKey(trackId);

  bool toggle(int trackId, Duration currentPosition) {
    final enabled = !_positions.containsKey(trackId);
    if (enabled) {
      _positions[trackId] = _nonNegativeMs(currentPosition.inMilliseconds);
    } else {
      _positions.remove(trackId);
    }
    return enabled;
  }

  /// Updates the saved position for [trackId] only if it is currently bookmarked.
  /// Returns true when the map was updated.
  bool recordIfEnabled(int? trackId, int positionMs) {
    if (trackId == null || !_positions.containsKey(trackId)) return false;
    _positions[trackId] = _nonNegativeMs(positionMs);
    return true;
  }

  bool remove(int trackId) => _positions.remove(trackId) != null;

  Future<void> persist() async {
    try {
      await _libraryRepository.setResumePositions(_positions);
    } catch (e) {
      AppLogger.error(
        'ResumePositionStore',
        'Failed to persist resume positions',
        e,
      );
    }
  }

  void persistInBackground() => unawaited(persist());

  static int _nonNegativeMs(int ms) => ms < 0 ? 0 : ms;

  static Duration _clampPosition(int savedMs, {required int? trackDurationMs}) {
    if (savedMs <= 0) return Duration.zero;
    if (trackDurationMs != null &&
        trackDurationMs > 0 &&
        savedMs > trackDurationMs) {
      return Duration(milliseconds: trackDurationMs);
    }
    return Duration(milliseconds: savedMs);
  }
}
