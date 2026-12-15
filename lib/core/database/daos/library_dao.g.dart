// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'library_dao.dart';

// ignore_for_file: type=lint
mixin _$LibraryDaoMixin on DatabaseAccessor<AppDatabase> {
  $TracksTable get tracks => attachedDatabase.tracks;
  $LibraryOrdersTable get libraryOrders => attachedDatabase.libraryOrders;
  $ScanStatesTable get scanStates => attachedDatabase.scanStates;
  $PlaylistsTable get playlists => attachedDatabase.playlists;
  $PlaylistTracksTable get playlistTracks => attachedDatabase.playlistTracks;
  $PlaybackStatesTable get playbackStates => attachedDatabase.playbackStates;
  $AppPreferencesTable get appPreferences => attachedDatabase.appPreferences;
  LibraryDaoManager get managers => LibraryDaoManager(this);
}

class LibraryDaoManager {
  final _$LibraryDaoMixin _db;
  LibraryDaoManager(this._db);
  $$TracksTableTableManager get tracks =>
      $$TracksTableTableManager(_db.attachedDatabase, _db.tracks);
  $$LibraryOrdersTableTableManager get libraryOrders =>
      $$LibraryOrdersTableTableManager(_db.attachedDatabase, _db.libraryOrders);
  $$ScanStatesTableTableManager get scanStates =>
      $$ScanStatesTableTableManager(_db.attachedDatabase, _db.scanStates);
  $$PlaylistsTableTableManager get playlists =>
      $$PlaylistsTableTableManager(_db.attachedDatabase, _db.playlists);
  $$PlaylistTracksTableTableManager get playlistTracks =>
      $$PlaylistTracksTableTableManager(
        _db.attachedDatabase,
        _db.playlistTracks,
      );
  $$PlaybackStatesTableTableManager get playbackStates =>
      $$PlaybackStatesTableTableManager(
        _db.attachedDatabase,
        _db.playbackStates,
      );
  $$AppPreferencesTableTableManager get appPreferences =>
      $$AppPreferencesTableTableManager(
        _db.attachedDatabase,
        _db.appPreferences,
      );
}
