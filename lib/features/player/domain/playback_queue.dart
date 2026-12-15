import 'dart:math';

import '../../../core/utils/formatters.dart';
import '../../library/domain/track.dart';
import 'playback_context.dart';

/// Immutable in-memory playback queue snapshot.
///
/// Shuffle and session-only queue edits modify only this snapshot and never
/// rewrite persisted library or playlist order.
class PlaybackQueue {
  const PlaybackQueue({
    required this.tracks,
    required this.originalTracks,
    required this.currentIndex,
    required this.context,
    required this.isShuffled,
    required this.repeatMode,
  });

  factory PlaybackQueue.empty({
    bool isShuffled = false,
    PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off,
  }) {
    return PlaybackQueue(
      tracks: const [],
      originalTracks: const [],
      currentIndex: -1,
      context: const PlaybackContext.library(),
      isShuffled: isShuffled,
      repeatMode: repeatMode,
    );
  }

  factory PlaybackQueue.fromSource({
    required List<Track> sourceTracks,
    required int startTrackId,
    required PlaybackContext context,
    bool shuffle = false,
    PlaybackRepeatMode repeatMode = PlaybackRepeatMode.off,
    Random? random,
  }) {
    final playable = sourceTracks.where((t) => t.isAvailable).toList();
    if (playable.isEmpty) {
      return PlaybackQueue.empty(isShuffled: shuffle, repeatMode: repeatMode);
    }

    var startIdx = playable.indexWhere((t) => t.id == startTrackId);
    if (startIdx < 0) {
      startIdx = 0;
    }

    final original = List<Track>.unmodifiable(playable);
    if (!shuffle || playable.length <= 1) {
      return PlaybackQueue(
        tracks: original,
        originalTracks: original,
        currentIndex: startIdx,
        context: context,
        isShuffled: shuffle,
        repeatMode: repeatMode,
      );
    }

    final current = playable[startIdx];
    final rest = [
      for (var i = 0; i < playable.length; i++)
        if (i != startIdx) playable[i],
    ];
    rest.shuffle(random ?? Random());
    final shuffled = List<Track>.unmodifiable([current, ...rest]);

    return PlaybackQueue(
      tracks: shuffled,
      originalTracks: original,
      currentIndex: 0,
      context: context,
      isShuffled: true,
      repeatMode: repeatMode,
    );
  }

  final List<Track> tracks;
  final List<Track> originalTracks;
  final int currentIndex;
  final PlaybackContext context;
  final bool isShuffled;
  final PlaybackRepeatMode repeatMode;

  bool get isEmpty => tracks.isEmpty;
  bool get isNotEmpty => tracks.isNotEmpty;
  int get length => tracks.length;

  List<int> get trackIds => [for (final t in tracks) t.id];

  Track? get currentTrack {
    if (currentIndex < 0 || currentIndex >= tracks.length) return null;
    return tracks[currentIndex];
  }

  bool get hasNext {
    if (tracks.isEmpty) return false;
    if (repeatMode == PlaybackRepeatMode.all) return true;
    return currentIndex + 1 < tracks.length;
  }

  bool get hasPrevious {
    if (tracks.isEmpty) return false;
    if (repeatMode == PlaybackRepeatMode.all) return true;
    return currentIndex > 0;
  }

  /// Resolves the next queue index for manual next navigation.
  ///
  /// Per spec: Repeat One still moves to adjacent queue item on manual next.
  int? nextIndex({bool isAutoAdvance = false}) {
    if (tracks.isEmpty) return null;
    if (isAutoAdvance && repeatMode == PlaybackRepeatMode.one) {
      return currentIndex;
    }
    if (currentIndex + 1 < tracks.length) {
      return currentIndex + 1;
    }
    if (repeatMode == PlaybackRepeatMode.all) {
      return 0;
    }
    return null;
  }

  /// Resolves the target index for previous navigation.
  ///
  /// Always moves to the previous track in the queue (wrapping to the last
  /// track when [repeatMode] is [PlaybackRepeatMode.all]), and returns `null`
  /// at index 0 when repeat is not [PlaybackRepeatMode.all].
  int? previousIndex() {
    if (tracks.isEmpty) return null;
    if (currentIndex > 0) {
      return currentIndex - 1;
    }
    if (repeatMode == PlaybackRepeatMode.all) {
      return tracks.length - 1;
    }
    return null;
  }

  PlaybackQueue withCurrentIndex(int index) {
    if (tracks.isEmpty) return this;
    final clamped = index.clamp(0, tracks.length - 1);
    return PlaybackQueue(
      tracks: tracks,
      originalTracks: originalTracks,
      currentIndex: clamped,
      context: context,
      isShuffled: isShuffled,
      repeatMode: repeatMode,
    );
  }

