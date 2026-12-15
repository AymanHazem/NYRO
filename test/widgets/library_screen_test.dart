import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/core/utils/text_direction_utils.dart';
import 'package:nyro/features/library/presentation/library_controller.dart';
import 'package:nyro/features/player/presentation/full_player_screen.dart';
import 'package:nyro/shared/widgets/artwork_thumbnail.dart';
import 'package:nyro/shared/widgets/track_tile.dart';

import '../helpers/test_fixtures.dart';

void main() {
  group('LibraryScreen widget tests', () {
    late NyroWidgetTestHarness harness;

    setUp(() => harness = NyroWidgetTestHarness());
    tearDown(() => harness.dispose());

    testWidgets('first-run permission rationale renders', (tester) async {
      harness.mediaStore.permissionStatus = AudioPermissionStatus.notDetermined;

      await harness.pumpApp(tester);

      expect(find.text('Access your local music'), findsOneWidget);
      expect(find.text('Allow audio access'), findsOneWidget);
      await harness.drainTimers(tester);
    });

    testWidgets('permission denied state renders retry and settings actions', (
      tester,
    ) async {
      harness.mediaStore.permissionStatus = AudioPermissionStatus.denied;

      await harness.pumpApp(tester);

      expect(find.text('Audio permission needed'), findsOneWidget);
      expect(find.text('Grant audio access'), findsOneWidget);
      expect(find.text('Open app settings'), findsOneWidget);
      await harness.drainTimers(tester);
    });

    testWidgets(
      'empty library state renders when permission granted and no tracks',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        harness.mediaStore.tracksByVolume = {'external_primary': []};

        await harness.pumpApp(tester);

        expect(find.text('No audio files found'), findsOneWidget);
        expect(find.text('Rescan library'), findsOneWidget);
        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'library rows render fallback labels when metadata is missing',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        await harness.seedLibrary([
          sampleTrackInput(
            99,
            title: null,
            artist: null,
            album: null,
            durationMs: null,
          ),
        ]);

        await harness.pumpApp(tester);

        expect(find.text('Untitled Track'), findsOneWidget);
        expect(find.text('Unknown Artist'), findsNothing);
        await harness.drainTimers(tester);
      },
    );

    testWidgets('scan error state renders retry action', (tester) async {
      harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
      harness.mediaStore.failOnPageCall = 1;

      await harness.pumpApp(tester);

      expect(find.text('Simulated mid-scan error'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      await harness.drainTimers(tester);
    });

    testWidgets(
      'library defaults to recently added without banners, hides burger icon, keeps hold-and-move, and lets settings manage filtered tracks',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        await harness.seedLibrary([
          sampleTrackInput(
            101,
            title: 'Older Track',
            artist: 'Kira',
            durationMs: 200000,
            dateAddedSeconds: 1000,
          ),
          sampleTrackInput(
            102,
            title: 'Newest Track',
            artist: 'Kira',
            durationMs: 210000,
            dateAddedSeconds: 2000,
          ),
          sampleTrackInput(
            103,
            title: 'Intro Skit',
            artist: 'Kira',
            durationMs: 45000, // < 2 min -> excluded by default
            dateAddedSeconds: 3000,
          ),
        ]);

        await harness.pumpApp(tester);

        expect(find.text('Newest Track'), findsOneWidget);
        expect(find.text('Older Track'), findsOneWidget);
        expect(find.text('Intro Skit'), findsNothing);
        expect(
          tester.getTopLeft(find.text('Newest Track')).dy,
          lessThan(tester.getTopLeft(find.text('Older Track')).dy),
        );
        expect(find.textContaining('Viewing by'), findsNothing);
        expect(find.textContaining('tracks hidden'), findsNothing);
        expect(find.text('Review'), findsNothing);
        expect(find.text('2 tracks'), findsNothing);

        await tester.tap(find.byTooltip('Library options'));
        await tester.pumpAndSettle();
        expect(find.text('Manual order'), findsNothing);
        expect(find.text('Title (A–Z)'), findsOneWidget);
        expect(find.text('Recently added'), findsOneWidget);
        expect(find.text('Artist (A-Z)'), findsNothing);
        Navigator.of(tester.element(find.text('Title (A–Z)'))).pop();
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.menu_rounded), findsNothing);
        expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
        expect(find.byIcon(Icons.favorite_rounded), findsNothing);
        expect(
          find.byType(ReorderableDelayedDragStartListener),
          findsNWidgets(2),
        );

        final titleRect = tester.getRect(find.text('Newest Track'));
        final moreRect = tester.getRect(find.byTooltip('Track options').first);
        expect(moreRect.left - titleRect.right, lessThanOrEqualTo(4));

        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Filtered tracks'));
        await tester.pumpAndSettle();
        expect(find.text('Intro Skit'), findsOneWidget);

        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();

        Navigator.of(tester.element(find.text('Filtered tracks').last)).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();
        expect(find.text('Intro Skit'), findsOneWidget);

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'moving a song in library persists its new position after closing and reopening app',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        await harness.seedLibrary([
          sampleTrackInput(
            401,
            title: 'Oldest Song',
            artist: 'Kira',
            dateAddedSeconds: 1000,
          ),
          sampleTrackInput(
            402,
            title: 'Middle Song',
            artist: 'Kira',
            dateAddedSeconds: 2000,
          ),
          sampleTrackInput(
            403,
            title: 'Newest Song',
            artist: 'Kira',
            dateAddedSeconds: 3000,
          ),
        ]);

        await harness.pumpApp(tester);

        expect(
          tester.getTopLeft(find.text('Newest Song')).dy,
          lessThan(tester.getTopLeft(find.text('Oldest Song')).dy),
        );

        final container = ProviderScope.containerOf(
          tester.element(find.text('Newest Song')),
        );
        final controller = container.read(libraryControllerProvider.notifier);
        final visible = container.read(visibleLibraryTracksProvider);
        await controller.reorderVisibleLibrary(visible, 2, 0);
        await tester.pumpAndSettle();

        expect(
          tester.getTopLeft(find.text('Oldest Song')).dy,
          lessThan(tester.getTopLeft(find.text('Newest Song')).dy),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await harness.pumpApp(tester);

        expect(
          tester.getTopLeft(find.text('Oldest Song')).dy,
          lessThan(tester.getTopLeft(find.text('Newest Song')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Newest Song')).dy,
          lessThan(tester.getTopLeft(find.text('Middle Song')).dy),
        );
        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'supports full RTL locale layout and automatic RTL text direction for Arabic titles',
      (tester) async {
        expect(resolveTextDirection('تملي معاك'), TextDirection.rtl);
        expect(resolveTextDirection('123 - عمرو دياب'), TextDirection.rtl);
        expect(resolveTextDirection('Nocturne'), TextDirection.ltr);
        expect(
          resolveTextDirection('1234', fallback: TextDirection.rtl),
          TextDirection.rtl,
        );

        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        await harness.seedLibrary([
          sampleTrackInput(
            601,
            title: 'تملي معاك',
            artist: 'عمرو دياب',
            durationMs: 240000,
            dateAddedSeconds: 2000,
          ),
        ]);

        await harness.pumpApp(tester);
        final arabicTitleText = tester.widget<Text>(find.text('تملي معاك'));
        expect(arabicTitleText.textDirection, TextDirection.rtl);
        expect(arabicTitleText.textAlign, isNull);

        tester.platformDispatcher.localeTestValue = const Locale('ar', 'EG');
        tester.platformDispatcher.localesTestValue = const [Locale('ar', 'EG')];
        addTearDown(() {
          tester.platformDispatcher.clearLocaleTestValue();
          tester.platformDispatcher.clearLocalesTestValue();
        });

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await harness.pumpApp(tester);

        expect(
          Directionality.of(tester.element(find.text('تملي معاك'))),
          TextDirection.rtl,
        );
        final titleRect = tester.getRect(find.text('تملي معاك'));
        final moreRect = tester.getRect(find.byTooltip('Track options').first);
        expect(moreRect.right, lessThanOrEqualTo(titleRect.left + 4));

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'tracks without embedded artwork render default NYRO artwork asset',
      (tester) async {
        await harness.pumpApp(
          tester,
          home: const Scaffold(
            body: Center(
              child: ArtworkThumbnail(
                contentUri: 'content://media/external/audio/media/999',
                size: 64,
              ),
            ),
          ),
        );

        final imageWidget = tester.widget<Image>(find.byType(Image));
        final provider = imageWidget.image;
        expect(provider, isA<ResizeImage>());
        final inner = (provider as ResizeImage).imageProvider;
        expect(inner, isA<AssetImage>());
        expect(
          (inner as AssetImage).assetName,
          ArtworkThumbnail.defaultArtworkAsset,
        );

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'tapping the currently active track in library opens full player without restarting playback',
      (tester) async {
        try {
          harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
          await harness.seedLibrary([
            sampleTrackInput(
              701,
              title: 'First Track',
              durationMs: 210000,
              dateAddedSeconds: 2000,
            ),
            sampleTrackInput(
              702,
              title: 'Second Track',
              durationMs: 220000,
              dateAddedSeconds: 1000,
            ),
          ]);

          await harness.pumpApp(tester);

          Finder libraryRow(String title) => find.descendant(
            of: find.byType(TrackTile),
            matching: find.text(title),
          );

          // First tap starts playback and stays on Library.
          await tester.tap(libraryRow('First Track'));
          await tester.pumpAndSettle();
          expect(find.byType(FullPlayerScreen), findsNothing);
          expect(harness.playback.currentSnapshot.isPlaying, isTrue);
          expect(harness.audioEngine.loadedUris, hasLength(1));

          // Advance mid-track, then tap the same playing track in Library.
          const midPosition = Duration(seconds: 45);
          await harness.playback.seek(midPosition);
          await tester.pumpAndSettle();

          await tester.tap(libraryRow('First Track'));
          await tester.pumpAndSettle();

          expect(find.byType(FullPlayerScreen), findsOneWidget);
          expect(harness.audioEngine.loadedUris, hasLength(1));
          expect(harness.audioEngine.position, midPosition);
          expect(harness.playback.currentPosition, midPosition);
          expect(harness.playback.currentSnapshot.isPlaying, isTrue);

          // Close player, pause the track, and verify tapping it still opens player
          // without resetting position to zero.
          await tester.tap(find.byTooltip('Minimize player'));
          await tester.pumpAndSettle();
          expect(find.byType(FullPlayerScreen), findsNothing);

          await harness.playback.pause();
          await tester.pumpAndSettle();

          await tester.tap(libraryRow('First Track'));
          await tester.pumpAndSettle();

          expect(find.byType(FullPlayerScreen), findsOneWidget);
          expect(harness.audioEngine.loadedUris, hasLength(1));
          expect(harness.audioEngine.position, midPosition);
          expect(harness.playback.currentPosition, midPosition);

          // Close player and tap a different track -> starts the new track on Library.
          await tester.tap(find.byTooltip('Minimize player'));
          await tester.pumpAndSettle();

          await tester.tap(libraryRow('Second Track'));
          await tester.pumpAndSettle();

          expect(find.byType(FullPlayerScreen), findsNothing);
          expect(harness.audioEngine.loadedUris, hasLength(2));
          expect(
            harness.playback.currentSnapshot.currentTrack?.title,
            'Second Track',
          );
          expect(harness.audioEngine.position, Duration.zero);
          expect(harness.playback.currentSnapshot.isPlaying, isTrue);
        } finally {
          await harness.drainTimers(tester);
        }
      },
    );
  });
}
