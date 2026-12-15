import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/platform/media_store_channel.dart';
import '../../../core/utils/formatters.dart';
import '../../player/domain/playback_context.dart';
import '../domain/track.dart';

enum LibrarySortMode {
  manual('Manual order'),
  title('Title (A-Z)'),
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

/// Optional preloaded library sort mode from app bootstrap so cold launches
/// render the persisted sort order immediately on frame 1 without flicker.
final initialLibrarySortModeProvider = Provider<LibrarySortMode?>((ref) {
  return null;
});

class PermissionController extends AsyncNotifier<AudioPermissionStatus> {
  bool _hasAutoScannedOnGrant = false;

  @override
  Future<AudioPermissionStatus> build() async {
    final status = await ref
        .read(mediaStoreClientProvider)
        .getAudioPermissionStatus();
    if (status.isGranted && !_hasAutoScannedOnGrant) {
      _hasAutoScannedOnGrant = true;
      unawaited(_scanIfNeededOnStartup());
      unawaited(
        ref
            .read(mediaStoreClientProvider)
            .requestNotificationPermission(onlyIfNotAskedBefore: true),
      );
    }
    return status;
  }

  Future<void> _scanIfNeededOnStartup() async {
    // Avoid expensive full scan on every launch if a recent scan already exists;
    // still scan immediately on first launch or empty library.
    final scanState = await ref.read(libraryRepositoryProvider).getScanState();
    final existingTracks = await ref
        .read(libraryRepositoryProvider)
        .getOrderedTracks();
    if (scanState?.lastSuccessfulScanAtMs == null || existingTracks.isEmpty) {
      await ref.read(scanCoordinatorProvider).scanLibrary();
    }
  }

  Future<AudioPermissionStatus> refreshStatus({
    bool scanIfGranted = true,
  }) async {
    final previous = state.value;
    final next = await ref
        .read(mediaStoreClientProvider)
        .getAudioPermissionStatus();
    state = AsyncData(next);

    if (next.isGranted && scanIfGranted) {
      final becameGranted = previous != AudioPermissionStatus.granted;
      if (becameGranted || !_hasAutoScannedOnGrant) {
        _hasAutoScannedOnGrant = true;
        unawaited(ref.read(scanCoordinatorProvider).scanLibrary());
      }
    }
    return next;
  }

  Future<AudioPermissionStatus> requestPermission() async {
    final next = await ref
        .read(mediaStoreClientProvider)
        .requestAudioPermission();
    state = AsyncData(next);
    if (next.isGranted) {
      _hasAutoScannedOnGrant = true;
      unawaited(ref.read(scanCoordinatorProvider).scanLibrary());
    }
    return next;
  }

  Future<bool> openSettings() {
    return ref.read(mediaStoreClientProvider).openAppSettings();
  }
}

final permissionControllerProvider =
    AsyncNotifierProvider<PermissionController, AudioPermissionStatus>(
      PermissionController.new,
    );

class LibraryUiState {
  const LibraryUiState({
    this.sortMode = LibrarySortMode.recentlyAdded,
    this.isReorderMode = false,
    this.isMultiSelect = false,
    this.selectedTrackIds = const {},
  });

  final LibrarySortMode sortMode;
  final bool isReorderMode;
  final bool isMultiSelect;
  final Set<int> selectedTrackIds;

  LibraryUiState copyWith({
    LibrarySortMode? sortMode,
    bool? isReorderMode,
    bool? isMultiSelect,
    Set<int>? selectedTrackIds,
  }) {
    return LibraryUiState(
      sortMode: sortMode ?? this.sortMode,
      isReorderMode: isReorderMode ?? this.isReorderMode,
      isMultiSelect: isMultiSelect ?? this.isMultiSelect,
      selectedTrackIds: selectedTrackIds ?? this.selectedTrackIds,
    );
  }
}

class LibraryController extends Notifier<LibraryUiState> {
  bool _userUpdatedSortMode = false;

  @override
  LibraryUiState build() {
    _userUpdatedSortMode = false;
    final preloaded = ref.watch(initialLibrarySortModeProvider);
    if (preloaded == null) {
      unawaited(_hydratePersistedSortMode());
    }
    return LibraryUiState(sortMode: preloaded ?? LibrarySortMode.recentlyAdded);
  }

