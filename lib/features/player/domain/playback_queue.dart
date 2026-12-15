import 'dart:math';

import '../../../core/utils/list_reorder.dart';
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
    final playable = [
      for (final t in sourceTracks)
        if (t.isAvailable) t,
    ];
    if (playable.isEmpty) {
      return PlaybackQueue.empty(isShuffled: shuffle, repeatMode: repeatMode);
    }

    final startIdx = _indexOfTrackOr(playable, startTrackId);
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

    return PlaybackQueue(
      tracks: _shuffleKeepingIndex(playable, startIdx, random),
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

  bool get hasNext => nextIndex() != null;
  bool get hasPrevious => previousIndex() != null;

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
    return _copyWith(currentIndex: index.clamp(0, tracks.length - 1));
  }

  PlaybackQueue withRepeatMode(PlaybackRepeatMode mode) {
    return _copyWith(repeatMode: mode);
  }

  PlaybackQueue withContext(PlaybackContext nextContext) {
    if (nextContext == context) return this;
    return _copyWith(context: nextContext);
  }

  /// Toggles shuffle without ever modifying persisted database order.
  ///
  /// Enabling shuffle keeps the current track at index 0 and shuffles the rest.
  /// Disabling shuffle restores [originalTracks] and selects the current track.
  PlaybackQueue withShuffle(bool enabled, {Random? random}) {
    if (enabled == isShuffled) return this;
    if (tracks.isEmpty) {
      return _copyWith(isShuffled: enabled);
    }

    final current = currentTrack;
    if (enabled) {
      if (current == null || tracks.length <= 1) {
        return _copyWith(isShuffled: true);
      }
      return _copyWith(
        tracks: _shuffleKeepingIndex(tracks, currentIndex, random),
        currentIndex: 0,
        isShuffled: true,
      );
    }

    final restored = List<Track>.unmodifiable(
      originalTracks.isNotEmpty ? originalTracks : tracks,
    );
    return _copyWith(
      tracks: restored,
      originalTracks: restored,
      currentIndex: _indexOfTrackOr(restored, current?.id),
      isShuffled: false,
    );
  }

  /// Reconciles the queue when its active source list is reordered or edited,
  /// keeping the currently playing track stable.
  PlaybackQueue reconcileWithSourceOrder(List<Track> updatedSourceTracks) {
    final playable = [
      for (final t in updatedSourceTracks)
        if (t.isAvailable) t,
    ];
    if (playable.isEmpty) {
      return PlaybackQueue.empty(
        isShuffled: isShuffled,
        repeatMode: repeatMode,
      );
    }

    final updatedOriginal = List<Track>.unmodifiable(playable);
    final current = currentTrack;
    if (isShuffled) {
      final byId = {for (final t in playable) t.id: t};
      final nextTracks = <Track>[
        for (final t in tracks)
          if (byId.containsKey(t.id)) byId[t.id]!,
      ];
      final existingIds = {for (final t in nextTracks) t.id};
      for (final t in playable) {
        if (!existingIds.contains(t.id)) {
          nextTracks.add(t);
        }
      }
      return _copyWith(
        tracks: List<Track>.unmodifiable(nextTracks),
        originalTracks: updatedOriginal,
        currentIndex: _indexOfTrackOr(nextTracks, current?.id),
      );
    }

    final nextIndex = _indexOfTrackOr(
      playable,
      current?.id,
      fallback: currentIndex.clamp(0, playable.length - 1),
    );
    return _copyWith(
      tracks: updatedOriginal,
      originalTracks: updatedOriginal,
      currentIndex: nextIndex,
    );
  }

  /// Session-only queue reorder using Flutter's legacy [ReorderableListView]
  /// index rule.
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

    final immutable = List<Track>.unmodifiable(updated);
    return _copyWith(
      tracks: immutable,
      originalTracks: isShuffled ? originalTracks : immutable,
      currentIndex: nextCurrent,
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
    final immutable = List<Track>.unmodifiable(updated);
    return _copyWith(
      tracks: immutable,
      originalTracks: isShuffled ? originalTracks : immutable,
      currentIndex: nextCurrent,
    );
  }

  /// Updates metadata for any occurrences of [updatedTrack] in the active and
  /// original queues without changing playback order or index.
  PlaybackQueue updateTrackMetadata(Track updatedTrack) {
    final nextTracks = _replaceTrack(tracks, updatedTrack);
    final nextOriginal = _replaceTrack(originalTracks, updatedTrack);
    if (identical(nextTracks, tracks) &&
        identical(nextOriginal, originalTracks)) {
      return this;
    }
    return _copyWith(tracks: nextTracks, originalTracks: nextOriginal);
  }

  /// Removes all occurrences of [trackId] from active and original queues,
  /// preserving [currentIndex] cleanly.
  PlaybackQueue removeTrackById(int trackId) {
    final updated = <Track>[];
    var removedBeforeCurrent = 0;
    var removedFromTracks = false;
    for (var i = 0; i < tracks.length; i++) {
      if (tracks[i].id == trackId) {
        removedFromTracks = true;
        if (i < currentIndex) removedBeforeCurrent++;
      } else {
        updated.add(tracks[i]);
      }
    }

    final updatedOriginal = [
      for (final t in originalTracks)
        if (t.id != trackId) t,
    ];
    final removedFromOriginal = updatedOriginal.length != originalTracks.length;
    if (!removedFromTracks && !removedFromOriginal) return this;

    if (updated.isEmpty) {
      return PlaybackQueue.empty(
        isShuffled: isShuffled,
        repeatMode: repeatMode,
      );
    }

    final nextCurrent = (currentIndex - removedBeforeCurrent).clamp(
      0,
      updated.length - 1,
    );
    return _copyWith(
      tracks: List<Track>.unmodifiable(updated),
      originalTracks: List<Track>.unmodifiable(
        updatedOriginal.isEmpty ? updated : updatedOriginal,
      ),
      currentIndex: nextCurrent,
    );
  }

  /// Appends all available tracks in [incoming] to the end of the active queue.
  PlaybackQueue appendTracks(List<Track> incoming) {
    final playable = [
      for (final t in incoming)
        if (t.isAvailable) t,
    ];
    if (playable.isEmpty) return this;
    if (tracks.isEmpty) {
      final immutable = List<Track>.unmodifiable(playable);
      return _copyWith(
        tracks: immutable,
        originalTracks: immutable,
        currentIndex: 0,
      );
    }
    return _copyWith(
      tracks: List<Track>.unmodifiable([...tracks, ...playable]),
      originalTracks: List<Track>.unmodifiable([
        ...originalTracks,
        ...playable,
      ]),
    );
  }

  PlaybackQueue _copyWith({
    List<Track>? tracks,
    List<Track>? originalTracks,
    int? currentIndex,
    PlaybackContext? context,
    bool? isShuffled,
    PlaybackRepeatMode? repeatMode,
  }) {
    return PlaybackQueue(
      tracks: tracks ?? this.tracks,
      originalTracks: originalTracks ?? this.originalTracks,
      currentIndex: currentIndex ?? this.currentIndex,
      context: context ?? this.context,
      isShuffled: isShuffled ?? this.isShuffled,
      repeatMode: repeatMode ?? this.repeatMode,
    );
  }

  static List<Track> _shuffleKeepingIndex(
    List<Track> items,
    int keepIndex,
    Random? random,
  ) {
    final current = items[keepIndex];
    final rest = [
      for (var i = 0; i < items.length; i++)
        if (i != keepIndex) items[i],
    ]..shuffle(random ?? Random());
    return List<Track>.unmodifiable([current, ...rest]);
  }

  static int _indexOfTrackOr(
    List<Track> list,
    int? trackId, {
    int fallback = 0,
  }) {
    if (trackId == null) return fallback;
    final idx = list.indexWhere((t) => t.id == trackId);
    return idx >= 0 ? idx : fallback;
  }

  static List<Track> _replaceTrack(List<Track> list, Track updated) {
    var changed = false;
    final next = <Track>[];
    for (final track in list) {
      if (track.id == updated.id) {
        changed = true;
        next.add(updated);
      } else {
        next.add(track);
      }
    }
    return changed ? List<Track>.unmodifiable(next) : list;
  }
}