  PlaybackQueue withRepeatMode(PlaybackRepeatMode mode) {
    return PlaybackQueue(
      tracks: tracks,
      originalTracks: originalTracks,
      currentIndex: currentIndex,
      context: context,
      isShuffled: isShuffled,
      repeatMode: mode,
    );
  }

  /// Toggles shuffle without ever modifying persisted database order.
  ///
  /// Enabling shuffle keeps the current track at index 0 and shuffles the rest.
  /// Disabling shuffle restores [originalTracks] and selects the current track.
  PlaybackQueue withShuffle(bool enabled, {Random? random}) {
    if (enabled == isShuffled) return this;
    if (tracks.isEmpty) {
      return PlaybackQueue(
        tracks: tracks,
        originalTracks: originalTracks,
        currentIndex: currentIndex,
        context: context,
        isShuffled: enabled,
        repeatMode: repeatMode,
      );
    }

    final current = currentTrack;
    if (enabled) {
      if (current == null || tracks.length <= 1) {
        return PlaybackQueue(
          tracks: tracks,
          originalTracks: originalTracks,
          currentIndex: currentIndex,
          context: context,
          isShuffled: true,
          repeatMode: repeatMode,
        );
      }
      final rest = [
        for (var i = 0; i < tracks.length; i++)
          if (i != currentIndex) tracks[i],
      ];
      rest.shuffle(random ?? Random());
      return PlaybackQueue(
        tracks: List<Track>.unmodifiable([current, ...rest]),
        originalTracks: originalTracks,
        currentIndex: 0,
        context: context,
        isShuffled: true,
        repeatMode: repeatMode,
      );
    } else {
      final restored = originalTracks.isNotEmpty ? originalTracks : tracks;
      var targetIdx = current == null
          ? 0
          : restored.indexWhere((t) => t.id == current.id);
      if (targetIdx < 0) targetIdx = 0;
      return PlaybackQueue(
        tracks: List<Track>.unmodifiable(restored),
        originalTracks: List<Track>.unmodifiable(restored),
        currentIndex: targetIdx,
        context: context,
        isShuffled: false,
        repeatMode: repeatMode,
      );
    }
  }

  /// Reconciles the queue when its active non-shuffled source list is reordered
  /// or edited, keeping the currently playing track stable.
  PlaybackQueue reconcileWithSourceOrder(List<Track> updatedSourceTracks) {
    final playable = updatedSourceTracks.where((t) => t.isAvailable).toList();
    if (playable.isEmpty) {
      return PlaybackQueue.empty(
        isShuffled: isShuffled,
        repeatMode: repeatMode,
      );
    }

    final updatedOriginal = List<Track>.unmodifiable(playable);
    final current = currentTrack;
    if (isShuffled) {
      // Keep shuffled active order for tracks that remain available, refresh metadata.
      final byId = {for (final t in playable) t.id: t};
      final nextTracks = <Track>[
        for (final t in tracks)
          if (byId.containsKey(t.id)) byId[t.id]!,
      ];
      final existingIds = nextTracks.map((t) => t.id).toSet();
      for (final t in playable) {
        if (!existingIds.contains(t.id)) {
          nextTracks.add(t);
        }
      }
      var nextIndex = current == null
          ? 0
          : nextTracks.indexWhere((t) => t.id == current.id);
      if (nextIndex < 0) nextIndex = 0;
      return PlaybackQueue(
        tracks: List<Track>.unmodifiable(nextTracks),
        originalTracks: updatedOriginal,
        currentIndex: nextIndex,
        context: context,
        isShuffled: true,
        repeatMode: repeatMode,
      );
    }

    var nextIndex = current == null
        ? 0
        : playable.indexWhere((t) => t.id == current.id);
    if (nextIndex < 0) {
      nextIndex = currentIndex.clamp(0, playable.length - 1);
    }
    return PlaybackQueue(
      tracks: updatedOriginal,
      originalTracks: updatedOriginal,
      currentIndex: nextIndex,
      context: context,
      isShuffled: false,
      repeatMode: repeatMode,
    );
  }

  /// Session-only queue reorder using Flutter's [ReorderableListView] index rule.
  PlaybackQueue moveItem(int oldIndex, int newIndex) {
    if (tracks.isEmpty) return this;
    final targetIndex = normalizeReorderIndex(
      oldIndex,
      newIndex,
      tracks.length,
    );
    if (targetIndex == oldIndex) return this;

    final updated = List<Track>.of(tracks);
    final moved = updated.removeAt(oldIndex);
    updated.insert(targetIndex, moved);

    var nextCurrent = currentIndex;
    if (currentIndex == oldIndex) {
      nextCurrent = targetIndex;
    } else if (oldIndex < currentIndex && targetIndex >= currentIndex) {
      nextCurrent = currentIndex - 1;
    } else if (oldIndex > currentIndex && targetIndex <= currentIndex) {
      nextCurrent = currentIndex + 1;
    }

    return PlaybackQueue(
      tracks: List<Track>.unmodifiable(updated),
      originalTracks: isShuffled
          ? originalTracks
          : List<Track>.unmodifiable(updated),
      currentIndex: nextCurrent,
      context: context,
      isShuffled: isShuffled,
      repeatMode: repeatMode,
    );
  }

