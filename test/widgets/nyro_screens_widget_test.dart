import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nyro/app/app.dart';
import 'package:nyro/app/providers.dart';
import 'package:nyro/core/database/app_database.dart';
import 'package:nyro/core/database/daos/library_dao.dart';
import 'package:nyro/core/platform/media_store_channel.dart';
import 'package:nyro/core/theme/nyro_theme.dart';
import 'package:nyro/core/utils/text_direction_utils.dart';
import 'package:nyro/features/library/data/library_repository.dart';
import 'package:nyro/features/library/data/scan_coordinator.dart';
import 'package:nyro/features/library/domain/track.dart';
import 'package:nyro/features/library/presentation/library_controller.dart';
import 'package:nyro/features/player/domain/playback_context.dart';
import 'package:nyro/features/player/domain/playback_controller_contract.dart';
import 'package:nyro/features/player/domain/playback_queue.dart';
import 'package:nyro/features/player/presentation/full_player_screen.dart';
import 'package:nyro/features/player/presentation/mini_player.dart';
import 'package:nyro/features/settings/presentation/settings_screen.dart';
import 'package:nyro/shared/widgets/artwork_thumbnail.dart';
import 'package:nyro/shared/widgets/nyro_transport_controls.dart';

import '../helpers/test_fakes.dart';

Widget _buildScopedApp({
  required AppDatabase db,
  required FakeMediaStoreClient mediaStore,
  required FakePlaybackController playback,
  ScanCoordinator? scanCoordinator,
  Widget? child,
}) {
  final coordinator =
      scanCoordinator ??
      ScanCoordinator(
        mediaStoreClient: mediaStore,
        libraryRepository: LibraryRepository(db.libraryDao),
      );
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      mediaStoreClientProvider.overrideWithValue(mediaStore),
      playbackHandlerProvider.overrideWithValue(playback),
      scanCoordinatorProvider.overrideWithValue(coordinator),
    ],
    child: child ?? const NyroApp(),
  );
}

