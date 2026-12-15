import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/database/daos/library_dao.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/features/library/data/library_repository.dart';
import 'package:nyro/features/library/domain/library_sort_mode.dart';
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

  test(
    'restoreSavedState aborts if user starts playback before restore finishes',
    () async {
      final savedTrack = await _insertSampleTrack(libraryRepo, 10);
      final tappedTrack = await _insertSampleTrack(libraryRepo, 11);
      await playbackRepo.saveState(
        currentTrackId: savedTrack.id,
        context: const PlaybackContext.library(),
        positionMs: 15000,
        speed: 1.0,
        repeatMode: PlaybackRepeatMode.off,
        shuffleEnabled: false,
      );

      final restoreFuture = handler.restoreSavedState();
      await handler.playFromSource(
        sourceTracks: [savedTrack, tappedTrack],
        startTrackId: tappedTrack.id,
        context: const PlaybackContext.library(),
      );
      await restoreFuture;
      await Future<void>.delayed(Duration.zero);

      expect(handler.currentSnapshot.currentTrack?.id, tappedTrack.id);
      expect(handler.currentSnapshot.isPlaying, isTrue);
    },
  );

  test(
    'restoreSavedState restores Library queue using persisted sort mode',
    () async {
      await libraryRepo.upsertScannedBatch([
        const UpsertTrackInput(
          volumeName: 'external_primary',
          mediaStoreId: 21,
          contentUri: 'content://media/external/audio/media/21',
          title: 'Alpha Old',
          durationMs: 180000,
          dateAddedSeconds: 1000,
        ),
        const UpsertTrackInput(
          volumeName: 'external_primary',
          mediaStoreId: 22,
          contentUri: 'content://media/external/audio/media/22',
          title: 'Zebra New',
          durationMs: 180000,
          dateAddedSeconds: 2000,
        ),
      ]);
      final ordered = await libraryRepo.getOrderedTracks();
      final zebra = ordered.firstWhere((t) => t.title == 'Zebra New');

      await playbackRepo.saveState(
        currentTrackId: zebra.id,
        context: const PlaybackContext.library(),
        positionMs: 5000,
        speed: 1.0,
        repeatMode: PlaybackRepeatMode.off,
        shuffleEnabled: false,
      );

      // Default sort mode is recentlyAdded -> [Zebra New, Alpha Old].
      await handler.restoreSavedState();
      expect(
        handler.currentSnapshot.queue.tracks.map((t) => t.title).toList(),
        ['Zebra New', 'Alpha Old'],
      );

      // Explicit title sort -> [Alpha Old, Zebra New].
      await libraryRepo.setLibrarySortMode(LibrarySortMode.title);
      final handler2 = MusicAudioHandler(
        playbackRepository: playbackRepo,
        libraryRepository: libraryRepo,
        playlistRepository: PlaylistRepository(db.playlistDao),
        engine: FakeAudioEngine(),
      );
      addTearDown(handler2.disposeHandler);

      await handler2.restoreSavedState();
      expect(
        handler2.currentSnapshot.queue.tracks.map((t) => t.title).toList(),
        ['Alpha Old', 'Zebra New'],
      );
    },
  );

  test('queues over 200 tracks publish window-relative queueIndex and translate skipToQueueItem', () async {
    final tracks = [
      for (var i = 1; i <= 300; i++)
        Track(
          id: i,
          volumeName: 'external_primary',
          mediaStoreId: i,
          contentUri: 'content://media/external/audio/media/$i',
          title: 'Track $i',
          durationMs: 180000,
          isAvailable: true,
          createdAtMs: 1,
          updatedAtMs: 1,
        ),
    ];

    // Start at index 249 (track id 250) -> window starts at 100 (length 200).
    await handler.playFromSource(
      sourceTracks: tracks,
      startTrackId: 250,
      context: const PlaybackContext.library(),
    );
    await Future<void>.delayed(Duration.zero);

    expect(handler.queue.value.length, 200);
    expect(handler.playbackState.value.queueIndex, 149);

    // MediaSession skipToQueueItem(0) maps to windowStart (100) -> track id 101,
    // and refreshes window because index 100 is at the start edge.
    await handler.skipToQueueItem(0);
    await Future<void>.delayed(Duration.zero);

    expect(handler.currentSnapshot.currentTrack?.id, 101);
    expect(handler.playbackState.value.queueIndex, 50);
  });

  test('MethodChannelMediaStoreClient caches album art per contentUri even with shared albumId', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('test/nyro_art_cache');
    final artB = Uint8List.fromList([1, 2, 3, 4]);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final uri = (call.arguments as Map)['contentUri'] as String;
          return uri.endsWith('/2') ? artB : null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final client = MethodChannelMediaStoreClient(methodChannel: channel);
    const sharedAlbumId = 42;

    final first = await client.loadAlbumArt(
      contentUri: 'content://media/external/audio/media/1',
      albumId: sharedAlbumId,
    );
    final second = await client.loadAlbumArt(
      contentUri: 'content://media/external/audio/media/2',
      albumId: sharedAlbumId,
    );

    expect(first, isNull);
    expect(second, artB);
    expect(
      client.peekCachedAlbumArt(
        contentUri: 'content://media/external/audio/media/1',
        albumId: sharedAlbumId,
      ),
      isNull,
    );
    expect(
      client.peekCachedAlbumArt(
        contentUri: 'content://media/external/audio/media/2',
        albumId: sharedAlbumId,
      ),
      artB,
    );
  });

  test(
    'track completion respects repeat off, repeat one, and repeat all',
    () async {
      final t1 = await _insertSampleTrack(libraryRepo, 31);
      final t2 = await _insertSampleTrack(libraryRepo, 32);

      // Repeat off: advances from t1 -> t2, then pauses and resets to 0 at end.
      await handler.playFromSource(
        sourceTracks: [t1, t2],
        startTrackId: t1.id,
        context: const PlaybackContext.library(),
      );
      await Future<void>.delayed(Duration.zero);

      engine.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      expect(handler.currentSnapshot.currentTrack?.id, t2.id);
      expect(handler.currentSnapshot.isPlaying, isTrue);

      await handler.setPlaybackSpeed(2.0);
      engine.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      expect(handler.currentSnapshot.currentTrack?.id, t2.id);
      expect(handler.currentSnapshot.isPlaying, isFalse);
      expect(handler.currentSnapshot.speed, 1.0);
      expect(handler.currentPosition, Duration.zero);

      // Repeat one: replays the same track from 0.
      await handler.setRepeat(PlaybackRepeatMode.one);
      await handler.play();
      await handler.seek(const Duration(seconds: 40));
      engine.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      expect(handler.currentSnapshot.currentTrack?.id, t2.id);
      expect(handler.currentPosition, Duration.zero);
      expect(handler.currentSnapshot.isPlaying, isTrue);

      // Repeat all: wraps from last track (t2) back to first (t1).
      await handler.setRepeat(PlaybackRepeatMode.all);
      engine.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      expect(handler.currentSnapshot.currentTrack?.id, t1.id);
      expect(handler.currentSnapshot.isPlaying, isTrue);
    },
  );

  test('restoreSavedState falls back to Library when saved playlist is deleted and clamps position', () async {
    final track = await _insertSampleTrack(libraryRepo, 41);
    await libraryRepo.setResumePositions({track.id: 999999});
    await playbackRepo.saveState(
      currentTrackId: track.id,
      context: const PlaybackContext.playlist(playlistId: 'deleted-pl'),
      positionMs: 999999,
      speed: 1.0,
      repeatMode: PlaybackRepeatMode.off,
      shuffleEnabled: false,
    );

    await handler.restoreSavedState();
    await Future<void>.delayed(Duration.zero);

    expect(
      handler.currentSnapshot.queue.context.type,
      PlaybackContextType.library,
    );
    expect(handler.currentSnapshot.currentTrack?.id, track.id);
    expect(handler.currentSnapshot.isPlaying, isFalse);
    expect(handler.currentSnapshot.resumePositionEnabled, isTrue);
    expect(handler.currentPosition, const Duration(milliseconds: 180000));
  });

  test('bookmarked tracks resume where stopped across app restarts and track switches while unbookmarked tracks start at zero', () async {
    final t1 = await _insertSampleTrack(libraryRepo, 51);
    final t2 = await _insertSampleTrack(libraryRepo, 52);
    final t3 = await _insertSampleTrack(libraryRepo, 53);

    // Default: unbookmarked track starts from 0:00 after switch and after reopen.
    await handler.playFromSource(
      sourceTracks: [t1, t2, t3],
      startTrackId: t1.id,
      context: const PlaybackContext.library(),
    );
    await handler.seek(const Duration(seconds: 65));
    await handler.playFromSource(
      sourceTracks: [t1, t2, t3],
      startTrackId: t2.id,
      context: const PlaybackContext.library(),
    );
    await handler.playFromSource(
      sourceTracks: [t1, t2, t3],
      startTrackId: t1.id,
      context: const PlaybackContext.library(),
    );
    expect(handler.currentPosition, Duration.zero);
    expect(handler.currentSnapshot.resumePositionEnabled, isFalse);

    await handler.seek(const Duration(seconds: 65));
    await handler.onTaskRemoved();

    final reopenedDefault = MusicAudioHandler(
      playbackRepository: playbackRepo,
      libraryRepository: libraryRepo,
      playlistRepository: PlaylistRepository(db.playlistDao),
      engine: FakeAudioEngine(
        defaultLoadedDuration: const Duration(minutes: 3),
      ),
    );
    addTearDown(reopenedDefault.disposeHandler);

    await reopenedDefault.restoreSavedState();
    expect(reopenedDefault.currentSnapshot.currentTrack?.id, t1.id);
    expect(reopenedDefault.currentSnapshot.resumePositionEnabled, isFalse);
    expect(reopenedDefault.currentPosition, Duration.zero);

    // Bookmark t1 at 75s, switch to t2 (bookmark t2 at 50s), switch to t3 (unbookmarked).
    await reopenedDefault.seek(const Duration(seconds: 75));
    expect(await reopenedDefault.toggleResumePosition(), isTrue);
    expect(reopenedDefault.currentSnapshot.resumePositionEnabled, isTrue);

    await reopenedDefault.playFromSource(
      sourceTracks: [t1, t2, t3],
      startTrackId: t2.id,
      context: const PlaybackContext.library(),
    );
    expect(reopenedDefault.currentPosition, Duration.zero);
    expect(reopenedDefault.currentSnapshot.resumePositionEnabled, isFalse);
    await reopenedDefault.seek(const Duration(seconds: 50));
    expect(await reopenedDefault.toggleResumePosition(), isTrue);

    // Switch to unbookmarked t3 at 30s, then switch back to t1 and t2.
    await reopenedDefault.skipToNext();
    expect(reopenedDefault.currentSnapshot.currentTrack?.id, t3.id);
    expect(reopenedDefault.currentPosition, Duration.zero);
    expect(reopenedDefault.currentSnapshot.resumePositionEnabled, isFalse);
    await reopenedDefault.seek(const Duration(seconds: 30));

    // Returning to t1 via playFromSource resumes at 75s.
    await reopenedDefault.playFromSource(
      sourceTracks: [t1, t2, t3],
      startTrackId: t1.id,
      context: const PlaybackContext.library(),
    );
    expect(reopenedDefault.currentSnapshot.currentTrack?.id, t1.id);
    expect(reopenedDefault.currentSnapshot.resumePositionEnabled, isTrue);
    expect(reopenedDefault.currentPosition, const Duration(seconds: 75));

    // Returning to t2 via skipToNext resumes at 50s.
    await reopenedDefault.skipToNext();
    expect(reopenedDefault.currentSnapshot.currentTrack?.id, t2.id);
    expect(reopenedDefault.currentSnapshot.resumePositionEnabled, isTrue);
    expect(reopenedDefault.currentPosition, const Duration(seconds: 50));

    // Advance t2 to 90s and close app -> reopen restores t2 at 90s AND still remembers t1 at 75s.
    await reopenedDefault.seek(const Duration(seconds: 90));
    await reopenedDefault.onTaskRemoved();

    final reopenedSaved = MusicAudioHandler(
      playbackRepository: playbackRepo,
      libraryRepository: libraryRepo,
      playlistRepository: PlaylistRepository(db.playlistDao),
      engine: FakeAudioEngine(
        defaultLoadedDuration: const Duration(minutes: 3),
      ),
    );
    addTearDown(reopenedSaved.disposeHandler);

    await reopenedSaved.restoreSavedState();
    expect(reopenedSaved.currentSnapshot.currentTrack?.id, t2.id);
    expect(reopenedSaved.currentSnapshot.resumePositionEnabled, isTrue);
    expect(reopenedSaved.currentPosition, const Duration(seconds: 90));

    await reopenedSaved.playFromSource(
      sourceTracks: [t1, t2, t3],
      startTrackId: t1.id,
      context: const PlaybackContext.library(),
    );
    expect(reopenedSaved.currentSnapshot.currentTrack?.id, t1.id);
    expect(reopenedSaved.currentSnapshot.resumePositionEnabled, isTrue);
    expect(reopenedSaved.currentPosition, const Duration(seconds: 75));

    // Unbookmarking t1 makes it start from 0:00 next time it is played.
    expect(await reopenedSaved.toggleResumePosition(), isFalse);
    await reopenedSaved.skipToNext();
    await reopenedSaved.skipToPrevious();
    expect(reopenedSaved.currentSnapshot.currentTrack?.id, t1.id);
    expect(reopenedSaved.currentSnapshot.resumePositionEnabled, isFalse);
    expect(reopenedSaved.currentPosition, Duration.zero);
  });
}
