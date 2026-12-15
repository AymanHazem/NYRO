import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/features/library/domain/track.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/player/domain/playback_controller_contract.dart';
import 'package:nyro/features/player/domain/playback_queue.dart';
import 'package:nyro/features/player/presentation/full_player_screen.dart';
import 'package:nyro/features/player/presentation/mini_player.dart';
import 'package:nyro/features/settings/presentation/settings_screen.dart';
import 'package:nyro/shared/widgets/artwork_thumbnail.dart';
import 'package:nyro/shared/widgets/nyro_motion.dart';
import 'package:nyro/shared/widgets/nyro_transport_controls.dart';

import '../helpers/test_fixtures.dart';

void main() {
  group('Player, queue & settings widget tests', () {
    late NyroWidgetTestHarness harness;

    setUp(() => harness = NyroWidgetTestHarness());
    tearDown(() => harness.dispose());

    testWidgets(
      'mini-player and full-player share playback state and control states',
      (tester) async {
        final track = sampleTrack(1, title: 'Nocturne');
        harness.playback.emitSnapshot(
          NyroPlaybackSnapshot(
            queue: PlaybackQueue.fromSource(
              sourceTracks: [track],
              startTrackId: 1,
              context: const PlaybackContext.library(),
            ),
            isPlaying: true,
            speed: 1.25,
            duration: const Duration(milliseconds: 210000),
          ),
        );

        await harness.pumpApp(
          tester,
          home: const Scaffold(bottomNavigationBar: MiniPlayer()),
        );

        expect(find.text('Nocturne'), findsOneWidget);
        expect(find.text('Aether'), findsNothing);
        expect(find.text('3:30'), findsOneWidget);
        expect(find.byTooltip('Pause'), findsOneWidget);

        await tester.tap(find.byTooltip('Pause'));
        await tester.pumpAndSettle();
        expect(harness.playback.currentSnapshot.isPlaying, isFalse);
        expect(find.byTooltip('Play'), findsOneWidget);

        await harness.pumpApp(tester, home: const FullPlayerScreen());

        expect(find.text('Nocturne'), findsOneWidget);
        expect(find.textContaining('Aether'), findsNothing);
        expect(find.text('1.25x'), findsOneWidget);
        final nextButton = tester.widget<NyroSkipButton>(
          find.ancestor(
            of: find.byTooltip('Next track'),
            matching: find.byType(NyroSkipButton),
          ),
        );
        expect(nextButton.onPressed, isNull);
        await harness.drainTimers(tester);
      },
    );

    testWidgets('settings screen enforces dark-only with no theme toggle', (
      tester,
    ) async {
      await harness.pumpApp(tester, home: const SettingsScreen());

      expect(find.text('Settings'), findsOneWidget);
      expect(find.textContaining('Light mode'), findsNothing);
      expect(find.textContaining('Dark mode'), findsNothing);
      expect(find.text('Rescan music'), findsOneWidget);
      expect(find.text('Filtered tracks'), findsOneWidget);
      expect(
        find.text('Below 2 minutes or removed from library'),
        findsOneWidget,
      );
      expect(find.text('Minimum duration filter (2 min)'), findsNothing);
      expect(find.text('Rescan MediaStore library'), findsNothing);
      expect(find.text('Indexed local tracks'), findsNothing);
      expect(find.text('Playback preferences'), findsNothing);
      await harness.drainTimers(tester);
    });

    testWidgets(
      'speed picker only exposes 1x to 3x in 0.25 steps and resets to 1x on next track',
      (tester) async {
        final track1 = sampleTrack(1, title: 'First Song');
        final track2 = sampleTrack(2, title: 'Second Song', durationMs: 220000);
        harness.playback.emitSnapshot(
          NyroPlaybackSnapshot(
            queue: PlaybackQueue.fromSource(
              sourceTracks: [track1, track2],
              startTrackId: 1,
              context: const PlaybackContext.library(),
            ),
            isPlaying: true,
            speed: 1.0,
            duration: const Duration(milliseconds: 210000),
          ),
        );

        await harness.pumpApp(tester, home: const FullPlayerScreen());

        await tester.ensureVisible(find.text('1.0x'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('1.0x'));
        await tester.pumpAndSettle();

        for (final label in [
          '1.0x',
          '1.25x',
          '1.5x',
          '1.75x',
          '2.0x',
          '2.25x',
          '2.5x',
          '2.75x',
          '3.0x',
        ]) {
          expect(find.widgetWithText(ChoiceChip, label), findsOneWidget);
        }
        expect(find.widgetWithText(ChoiceChip, '0.5x'), findsNothing);
        expect(find.widgetWithText(ChoiceChip, '0.75x'), findsNothing);

        await tester.tap(find.widgetWithText(ChoiceChip, '2.0x'));
        await tester.pumpAndSettle();
        expect(harness.playback.currentSnapshot.speed, 2.0);

        Navigator.of(tester.element(find.text('Playback speed'))).pop();
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byTooltip('Next track'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Next track'));
        await tester.pumpAndSettle();
        expect(harness.playback.currentSnapshot.currentTrack?.id, 2);
        expect(harness.playback.currentSnapshot.speed, 1.0);

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'full player keeps favorite heart toggle and adds song to Favorites',
      (tester) async {
        final ids = await harness.db.libraryDao.upsertScannedBatch([
          sampleTrackInput(
            201,
            title: 'Starlight',
            artist: 'Nova',
            album: 'Orbit',
          ),
        ]);
        final saved = (await harness.db.libraryDao.getTrackById(ids.first))!;
        harness.playback.emitSnapshot(
          NyroPlaybackSnapshot(
            queue: PlaybackQueue.fromSource(
              sourceTracks: [Track.fromRow(saved)],
              startTrackId: saved.id,
              context: const PlaybackContext.library(),
            ),
            isPlaying: true,
            duration: const Duration(milliseconds: 210000),
          ),
        );

        await harness.pumpApp(tester, home: const FullPlayerScreen());

        expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
        await tester.tap(find.byIcon(Icons.favorite_border_rounded));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
        final favTracks = await harness.db.playlistDao.getPlaylistTracks(
          'favorites',
        );
        expect(favTracks.map((e) => e.track.title).toList(), ['Starlight']);
        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'queue has no standalone navigation tab and opens inline sheet from full player without redirecting',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await harness.seedLibrary([
          sampleTrackInput(
            701,
            title: 'Current Song',
            artist: 'Hidden Artist',
            durationMs: 185000,
            dateAddedSeconds: 3000,
          ),
          sampleTrackInput(
            702,
            title: 'Next Song',
            artist: 'Hidden Artist',
            durationMs: 240000,
            dateAddedSeconds: 2000,
          ),
          sampleTrackInput(
            703,
            title: 'Third Song',
            artist: 'Hidden Artist',
            durationMs: 195000,
            dateAddedSeconds: 1000,
          ),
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
            ),
            isPlaying: true,
            duration: const Duration(milliseconds: 185000),
          ),
        );

        await harness.pumpApp(tester);

        expect(find.text('Library'), findsOneWidget);
        expect(find.text('Playlists'), findsOneWidget);
        expect(find.text('Settings'), findsOneWidget);
        expect(find.text('Queue'), findsNothing);

        expect(find.text('Current Song'), findsWidgets);
        expect(find.text('3:05'), findsWidgets);
        expect(find.text('Hidden Artist'), findsNothing);

        await tester.tap(find.byType(MiniPlayer));
        await tester.pumpAndSettle();
        expect(find.byType(FullPlayerScreen), findsOneWidget);

        await tester.ensureVisible(find.byIcon(Icons.queue_music_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.queue_music_rounded));
        await tester.pumpAndSettle();

        expect(find.byType(FullPlayerScreen), findsOneWidget);
        expect(find.text('Up next'), findsOneWidget);
        expect(find.text('Next Song'), findsOneWidget);
        expect(find.text('Third Song'), findsOneWidget);
        expect(find.text('Hidden Artist'), findsNothing);

        await tester.tap(find.byTooltip('Remove from queue').first);
        await tester.pumpAndSettle();
        expect(find.text('Next Song'), findsNothing);
        expect(find.text('Third Song'), findsOneWidget);

        Navigator.of(tester.element(find.text('Up next'))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(FullPlayerScreen), findsOneWidget);

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'full player swipe-down snaps back on short drag and dismisses on deep drag',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await harness.seedLibrary([
          sampleTrackInput(801, title: 'Swipe Track', durationMs: 210000),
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
            ),
            isPlaying: true,
            duration: const Duration(milliseconds: 210000),
          ),
        );

        await harness.pumpApp(tester);

        await tester.tap(find.byType(MiniPlayer));
        await tester.pumpAndSettle();
        expect(find.byType(FullPlayerScreen), findsOneWidget);

        // Short downward drag (< 22% height, slow velocity) snaps back.
        await tester.drag(find.byType(FullPlayerScreen), const Offset(0, 60));
        await tester.pumpAndSettle();
        expect(find.byType(FullPlayerScreen), findsOneWidget);

        // Deep downward drag (> 22% height) dismisses back to Library.
        await tester.drag(find.byType(FullPlayerScreen), const Offset(0, 320));
        await tester.pumpAndSettle();
        expect(find.byType(FullPlayerScreen), findsNothing);
        expect(find.byType(MiniPlayer), findsOneWidget);

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'full player artwork scales to 0.94 when paused and respects disableAnimations',
      (tester) async {
        final track = sampleTrack(901, title: 'Scale Track');
        final playingSnapshot = NyroPlaybackSnapshot(
          queue: PlaybackQueue.fromSource(
            sourceTracks: [track],
            startTrackId: track.id,
            context: const PlaybackContext.library(),
          ),
          isPlaying: true,
          duration: const Duration(milliseconds: 210000),
        );
        harness.playback.emitSnapshot(playingSnapshot);

        await harness.pumpApp(tester, home: const FullPlayerScreen());

        AnimatedScale artworkScale() => tester.widget<AnimatedScale>(
          find.ancestor(
            of: find.byType(ArtworkThumbnail),
            matching: find.byType(AnimatedScale),
          ),
        );

        expect(artworkScale().scale, 1.0);

        harness.playback.emitSnapshot(
          playingSnapshot.copyWith(isPlaying: false),
        );
        await tester.pumpAndSettle();
        expect(artworkScale().scale, 0.94);

        // Reduced motion keeps artwork scale steady at 1.0.
        await harness.pumpApp(
          tester,
          home: const MediaQuery(
            data: MediaQueryData(size: Size(412, 915), disableAnimations: true),
            child: FullPlayerScreen(),
          ),
        );
        expect(artworkScale().scale, 1.0);

        await harness.drainTimers(tester);
      },
    );

    testWidgets('mini player mounts cleanly from idle to active track', (
      tester,
    ) async {
      await harness.pumpApp(
        tester,
        home: const Scaffold(bottomNavigationBar: MiniPlayer()),
      );

      expect(find.byKey(const ValueKey('mini_player_empty')), findsOneWidget);
      expect(find.byKey(const ValueKey('mini_player_active')), findsNothing);

      final track = sampleTrack(902, title: 'Rising Track');
      harness.playback.emitSnapshot(
        NyroPlaybackSnapshot(
          queue: PlaybackQueue.fromSource(
            sourceTracks: [track],
            startTrackId: track.id,
            context: const PlaybackContext.library(),
          ),
          isPlaying: true,
          duration: const Duration(milliseconds: 190000),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('mini_player_active')), findsOneWidget);
      expect(find.text('Rising Track'), findsOneWidget);

      await harness.drainTimers(tester);
    });

    testWidgets('NyroCollapsibleBanner expands and collapses smoothly', (
      tester,
    ) async {
      Widget? banner = const SizedBox(
        key: ValueKey('test_banner'),
        height: 44,
        child: Text('Banner active'),
      );

      late StateSetter setBannerState;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setBannerState = setState;
                return Column(children: [NyroCollapsibleBanner(child: banner)]);
              },
            ),
          ),
        ),
      );

      expect(find.text('Banner active'), findsOneWidget);

      setBannerState(() => banner = null);
      await tester.pumpAndSettle();

      expect(find.text('Banner active'), findsNothing);
      expect(find.byKey(const ValueKey('banner_empty')), findsOneWidget);
    });

    testWidgets(
      'bottom dock switches between Library, Playlists, and Settings with smooth depth zoom and keeps inactive branches offstage once settled',
      (tester) async {
        try {
          harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
          await harness.seedLibrary([
            sampleTrackInput(950, title: 'Tab Track', durationMs: 210000),
          ]);

          await harness.pumpApp(tester);
          expect(find.text('Tab Track'), findsOneWidget);

          // Forward (Library -> Playlists): incoming zooms up (0.92 -> 1.0)
          // while outgoing stays visible underneath and scales up (1.0 -> 1.04).
          await tester.tap(find.text('Playlists'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 60));
          final playlistsScales = tester
              .widgetList<ScaleTransition>(
                find.ancestor(
                  of: find.text('No playlists yet'),
                  matching: find.byType(ScaleTransition),
                ),
              )
              .map((w) => w.scale.value);
          final outgoingLibraryScales = tester
              .widgetList<ScaleTransition>(
                find.ancestor(
                  of: find.text('Tab Track'),
                  matching: find.byType(ScaleTransition),
                ),
              )
              .map((w) => w.scale.value);
          expect(playlistsScales.any((s) => s < 1.0), isTrue);
          expect(outgoingLibraryScales.any((s) => s > 1.0), isTrue);

          await tester.pumpAndSettle();
          expect(find.text('No playlists yet'), findsOneWidget);
          expect(find.text('Tab Track'), findsNothing);

          // Playlists -> Settings
          await tester.tap(find.text('Settings'));
          await tester.pumpAndSettle();
          expect(find.text('Rescan music'), findsOneWidget);

          // Backward (Settings -> Library): incoming settles down (1.05 -> 1.0)
          // while outgoing peels down (1.0 -> 0.92) on top.
          await tester.tap(find.text('Library'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 60));
          final incomingLibraryScales = tester
              .widgetList<ScaleTransition>(
                find.ancestor(
                  of: find.text('Tab Track'),
                  matching: find.byType(ScaleTransition),
                ),
              )
              .map((w) => w.scale.value);
          final outgoingSettingsScales = tester
              .widgetList<ScaleTransition>(
                find.ancestor(
                  of: find.text('Rescan music'),
                  matching: find.byType(ScaleTransition),
                ),
              )
              .map((w) => w.scale.value);
          expect(incomingLibraryScales.any((s) => s > 1.0), isTrue);
          expect(outgoingSettingsScales.any((s) => s < 1.0), isTrue);

          await tester.pumpAndSettle();
          expect(find.text('Tab Track'), findsOneWidget);
          expect(find.text('Rescan music'), findsNothing);
        } finally {
          await harness.drainTimers(tester);
        }
      },
    );
  });
}
