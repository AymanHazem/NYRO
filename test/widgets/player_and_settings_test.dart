import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nyro/core/constants/app_constants.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/core/theme/nyro_theme.dart';
import 'package:nyro/features/library/domain/track.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/player/presentation/full_player_screen.dart';
import 'package:nyro/features/player/presentation/mini_player.dart';
import 'package:nyro/features/player/presentation/widgets/seek_progress_section.dart';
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
        await harness.playback.playFromSource(
          sourceTracks: [track],
          startTrackId: 1,
          context: const PlaybackContext.library(),
        );
        await harness.playback.setPlaybackSpeed(1.25);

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
      'settings screen Created by section opens creator links and falls back to clipboard copy',
      (tester) async {
        String? copiedText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(() {
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          );
        });

        await harness.pumpApp(tester, home: const SettingsScreen());

        await tester.scrollUntilVisible(
          find.text('Portfolio'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Created by'), findsOneWidget);
        expect(find.text('Ayman Hazem'), findsOneWidget);
        expect(find.text('ayman.hazem.gassar@gmail.com'), findsOneWidget);

        final expectedLinks = <String, String>{
          'Email': 'mailto:ayman.hazem.gassar@gmail.com',
          'GitHub': 'https://github.com/AymanHazem',
          'LinkedIn': 'https://www.linkedin.com/in/ayman-hazem/',
          'Portfolio': 'https://aymanhazem.vercel.app/',
        };

        for (final label in expectedLinks.keys) {
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
        }
        expect(harness.mediaStore.openedUrls, expectedLinks.values.toList());

        harness.mediaStore.nextOpenExternalUrlResult = false;
        await tester.tap(find.text('Email'));
        await tester.pumpAndSettle();

        expect(copiedText, 'ayman.hazem.gassar@gmail.com');
        expect(find.text('Email copied to clipboard'), findsOneWidget);

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'settings screen Created by section survives 320x640 at 200% text scale',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await harness.pumpApp(
          tester,
          child: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2.0),
            ),
            child: MaterialApp(
              theme: NyroTheme.darkTheme,
              home: const SettingsScreen(),
            ),
          ),
        );

        await tester.scrollUntilVisible(
          find.text('Portfolio'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Created by'), findsOneWidget);
        expect(find.text('Ayman Hazem'), findsOneWidget);
        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'vertical speed fader only exposes 1x to 3x in 0.25 steps and resets to 1x on next track',
      (tester) async {
        final track1 = sampleTrack(1, title: 'First Song');
        final track2 = sampleTrack(2, title: 'Second Song', durationMs: 220000);
        await harness.playback.playFromSource(
          sourceTracks: [track1, track2],
          startTrackId: 1,
          context: const PlaybackContext.library(),
        );

        await harness.pumpApp(tester, home: const FullPlayerScreen());

        await tester.ensureVisible(find.text('1.0x'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('1.0x'));
        await tester.pumpAndSettle();

        final popover = find.byKey(const ValueKey('speed_fader_popover'));
        final slider = find.byKey(const ValueKey('speed_fader_slider'));
        expect(popover, findsOneWidget);
        expect(slider, findsOneWidget);
        expect(find.byType(ChoiceChip), findsNothing);

        final popoverRect = tester.getRect(popover);
        expect(popoverRect.height, inInclusiveRange(152.0, 224.0));

        // Semantics increase steps strictly from 1.0x to 3.0x in 0.25 increments.
        final semanticsHandle = tester.ensureSemantics();
        final sliderSemantics = find.semantics.byLabel('Playback speed');
        expect(
          tester
              .getSemantics(slider)
              .getSemanticsData()
              .hasAction(SemanticsAction.decrease),
          isFalse,
        );
        for (final expected in AppConstants.speedPresets.skip(1)) {
          tester.semantics.increase(sliderSemantics);
          await tester.pumpAndSettle();
          expect(harness.playback.currentSnapshot.speed, expected);
        }
        // Exposes no further increase past 3.0x and steps down cleanly.
        expect(
          tester
              .getSemantics(slider)
              .getSemanticsData()
              .hasAction(SemanticsAction.increase),
          isFalse,
        );

        tester.semantics.decrease(sliderSemantics);
        await tester.pumpAndSettle();
        expect(harness.playback.currentSnapshot.speed, 2.75);
        semanticsHandle.dispose();

        // Tapping the vertical midpoint of the fader selects 2.0x.
        await tester.tapAt(tester.getCenter(slider));
        await tester.pumpAndSettle();
        expect(harness.playback.currentSnapshot.speed, 2.0);
        expect(
          tester
              .widget<Text>(find.byKey(const ValueKey('speed_fader_readout')))
              .data,
          '2.0x',
        );

        // Dragging downward along the fader clamps cleanly to 1.0x, then upward to 3.0x.
        final sliderRect = tester.getRect(slider);
        await tester.dragFrom(sliderRect.center, Offset(0, sliderRect.height));
        await tester.pumpAndSettle();
        expect(harness.playback.currentSnapshot.speed, 1.0);

        await tester.dragFrom(
          Offset(sliderRect.center.dx, sliderRect.bottom - 14),
          Offset(0, -sliderRect.height),
        );
        await tester.pumpAndSettle();
        expect(harness.playback.currentSnapshot.speed, 3.0);

        // Tapping outside dismisses the popover.
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(popover, findsNothing);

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
        await harness.playback.playFromSource(
          sourceTracks: [Track.fromRow(saved)],
          startTrackId: saved.id,
          context: const PlaybackContext.library(),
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
      'full player resume-position toggle updates icon, tooltip, and persistence state',
      (tester) async {
        try {
          final ids = await harness.seedLibrary([
            sampleTrackInput(202, title: 'Long Lecture', durationMs: 3600000),
          ]);
          final saved = (await harness.db.libraryDao.getTrackById(ids.first))!;
          await harness.playback.playFromSource(
            sourceTracks: [Track.fromRow(saved)],
            startTrackId: saved.id,
            context: const PlaybackContext.library(),
          );

          await harness.pumpApp(tester, home: const FullPlayerScreen());

          expect(find.byIcon(Icons.bookmark_border_rounded), findsOneWidget);
          expect(find.byTooltip('Resume where you stopped'), findsOneWidget);

          await tester.tap(find.byTooltip('Resume where you stopped'));
          await tester.pumpAndSettle();

          expect(find.byIcon(Icons.bookmark_rounded), findsOneWidget);
          expect(find.byTooltip('Resume position on'), findsOneWidget);
          expect(
            harness.playback.currentSnapshot.resumePositionEnabled,
            isTrue,
          );

          await tester.tap(find.byTooltip('Resume position on'));
          await tester.pumpAndSettle();

          expect(find.byIcon(Icons.bookmark_border_rounded), findsOneWidget);
          expect(
            harness.playback.currentSnapshot.resumePositionEnabled,
            isFalse,
          );
        } finally {
          await harness.drainTimers(tester);
        }
      },
    );

    testWidgets(
      'queue has no standalone navigation tab and opens inline sheet from full player without redirecting',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        await harness.seedLibrary([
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
        final tracks = (await harness.db.libraryDao.getAvailableTracksOrdered())
            .map(Track.fromRow)
            .toList();
        await harness.playback.playFromSource(
          sourceTracks: tracks,
          startTrackId: tracks.first.id,
          context: const PlaybackContext.library(),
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
        await harness.seedLibrary([
          sampleTrackInput(801, title: 'Swipe Track', durationMs: 210000),
        ]);
        final tracks = (await harness.db.libraryDao.getAvailableTracksOrdered())
            .map(Track.fromRow)
            .toList();
        await harness.playback.playFromSource(
          sourceTracks: tracks,
          startTrackId: tracks.first.id,
          context: const PlaybackContext.library(),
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
        await harness.playback.playFromSource(
          sourceTracks: [track],
          startTrackId: track.id,
          context: const PlaybackContext.library(),
        );

        await harness.pumpApp(tester, home: const FullPlayerScreen());

        AnimatedScale artworkScale() => tester.widget<AnimatedScale>(
          find.ancestor(
            of: find.byType(ArtworkThumbnail),
            matching: find.byType(AnimatedScale),
          ),
        );

        expect(artworkScale().scale, 1.0);

        await harness.playback.pause();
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
      await harness.playback.playFromSource(
        sourceTracks: [track],
        startTrackId: track.id,
        context: const PlaybackContext.library(),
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
      'bottom dock switches between Library, Playlists, and Settings with fast opacity crossfade and keeps inactive branches offstage once settled',
      (tester) async {
        try {
          harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
          await harness.seedLibrary([
            sampleTrackInput(950, title: 'Tab Track', durationMs: 210000),
          ]);

          await harness.pumpApp(tester);
          expect(find.text('Tab Track'), findsOneWidget);

          // Library -> Playlists: fast opacity crossfade without full-screen scaling.
          await tester.tap(find.text('Playlists'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
          expect(
            find.ancestor(
              of: find.text('No playlists yet'),
              matching: find.byType(FadeTransition),
            ),
            findsWidgets,
          );
          expect(
            find.ancestor(
              of: find.text('No playlists yet'),
              matching: find.byType(ScaleTransition),
            ),
            findsNothing,
          );

          await tester.pumpAndSettle();
          expect(find.text('No playlists yet'), findsOneWidget);
          expect(find.text('Tab Track'), findsNothing);

          // Playlists -> Settings -> Library
          await tester.tap(find.text('Settings'));
          await tester.pumpAndSettle();
          expect(find.text('Rescan music'), findsOneWidget);

          await tester.tap(find.text('Library'));
          await tester.pumpAndSettle();
          expect(find.text('Tab Track'), findsOneWidget);
          expect(find.text('Rescan music'), findsNothing);
        } finally {
          await harness.drainTimers(tester);
        }
      },
    );

    testWidgets(
      'harmonic seek bar shows floating scrub pill on drag, commits seek, handles playback ticks, reduced motion, and zero duration',
      (tester) async {
        Duration? soughtTo;
        var isPlaying = true;
        late StateSetter setHostState;

        await harness.playback.seek(const Duration(seconds: 60));

        await harness.pumpApp(
          tester,
          home: Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: StatefulBuilder(
                  builder: (context, setState) {
                    setHostState = setState;
                    return SeekProgressSection(
                      trackId: 1,
                      duration: const Duration(seconds: 200),
                      isPlaying: isPlaying,
                      onSeek: (pos) async {
                        soughtTo = pos;
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        );

        expect(find.text('1:00'), findsOneWidget);
        expect(find.text('3:20'), findsOneWidget);
        expect(find.byKey(const ValueKey('seek_scrub_pill')), findsNothing);
        expect(find.byKey(const ValueKey('seek_jog_rocker')), findsOneWidget);

        // ±10s jog rocker steps forward/backward, accumulates rapid taps, and clamps to bounds.
        final back10 = find.byTooltip('Back 10 seconds');
        final forward10 = find.byTooltip('Forward 10 seconds');
        expect(tester.getSize(back10).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(back10).height, greaterThanOrEqualTo(44));
        expect(tester.getSize(forward10).width, greaterThanOrEqualTo(48));
        expect(tester.getSize(forward10).height, greaterThanOrEqualTo(44));

        await tester.tap(forward10);
        await tester.tap(forward10);
        await tester.pumpAndSettle();
        expect(soughtTo, const Duration(seconds: 80));

        await tester.tap(back10);
        await tester.pumpAndSettle();
        expect(soughtTo, const Duration(seconds: 70));

        await harness.playback.seek(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        await tester.tap(back10);
        await tester.pumpAndSettle();
        expect(soughtTo, Duration.zero);

        await harness.playback.seek(const Duration(seconds: 196));
        await tester.pumpAndSettle();
        await tester.tap(forward10);
        await tester.pumpAndSettle();
        expect(soughtTo, const Duration(seconds: 200));

        await harness.playback.seek(const Duration(seconds: 60));
        await tester.pumpAndSettle();
        soughtTo = null;

        // Live position ticks advance phase smoothly and settle cleanly.
        harness.audioEngine.emitPosition(const Duration(milliseconds: 60200));
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pumpAndSettle();

        // Dragging reveals floating scrub readout pill and commits seek on release.
        final sliderFinder = find.byType(Slider);
        final gesture = await tester.startGesture(
          tester.getCenter(sliderFinder),
        );
        await tester.pump();
        await gesture.moveBy(const Offset(60, 0));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 160));

        expect(find.byKey(const ValueKey('seek_scrub_pill')), findsOneWidget);

        await gesture.up();
        await tester.pumpAndSettle();

        expect(soughtTo, isNotNull);
        expect(soughtTo!.inSeconds, greaterThan(100));
        expect(find.byKey(const ValueKey('seek_scrub_pill')), findsNothing);

        // Toggling pause and resume settles cleanly.
        setHostState(() => isPlaying = false);
        await tester.pumpAndSettle();
        setHostState(() => isPlaying = true);
        await tester.pumpAndSettle();

        var disabledSeekCalled = false;
        // Reduced motion and zero duration disable wave motion and slider cleanly.
        await harness.pumpApp(
          tester,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 780),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: Center(
                child: SeekProgressSection(
                  trackId: 2,
                  duration: Duration.zero,
                  isPlaying: true,
                  onSeek: (_) async {
                    disabledSeekCalled = true;
                  },
                ),
              ),
            ),
          ),
        );

        expect(find.text('--:--'), findsOneWidget);
        expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
        await tester.tap(find.byTooltip('Forward 10 seconds'));
        await tester.pumpAndSettle();
        expect(disabledSeekCalled, isFalse);
        await harness.drainTimers(tester);
      },
    );
  });
}