  /// Session-only removal of an item at [index].
  PlaybackQueue removeItemAt(int index) {
    if (index < 0 || index >= tracks.length) return this;
    final updated = List<Track>.of(tracks)..removeAt(index);
    if (updated.isEmpty) {
      return PlaybackQueue.empty(
        isShuffled: isShuffled,
        repeatMode: repeatMode,
      );
    }
    var nextCurrent = currentIndex;
    if (index < currentIndex) {
      nextCurrent = currentIndex - 1;
    } else if (index == currentIndex) {
      nextCurrent = currentIndex.clamp(0, updated.length - 1);
    }
    return PlaybackQueue(
      tracks: List<Track>.unmodifiable(updated),
      originalTracks: isShuffled
          ? originalTracks
          : List<Track>.unmodifiable(updated),
      currentIndex: nextCurrent,
      context: context,
      isShuffled: isShuffled,
      repeatMode: repeatMode,
    );
  }

  /// Updates metadata for any occurrences of [updatedTrack] in the active and
  /// original queues without changing playback order or index.
  PlaybackQueue updateTrackMetadata(Track updatedTrack) {
    final hasInTracks = tracks.any((t) => t.id == updatedTrack.id);
    final hasInOriginal = originalTracks.any((t) => t.id == updatedTrack.id);
    if (!hasInTracks && !hasInOriginal) return this;

    return PlaybackQueue(
      tracks: List<Track>.unmodifiable([
        for (final t in tracks) t.id == updatedTrack.id ? updatedTrack : t,
      ]),
      originalTracks: List<Track>.unmodifiable([
        for (final t in originalTracks)
          t.id == updatedTrack.id ? updatedTrack : t,
      ]),
      currentIndex: currentIndex,
      context: context,
      isShuffled: isShuffled,
      repeatMode: repeatMode,
    );
  }

  /// Removes all occurrences of [trackId] from active and original queues,
  /// preserving [currentIndex] cleanly.
  PlaybackQueue removeTrackById(int trackId) {
    final hasInTracks = tracks.any((t) => t.id == trackId);
    final hasInOriginal = originalTracks.any((t) => t.id == trackId);
    if (!hasInTracks && !hasInOriginal) return this;

    final updated = <Track>[];
    var removedBeforeCurrent = 0;
    for (var i = 0; i < tracks.length; i++) {
      if (tracks[i].id == trackId) {
        if (i < currentIndex) removedBeforeCurrent++;
      } else {
        updated.add(tracks[i]);
      }
    }

    if (updated.isEmpty) {
      return PlaybackQueue.empty(
        isShuffled: isShuffled,
        repeatMode: repeatMode,
      );
    }

    final updatedOriginal = [
      for (final t in originalTracks)
        if (t.id != trackId) t,
    ];
    final nextCurrent = (currentIndex - removedBeforeCurrent).clamp(
      0,
      updated.length - 1,
    );
    return PlaybackQueue(
      tracks: List<Track>.unmodifiable(updated),
      originalTracks: List<Track>.unmodifiable(
        updatedOriginal.isEmpty ? updated : updatedOriginal,
      ),
      currentIndex: nextCurrent,
      context: context,
      isShuffled: isShuffled,
      repeatMode: repeatMode,
    );
  }

  /// Appends [track] to the end of the active queue.
  PlaybackQueue appendTrack(Track track) {
    if (!track.isAvailable) return this;
    if (tracks.isEmpty) {
      return PlaybackQueue(
        tracks: List<Track>.unmodifiable([track]),
        originalTracks: List<Track>.unmodifiable([track]),
        currentIndex: 0,
        context: context,
        isShuffled: isShuffled,
        repeatMode: repeatMode,
      );
    }
    final updated = List<Track>.of(tracks)..add(track);
    final updatedOriginal = List<Track>.of(originalTracks)..add(track);
    return PlaybackQueue(
      tracks: List<Track>.unmodifiable(updated),
      originalTracks: List<Track>.unmodifiable(updatedOriginal),
      currentIndex: currentIndex,
      context: context,
      isShuffled: isShuffled,
      repeatMode: repeatMode,
    );
  }
}
