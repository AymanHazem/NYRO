import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/database/daos/library_dao.dart';
import 'package:nyro/features/library/data/library_repository.dart';
import 'package:nyro/features/library/domain/track.dart';
import 'package:nyro/features/player/data/music_audio_handler.dart';
import 'package:nyro/features/player/data/playback_repository.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/playlists/data/playlist_repository.dart';

import '../../helpers/test_fakes.dart';

Future<Track> _insertSampleTrack(LibraryRepository repo, int mediaId) async {
  await repo.upsertScannedBatch([
    UpsertTrackInput(
      volumeName: 'external_primary',
      mediaStoreId: mediaId,
      contentUri: 'content://media/external/audio/media/$mediaId',
      title: 'Night Drive $mediaId',
      artist: 'NYRO',
      album: 'Sessions',
      durationMs: 180000,
    ),
  ]);
  final tracks = await repo.getOrderedTracks();
  return tracks.firstWhere((t) => t.mediaStoreId == mediaId);
}

void main() {
  late AppDatabase db;
  late FakeAudioEngine engine;
  late MusicAudioHandler handler;
  late LibraryRepository libraryRepo;
  late PlaybackRepository playbackRepo;

  setUp(() {
    db = createTestDatabase();
    engine = FakeAudioEngine(defaultLoadedDuration: const Duration(minutes: 3));
    libraryRepo = LibraryRepository(db.libraryDao);
    playbackRepo = PlaybackRepository(db.playbackStateDao);
    handler = MusicAudioHandler(
      playbackRepository: playbackRepo,
      libraryRepository: libraryRepo,
      playlistRepository: PlaylistRepository(db.playlistDao),
      engine: engine,
    );
  });

  tearDown(() async {
    await handler.disposeHandler();
    await db.close();
  });

  test('onTaskRemoved stops audio, persists position, transitions audio_service state to idle, and suppresses trailing ready events', () async {
    final track = await _insertSampleTrack(libraryRepo, 1);
    await handler.playFromSource(
      sourceTracks: [track],
      startTrackId: track.id,
      context: const PlaybackContext.library(),
    );
    await handler.seek(const Duration(seconds: 42));
    await Future<void>.delayed(Duration.zero);

    expect(handler.currentSnapshot.isPlaying, isTrue);
    expect(handler.playbackState.value.playing, isTrue);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(handler.playbackState.value.controls, isNotEmpty);

    await handler.onTaskRemoved();

    expect(engine.stopCallCount, 1);
    expect(engine.state.playing, isFalse);
    expect(handler.currentSnapshot.isPlaying, isFalse);
    expect(handler.playbackState.value.playing, isFalse);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
    expect(handler.playbackState.value.controls, isEmpty);

    final saved = await playbackRepo.loadState();
    expect(saved?.currentTrackId, track.id);
    expect(saved?.positionMs, 42000);

    // Trailing idle stream events from the audio engine must never flip
    // processingState back to ready once stopped.
    engine.emitTrailingIdleEvent();
    await Future<void>.delayed(Duration.zero);
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
    expect(handler.playbackState.value.playing, isFalse);
  });

  test(
    'play after stop cleanly resumes playback and restores controls',
    () async {
      final track = await _insertSampleTrack(libraryRepo, 2);
      await handler.playFromSource(
        sourceTracks: [track],
        startTrackId: track.id,
        context: const PlaybackContext.library(),
      );
      await Future<void>.delayed(Duration.zero);

      await handler.stop();
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.idle,
      );

      await handler.play();
      await Future<void>.delayed(Duration.zero);

      expect(handler.currentSnapshot.isPlaying, isTrue);
      expect(handler.playbackState.value.playing, isTrue);
      expect(
        handler.playbackState.value.processingState,
        AudioProcessingState.ready,
      );
      expect(handler.playbackState.value.controls, isNotEmpty);
    },
  );

  test(
    'interrupted load leaves snapshot without error and skips autoplay',
    () async {
      final track = await _insertSampleTrack(libraryRepo, 3);
      engine.nextLoadInterrupted = true;

      await handler.playFromSource(
        sourceTracks: [track],
        startTrackId: track.id,
        context: const PlaybackContext.library(),
      );
      await Future<void>.delayed(Duration.zero);

      expect(handler.currentSnapshot.error, isNull);
      expect(handler.currentSnapshot.isPlaying, isFalse);
    },
  );

  test('addTracksToQueue on empty queue auto-plays and removeFromQueue stops when emptied', () async {
    final track = await _insertSampleTrack(libraryRepo, 4);

    await handler.addTracksToQueue([track]);
    await Future<void>.delayed(Duration.zero);

    expect(handler.currentSnapshot.currentTrack?.id, track.id);
    expect(handler.currentSnapshot.isPlaying, isTrue);
    expect(handler.currentSnapshot.speed, 1.0);

    await handler.removeFromQueue(0);
    await Future<void>.delayed(Duration.zero);

    expect(handler.currentSnapshot.queue.isEmpty, isTrue);
    expect(handler.currentSnapshot.isPlaying, isFalse);
    expect(engine.stopCallCount, 1);
  });
}