  Future<void> _hydratePersistedSortMode() async {
    final savedName = await ref
        .read(libraryRepositoryProvider)
        .getLibrarySortModeName();
    final savedMode = LibrarySortMode.tryParse(savedName);
    if (!ref.mounted || _userUpdatedSortMode || savedMode == null) return;
    if (state.sortMode != savedMode) {
      state = state.copyWith(sortMode: savedMode);
    }
  }

  void setSortMode(LibrarySortMode mode) {
    _userUpdatedSortMode = true;
    state = state.copyWith(
      sortMode: mode,
      isReorderMode: mode == LibrarySortMode.manual
          ? state.isReorderMode
          : false,
    );
    unawaited(
      ref.read(libraryRepositoryProvider).setLibrarySortModeName(mode.name),
    );
  }

  void toggleReorderMode() {
    final next = !state.isReorderMode;
    if (next) {
      _userUpdatedSortMode = true;
      unawaited(
        ref
            .read(libraryRepositoryProvider)
            .setLibrarySortModeName(LibrarySortMode.manual.name),
      );
    }
    state = state.copyWith(
      sortMode: next ? LibrarySortMode.manual : state.sortMode,
      isReorderMode: next,
      isMultiSelect: false,
      selectedTrackIds: const {},
    );
  }

  void enterMultiSelect([int? initialTrackId]) {
    state = state.copyWith(
      isReorderMode: false,
      isMultiSelect: true,
      selectedTrackIds: initialTrackId == null ? const {} : {initialTrackId},
    );
  }

  void toggleTrackSelection(int trackId) {
    final next = Set<int>.of(state.selectedTrackIds);
    if (!next.remove(trackId)) {
      next.add(trackId);
    }
    state = state.copyWith(selectedTrackIds: next);
  }

  void selectAll(List<Track> tracks) {
    state = state.copyWith(
      isMultiSelect: true,
      selectedTrackIds: {for (final t in tracks) t.id},
    );
  }

  void exitMultiSelect() {
    state = state.copyWith(isMultiSelect: false, selectedTrackIds: const {});
  }

  Future<void> triggerRescan() async {
    final status = await ref
        .read(permissionControllerProvider.notifier)
        .refreshStatus(scanIfGranted: false);
    if (!status.isGranted) return;
    await ref.read(scanCoordinatorProvider).scanLibrary();
  }

  /// Persists global manual order without touching any playlist order, and
  /// reconciles the active queue if it plays from the library.
  Future<void> reorderGlobalLibrary(int oldIndex, int newIndex) async {
    _userUpdatedSortMode = true;
    await ref
        .read(libraryRepositoryProvider)
        .reorderLibrary(oldIndex, newIndex);
    await ref
        .read(libraryRepositoryProvider)
        .setLibrarySortModeName(LibrarySortMode.manual.name);
    final updated = await ref
        .read(libraryRepositoryProvider)
        .getOrderedTracks();
    await ref
        .read(playbackHandlerProvider)
        .reconcileActiveSource(
          sourceType: PlaybackContextType.library,
          updatedTracks: updated,
        );
  }

  /// Reorders the currently visible library list (switching to manual order
  /// seamlessly if the user dragged while viewing another sort mode) and
  /// persists manual order mode across restarts.
  Future<void> reorderVisibleLibrary(
    List<Track> visibleTracks,
    int oldIndex,
    int newIndex,
  ) async {
    if (state.sortMode == LibrarySortMode.manual) {
      await reorderGlobalLibrary(oldIndex, newIndex);
      return;
    }
    _userUpdatedSortMode = true;
    final reordered = reorderList(visibleTracks, oldIndex, newIndex);
    await ref
        .read(libraryRepositoryProvider)
        .setAvailableLibraryOrder(reordered.map((t) => t.id).toList());
    await ref
        .read(libraryRepositoryProvider)
        .setLibrarySortModeName(LibrarySortMode.manual.name);
    state = state.copyWith(sortMode: LibrarySortMode.manual);
    final updated = await ref
        .read(libraryRepositoryProvider)
        .getOrderedTracks();
    await ref
        .read(playbackHandlerProvider)
        .reconcileActiveSource(
          sourceType: PlaybackContextType.library,
          updatedTracks: updated,
        );
  }

  /// Manually includes or excludes a short (< 2 min) track in the library.
  Future<void> setTrackUserIncluded(int trackId, bool included) async {
    await ref
        .read(libraryRepositoryProvider)
        .setTrackUserIncluded(trackId, included);
    final updated = await ref
        .read(libraryRepositoryProvider)
        .getOrderedTracks();
    await ref
        .read(playbackHandlerProvider)
        .reconcileActiveSource(
          sourceType: PlaybackContextType.library,
          updatedTracks: updated,
        );
  }

