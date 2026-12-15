import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/database/daos/library_dao.dart';
import 'package:nyro/core/errors/app_failure.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/core/utils/list_reorder.dart';
import 'package:nyro/features/library/data/library_repository.dart';
import 'package:nyro/features/library/data/scan_coordinator.dart';
import 'package:nyro/features/library/domain/library_sort_mode.dart';
import 'package:nyro/features/player/data/playback_repository.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/playlists/data/playlist_repository.dart';

import '../../helpers/test_fakes.dart';

UpsertTrackInput _input(
  int mediaId, {
  String volume = 'external_primary',
  String? title,
  String? artist,
  String? album,
  int durationMs = 180000,
}) {
  return UpsertTrackInput(
    volumeName: volume,
    mediaStoreId: mediaId,
    contentUri: 'content://media/$volume/audio/media/$mediaId',
    title: title,
    artist: artist,
    album: album,
    durationMs: durationMs,
    mimeType: 'audio/mpeg',
    sizeBytes: 4000000,
  );
}

MediaStoreTrackDto _dto(
  int mediaId, {
  String volume = 'external_primary',
  String? title,
  String? artist,
  String? album,
  int durationMs = 180000,
}) {
  return MediaStoreTrackDto(
    volumeName: volume,
    mediaStoreId: mediaId,
    contentUri: 'content://media/$volume/audio/media/$mediaId',
    title: title,
    artist: artist,
    album: album,
    durationMs: durationMs,
    mimeType: 'audio/mpeg',
    sizeBytes: 4000000,
  );
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('Library ordering and persistence', () {
    late AppDatabase db;
    late LibraryRepository libraryRepo;

    setUp(() {
      db = createTestDatabase();
      libraryRepo = LibraryRepository(db.libraryDao);
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'first scan creates deterministic initial order (title, artist, id)',
      () async {
        await libraryRepo.upsertScannedBatch([
          _input(10, title: 'Zebra', artist: 'B'),
          _input(11, title: 'Alpha', artist: 'C'),
          _input(12, title: 'Alpha', artist: 'A'),
          _input(13, title: 'Middle', artist: 'M'),
        ]);

        final ordered = await libraryRepo.getOrderedTracks();
        expect(ordered.map((t) => '${t.title}:${t.artist}').toList(), [
          'Alpha:A',
          'Alpha:C',
          'Middle:M',
          'Zebra:B',
        ]);
      },
    );

    test('newly discovered tracks append to the end without resetting manual order', () async {
      await libraryRepo.upsertScannedBatch([
        _input(1, title: 'A'),
        _input(2, title: 'B'),
        _input(3, title: 'C'),
      ]);

      // Move C (index 2) to top (index 0) -> [C, A, B].
      await libraryRepo.reorderLibrary(2, 0);
      expect(
        (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
        ['C', 'A', 'B'],
      );

      // Re-scan existing + newly discovered tracks ("AAA" would sort first if re-sorted).
      await libraryRepo.upsertScannedBatch([
        _input(1, title: 'A'),
        _input(2, title: 'B Updated'),
        _input(3, title: 'C'),
        _input(4, title: 'ZZZ New'),
        _input(5, title: 'AAA New'),
      ]);

      final afterRescan = await libraryRepo.getOrderedTracks();
      expect(afterRescan.map((t) => t.title).toList(), [
        'C',
        'A',
        'B Updated',
        'AAA New',
        'ZZZ New',
      ]);
    });

    test(
      'reorder handles both upward and downward index normalization',
      () async {
        expect(normalizeReorderIndex(0, 3, 4), 2); // downward
        expect(normalizeReorderIndex(3, 1, 4), 1); // upward

        await libraryRepo.upsertScannedBatch([
          _input(1, title: 'A'),
          _input(2, title: 'B'),
          _input(3, title: 'C'),
          _input(4, title: 'D'),
        ]);

        // Move index 0 ("A") downward past index 2 (Flutter newIndex = 3).
        await libraryRepo.reorderLibrary(0, 3);
        expect(
          (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
          ['B', 'C', 'A', 'D'],
        );

        // Move index 3 ("D") upward to index 1.
        await libraryRepo.reorderLibrary(3, 1);
        expect(
          (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
          ['B', 'D', 'C', 'A'],
        );
      },
    );

    test(
      'manual order survives closing and reopening SQLite database',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('nyro_db_test_');
        final dbFile = File('${tempDir.path}/nyro.sqlite');
        try {
          final db1 = AppDatabase(NativeDatabase(dbFile));
          final repo1 = LibraryRepository(db1.libraryDao);
          await repo1.upsertScannedBatch([
            _input(1, title: 'First'),
            _input(2, title: 'Second'),
            _input(3, title: 'Third'),
          ]);
          await repo1.reorderLibrary(2, 0); // [Third, First, Second]
          await db1.close();

          final db2 = AppDatabase(NativeDatabase(dbFile));
          final repo2 = LibraryRepository(db2.libraryDao);
          final reopened = await repo2.getOrderedTracks();
          expect(reopened.map((t) => t.title).toList(), [
            'Third',
            'First',
            'Second',
          ]);
          await db2.close();
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );

    test(
      'unavailable tracks preserve order and return to original slot',
      () async {
        final ids = await libraryRepo.upsertScannedBatch([
          _input(1, title: 'A'),
          _input(2, title: 'B'),
          _input(3, title: 'C'),
          _input(4, title: 'D'),
        ]);

        // Mark B unavailable via completed reconciliation observing A, C, D.
        await libraryRepo.reconcileUnavailableTracks({ids[0], ids[2], ids[3]});
        expect(
          (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
          ['A', 'C', 'D'],
        );

        // Reorder available tracks: move D (visible index 2) to visible index 0 -> [D, A, C].
        await libraryRepo.reorderLibrary(2, 0);
        expect(
          (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
          ['D', 'A', 'C'],
        );

        // Track B returns from removable storage -> stays in its original slot (index 1).
        await libraryRepo.upsertScannedBatch([_input(2, title: 'B')]);
        expect(
          (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
          ['D', 'B', 'A', 'C'],
        );
      },
    );
  });

  group('Playlists and strict order independence', () {
    late AppDatabase db;
    late LibraryRepository libraryRepo;
    late PlaylistRepository playlistRepo;
    late List<int> trackIds;

    setUp(() async {
      db = createTestDatabase();
      libraryRepo = LibraryRepository(db.libraryDao);
      playlistRepo = PlaylistRepository(db.playlistDao);
      trackIds = await libraryRepo.upsertScannedBatch([
        _input(1, title: 'Track 1'),
        _input(2, title: 'Track 2'),
        _input(3, title: 'Track 3'),
        _input(4, title: 'Track 4'),
      ]);
    });

    tearDown(() async {
      await db.close();
    });

    test(
      'creates trimmed playlist and rejects empty or whitespace names',
      () async {
        final created = await playlistRepo.createPlaylist('  Night Drive  ');
        expect(created.name, 'Night Drive');
        expect(
          created.id,
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
        final createdSecond = await playlistRepo.createPlaylist('Second');
        expect(createdSecond.id, isNot(created.id));

        await expectLater(
          () => playlistRepo.createPlaylist('   '),
          throwsA(isA<ValidationFailure>()),
        );
      },
    );

    test('renaming and deleting playlist never deletes tracks', () async {
      final pl = await playlistRepo.createPlaylist('Focus');
      await playlistRepo.addTracksToPlaylist(pl.id, trackIds);

      await playlistRepo.renamePlaylist(pl.id, 'Deep Focus');
      expect((await playlistRepo.getPlaylist(pl.id))?.name, 'Deep Focus');

      await playlistRepo.deletePlaylist(pl.id);
      expect(await playlistRepo.getPlaylist(pl.id), isNull);
      expect(await playlistRepo.getPlaylistTracks(pl.id), isEmpty);

      // Original tracks in library remain intact.
      final libraryTracks = await libraryRepo.getOrderedTracks();
      expect(libraryTracks.length, 4);
    });

    test(
      'prevents duplicate membership and removes only from target playlist',
      () async {
        final plA = await playlistRepo.createPlaylist('A');
        final plB = await playlistRepo.createPlaylist('B');

        final addedFirst = await playlistRepo.addTracksToPlaylist(plA.id, [
          trackIds[0],
          trackIds[1],
          trackIds[0],
        ]);
        expect(addedFirst, 2);

        final addedDup = await playlistRepo.addTracksToPlaylist(plA.id, [
          trackIds[0],
        ]);
        expect(addedDup, 0);

        await playlistRepo.addTracksToPlaylist(plB.id, [
          trackIds[0],
          trackIds[1],
        ]);
        await playlistRepo.removeTracksFromPlaylist(plA.id, [trackIds[0]]);

        expect(
          (await playlistRepo.getPlaylistTracks(plA.id))
              .map((e) => e.track.id)
              .toList(),
          [trackIds[1]],
        );
        expect(
          (await playlistRepo.getPlaylistTracks(plB.id))
              .map((e) => e.track.id)
              .toList(),
          [trackIds[0], trackIds[1]],
        );
        expect((await libraryRepo.getOrderedTracks()).length, 4);
      },
    );

    test('global library, playlist A, and playlist B maintain completely independent orders', () async {
      final plA = await playlistRepo.createPlaylist('Playlist A');
      final plB = await playlistRepo.createPlaylist('Playlist B');
      await playlistRepo.addTracksToPlaylist(plA.id, trackIds);
      await playlistRepo.addTracksToPlaylist(plB.id, trackIds);

      // Reorder Playlist A: [4, 1, 2, 3]
      await playlistRepo.reorderPlaylist(plA.id, 3, 0);
      // Reorder Playlist B: [2, 3, 1, 4]
      await playlistRepo.reorderPlaylist(plB.id, 0, 3);
      // Reorder Library: [1, 3, 4, 2]
      await libraryRepo.reorderLibrary(1, 4);

      expect((await libraryRepo.getOrderedTracks()).map((t) => t.id).toList(), [
        trackIds[0],
        trackIds[2],
        trackIds[3],
        trackIds[1],
      ]);
      expect(
        (await playlistRepo.getPlaylistTracks(plA.id))
            .map((e) => e.track.id)
            .toList(),
        [trackIds[3], trackIds[0], trackIds[1], trackIds[2]],
      );
      expect(
        (await playlistRepo.getPlaylistTracks(plB.id))
            .map((e) => e.track.id)
            .toList(),
        [trackIds[1], trackIds[2], trackIds[0], trackIds[3]],
      );
    });
  });

  group('ScanCoordinator reconciliation and error safety', () {
    late AppDatabase db;
    late LibraryRepository libraryRepo;
    late FakeMediaStoreClient fakeClient;
    late ScanCoordinator coordinator;

    setUp(() {
      db = createTestDatabase();
      libraryRepo = LibraryRepository(db.libraryDao);
      fakeClient = FakeMediaStoreClient(
        tracksByVolume: {
          'external_primary': [
            _dto(1, title: 'Song 1', artist: 'Artist 1'),
            _dto(2, title: 'Song 2', artist: 'Artist 2'),
            _dto(3, title: 'Song 3', artist: 'Artist 3'),
          ],
        },
      );
      coordinator = ScanCoordinator(
        mediaStoreClient: fakeClient,
        libraryRepository: libraryRepo,
      );
    });

    tearDown(() async {
      coordinator.dispose();
      fakeClient.dispose();
      await db.close();
    });

    test(
      'completed scan upserts metadata and marks missing tracks unavailable',
      () async {
        final first = await coordinator.scanLibrary();
        expect(first.phase, ScanPhase.completed);
        expect((await libraryRepo.getOrderedTracks()).length, 3);

        // Remove Song 2, update Song 1 metadata, add Song 4.
        fakeClient.tracksByVolume = {
          'external_primary': [
            _dto(1, title: 'Song 1 Remastered', artist: 'Artist 1'),
            _dto(3, title: 'Song 3', artist: 'Artist 3'),
            _dto(4, title: 'Song 4', artist: 'Artist 4'),
          ],
        };

        final second = await coordinator.scanLibrary();
        expect(second.phase, ScanPhase.completed);
        final available = await libraryRepo.getOrderedTracks();
        expect(available.map((t) => t.title).toList(), [
          'Song 1 Remastered',
          'Song 3',
          'Song 4',
        ]);
      },
    );

    test(
      'failed mid-scan never marks previously known tracks unavailable',
      () async {
        await coordinator.scanLibrary();
        expect((await libraryRepo.getOrderedTracks()).length, 3);

        // Simulate an interrupted scan on page 1.
        fakeClient.pageCallCount = 0;
        fakeClient.failOnPageCall = 1;
        final failed = await coordinator.scanLibrary();
        expect(failed.phase, ScanPhase.error);

        // All 3 previously discovered tracks remain available!
        expect((await libraryRepo.getOrderedTracks()).length, 3);
      },
    );

    test('skips observer scan when MediaStore change token is unchanged, and rescans when token changes, is null, or scan is manual', () async {
      fakeClient.changeToken = 'external_primary:v1:10';
      await coordinator.scanLibrary();
      expect(fakeClient.pageCallCount, 1);

      // Unchanged token skips observer-triggered scan.
      await coordinator.scanLibrary(silentIfNoPermission: true);
      expect(fakeClient.pageCallCount, 1);

      // Manual scan always runs even when token is unchanged.
      await coordinator.scanLibrary();
      expect(fakeClient.pageCallCount, 2);

      // Changed token triggers observer scan.
      fakeClient.changeToken = 'external_primary:v1:11';
      await coordinator.scanLibrary(silentIfNoPermission: true);
      expect(fakeClient.pageCallCount, 3);

      // Null token (API <= 29 fallback) always runs observer scan.
      fakeClient.changeToken = null;
      await coordinator.scanLibrary(silentIfNoPermission: true);
      expect(fakeClient.pageCallCount, 4);
    });
  });

  group('Playback state persistence and 10k-track scale check', () {
    late AppDatabase db;

    setUp(() {
      db = createTestDatabase();
    });

    tearDown(() async {
      await db.close();
    });

    test('saves and clamps playback resume state cleanly', () async {
      final libraryRepo = LibraryRepository(db.libraryDao);
      final playbackRepo = PlaybackRepository(db.playbackStateDao);
      final ids = await libraryRepo.upsertScannedBatch([
        _input(1, title: 'Resume Me'),
      ]);

      await playbackRepo.saveState(
        currentTrackId: ids.first,
        context: const PlaybackContext.playlist(playlistId: 'pl-1'),
        positionMs: 42500,
        speed: 3.5, // should clamp to 3.0
        repeatMode: PlaybackRepeatMode.all,
        shuffleEnabled: true,
      );

      final loaded = await playbackRepo.loadState();
      expect(loaded, isNotNull);
      expect(loaded!.currentTrackId, ids.first);
      expect(loaded.contextType, PlaybackContextType.playlist);
      expect(loaded.contextId, 'pl-1');
      expect(loaded.positionMs, 42500);
      expect(loaded.speed, 3.0);
      expect(loaded.repeatMode, PlaybackRepeatMode.all);
      expect(loaded.shuffleEnabled, isTrue);
    });

    test(
      'handles 10,000 generated track rows for scan, query, and reorder',
      () async {
        final libraryRepo = LibraryRepository(db.libraryDao);
        const total = 10000;
        const batchSize = 500;

        for (var start = 0; start < total; start += batchSize) {
          final batch = [
            for (var i = start; i < start + batchSize; i++)
              _input(
                i + 1,
                title: 'Track ${i.toString().padLeft(5, '0')}',
                artist: 'Artist ${i % 100}',
                album: 'Album ${i % 50}',
              ),
          ];
          await libraryRepo.upsertScannedBatch(batch);
        }

        final all = await libraryRepo.getOrderedTracks();
        expect(all.length, total);
        expect(all.first.title, 'Track 00000');
        expect(all.last.title, 'Track 09999');

        // Reorder last track to top across 10,000 rows.
        await libraryRepo.reorderLibrary(total - 1, 0);
        final afterReorder = await libraryRepo.getOrderedTracks();
        expect(afterReorder.first.title, 'Track 09999');
        expect(afterReorder[1].title, 'Track 00000');
      },
    );
  });

  group('Minimum duration filter (< 2 min) and Favorites playlist', () {
    late AppDatabase db;
    late LibraryRepository libraryRepo;
    late PlaylistRepository playlistRepo;

    setUp(() {
      db = createTestDatabase();
      libraryRepo = LibraryRepository(db.libraryDao);
      playlistRepo = PlaylistRepository(db.playlistDao);
    });

    tearDown(() async {
      await db.close();
    });

    test('excludes tracks < 2 min automatically and allows any track >= 2 min (no upper limit)', () async {
      final ids = await libraryRepo.upsertScannedBatch([
        _input(1, title: 'Short Clip', durationMs: 90 * 1000), // 1:30
        _input(2, title: 'Exact Two Min', durationMs: 120 * 1000), // 2:00
        _input(3, title: 'Normal Song', durationMs: 210 * 1000), // 3:30
        _input(4, title: 'Long Mix', durationMs: 7200 * 1000), // 2 hours
      ]);

      final visible = await libraryRepo.getOrderedTracks();
      expect(visible.map((t) => t.title).toList(), [
        'Exact Two Min',
        'Long Mix',
        'Normal Song',
      ]);

      final filtered = await libraryRepo.watchDurationFilteredTracks().first;
      expect(filtered.map((t) => t.title).toList(), ['Short Clip']);

      // User manually includes Short Clip.
      await libraryRepo.setTrackUserIncluded(ids[0], true);

      final afterInclude = await libraryRepo.getOrderedTracks();
      expect(afterInclude.length, 4);
      expect(afterInclude.map((t) => t.title), contains('Short Clip'));

      // Rescanning preserves userIncluded flag.
      await libraryRepo.upsertScannedBatch([
        _input(1, title: 'Short Clip Updated', durationMs: 90 * 1000),
      ]);
      final afterRescan = await libraryRepo.getOrderedTracks();
      expect(afterRescan.map((t) => t.title), contains('Short Clip Updated'));
    });

    test('reordering visible library tracks does not corrupt order when filtered tracks exist', () async {
      await libraryRepo.upsertScannedBatch([
        _input(1, title: 'A Song', durationMs: 180 * 1000),
        _input(2, title: 'B Short', durationMs: 45 * 1000),
        _input(3, title: 'C Song', durationMs: 200 * 1000),
        _input(4, title: 'D Song', durationMs: 240 * 1000),
      ]);

      expect(
        (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
        ['A Song', 'C Song', 'D Song'],
      );

      await libraryRepo.reorderLibrary(2, 0); // Move D Song to top
      expect(
        (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
        ['D Song', 'A Song', 'C Song'],
      );
    });

    test(
      'favorites toggle auto-creates Favorites playlist with independent order',
      () async {
        final ids = await libraryRepo.upsertScannedBatch([
          _input(1, title: 'Alpha'),
          _input(2, title: 'Beta'),
        ]);

        final addedFirst = await playlistRepo.toggleFavoriteTrack(ids[0]);
        expect(addedFirst, isTrue);

        final addedSecond = await playlistRepo.toggleFavoriteTrack(ids[1]);
        expect(addedSecond, isTrue);

        final favPlaylist = await playlistRepo.getPlaylist('favorites');
        expect(favPlaylist?.name, 'Favorites');
        final favTracks = await playlistRepo.getPlaylistTracks('favorites');
        expect(favTracks.map((e) => e.track.id).toList(), [ids[0], ids[1]]);

        // Reorder Favorites: does not change Library order.
        await playlistRepo.reorderPlaylist('favorites', 1, 0);
        expect(
          (await playlistRepo.getPlaylistTracks('favorites'))
              .map((e) => e.track.id)
              .toList(),
          [ids[1], ids[0]],
        );
        expect(
          (await libraryRepo.getOrderedTracks()).map((t) => t.id).toList(),
          [ids[0], ids[1]],
        );

        // Toggle off removes from Favorites.
        final stillFavorite = await playlistRepo.toggleFavoriteTrack(ids[0]);
        expect(stillFavorite, isFalse);
        final favIds = await playlistRepo.watchFavoriteTrackIds().first;
        expect(favIds, {ids[1]});
      },
    );

    test(
      'rename song persists across MediaStore rescans and rejects blank names',
      () async {
        final ids = await libraryRepo.upsertScannedBatch([
          _input(1, title: 'Original Name'),
        ]);

        await expectLater(
          () => libraryRepo.renameTrack(ids[0], '   '),
          throwsA(isA<ValidationFailure>()),
        );

        final renamed = await libraryRepo.renameTrack(
          ids[0],
          '  Custom Song  ',
        );
        expect(renamed?.title, 'Custom Song');
        expect(renamed?.hasCustomTitle, isTrue);

        // Rescanning the same MediaStore track must preserve custom renamed title.
        await libraryRepo.upsertScannedBatch([
          _input(1, title: 'Original Name'),
        ]);
        final tracks = await libraryRepo.getOrderedTracks();
        expect(tracks.single.title, 'Custom Song');
      },
    );

    test('delete from library hides track from main library across rescans while keeping it in playlists', () async {
      final ids = await libraryRepo.upsertScannedBatch([
        _input(1, title: 'Keep Me'),
        _input(2, title: 'Playlist Only'),
      ]);
      final playlist = await playlistRepo.createPlaylist('Chill');
      await playlistRepo.addTracksToPlaylist(playlist.id, ids);

      await libraryRepo.deleteTrackFromLibrary(ids[1]);

      expect(
        (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
        ['Keep Me'],
      );
      expect(
        (await libraryRepo.watchDurationFilteredTracks().first)
            .map((t) => t.title)
            .toList(),
        ['Playlist Only'],
      );
      final playlistItems = await playlistRepo.getPlaylistTracks(playlist.id);
      expect(playlistItems.map((e) => e.track.title).toList(), [
        'Keep Me',
        'Playlist Only',
      ]);
      expect(playlistItems[1].track.isAvailable, isTrue);

      // Rescan still sees the audio file on device, yet keeps it hidden from main library
      // and intact inside playlists.
      await libraryRepo.upsertScannedBatch([
        _input(1, title: 'Keep Me'),
        _input(2, title: 'Playlist Only'),
      ]);
      expect(
        (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
        ['Keep Me'],
      );
      expect(
        (await libraryRepo.watchDurationFilteredTracks().first)
            .map((t) => t.title)
            .toList(),
        ['Playlist Only'],
      );
      expect(
        (await playlistRepo.getPlaylistTracks(playlist.id))
            .map((e) => e.track.title)
            .toList(),
        ['Keep Me', 'Playlist Only'],
      );

      // Re-adding from Filtered tracks restores it to main library.
      await libraryRepo.setTrackUserIncluded(ids[1], true);
      expect(
        (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
        ['Keep Me', 'Playlist Only'],
      );
      expect(await libraryRepo.watchDurationFilteredTracks().first, isEmpty);
    });

    test(
      'persisted library sort mode survives closing and reopening database',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('nyro_pref_');
        final dbFile = File('${tempDir.path}/nyro.sqlite');
        try {
          final db1 = AppDatabase(NativeDatabase(dbFile));
          final repo1 = LibraryRepository(db1.libraryDao);
          expect(await repo1.getLibrarySortMode(), isNull);
          await repo1.setLibrarySortMode(LibrarySortMode.manual);
          await db1.close();

          final db2 = AppDatabase(NativeDatabase(dbFile));
          final repo2 = LibraryRepository(db2.libraryDao);
          expect(await repo2.getLibrarySortMode(), LibrarySortMode.manual);
          await db2.close();
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );

    test(
      'delete permanently removes track row and renormalizes playlists',
      () async {
        final ids = await libraryRepo.upsertScannedBatch([
          _input(1, title: 'First'),
          _input(2, title: 'Delete Device'),
          _input(3, title: 'Third'),
        ]);
        final playlist = await playlistRepo.createPlaylist('Mix');
        await playlistRepo.addTracksToPlaylist(playlist.id, ids);

        await libraryRepo.deleteTrackPermanently(ids[1]);

        expect(await libraryRepo.getTrackById(ids[1]), isNull);
        expect(
          (await libraryRepo.getOrderedTracks()).map((t) => t.title).toList(),
          ['First', 'Third'],
        );
        final plItems = await playlistRepo.getPlaylistTracks(playlist.id);
        expect(plItems.map((e) => e.track.title).toList(), ['First', 'Third']);
        expect(plItems.map((e) => e.position).toList(), [0, 1]);
      },
    );

    test(
      'search escapes literal SQL LIKE wildcards (%, _, backslash) accurately',
      () async {
        await libraryRepo.upsertScannedBatch([
          _input(1, title: '100% Pure Energy'),
          _input(2, title: '1000 Pure Energy'),
          _input(3, title: 'under_score_mix'),
          _input(4, title: 'underXscoreXmix'),
        ]);

        final pctMatches = await libraryRepo.watchSearchTracks('100%').first;
        expect(pctMatches.map((t) => t.title).toList(), ['100% Pure Energy']);

        final underscoreMatches = await libraryRepo
            .watchSearchTracks('under_score')
            .first;
        expect(underscoreMatches.map((t) => t.title).toList(), [
          'under_score_mix',
        ]);
      },
    );

    test('upsertScannedBatch deduplicates intra-batch collisions and hasAnyVisibleTrack reflects visibility', () async {
      expect(await libraryRepo.hasAnyVisibleTrack(), isFalse);

      final ids = await libraryRepo.upsertScannedBatch([
        _input(7, title: 'Original'),
        _input(7, title: 'Updated Same Batch'),
      ]);

      expect(ids, hasLength(1));
      expect(await libraryRepo.hasAnyVisibleTrack(), isTrue);
      final ordered = await libraryRepo.getOrderedTracks();
      expect(ordered.map((t) => t.title).toList(), ['Updated Same Batch']);
    });
  });
}
