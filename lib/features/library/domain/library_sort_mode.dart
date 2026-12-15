import 'track.dart';

enum LibrarySortMode {
  manual('Manual order'),
  title('Title (A–Z)'),
  recentlyAdded('Recently added');

  const LibrarySortMode(this.label);
  final String label;

  static LibrarySortMode? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final mode in values) {
      if (mode.name == raw) return mode;
    }
    return null;
  }
}

List<Track> sortLibraryTracks(List<Track> tracks, LibrarySortMode sortMode) {
  return switch (sortMode) {
    LibrarySortMode.manual => tracks,
    LibrarySortMode.title =>
      List<Track>.of(tracks)..sort((a, b) {
        final cmp = a.displayTitle.toLowerCase().compareTo(
          b.displayTitle.toLowerCase(),
        );
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      }),
    LibrarySortMode.recentlyAdded =>
      List<Track>.of(tracks)..sort((a, b) {
        final bAdded = b.dateAddedSeconds ?? 0;
        final aAdded = a.dateAddedSeconds ?? 0;
        final cmp = bAdded.compareTo(aAdded);
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      }),
  };
}
