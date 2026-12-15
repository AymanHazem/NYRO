import 'package:drift/drift.dart';

@DataClassName('TrackRow')
@TableIndex(name: 'idx_tracks_title', columns: {#title})
@TableIndex(name: 'idx_tracks_artist', columns: {#artist})
@TableIndex(name: 'idx_tracks_album', columns: {#album})
@TableIndex(name: 'idx_tracks_available', columns: {#isAvailable})
class Tracks extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get volumeName => text()();
  IntColumn get mediaStoreId => integer()();
  TextColumn get contentUri => text()();
  TextColumn get title => text().nullable()();
  TextColumn get artist => text().nullable()();
  TextColumn get album => text().nullable()();
  IntColumn get durationMs => integer().nullable()();
  TextColumn get mimeType => text().nullable()();
  IntColumn get sizeBytes => integer().nullable()();
  IntColumn get dateAddedSeconds => integer().nullable()();
  IntColumn get dateModifiedSeconds => integer().nullable()();
  IntColumn get albumId => integer().nullable()();
  TextColumn get relativePath => text().nullable()();
  BoolColumn get isAvailable => boolean().withDefault(const Constant(true))();
  BoolColumn get userIncluded => boolean().withDefault(const Constant(false))();
  BoolColumn get userHidden => boolean().withDefault(const Constant(false))();
  BoolColumn get hasCustomTitle =>
      boolean().withDefault(const Constant(false))();
  IntColumn get createdAtMs => integer()();
  IntColumn get updatedAtMs => integer()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {volumeName, mediaStoreId},
  ];
}

@DataClassName('LibraryOrderRow')
@TableIndex(name: 'idx_library_order_position', columns: {#position})
class LibraryOrders extends Table {
  @override
  String get tableName => 'library_order';

  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {trackId};
}

@DataClassName('PlaylistRow')
class Playlists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get createdAtMs => integer()();
  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('PlaylistTrackRow')
@TableIndex(
  name: 'idx_playlist_tracks_order',
  columns: {#playlistId, #position},
)
@TableIndex(name: 'idx_playlist_tracks_track', columns: {#trackId})
class PlaylistTracks extends Table {
  @override
  String get tableName => 'playlist_tracks';

  TextColumn get playlistId =>
      text().references(Playlists, #id, onDelete: KeyAction.cascade)();
  IntColumn get trackId =>
      integer().references(Tracks, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  IntColumn get addedAtMs => integer()();

  @override
  Set<Column> get primaryKey => {playlistId, trackId};
}

@DataClassName('PlaybackStateRow')
class PlaybackStates extends Table {
  @override
  String get tableName => 'playback_state';

  IntColumn get id => integer()();
  IntColumn get currentTrackId => integer().nullable().references(
    Tracks,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get contextType => text().nullable()();
  TextColumn get contextId => text().nullable()();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  RealColumn get speed => real().withDefault(const Constant(1.0))();
  TextColumn get repeatMode => text().withDefault(const Constant('off'))();
  BoolColumn get shuffleEnabled =>
      boolean().withDefault(const Constant(false))();
  IntColumn get updatedAtMs => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ScanStateRow')
class ScanStates extends Table {
  @override
  String get tableName => 'scan_state';

  IntColumn get id => integer()();
  IntColumn get lastSuccessfulScanAtMs => integer().nullable()();
  IntColumn get lastFullReconciliationAtMs => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AppPreferenceRow')
class AppPreferences extends Table {
  @override
  String get tableName => 'app_preferences';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
