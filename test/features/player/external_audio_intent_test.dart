import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyro/app/app.dart';
import 'package:nyro/app/providers.dart';
import 'package:nyro/core/constants/app_constants.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/database/daos/library_dao.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/features/library/data/library_repository.dart';
import 'package:nyro/features/library/data/scan_coordinator.dart';
import 'package:nyro/features/library/domain/track.dart';
import 'package:nyro/features/player/data/music_audio_handler.dart';
import 'package:nyro/features/player/data/playback_repository.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/playlists/data/playlist_repository.dart';

import '../../helpers/test_fakes.dart';

Future<Track> _insertSampleTrack(
  LibraryRepository repo,
  int mediaId, {
  String? contentUri,
  int? sizeBytes,
}) async {
  await repo.upsertScannedBatch([
    UpsertTrackInput(
      volumeName: 'external_primary',
      mediaStoreId: mediaId,
      contentUri: contentUri ?? 'content://media/external/audio/media/$mediaId',
      title: 'Library Track $mediaId',
      artist: 'NYRO',
      album: 'Sessions',
      durationMs: 180000,
      sizeBytes: sizeBytes,
    ),
  ]);
  final tracks = await repo.getOrderedTracks();
  return tracks.firstWhere((t) => t.mediaStoreId == mediaId);
}