Future<void> _drainDriftTimers(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(Duration.zero);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('NYRO screen widget tests', () {
    late AppDatabase db;
    late FakeMediaStoreClient mediaStore;
    late FakePlaybackController playback;

    setUp(() {
      db = createTestDatabase();
      mediaStore = FakeMediaStoreClient();
      playback = FakePlaybackController();
    });

    tearDown(() async {
      playback.dispose();
      mediaStore.dispose();
      await db.close();
    });

    testWidgets('first-run permission rationale renders', (tester) async {
      mediaStore.permissionStatus = AudioPermissionStatus.notDetermined;

      await tester.pumpWidget(
        _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
      );
      await tester.pumpAndSettle();

      expect(find.text('Access your local music'), findsOneWidget);
      expect(find.text('Allow audio access'), findsOneWidget);
      await _drainDriftTimers(tester);
    });

    testWidgets('permission denied state renders retry and settings actions', (
      tester,
    ) async {
      mediaStore.permissionStatus = AudioPermissionStatus.denied;

      await tester.pumpWidget(
        _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
      );
      await tester.pumpAndSettle();

      expect(find.text('Audio permission needed'), findsOneWidget);
      expect(find.text('Grant audio access'), findsOneWidget);
      expect(find.text('Open app settings'), findsOneWidget);
      await _drainDriftTimers(tester);
    });

    testWidgets(
      'empty library state renders when permission granted and no tracks',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        mediaStore.tracksByVolume = {'external_primary': []};

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        expect(find.text('No audio files found'), findsOneWidget);
        expect(find.text('Rescan library'), findsOneWidget);
        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'library rows render fallback labels when metadata is missing',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 99,
            contentUri: 'content://media/external/audio/media/99',
            title: null,
            artist: null,
            album: null,
          ),
        ]);
        await db.libraryDao.reconcileUnavailableTracks({1});

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        expect(find.text('Untitled Track'), findsOneWidget);
        expect(find.text('Unknown Artist'), findsNothing);
        await _drainDriftTimers(tester);
      },
    );

    testWidgets('scan error state renders retry action', (tester) async {
      mediaStore.permissionStatus = AudioPermissionStatus.granted;
      mediaStore.failOnPageCall = 1;

      await tester.pumpWidget(
        _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
      );
      await tester.pumpAndSettle();

      expect(find.text('Simulated mid-scan error'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      await _drainDriftTimers(tester);
    });

    testWidgets(
      'playlist create, empty state, rename, and delete work end-to-end',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        // Switch to Playlists tab.
        await tester.tap(find.text('Playlists'));
        await tester.pumpAndSettle();
        expect(find.text('No playlists yet'), findsOneWidget);

        // Create playlist.
        await tester.tap(find.text('Create playlist'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Late Night');
        await tester.tap(find.text('Create'));
        await tester.pumpAndSettle();

        // Navigates into the new empty playlist detail with Add tracks CTA.
        expect(find.text('Late Night'), findsOneWidget);
        expect(find.text('This playlist is empty'), findsOneWidget);
        expect(find.text('Add tracks'), findsOneWidget);

        // Rename playlist.
        await tester.tap(find.byTooltip('Playlist menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rename playlist'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Midnight Synth');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Midnight Synth'), findsOneWidget);

        // Delete playlist with confirmation.
        await tester.tap(find.byTooltip('Playlist menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete playlist'));
        await tester.pumpAndSettle();
        expect(find.text('Delete playlist?'), findsOneWidget);
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(find.text('No playlists yet'), findsOneWidget);
        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'mini-player and full-player share playback state and control states',
      (tester) async {
        final track = const Track(
          id: 1,
          volumeName: 'external_primary',
          mediaStoreId: 1,
          contentUri: 'content://media/external/audio/media/1',
          title: 'Nocturne',
          artist: 'Aether',
          album: 'Obsidian',
          durationMs: 210000,
          isAvailable: true,
          createdAtMs: 1,
          updatedAtMs: 1,
        );
        playback.emitSnapshot(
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

        // Verify MiniPlayer shows active track and toggles play/pause.
        await tester.pumpWidget(
          _buildScopedApp(
            db: db,
            mediaStore: mediaStore,
            playback: playback,
            child: MaterialApp(
              theme: NyroTheme.buildDarkTheme(),
              home: const Scaffold(bottomNavigationBar: MiniPlayer()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nocturne'), findsOneWidget);
        expect(find.text('Aether'), findsNothing);
        expect(find.text('3:30'), findsOneWidget);
        expect(find.byTooltip('Pause'), findsOneWidget);

        await tester.tap(find.byTooltip('Pause'));
        await tester.pumpAndSettle();
        expect(playback.currentSnapshot.isPlaying, isFalse);
        expect(find.byTooltip('Play'), findsOneWidget);

        // Verify FullPlayer reflects same paused state, speed, and disabled next button (1-track queue).
        await tester.pumpWidget(
          _buildScopedApp(
            db: db,
            mediaStore: mediaStore,
            playback: playback,
            child: MaterialApp(
              theme: NyroTheme.buildDarkTheme(),
              home: const FullPlayerScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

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
        await _drainDriftTimers(tester);
      },
    );

    testWidgets('settings screen enforces dark-only with no theme toggle', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildScopedApp(
          db: db,
          mediaStore: mediaStore,
          playback: playback,
          child: MaterialApp(
            theme: NyroTheme.buildDarkTheme(),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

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
      await _drainDriftTimers(tester);
    });

    testWidgets(
      'library defaults to recently added without banners, hides burger icon, keeps hold-and-move, and lets settings manage filtered tracks',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 101,
            contentUri: 'content://media/external/audio/media/101',
            title: 'Older Track',
            artist: 'Kira',
            durationMs: 200000,
            dateAddedSeconds: 1000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 102,
            contentUri: 'content://media/external/audio/media/102',
            title: 'Newest Track',
            artist: 'Kira',
            durationMs: 210000,
            dateAddedSeconds: 2000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 103,
            contentUri: 'content://media/external/audio/media/103',
            title: 'Intro Skit',
            artist: 'Kira',
            durationMs: 45000, // < 2 min -> excluded by default
            dateAddedSeconds: 3000,
          ),
        ]);
        await db.libraryDao.reconcileUnavailableTracks(ids.toSet());

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        // Default order is Recently added (Newest Track above Older Track) with no sort/hidden banners.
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

        // Library options menu has no Artist (A-Z) sort option.
        await tester.tap(find.byTooltip('Library options'));
        await tester.pumpAndSettle();
        expect(find.text('Manual order'), findsOneWidget);
        expect(find.text('Title (A-Z)'), findsOneWidget);
        expect(find.text('Recently added'), findsOneWidget);
        expect(find.text('Artist (A-Z)'), findsNothing);
        Navigator.of(tester.element(find.text('Manual order'))).pop();
        await tester.pumpAndSettle();

        // Burger drag icon and library heart icons are removed; hold-and-move listener remains.
        expect(find.byIcon(Icons.menu_rounded), findsNothing);
        expect(find.byIcon(Icons.favorite_border_rounded), findsNothing);
        expect(find.byIcon(Icons.favorite_rounded), findsNothing);
        expect(
          find.byType(ReorderableDelayedDragStartListener),
          findsNWidgets(2),
        );

        // Song title expands to fill all horizontal space right up to the 3-dot button.
        final titleRect = tester.getRect(find.text('Newest Track'));
        final moreRect = tester.getRect(find.byTooltip('Track options').first);
        expect(moreRect.left - titleRect.right, lessThanOrEqualTo(4));

        // Hidden tracks (< 2 min) are managed from Settings.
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

        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'speed picker only exposes 1x to 3x in 0.25 steps and resets to 1x on next track',
      (tester) async {
        final track1 = const Track(
          id: 1,
          volumeName: 'external_primary',
          mediaStoreId: 1,
          contentUri: 'content://media/external/audio/media/1',
          title: 'First Song',
          artist: 'Aether',
          album: 'Obsidian',
          durationMs: 210000,
          isAvailable: true,
          createdAtMs: 1,
          updatedAtMs: 1,
        );
        final track2 = const Track(
          id: 2,
          volumeName: 'external_primary',
          mediaStoreId: 2,
          contentUri: 'content://media/external/audio/media/2',
          title: 'Second Song',
          artist: 'Aether',
          album: 'Obsidian',
          durationMs: 220000,
          isAvailable: true,
          createdAtMs: 2,
          updatedAtMs: 2,
        );
        playback.emitSnapshot(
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

        await tester.pumpWidget(
          _buildScopedApp(
            db: db,
            mediaStore: mediaStore,
            playback: playback,
            child: MaterialApp(
              theme: NyroTheme.buildDarkTheme(),
              home: const FullPlayerScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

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
        expect(playback.currentSnapshot.speed, 2.0);

        Navigator.of(tester.element(find.text('Playback speed'))).pop();
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byTooltip('Next track'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Next track'));
        await tester.pumpAndSettle();
        expect(playback.currentSnapshot.currentTrack?.id, 2);
        expect(playback.currentSnapshot.speed, 1.0);

        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'full player keeps favorite heart toggle and adds song to Favorites',
      (tester) async {
        final ids = await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 201,
            contentUri: 'content://media/external/audio/media/201',
            title: 'Starlight',
            artist: 'Nova',
            album: 'Orbit',
            durationMs: 210000,
          ),
        ]);
        final saved = (await db.libraryDao.getTrackById(ids.first))!;
        playback.emitSnapshot(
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

        await tester.pumpWidget(
          _buildScopedApp(
            db: db,
            mediaStore: mediaStore,
            playback: playback,
            child: MaterialApp(
              theme: NyroTheme.buildDarkTheme(),
              home: const FullPlayerScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
        await tester.tap(find.byIcon(Icons.favorite_border_rounded));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
        final favTracks = await db.playlistDao.getPlaylistTracks('favorites');
        expect(favTracks.map((e) => e.track.title).toList(), ['Starlight']);
        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      '3-dot track menu exposes ringtone, share, rename, two-option delete and removes play next / move to position',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 301,
            contentUri: 'content://media/external/audio/media/301',
            title: 'Alpha Song',
            artist: 'Kira',
            durationMs: 210000,
            dateAddedSeconds: 2000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 302,
            contentUri: 'content://media/external/audio/media/302',
            title: 'Beta Song',
            artist: 'Kira',
            durationMs: 210000,
            dateAddedSeconds: 1000,
          ),
        ]);
        await db.libraryDao.reconcileUnavailableTracks(ids.toSet());

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        // Open 3-dot menu for Alpha Song.
        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();

        expect(find.text('Add to queue'), findsOneWidget);
        expect(find.text('Add to playlist'), findsOneWidget);
        expect(find.text('Rename song'), findsOneWidget);
        expect(find.text('Set as ringtone'), findsOneWidget);
        expect(find.text('Share file'), findsOneWidget);
        expect(find.text('Track details'), findsOneWidget);
        expect(find.text('Delete'), findsOneWidget);
        expect(find.text('Play next'), findsNothing);
        expect(find.text('Move to position'), findsNothing);

        // Set as ringtone.
        await tester.tap(find.text('Set as ringtone'));
        await tester.pumpAndSettle();
        expect(mediaStore.ringtoneUris, [
          'content://media/external/audio/media/301',
        ]);

        // Share file.
        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Share file'));
        await tester.pumpAndSettle();
        expect(mediaStore.sharedUris, [
          'content://media/external/audio/media/301',
        ]);

        // Rename song.
        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rename song'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Alpha Renamed');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Alpha Renamed'), findsOneWidget);

        // Delete -> choose Delete from library (keeps file on device).
        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.text('Delete from library'), findsOneWidget);
        expect(find.text('Delete from device'), findsOneWidget);
        await tester.tap(find.text('Delete from library'));
        await tester.pumpAndSettle();

        expect(find.text('Alpha Renamed'), findsNothing);
        expect(mediaStore.deletedDeviceUris, isEmpty);
        expect(find.text('Beta Song'), findsOneWidget);

        // Delete Beta Song -> choose Delete from device (calls MediaStore delete).
        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete from device'));
        await tester.pumpAndSettle();

        expect(mediaStore.deletedDeviceUris, [
          'content://media/external/audio/media/302',
        ]);
        expect(find.text('Beta Song'), findsNothing);
        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'moving a song in library persists its new position after closing and reopening app',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 401,
            contentUri: 'content://media/external/audio/media/401',
            title: 'Oldest Song',
            artist: 'Kira',
            durationMs: 210000,
            dateAddedSeconds: 1000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 402,
            contentUri: 'content://media/external/audio/media/402',
            title: 'Middle Song',
            artist: 'Kira',
            durationMs: 210000,
            dateAddedSeconds: 2000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 403,
            contentUri: 'content://media/external/audio/media/403',
            title: 'Newest Song',
            artist: 'Kira',
            durationMs: 210000,
            dateAddedSeconds: 3000,
          ),
        ]);
        await db.libraryDao.reconcileUnavailableTracks(ids.toSet());

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        // Initially defaults to Recently Added: Newest -> Middle -> Oldest.
        expect(
          tester.getTopLeft(find.text('Newest Song')).dy,
          lessThan(tester.getTopLeft(find.text('Oldest Song')).dy),
        );

        // Simulate user moving Oldest Song (index 2) to top (index 0).
        final container = ProviderScope.containerOf(
          tester.element(find.text('Newest Song')),
        );
        final currentTracks = container.read(libraryTracksProvider).value!;
        final controller = container.read(libraryControllerProvider.notifier);
        final visible = controller.applySort(currentTracks);
        await controller.reorderVisibleLibrary(visible, 2, 0);
        await tester.pumpAndSettle();

        // Order is now Oldest -> Newest -> Middle.
        expect(
          tester.getTopLeft(find.text('Oldest Song')).dy,
          lessThan(tester.getTopLeft(find.text('Newest Song')).dy),
        );

        // Simulate closing the app completely and reopening with a brand-new ProviderScope.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        // Moved position MUST persist across reopen!
        expect(
          tester.getTopLeft(find.text('Oldest Song')).dy,
          lessThan(tester.getTopLeft(find.text('Newest Song')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Newest Song')).dy,
          lessThan(tester.getTopLeft(find.text('Middle Song')).dy),
        );
        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'deleting a song from library hides it from Library while keeping it in its playlist',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 501,
            contentUri: 'content://media/external/audio/media/501',
            title: 'Playlist Only Track',
            artist: 'Kira',
            durationMs: 210000,
            dateAddedSeconds: 2000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 502,
            contentUri: 'content://media/external/audio/media/502',
            title: 'Main Track',
            artist: 'Kira',
            durationMs: 210000,
            dateAddedSeconds: 1000,
          ),
        ]);
        await db.libraryDao.reconcileUnavailableTracks(ids.toSet());
        final playlist = await db.playlistDao.createPlaylist(
          id: 'pl-custom',
          rawName: 'Special Mix',
        );
        await db.playlistDao.addTracksToPlaylist(
          playlistId: playlist.id,
          trackIds: [ids[0]],
        );

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        // Delete "Playlist Only Track" from Library.
        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete from library'));
        await tester.pumpAndSettle();

        // Hidden from Library.
        expect(find.text('Playlist Only Track'), findsNothing);
        expect(find.text('Main Track'), findsOneWidget);

        // Open Playlists -> Special Mix: song is STILL there!
        await tester.tap(find.text('Playlists'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Special Mix'));
        await tester.pumpAndSettle();
        expect(find.text('Playlist Only Track'), findsOneWidget);

        // Open Settings -> Filtered tracks: removed track automatically appears there and can be restored!
        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Filtered tracks'));
        await tester.pumpAndSettle();
        expect(find.text('Playlist Only Track'), findsOneWidget);

        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        Navigator.of(tester.element(find.text('Filtered tracks').last)).pop();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();
        expect(find.text('Playlist Only Track'), findsOneWidget);

        await _drainDriftTimers(tester);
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

        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 601,
            contentUri: 'content://media/external/audio/media/601',
            title: 'تملي معاك',
            artist: 'عمرو دياب',
            durationMs: 240000,
            dateAddedSeconds: 2000,
          ),
        ]);
        await db.libraryDao.reconcileUnavailableTracks(ids.toSet());

        // Under English locale, Arabic title still resolves TextDirection.rtl
        // and keeps default start alignment (right-aligned for RTL text).
        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();
        final arabicTitleText = tester.widget<Text>(find.text('تملي معاك'));
        expect(arabicTitleText.textDirection, TextDirection.rtl);
        expect(arabicTitleText.textAlign, isNull);

        // Switch device locale to Arabic (RTL): app mirrors to TextDirection.rtl.
        tester.platformDispatcher.localeTestValue = const Locale('ar', 'EG');
        tester.platformDispatcher.localesTestValue = const [Locale('ar', 'EG')];
        addTearDown(() {
          tester.platformDispatcher.clearLocaleTestValue();
          tester.platformDispatcher.clearLocalesTestValue();
        });

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        expect(
          Directionality.of(tester.element(find.text('تملي معاك'))),
          TextDirection.rtl,
        );
        // In RTL, 3-dot button sits to the LEFT of the song title.
        final titleRect = tester.getRect(find.text('تملي معاك'));
        final moreRect = tester.getRect(find.byTooltip('Track options').first);
        expect(moreRect.right, lessThanOrEqualTo(titleRect.left + 4));

        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'queue has no standalone navigation tab and opens inline sheet from full player without redirecting',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 701,
            contentUri: 'content://media/external/audio/media/701',
            title: 'Current Song',
            artist: 'Hidden Artist',
            durationMs: 185000,
            dateAddedSeconds: 3000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 702,
            contentUri: 'content://media/external/audio/media/702',
            title: 'Next Song',
            artist: 'Hidden Artist',
            durationMs: 240000,
            dateAddedSeconds: 2000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 703,
            contentUri: 'content://media/external/audio/media/703',
            title: 'Third Song',
            artist: 'Hidden Artist',
            durationMs: 195000,
            dateAddedSeconds: 1000,
          ),
        ]);
        await db.libraryDao.reconcileUnavailableTracks(ids.toSet());
        final tracks = (await db.libraryDao.getTracksByIds(ids))
            .map(Track.fromRow)
            .toList();
        playback.emitSnapshot(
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

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        // Bottom bar has Library, Playlists, Settings — no standalone Queue tab.
        expect(find.text('Library'), findsOneWidget);
        expect(find.text('Playlists'), findsOneWidget);
        expect(find.text('Settings'), findsOneWidget);
        expect(find.text('Queue'), findsNothing);

        // Library rows display song title and duration, never artist metadata.
        expect(find.text('Current Song'), findsWidgets);
        expect(find.text('3:05'), findsWidgets);
        expect(find.text('Hidden Artist'), findsNothing);

        // Open FullPlayerScreen by tapping MiniPlayer.
        await tester.tap(find.byType(MiniPlayer));
        await tester.pumpAndSettle();
        expect(find.byType(FullPlayerScreen), findsOneWidget);

        // Tap queue icon on FullPlayerScreen: Up next sheet appears over FullPlayerScreen without popping it.
        await tester.ensureVisible(find.byIcon(Icons.queue_music_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.queue_music_rounded));
        await tester.pumpAndSettle();

        expect(find.byType(FullPlayerScreen), findsOneWidget);
        expect(find.text('Up next'), findsOneWidget);
        expect(find.text('Next Song'), findsOneWidget);
        expect(find.text('Third Song'), findsOneWidget);
        expect(find.text('Hidden Artist'), findsNothing);

        // Removing an upcoming song updates the queue inline.
        await tester.tap(find.byTooltip('Remove from queue').first);
        await tester.pumpAndSettle();
        expect(find.text('Next Song'), findsNothing);
        expect(find.text('Third Song'), findsOneWidget);

        // Dismiss sheet -> still on FullPlayerScreen.
        Navigator.of(tester.element(find.text('Up next'))).pop();
        await tester.pumpAndSettle();
        expect(find.byType(FullPlayerScreen), findsOneWidget);

        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'add tracks to playlist picker lists tracks in recently added order',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 801,
            contentUri: 'content://media/external/audio/media/801',
            title: 'Alpha Oldest',
            durationMs: 200000,
            dateAddedSeconds: 1000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 802,
            contentUri: 'content://media/external/audio/media/802',
            title: 'Zebra Newest',
            durationMs: 210000,
            dateAddedSeconds: 3000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 803,
            contentUri: 'content://media/external/audio/media/803',
            title: 'Middle Track',
            durationMs: 205000,
            dateAddedSeconds: 2000,
          ),
        ]);
        await db.libraryDao.reconcileUnavailableTracks(ids.toSet());
        await db.playlistDao.createPlaylist(
          id: 'pl-recent-order',
          rawName: 'Recent Picker',
        );

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Playlists'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Recent Picker'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add tracks'));
        await tester.pumpAndSettle();

        expect(find.text('Add tracks from Library'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Zebra Newest')).dy,
          lessThan(tester.getTopLeft(find.text('Middle Track')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Middle Track')).dy,
          lessThan(tester.getTopLeft(find.text('Alpha Oldest')).dy),
        );

        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'tracks without embedded artwork render default NYRO artwork asset',
      (tester) async {
        await tester.pumpWidget(
          _buildScopedApp(
            db: db,
            mediaStore: mediaStore,
            playback: playback,
            child: MaterialApp(
              theme: NyroTheme.buildDarkTheme(),
              home: const Scaffold(
                body: Center(
                  child: ArtworkThumbnail(
                    contentUri: 'content://media/external/audio/media/999',
                    size: 64,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final imageWidget = tester.widget<Image>(find.byType(Image));
        final provider = imageWidget.image;
        expect(provider, isA<ResizeImage>());
        final inner = (provider as ResizeImage).imageProvider;
        expect(inner, isA<AssetImage>());
        expect(
          (inner as AssetImage).assetName,
          ArtworkThumbnail.defaultArtworkAsset,
        );

        await _drainDriftTimers(tester);
      },
    );

    testWidgets(
      'Select tracks in Library and Playlist starts with nothing selected until user selects tracks',
      (tester) async {
        mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await db.libraryDao.upsertScannedBatch([
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 901,
            contentUri: 'content://media/external/audio/media/901',
            title: 'Track One',
            durationMs: 200000,
            dateAddedSeconds: 2000,
          ),
          const UpsertTrackInput(
            volumeName: 'external_primary',
            mediaStoreId: 902,
            contentUri: 'content://media/external/audio/media/902',
            title: 'Track Two',
            durationMs: 210000,
            dateAddedSeconds: 1000,
          ),
        ]);
        await db.libraryDao.reconcileUnavailableTracks(ids.toSet());
        final playlist = await db.playlistDao.createPlaylist(
          id: 'pl-select-test',
          rawName: 'Select Test',
        );
        await db.playlistDao.addTracksToPlaylist(
          playlistId: playlist.id,
          trackIds: ids,
        );

        await tester.pumpWidget(
          _buildScopedApp(db: db, mediaStore: mediaStore, playback: playback),
        );
        await tester.pumpAndSettle();

        // Library -> Select tracks starts with 0 selected and disabled actions.
        await tester.tap(find.byTooltip('Library options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select tracks'));
        await tester.pumpAndSettle();

        expect(find.text('0 selected'), findsOneWidget);
        final libCheckboxes = tester
            .widgetList<Checkbox>(find.byType(Checkbox))
            .toList();
        expect(libCheckboxes, hasLength(2));
        expect(libCheckboxes.every((cb) => cb.value == false), isTrue);

        IconButton libPlaylistBtn() => tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.playlist_add_rounded),
        );
        IconButton libQueueBtn() => tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.queue_music_rounded),
        );
        expect(libPlaylistBtn().onPressed, isNull);
        expect(libQueueBtn().onPressed, isNull);

        // Selecting a track enables actions; deselecting returns to 0 selected without exiting mode.
        await tester.tap(find.text('Track Two'));
        await tester.pumpAndSettle();
        expect(find.text('1 selected'), findsOneWidget);
        expect(libPlaylistBtn().onPressed, isNotNull);
        expect(libQueueBtn().onPressed, isNotNull);

        await tester.tap(find.text('Track Two'));
        await tester.pumpAndSettle();
        expect(find.text('0 selected'), findsOneWidget);
        expect(libPlaylistBtn().onPressed, isNull);

        // Cancel exits multi-select.
        await tester.tap(find.byTooltip('Cancel selection'));
        await tester.pumpAndSettle();
        expect(find.text('0 selected'), findsNothing);

        // Playlist detail -> Select tracks also starts with 0 selected.
        await tester.tap(find.text('Playlists'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select Test'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Playlist menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Select tracks'));
        await tester.pumpAndSettle();

        expect(find.text('0 selected'), findsOneWidget);
        final plCheckboxes = tester
            .widgetList<Checkbox>(find.byType(Checkbox))
            .toList();
        expect(plCheckboxes, hasLength(2));
        expect(plCheckboxes.every((cb) => cb.value == false), isTrue);

        IconButton removeBtn() => tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.remove_circle_outline_rounded),
        );
        expect(removeBtn().onPressed, isNull);

        await tester.tap(find.text('Track One'));
        await tester.pumpAndSettle();
        expect(find.text('1 selected'), findsOneWidget);
        expect(removeBtn().onPressed, isNotNull);

        await tester.tap(find.text('Track One'));
        await tester.pumpAndSettle();
        expect(find.text('0 selected'), findsOneWidget);
        expect(removeBtn().onPressed, isNull);

        await _drainDriftTimers(tester);
      },
    );
  });
}
