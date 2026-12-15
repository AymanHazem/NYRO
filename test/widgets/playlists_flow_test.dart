import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nyro/core/platform/media_store_channel.dart';

import '../helpers/test_fixtures.dart';

void main() {
  group('Playlists & multi-select widget tests', () {
    late NyroWidgetTestHarness harness;

    setUp(() => harness = NyroWidgetTestHarness());
    tearDown(() => harness.dispose());

    testWidgets(
      'playlist create, empty state, rename, and delete work end-to-end',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;

        await harness.pumpApp(tester);

        await tester.tap(find.text('Playlists'));
        await tester.pumpAndSettle();
        expect(find.text('No playlists yet'), findsOneWidget);

        await tester.tap(find.text('Create playlist'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Late Night');
        await tester.tap(find.text('Create'));
        await tester.pumpAndSettle();

        expect(find.text('Late Night'), findsOneWidget);
        expect(find.text('This playlist is empty'), findsOneWidget);
        expect(find.text('Add tracks'), findsOneWidget);

        await tester.tap(find.byTooltip('Playlist menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rename playlist'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Midnight Synth');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('Midnight Synth'), findsOneWidget);

        await tester.tap(find.byTooltip('Playlist menu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete playlist'));
        await tester.pumpAndSettle();
        expect(find.text('Delete playlist?'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Delete playlist'));
        await tester.pumpAndSettle();

        expect(find.text('No playlists yet'), findsOneWidget);
        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'add tracks to playlist picker lists tracks in recently added order',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        await harness.seedLibrary([
          sampleTrackInput(
            801,
            title: 'Alpha Oldest',
            durationMs: 200000,
            dateAddedSeconds: 1000,
          ),
          sampleTrackInput(
            802,
            title: 'Zebra Newest',
            durationMs: 210000,
            dateAddedSeconds: 3000,
          ),
          sampleTrackInput(
            803,
            title: 'Middle Track',
            durationMs: 205000,
            dateAddedSeconds: 2000,
          ),
        ]);
        await harness.db.playlistDao.createPlaylist(
          id: 'pl-recent-order',
          rawName: 'Recent Picker',
        );

        await harness.pumpApp(tester);

        await tester.tap(find.text('Playlists'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Recent Picker'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add tracks'));
        await tester.pumpAndSettle();

        expect(find.text('Add tracks from library'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Zebra Newest')).dy,
          lessThan(tester.getTopLeft(find.text('Middle Track')).dy),
        );
        expect(
          tester.getTopLeft(find.text('Middle Track')).dy,
          lessThan(tester.getTopLeft(find.text('Alpha Oldest')).dy),
        );

        await harness.drainTimers(tester);
      },
    );

    testWidgets(
      'Select tracks in Library and Playlist starts with nothing selected until user selects tracks',
      (tester) async {
        harness.mediaStore.permissionStatus = AudioPermissionStatus.granted;
        final ids = await harness.seedLibrary([
          sampleTrackInput(
            901,
            title: 'Track One',
            durationMs: 200000,
            dateAddedSeconds: 2000,
          ),
          sampleTrackInput(
            902,
            title: 'Track Two',
            durationMs: 210000,
            dateAddedSeconds: 1000,
          ),
        ]);
        final playlist = await harness.db.playlistDao.createPlaylist(
          id: 'pl-select-test',
          rawName: 'Select Test',
        );
        await harness.db.playlistDao.addTracksToPlaylist(
          playlistId: playlist.id,
          trackIds: ids,
        );

        await harness.pumpApp(tester);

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

        await tester.tap(find.text('Track Two'));
        await tester.pumpAndSettle();
        expect(find.text('1 selected'), findsOneWidget);
        expect(libPlaylistBtn().onPressed, isNotNull);
        expect(libQueueBtn().onPressed, isNotNull);

        await tester.tap(find.text('Track Two'));
        await tester.pumpAndSettle();
        expect(find.text('0 selected'), findsOneWidget);
        expect(libPlaylistBtn().onPressed, isNull);

        await tester.tap(find.byTooltip('Cancel selection'));
        await tester.pumpAndSettle();
        expect(find.text('0 selected'), findsNothing);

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

        await harness.drainTimers(tester);
      },
    );
  });
}
