import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nyro/app/app.dart';
import 'package:nyro/app/providers.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/database/daos/library_dao.dart';
import 'package:nyro/core/theme/nyro_theme.dart';
import 'package:nyro/features/library/data/library_repository.dart';
import 'package:nyro/features/library/data/scan_coordinator.dart';
import 'package:nyro/features/library/domain/track.dart';

import 'test_fakes.dart';

UpsertTrackInput sampleTrackInput(
  int mediaId, {
  String volume = 'external_primary',
  String? title,
  String? artist,
  String? album,
  int? durationMs = 210000,
  int? dateAddedSeconds,
}) {
  return UpsertTrackInput(
    volumeName: volume,
    mediaStoreId: mediaId,
    contentUri: 'content://media/$volume/audio/media/$mediaId',
    title: title,
    artist: artist,
    album: album,
    durationMs: durationMs,
    dateAddedSeconds: dateAddedSeconds,
  );
}

Track sampleTrack(
  int id, {
  String? title,
  String? artist = 'Aether',
  String? album = 'Obsidian',
  int? durationMs = 210000,
  bool isAvailable = true,
}) {
  return Track(
    id: id,
    volumeName: 'external_primary',
    mediaStoreId: id,
    contentUri: 'content://media/external/audio/media/$id',
    title: title ?? 'Track $id',
    artist: artist,
    album: album,
    durationMs: durationMs,
    isAvailable: isAvailable,
    createdAtMs: id,
    updatedAtMs: id,
  );
}

/// Manages lifecycle and teardown for NYRO widget tests, ensuring every
/// [ScanCoordinator], [FakePlaybackController], [FakeMediaStoreClient], and
/// [AppDatabase] is disposed cleanly without leaking timers or streams.
class NyroWidgetTestHarness {
  NyroWidgetTestHarness()
    : db = createTestDatabase(),
      mediaStore = FakeMediaStoreClient(),
      playback = FakePlaybackController();

  final AppDatabase db;
  final FakeMediaStoreClient mediaStore;
  final FakePlaybackController playback;
  final List<ScanCoordinator> _coordinators = [];

  Future<List<int>> seedLibrary(List<UpsertTrackInput> items) async {
    final ids = await db.libraryDao.upsertScannedBatch(items);
    await db.libraryDao.reconcileUnavailableTracks(ids.toSet());
    return ids;
  }

  Widget buildApp({Widget? child, Widget? home}) {
    final coordinator = ScanCoordinator(
      mediaStoreClient: mediaStore,
      libraryRepository: LibraryRepository(db.libraryDao),
    );
    _coordinators.add(coordinator);

    final resolvedChild =
        child ??
        (home != null
            ? MaterialApp(theme: NyroTheme.darkTheme, home: home)
            : const NyroApp());

    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        mediaStoreClientProvider.overrideWithValue(mediaStore),
        playbackHandlerProvider.overrideWithValue(playback),
        scanCoordinatorProvider.overrideWithValue(coordinator),
      ],
      child: resolvedChild,
    );
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    Widget? child,
    Widget? home,
  }) async {
    await tester.pumpWidget(buildApp(child: child, home: home));
    await tester.pumpAndSettle();
  }

  Future<void> drainTimers(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
  }

  Future<void> dispose() async {
    for (final coordinator in _coordinators) {
      coordinator.dispose();
    }
    _coordinators.clear();
    playback.dispose();
    mediaStore.dispose();
    await db.close();
  }
}