void main() {
  late AppDatabase db;
  late FakeAudioEngine engine;
  late LibraryRepository libraryRepo;
  late PlaybackRepository playbackRepo;
  late PlaylistRepository playlistRepo;
  late MusicAudioHandler handler;

  setUp(() {
    db = createTestDatabase();
    engine = FakeAudioEngine(defaultLoadedDuration: const Duration(minutes: 4));
    libraryRepo = LibraryRepository(db.libraryDao);
    playbackRepo = PlaybackRepository(db.playbackStateDao);
    playlistRepo = PlaylistRepository(db.playlistDao);
    handler = MusicAudioHandler(
      playbackRepository: playbackRepo,
      libraryRepository: libraryRepo,
      playlistRepository: playlistRepo,
      engine: engine,
    );
  });

  tearDown(() async {
    await handler.disposeHandler();
    await db.close();
  });

  test('plays unindexed external content:// URI without mutating library DB or saved playback state', () async {
    final libraryTrack = await _insertSampleTrack(libraryRepo, 10);
    await handler.playFromSource(
      sourceTracks: [libraryTrack],
      startTrackId: libraryTrack.id,
      context: const PlaybackContext.library(),
    );
    await handler.seek(const Duration(seconds: 25));

    const externalUri =
        'content://com.android.externalstorage.documents/document/primary%3ADownload%2Fvoice_memo.mp3';
    final started = await handler.playExternalAudio(
      const ExternalAudioRequest(
        contentUri: externalUri,
        title: 'Voice Memo',
        artist: 'Field',
        album: 'Downloads',
        durationMs: 95000,
        mimeType: 'audio/mpeg',
        sizeBytes: 1500000,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(started, isTrue);
    expect(engine.loadedUris.last.toString(), externalUri);
    expect(handler.currentSnapshot.isPlaying, isTrue);
    expect(handler.currentSnapshot.currentTrack?.isExternal, isTrue);
    expect(handler.currentSnapshot.currentTrack?.displayTitle, 'Voice Memo');
    expect(
      handler.currentSnapshot.queue.context.type,
      PlaybackContextType.external,
    );

    // MediaSession metadata and notification controls update cleanly.
    expect(handler.mediaItem.value?.id, externalUri);
    expect(handler.mediaItem.value?.title, 'Voice Memo');
    expect(handler.playbackState.value.playing, isTrue);
    expect(
      handler.playbackState.value.controls.any(
        (c) =>
            c.customAction?.name ==
            MusicAudioHandler.customActionToggleFavorite,
      ),
      isFalse,
    );

    // DB-mutating operations are safe no-ops for temporary external tracks.
    expect(
      await handler.customAction(MusicAudioHandler.customActionToggleFavorite),
      isFalse,
    );
    expect(await handler.toggleResumePosition(), isFalse);
    await handler.persistNow();

    // Library database and prior persisted playback state remain untouched.
    final tracks = await libraryRepo.getOrderedTracks();
    expect(tracks, hasLength(1));
    expect(tracks.single.id, libraryTrack.id);

    final saved = await playbackRepo.loadState();
    expect(saved?.currentTrackId, libraryTrack.id);
    expect(saved?.positionMs, 25000);
  });

  test('matches an already-indexed library track by contentUri and plays in Library context with full features', () async {
    const sharedUri = 'content://media/external/audio/media/42';
    final libraryTrack = await _insertSampleTrack(
      libraryRepo,
      42,
      contentUri: sharedUri,
    );
    await _insertSampleTrack(libraryRepo, 43);

    final started = await handler.playExternalAudio(
      const ExternalAudioRequest(
        contentUri: sharedUri,
        title: 'Fallback Title',
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(started, isTrue);
    expect(handler.currentSnapshot.currentTrack?.id, libraryTrack.id);
    expect(handler.currentSnapshot.currentTrack?.isExternal, isFalse);
    expect(
      handler.currentSnapshot.queue.context.type,
      PlaybackContextType.library,
    );
    expect(handler.currentSnapshot.queue.length, 2);
    expect(
      handler.currentSnapshot.currentTrack?.displayTitle,
      'Library Track 42',
    );
    expect(await libraryRepo.getOrderedTracks(), hasLength(2));
  });

  test('matches FileProvider URI to library track via mediaStoreId or file fingerprint and preserves resume bookmark', () async {
    final libraryTrack = await _insertSampleTrack(
      libraryRepo,
      77,
      sizeBytes: 4821390,
    );
    await libraryRepo.renameTrack(libraryTrack.id, 'My Renamed Song');

    // Bookmark track at 65 seconds ("Resume where you stopped").
    await handler.playFromSource(
      sourceTracks: [libraryTrack],
      startTrackId: libraryTrack.id,
      context: const PlaybackContext.library(),
    );
    await handler.seek(const Duration(seconds: 65));
    expect(await handler.toggleResumePosition(), isTrue);
    await handler.stop();

    // Reopen the same file via a 3rd-party File Manager FileProvider URI
    // (different URI string, matched via mediaStoreId).
    final byMediaId = await handler.playExternalAudio(
      const ExternalAudioRequest(
        contentUri: 'content://com.android.fileexplorer.myprovider/external_files/Music/song.mp3',
        mediaStoreId: 77,
        title: 'song',
        durationMs: 180000,
        sizeBytes: 4821390,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(byMediaId, isTrue);
    expect(handler.currentSnapshot.currentTrack?.id, libraryTrack.id);
    expect(handler.currentSnapshot.currentTrack?.isExternal, isFalse);
    expect(
      handler.currentSnapshot.queue.context.type,
      PlaybackContextType.library,
    );
    expect(handler.currentSnapshot.resumePositionEnabled, isTrue);
    expect(handler.currentPosition, const Duration(seconds: 65));
    expect(engine.loadedUris.last.toString(), libraryTrack.contentUri);

    // Even without mediaStoreId, exact sizeBytes + durationMs fingerprint
    // still matches the renamed library track and preserves resume bookmark.
    await handler.stop();
    final byFingerprint = await handler.playExternalAudio(
      const ExternalAudioRequest(
        contentUri:
            'content://com.google.android.apps.nbu.files.provider/1/song.mp3',
        title: 'Original Filename',
        durationMs: 180500,
        sizeBytes: 4821390,
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(byFingerprint, isTrue);
    expect(handler.currentSnapshot.currentTrack?.id, libraryTrack.id);
    expect(handler.currentSnapshot.resumePositionEnabled, isTrue);
    expect(handler.currentPosition, const Duration(seconds: 65));
  });

  test(
    'warm start replaces external playback cleanly on the same handler',
    () async {
      const firstUri = 'content://com.example.files/audio/first.ogg';
      const secondUri = 'content://com.example.files/audio/second.flac';

      await handler.playExternalAudio(
        const ExternalAudioRequest(contentUri: firstUri, title: 'First'),
      );
      await handler.playExternalAudio(
        const ExternalAudioRequest(contentUri: secondUri, title: 'Second'),
      );
      await Future<void>.delayed(Duration.zero);

      expect(engine.loadedUris.map((u) => u.toString()).toList(), [
        firstUri,
        secondUri,
      ]);
      expect(handler.currentSnapshot.currentTrack?.displayTitle, 'Second');
      expect(handler.currentSnapshot.queue.length, 1);
      expect(handler.currentSnapshot.isPlaying, isTrue);
    },
  );

  test(
    'rejects unsupported schemes and native access errors gracefully',
    () async {
      final invalidScheme = await handler.playExternalAudio(
        const ExternalAudioRequest(contentUri: 'https://example.com/song.mp3'),
      );
      expect(invalidScheme, isFalse);
      expect(handler.currentSnapshot.error, isNotNull);
      expect(engine.loadedUris, isEmpty);

      final accessError = await handler.playExternalAudio(
        const ExternalAudioRequest(
          contentUri: 'content://com.example.files/missing.mp3',
          error: 'Permission to read this audio file was denied.',
        ),
      );
      expect(accessError, isFalse);
      expect(
        handler.currentSnapshot.error?.message,
        'Permission to read this audio file was denied.',
      );
      expect(engine.loadedUris, isEmpty);
    },
  );

  test('MethodChannelMediaStoreClient.consumeInitialExternalAudio parses native payload', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel(AppConstants.mediaStoreMethodChannel);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'consumeInitialExternalAudio') {
            return <String, Object?>{
              'contentUri': 'content://com.example.files/audio/123',
              'title': 'External Song',
              'artist': 'Artist',
              'album': 'Album',
              'durationMs': 210000,
              'mimeType': 'audio/mpeg',
              'sizeBytes': 4096000,
            };
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final client = MethodChannelMediaStoreClient(methodChannel: channel);
    final req = await client.consumeInitialExternalAudio();
    expect(req, isNotNull);
    expect(req!.contentUri, 'content://com.example.files/audio/123');
    expect(req.title, 'External Song');
    expect(req.durationMs, 210000);
    expect(req.mimeType, 'audio/mpeg');
    expect(req.error, isNull);
  });

  testWidgets(
    'NyroApp handles warm-start external audio stream and opens FullPlayerScreen without duplicating routes',
    (tester) async {
      final mediaStoreClient = FakeMediaStoreClient();
      final scanCoordinator = ScanCoordinator(
        mediaStoreClient: mediaStoreClient,
        libraryRepository: libraryRepo,
      );
      addTearDown(() {
        scanCoordinator.dispose();
        mediaStoreClient.dispose();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            mediaStoreClientProvider.overrideWithValue(mediaStoreClient),
            playbackHandlerProvider.overrideWithValue(handler),
            scanCoordinatorProvider.overrideWithValue(scanCoordinator),
          ],
          child: const NyroApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        mediaStoreClient.emitExternalAudio(
          const ExternalAudioRequest(
            contentUri: 'content://com.example.files/audio/warm_1.mp3',
            title: 'Warm Start Track 1',
            durationMs: 120000,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(find.text('Warm Start Track 1'), findsOneWidget);
      expect(find.text('External file'), findsOneWidget);
      expect(find.byTooltip('Add to Favorites'), findsNothing);
      expect(find.byTooltip('Add to playlist'), findsNothing);

      // Sending a second external file while already on FullPlayerScreen
      // updates the player in place without pushing a second /player route.
      await tester.runAsync(() async {
        mediaStoreClient.emitExternalAudio(
          const ExternalAudioRequest(
            contentUri: 'content://com.example.files/audio/warm_2.mp3',
            title: 'Warm Start Track 2',
            durationMs: 145000,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(find.text('Warm Start Track 2'), findsOneWidget);

      // A single minimize tap returns directly to the library shell.
      await tester.tap(find.byTooltip('Minimize player'));
      await tester.pumpAndSettle();
      expect(find.text('External file'), findsNothing);

      // Unmount ProviderScope and flush Drift's zero-duration stream close timer.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'NyroApp(openPlayerOnStart: true) opens FullPlayerScreen on cold start without Page Not Found',
    (tester) async {
      final mediaStoreClient = FakeMediaStoreClient();
      final scanCoordinator = ScanCoordinator(
        mediaStoreClient: mediaStoreClient,
        libraryRepository: libraryRepo,
      );
      addTearDown(() {
        scanCoordinator.dispose();
        mediaStoreClient.dispose();
      });

      await tester.runAsync(() async {
        await handler.playExternalAudio(
          const ExternalAudioRequest(
            contentUri: 'content://com.example.files/audio/cold.mp3',
            title: 'Cold Start Track',
            durationMs: 180000,
          ),
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            mediaStoreClientProvider.overrideWithValue(mediaStoreClient),
            playbackHandlerProvider.overrideWithValue(handler),
            scanCoordinatorProvider.overrideWithValue(scanCoordinator),
          ],
          child: const NyroApp(openPlayerOnStart: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Page Not Found'), findsNothing);
      expect(find.text('Cold Start Track'), findsOneWidget);
      expect(find.text('External file'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}
