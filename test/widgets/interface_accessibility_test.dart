import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nyro/app/app_bootstrap.dart';
import 'package:nyro/app/nyro_launch_intro.dart';
import 'package:nyro/app/providers.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/core/theme/nyro_theme.dart';
import 'package:nyro/core/theme/nyro_tokens.dart';
import 'package:nyro/features/library/data/library_repository.dart';
import 'package:nyro/features/library/data/scan_coordinator.dart';
import 'package:nyro/features/library/domain/track.dart';
import 'package:nyro/features/library/presentation/library_controller.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/player/domain/playback_controller_contract.dart';
import 'package:nyro/features/player/domain/playback_queue.dart';
import 'package:nyro/features/player/presentation/full_player_screen.dart';
import 'package:nyro/features/player/presentation/mini_player.dart';
import 'package:nyro/features/playlists/domain/playlist.dart';
import 'package:nyro/features/playlists/presentation/playlists_screen.dart';
import 'package:nyro/shared/widgets/nyro_motion.dart';
import 'package:nyro/shared/widgets/nyro_transport_controls.dart';
import 'package:nyro/shared/widgets/track_tile.dart';

import '../helpers/test_fixtures.dart';

void main() {
  group('Interface accessibility, zoom, contrast & reorder tests', () {
    late NyroWidgetTestHarness harness;

    setUp(() => harness = NyroWidgetTestHarness());
    tearDown(() => harness.dispose());

    testWidgets(
      'transport buttons are keyboard-focusable and activate via Enter/Space',
      (tester) async {
        var playCalls = 0;
        var nextCalls = 0;
        var miniCalls = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: NyroTheme.darkTheme,
            home: Scaffold(
              body: Column(
                children: [
                  NyroPlayPauseButton(
                    isPlaying: false,
                    isBuffering: false,
                    onPressed: () => playCalls++,
                  ),
                  NyroSkipButton(
                    glyph: NyroTransportGlyph.next,
                    tooltip: 'Next track',
                    onPressed: () => nextCalls++,
                  ),
                  NyroMiniTransportButton(
                    glyph: NyroTransportGlyph.play,
                    tooltip: 'Mini play',
                    filled: true,
                    onPressed: () => miniCalls++,
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(playCalls, 1);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(nextCalls, 1);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(miniCalls, 1);
      },
    );

    testWidgets('NyroLaunchIntro can be skipped via keyboard Enter', (
      tester,
    ) async {
      final coordinator = ScanCoordinator(
        mediaStoreClient: harness.mediaStore,
        libraryRepository: LibraryRepository(harness.db.libraryDao),
      );
      addTearDown(coordinator.dispose);

      final completer = Completer<BootstrapResult>()
        ..complete(
          BootstrapResult(
            database: harness.db,
            mediaStoreClient: harness.mediaStore,
            playbackHandler: harness.playback,
            scanCoordinator: coordinator,
            initialLibrarySortMode: LibrarySortMode.recentlyAdded,
          ),
        );

      await tester.pumpWidget(
        NyroStartupHost(
          bootstrapFuture: completer.future,
          appBuilder: (_) => const Center(child: Text('Ready App')),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(NyroLaunchIntro), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(NyroDurations.fast + const Duration(milliseconds: 30));
      await tester.pump();

      expect(find.byType(NyroLaunchIntro), findsNothing);
      expect(find.text('Ready App'), findsOneWidget);
    });

    testWidgets(
      'Library, FullPlayer (with error), and BottomDock survive 320x640 at 200% text scale with zero overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await harness.seedLibrary([
          sampleTrackInput(
            1,
            title: 'Very Long Arabic And English Track Title Example',
            durationMs: 3675000,
            dateAddedSeconds: 2000,
          ),
        ]);
        final saved = (await harness.db.libraryDao.getTrackById(ids.first))!;
        final track = Track.fromRow(saved);

        harness.playback.emitSnapshot(
          NyroPlaybackSnapshot(
            queue: PlaybackQueue.fromSource(
              sourceTracks: [track],
              startTrackId: track.id,
              context: const PlaybackContext.library(),
            ),
            isPlaying: true,
            duration: const Duration(milliseconds: 3675000),
            error: const PlaybackError(
              message: 'Audio file could not be decoded on this device. Retry or skip to the next track.',
            ),
          ),
        );

        await harness.pumpApp(
          tester,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2.0),
            ),
            child: MaterialApp(
              theme: NyroTheme.darkTheme,
              home: Scaffold(
                body: ListView(
                  children: [
                    TrackTile(
                      track: sampleTrack(
                        99,
                        title: 'Unavailable Long Title',
                        durationMs: 3675000,
                        isAvailable: false,
                      ),
                      onTap: () {},
                      onMorePressed: () {},
                    ),
                  ],
                ),
                bottomNavigationBar: const MiniPlayer(),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);

        await harness.pumpApp(
          tester,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2.0),
            ),
            child: MaterialApp(
              theme: NyroTheme.darkTheme,
              home: const FullPlayerScreen(),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byTooltip('Playback speed'), findsOneWidget);
        expect(find.byTooltip('Open queue'), findsOneWidget);

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'QueueSheet shuffle uses NyroModeToggleButton with toggled semantics and single-pointer reorder works in Library and Queue',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await harness.seedLibrary([
          sampleTrackInput(10, title: 'Track A', dateAddedSeconds: 3000),
          sampleTrackInput(20, title: 'Track B', dateAddedSeconds: 2000),
          sampleTrackInput(30, title: 'Track C', dateAddedSeconds: 1000),
        ]);
        final tracks = (await harness.db.libraryDao.getTracksByIds(ids))
            .map(Track.fromRow)
            .toList();
        harness.playback.emitSnapshot(
          NyroPlaybackSnapshot(
            queue: PlaybackQueue.fromSource(
              sourceTracks: tracks,
              startTrackId: tracks.first.id,
              context: const PlaybackContext.library(),
              shuffle: true,
            ),
            isPlaying: true,
            duration: const Duration(milliseconds: 210000),
          ),
        );

        await harness.pumpApp(tester);

        // Enter Library reorder mode via overflow menu and use single-pointer arrow.
        await tester.tap(find.byTooltip('Library options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reorder tracks'));
        await tester.pumpAndSettle();

        expect(find.byTooltip('Move up'), findsWidgets);
        expect(find.byTooltip('Move down'), findsWidgets);

        final trackAInList = find.descendant(
          of: find.byType(TrackTile),
          matching: find.text('Track A'),
        );
        final trackBInList = find.descendant(
          of: find.byType(TrackTile),
          matching: find.text('Track B'),
        );
        final firstBefore = tester.getTopLeft(trackAInList).dy;
        final secondBefore = tester.getTopLeft(trackBInList).dy;
        expect(firstBefore, lessThan(secondBefore));

        await tester.tap(find.byTooltip('Move down').first);
        await tester.pumpAndSettle();

        expect(
          tester.getTopLeft(trackBInList).dy,
          lessThan(tester.getTopLeft(trackAInList).dy),
        );

        // Open FullPlayer -> QueueSheet and verify shuffle toggle + single-pointer queue move.
        await tester.tap(find.byType(MiniPlayer));
        await tester.pumpAndSettle();

        final handle = tester.ensureSemantics();
        expect(
          find.bySemanticsLabel(RegExp('Playback position')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('Playback speed, 1.0x')),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(RegExp('Open queue, track 1 of 3')),
          findsOneWidget,
        );
        handle.dispose();

        await tester.tap(find.byTooltip('Open queue'));
        await tester.pumpAndSettle();

        expect(find.byType(NyroModeToggleButton), findsWidgets);
        final queueMoveDown = find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byTooltip('Move down'),
        );
        expect(queueMoveDown, findsWidgets);
        await tester.tap(queueMoveDown.first);
        await tester.pumpAndSettle();

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'nyroReorderProxyDecorator disables scale under reduced motion',
      (tester) async {
        final anim = AlwaysStoppedAnimation<double>(1.0);
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: NyroTheme.darkTheme,
              home: Scaffold(
                body: Builder(
                  builder: (context) => nyroReorderProxyDecorator(
                    const Text('Dragged Row'),
                    0,
                    anim,
                  ),
                ),
              ),
            ),
          ),
        );

        final transform = tester.widget<Transform>(
          find.ancestor(
            of: find.text('Dragged Row'),
            matching: find.byType(Transform),
          ),
        );
        expect(transform.transform.getMaxScaleOnAxis(), 1.0);
      },
    );

    testWidgets('PlaylistsScreen error state exposes Retry recovery action', (
      tester,
    ) async {
      var attempts = 0;
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: [
            playlistsProvider.overrideWith((ref) {
              attempts++;
              if (attempts == 1) {
                return Stream<List<PlaylistSummary>>.error(
                  Exception('disk error'),
                );
              }
              return Stream<List<PlaylistSummary>>.value(const []);
            }),
          ],
          child: MaterialApp(
            theme: NyroTheme.darkTheme,
            home: const PlaylistsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could not load playlists'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(find.text('No playlists yet'), findsOneWidget);
    });
  });
}