  /// Renames a song's display title inside NYRO and updates any active queue
  /// or playback notification metadata immediately.
  Future<Track?> renameTrack(Track track, String newTitle) async {
    final updated = await ref
        .read(libraryRepositoryProvider)
        .renameTrack(track.id, newTitle);
    if (updated != null) {
      await ref.read(playbackHandlerProvider).updateTrackMetadata(updated);
    }
    return updated;
  }

  /// Hides a song from NYRO's main library while keeping it in playlists and
  /// leaving the audio file intact on device storage.
  Future<void> deleteTrackFromLibrary(Track track) async {
    await ref.read(libraryRepositoryProvider).deleteTrackFromLibrary(track.id);
    final updated = await ref
        .read(libraryRepositoryProvider)
        .getOrderedTracks();
    await ref
        .read(playbackHandlerProvider)
        .reconcileActiveSource(
          sourceType: PlaybackContextType.library,
          updatedTracks: updated,
        );
  }

  /// Deletes the audio file from Android device storage and removes it from
  /// NYRO's library, playlists, and active playback queue when confirmed.
  Future<DeviceDeleteResult> deleteTrackFromDevice(Track track) async {
    final result = await ref
        .read(mediaStoreClientProvider)
        .deleteTrackFromDevice(contentUri: track.contentUri);
    if (result == DeviceDeleteResult.deleted) {
      await ref
          .read(libraryRepositoryProvider)
          .deleteTrackPermanently(track.id);
      await ref.read(playbackHandlerProvider).removeTrackById(track.id);
    }
    return result;
  }

  Future<bool> shareTrack(Track track) {
    return ref
        .read(mediaStoreClientProvider)
        .shareAudioTrack(
          contentUri: track.contentUri,
          title: track.displayTitle,
          mimeType: track.mimeType,
        );
  }

  Future<RingtoneResult> setTrackAsRingtone(Track track) {
    return ref
        .read(mediaStoreClientProvider)
        .setAsRingtone(
          contentUri: track.contentUri,
          title: track.displayTitle,
          mimeType: track.mimeType,
        );
  }

  Future<void> playFromLibrary(
    List<Track> visibleTracks,
    int startTrackId, {
    bool? shuffleOverride,
  }) {
    return ref
        .read(playbackHandlerProvider)
        .playFromSource(
          sourceTracks: visibleTracks,
          startTrackId: startTrackId,
          context: const PlaybackContext.library(),
          shuffleOverride: shuffleOverride,
        );
  }

  List<Track> applySort(List<Track> manualOrderedTracks) {
    return switch (state.sortMode) {
      LibrarySortMode.manual => manualOrderedTracks,
      LibrarySortMode.title =>
        List<Track>.of(manualOrderedTracks)..sort(
          (a, b) => a.displayTitle.toLowerCase().compareTo(
            b.displayTitle.toLowerCase(),
          ),
        ),
      LibrarySortMode.recentlyAdded =>
        List<Track>.of(manualOrderedTracks)..sort((a, b) {
          final bAdded = b.dateAddedSeconds ?? 0;
          final aAdded = a.dateAddedSeconds ?? 0;
          final cmp = bAdded.compareTo(aAdded);
          return cmp != 0 ? cmp : b.id.compareTo(a.id);
        }),
    };
  }
}

final libraryControllerProvider =
    NotifierProvider<LibraryController, LibraryUiState>(LibraryController.new);

/// Memoized sorted library list so playback/selection rebuilds never re-sort
/// thousands of tracks on the UI thread.
final visibleLibraryTracksProvider = Provider<List<Track>>((ref) {
  final rawTracks = ref.watch(libraryTracksProvider).value ?? const <Track>[];
  final sortMode = ref.watch(
    libraryControllerProvider.select((s) => s.sortMode),
  );
  return switch (sortMode) {
    LibrarySortMode.manual => rawTracks,
    LibrarySortMode.title =>
      List<Track>.of(rawTracks)..sort(
        (a, b) => a.displayTitle.toLowerCase().compareTo(
          b.displayTitle.toLowerCase(),
        ),
      ),
    LibrarySortMode.recentlyAdded =>
      List<Track>.of(rawTracks)..sort((a, b) {
        final bAdded = b.dateAddedSeconds ?? 0;
        final aAdded = a.dateAddedSeconds ?? 0;
        final cmp = bAdded.compareTo(aAdded);
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      }),
  };
});
