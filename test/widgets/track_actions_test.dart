import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nyro/core/platform/media_store_channel.dart';

import '../helpers/test_fixtures.dart';

void main() {
  group('Track actions & deletion widget tests', () {
    late NyroWidgetTestHarness harness;

    setUp(() => harness = NyroWidgetTestHarness());
    tearDown(() => harness.dispose());

    Future<void> openFirstTrackDeleteOption(
      WidgetTester tester,
      String optionText,
    ) async {
      await tester.tap(find.byTooltip('Track options').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Delete track'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete track'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(optionText));
      await tester.pumpAndSettle();
    }

    testWidgets(
      '3-dot track menu exposes ringtone, share, rename, two-option delete and removes play next / move to position',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        await harness.seedLibrary([
          sampleTrackInput(
            301,
            title: 'Alpha Song',
            artist: 'Kira',
            dateAddedSeconds: 2000,
          ),
          sampleTrackInput(
            302,
            title: 'Beta Song',
            artist: 'Kira',
            dateAddedSeconds: 1000,
          ),
        ]);

        await harness.pumpApp(tester);

        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();

        expect(find.text('Add to queue'), findsOneWidget);
        expect(find.text('Add to playlist'), findsOneWidget);
        expect(find.text('Rename track'), findsOneWidget);
        expect(find.text('Set as ringtone'), findsOneWidget);
        expect(find.text('Share track'), findsOneWidget);
        expect(find.text('Track details'), findsOneWidget);
        expect(find.text('Delete track'), findsOneWidget);
        expect(find.text('Play next'), findsNothing);
        expect(find.text('Move to position'), findsNothing);

        await tester.tap(find.text('Set as ringtone'));
        await tester.pumpAndSettle();
        expect(harness.mediaStore.ringtoneUris, [
          'content://media/external_primary/audio/media/301',
        ]);

        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Share track'));
        await tester.pumpAndSettle();
        expect(harness.mediaStore.sharedUris, [
          'content://media/external_primary/audio/media/301',
        ]);

        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rename track'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Alpha Renamed');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Alpha Renamed'), findsOneWidget);

        await openFirstTrackDeleteOption(tester, 'Remove from library');
        expect(find.text('Alpha Renamed'), findsNothing);
        expect(harness.mediaStore.deletedDeviceUris, isEmpty);
        expect(find.text('Beta Song'), findsOneWidget);

        await openFirstTrackDeleteOption(tester, 'Delete from device');
        expect(harness.mediaStore.deletedDeviceUris, [
          'content://media/external_primary/audio/media/302',
        ]);
        expect(find.text('Beta Song'), findsNothing);
        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'deleting a song from library hides it from Library while keeping it in its playlist',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await harness.seedLibrary([
          sampleTrackInput(
            501,
            title: 'Playlist Only Track',
            artist: 'Kira',
            dateAddedSeconds: 2000,
          ),
          sampleTrackInput(
            502,
            title: 'Main Track',
            artist: 'Kira',
            dateAddedSeconds: 1000,
          ),
        ]);
        final playlist = await harness.db.playlistDao.createPlaylist(
          id: 'pl-custom',
          rawName: 'Special Mix',
        );
        await harness.db.playlistDao.addTracksToPlaylist(
          playlistId: playlist.id,
          trackIds: [ids[0]],
        );

        await harness.pumpApp(tester);

        await openFirstTrackDeleteOption(tester, 'Remove from library');
        expect(find.text('Playlist Only Track'), findsNothing);
        expect(find.text('Main Track'), findsOneWidget);

        await tester.tap(find.text('Playlists'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Special Mix'));
        await tester.pumpAndSettle();
        expect(find.text('Playlist Only Track'), findsOneWidget);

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

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'cancelled ringtone write consent shows Ringtone not changed feedback',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        harness.mediaStore.nextRingtoneResult = RingtoneResult.cancelled;
        await harness.seedLibrary([
          sampleTrackInput(
            601,
            title: 'Consent Track',
            artist: 'Kira',
            dateAddedSeconds: 1000,
          ),
        ]);

        await harness.pumpApp(tester);

        await tester.tap(find.byTooltip('Track options').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Set as ringtone'));
        await tester.pumpAndSettle();

        expect(find.text('Ringtone not changed.'), findsOneWidget);
        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'removing a track from Library preserves active Library queue sort order',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        await harness.seedLibrary([
          sampleTrackInput(701, title: 'Alpha Oldest', dateAddedSeconds: 1000),
          sampleTrackInput(702, title: 'Beta Middle', dateAddedSeconds: 2000),
          sampleTrackInput(703, title: 'Gamma Newest', dateAddedSeconds: 3000),
        ]);

        await harness.pumpApp(tester);

        // Default sort is recentlyAdded: [Gamma Newest, Beta Middle, Alpha Oldest].
        await tester.tap(find.text('Gamma Newest'));
        await tester.pumpAndSettle();
        expect(
          harness.playback.currentSnapshot.queue.tracks
              .map((t) => t.title)
              .toList(),
          ['Gamma Newest', 'Beta Middle', 'Alpha Oldest'],
        );

        // Hide Beta Middle (index 1) from Library -> remaining queue stays in recentlyAdded order.
        await tester.tap(find.byTooltip('Track options').at(1));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Delete track'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete track'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove from library'));
        await tester.pumpAndSettle();

        expect(
          harness.playback.currentSnapshot.queue.tracks
              .map((t) => t.title)
              .toList(),
          ['Gamma Newest', 'Alpha Oldest'],
        );
        await harness.drainTimers(tester);
      },
    );
  });
}
