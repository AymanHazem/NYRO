import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nyro/app/app_bootstrap.dart';
import 'package:nyro/app/nyro_launch_intro.dart';
import 'package:nyro/app/nyro_startup_host.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/theme/nyro_tokens.dart';
import 'package:nyro/features/library/data/library_repository.dart';
import 'package:nyro/features/library/data/scan_coordinator.dart';
import 'package:nyro/features/library/presentation/library_controller.dart';
import 'package:nyro/features/player/data/music_audio_handler.dart';
import 'package:nyro/features/player/data/playback_repository.dart';
import 'package:nyro/features/playlists/data/playlist_repository.dart';

import '../helpers/test_fakes.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('NyroStartupHost & NyroLaunchIntro', () {
    late AppDatabase db;
    late FakeMediaStoreClient mediaStore;
    late MusicAudioHandler playback;
    late ScanCoordinator scanCoordinator;

    BootstrapResult createBootstrap() {
      return BootstrapResult(
        database: db,
        mediaStoreClient: mediaStore,
        playbackHandler: playback,
        scanCoordinator: scanCoordinator,
        initialLibrarySortMode: LibrarySortMode.recentlyAdded,
      );
    }

    setUp(() {
      db = createTestDatabase();
      mediaStore = FakeMediaStoreClient();
      playback = MusicAudioHandler(
        playbackRepository: PlaybackRepository(db.playbackStateDao),
        libraryRepository: LibraryRepository(db.libraryDao),
        playlistRepository: PlaylistRepository(db.playlistDao),
        mediaStoreClient: mediaStore,
        engine: FakeAudioEngine(),
      );
      scanCoordinator = ScanCoordinator(
        mediaStoreClient: mediaStore,
        libraryRepository: LibraryRepository(db.libraryDao),
      );
    });

    tearDown(() async {
      scanCoordinator.dispose();
      await playback.disposeHandler();
      mediaStore.dispose();
      await db.close();
    });

    testWidgets(
      'waits for bootstrap and warmup frames, plays full intro without remounting app, and dismisses cleanly',
      (tester) async {
        final completer = Completer<BootstrapResult>();
        var mountCount = 0;

        await tester.pumpWidget(
          NyroStartupHost(
            bootstrapFuture: completer.future,
            appBuilder: (_) => _MountCounter(
              onMount: () => mountCount++,
              child: const Center(child: Text('Library Ready')),
            ),
          ),
        );

        // Before bootstrap completes, intro holds dark canvas without starting.
        expect(find.byType(NyroLaunchIntro), findsOneWidget);
        expect(find.text('Library Ready'), findsNothing);

        // Even after a long bootstrap delay, intro has not burned its timeline.
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(NyroLaunchIntro), findsOneWidget);

        // Bootstrap completes -> app mounts underneath -> warmup frames fire.
        completer.complete(createBootstrap());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 16));

        expect(find.text('Library Ready'), findsOneWidget);
        expect(mountCount, 1);

        // Mid-animation: intro is still visibly playing its full 950ms sweep.
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(NyroLaunchIntro), findsOneWidget);

        // Let draw + exit finish.
        await tester.pumpAndSettle();

        expect(find.byType(NyroLaunchIntro), findsNothing);
        expect(find.text('Library Ready'), findsOneWidget);
        // App was never unmounted/remounted when overlay dismissed.
        expect(mountCount, 1);
      },
    );

    testWidgets('tap skips intro immediately once app is mounted', (
      tester,
    ) async {
      final completer = Completer<BootstrapResult>()
        ..complete(createBootstrap());

      await tester.pumpWidget(
        NyroStartupHost(
          bootstrapFuture: completer.future,
          appBuilder: (_) => const Center(child: Text('Interactive Library')),
        ),
      );
      // Let bootstrap + warmup frames start the intro.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byType(NyroLaunchIntro), findsOneWidget);

      await tester.tap(find.byType(NyroLaunchIntro));
      // Start fast 150ms exit fade, advance past it, flush dismissal.
      await tester.pump();
      await tester.pump(NyroDurations.fast + const Duration(milliseconds: 30));
      await tester.pump();

      expect(find.byType(NyroLaunchIntro), findsNothing);
      expect(find.text('Interactive Library'), findsOneWidget);
    });

    testWidgets('respects reduced motion by skipping sweep animation', (
      tester,
    ) async {
      final completer = Completer<BootstrapResult>()
        ..complete(createBootstrap());

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: NyroStartupHost(
            bootstrapFuture: completer.future,
            appBuilder: (_) => const Center(child: Text('Reduced Motion App')),
          ),
        ),
      );
      // Let bootstrap + warmup frames trigger reduced-motion exit fade.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump();

      // Exits after only the short fade duration without waiting for launchIntro.
      await tester.pump(NyroDurations.fast + const Duration(milliseconds: 30));
      await tester.pump();
      expect(find.byType(NyroLaunchIntro), findsNothing);
      expect(find.text('Reduced Motion App'), findsOneWidget);
    });
  });
}

class _MountCounter extends StatefulWidget {
  const _MountCounter({required this.onMount, required this.child});

  final VoidCallback onMount;
  final Widget child;

  @override
  State<_MountCounter> createState() => _MountCounterState();
}

class _MountCounterState extends State<_MountCounter> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
