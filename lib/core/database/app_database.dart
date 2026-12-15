import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'daos/library_dao.dart';
import 'daos/playback_state_dao.dart';
import 'daos/playlist_dao.dart';
import 'tables/tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Tracks,
    LibraryOrders,
    Playlists,
    PlaylistTracks,
    PlaybackStates,
    ScanStates,
    AppPreferences,
  ],
  daos: [LibraryDao, PlaylistDao, PlaybackStateDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  AppDatabase.defaults()
    : super(
        driftDatabase(
          name: 'nyro_music_db',
          native: const DriftNativeOptions(shareAcrossIsolates: false),
        ),
      );

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.addColumn(tracks, tracks.userIncluded);
      }
      if (from < 3) {
        await m.addColumn(tracks, tracks.userHidden);
        await m.addColumn(tracks, tracks.hasCustomTitle);
      }
      if (from < 4) {
        await m.createTable(appPreferences);
      }
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
