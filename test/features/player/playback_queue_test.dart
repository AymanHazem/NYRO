import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nyro/core/constants/app_constants.dart';
import 'package:nyro/features/library/domain/track.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/player/domain/playback_queue.dart';

Track _track(int id, {bool available = true}) {
  return Track(
    id: id,
    volumeName: 'external_primary',
    mediaStoreId: id,
    contentUri: 'content://media/external/audio/media/$id',
    title: 'Track $id',
    artist: 'Artist $id',
    album: 'Album $id',
    durationMs: 200000,
    isAvailable: available,
    createdAtMs: 1,
    updatedAtMs: 1,
  );
}

void main() {
  group('PlaybackQueue navigation, repeat, shuffle, and reconciliation', () {
    final tracks = [for (var i = 1; i <= 5; i++) _track(i)];

    test('start from library, playlist, or search preserves source order and excludes unavailable', () {
      final mixed = [_track(1), _track(2, available: false), _track(3)];

      final queue = PlaybackQueue.fromSource(
        sourceTracks: mixed,
        startTrackId: 3,
        context: const PlaybackContext.playlist(playlistId: 'p1', name: 'Mix'),
      );

      expect(queue.trackIds, [1, 3]);
      expect(queue.currentIndex, 1);
      expect(queue.currentTrack?.id, 3);
      expect(queue.context.type, PlaybackContextType.playlist);
      expect(queue.context.id, 'p1');
    });

    test(
      'repeat-off boundaries and previous always moves to previous track',
      () {
        final queue = PlaybackQueue.fromSource(
          sourceTracks: tracks,
          startTrackId: 1,
          context: const PlaybackContext.library(),
          repeatMode: PlaybackRepeatMode.off,
        );

        // At index 0 with repeat off, there is no previous track.
        expect(queue.previousIndex(), isNull);

        final mid = queue.withCurrentIndex(2);
        // Always moves directly to previous track without restarting current track.
        expect(mid.previousIndex(), 1);

        final last = queue.withCurrentIndex(4);
        expect(last.nextIndex(isAutoAdvance: false), isNull);
        expect(last.nextIndex(isAutoAdvance: true), isNull);
      },
    );

    test('repeat-all wraps forward and backward', () {
      final queue = PlaybackQueue.fromSource(
        sourceTracks: tracks,
        startTrackId: 5,
        context: const PlaybackContext.library(),
        repeatMode: PlaybackRepeatMode.all,
      );

      expect(queue.nextIndex(isAutoAdvance: true), 0);
      expect(queue.nextIndex(isAutoAdvance: false), 0);

      final first = queue.withCurrentIndex(0);
      expect(first.previousIndex(), 4);
    });

    test('repeat-one repeats on auto-advance but allows manual next', () {
      final queue = PlaybackQueue.fromSource(
        sourceTracks: tracks,
        startTrackId: 2,
        context: const PlaybackContext.library(),
        repeatMode: PlaybackRepeatMode.one,
      );

      expect(queue.nextIndex(isAutoAdvance: true), 1); // stays on track 2
      expect(queue.nextIndex(isAutoAdvance: false), 2); // moves to track 3
    });

    test('shuffle keeps current track active and unshuffle restores exact original order', () {
      final queue = PlaybackQueue.fromSource(
        sourceTracks: tracks,
        startTrackId: 3,
        context: const PlaybackContext.library(),
      );

      final shuffled = queue.withShuffle(true, random: Random(42));
      expect(shuffled.isShuffled, isTrue);
      expect(shuffled.currentIndex, 0);
      expect(shuffled.currentTrack?.id, 3);
      expect(shuffled.trackIds.toSet(), {1, 2, 3, 4, 5});
      // Original source order is untouched.
      expect(shuffled.originalTracks.map((t) => t.id).toList(), [
        1,
        2,
        3,
        4,
        5,
      ]);

      final unshuffled = shuffled.withShuffle(false);
      expect(unshuffled.isShuffled, isFalse);
      expect(unshuffled.trackIds, [1, 2, 3, 4, 5]);
      expect(unshuffled.currentIndex, 2);
      expect(unshuffled.currentTrack?.id, 3);
    });

    test(
      'reconciling active non-shuffled source keeps current track stable',
      () {
        final queue = PlaybackQueue.fromSource(
          sourceTracks: tracks,
          startTrackId: 3,
          context: const PlaybackContext.library(),
        );

        final reorderedSource = [
          _track(5),
          _track(4),
          _track(3),
          _track(1),
          _track(2),
        ];
        final reconciled = queue.reconcileWithSourceOrder(reorderedSource);

        expect(reconciled.trackIds, [5, 4, 3, 1, 2]);
        expect(reconciled.currentTrack?.id, 3);
        expect(reconciled.currentIndex, 2);
      },
    );

    test('session-only move, remove, append, metadata update, and removeTrackById work accurately', () {
      final queue = PlaybackQueue.fromSource(
        sourceTracks: tracks.sublist(0, 3), // [1, 2, 3], current = 1 (idx 0)
        startTrackId: 1,
        context: const PlaybackContext.library(),
      );

      final withAppend = queue.appendTrack(_track(4)).appendTrack(_track(5));
      expect(withAppend.trackIds, [1, 2, 3, 4, 5]);
      expect(withAppend.currentIndex, 0);

      final moved = withAppend.moveItem(3, 1); // move 4 to idx 1
      expect(moved.trackIds, [1, 4, 2, 3, 5]);
      expect(moved.currentTrack?.id, 1);

      final renamed = moved.updateTrackMetadata(
        const Track(
          id: 1,
          volumeName: 'external_primary',
          mediaStoreId: 1,
          contentUri: 'content://media/external/audio/media/1',
          title: 'Renamed Track 1',
          artist: 'Artist 1',
          album: 'Album 1',
          durationMs: 200000,
          isAvailable: true,
          createdAtMs: 1,
          updatedAtMs: 2,
        ),
      );
      expect(renamed.currentTrack?.displayTitle, 'Renamed Track 1');

      final removed = renamed.removeItemAt(1);
      expect(removed.trackIds, [1, 2, 3, 5]);

      final afterDelete = removed.removeTrackById(1);
      expect(afterDelete.trackIds, [2, 3, 5]);
      expect(afterDelete.currentIndex, 0);
      expect(afterDelete.currentTrack?.id, 2);

      final batchAppended = PlaybackQueue.empty().appendTracks([
        _track(10),
        _track(11, available: false),
        _track(12),
      ]);
      expect(batchAppended.trackIds, [10, 12]);
      expect(batchAppended.currentIndex, 0);
    });

    test('playback speed only allows 1.0 to 3.0 in 0.25 increments', () {
      expect(AppConstants.speedPresets, [
        1.0,
        1.25,
        1.5,
        1.75,
        2.0,
        2.25,
        2.5,
        2.75,
        3.0,
      ]);
      expect(AppConstants.normalizePlaybackSpeed(0.5), 1.0);
      expect(AppConstants.normalizePlaybackSpeed(0.75), 1.0);
      expect(AppConstants.normalizePlaybackSpeed(1.1), 1.0);
      expect(AppConstants.normalizePlaybackSpeed(1.15), 1.25);
      expect(AppConstants.normalizePlaybackSpeed(2.63), 2.75);
      expect(AppConstants.normalizePlaybackSpeed(4.0), 3.0);
    });
  });
}
