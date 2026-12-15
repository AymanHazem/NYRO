import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/platform/media_store_channel.dart';
import '../../../core/utils/list_reorder.dart';
import '../../player/domain/playback_context.dart';
import '../domain/library_sort_mode.dart';
import '../domain/track.dart';
import 'permission_controller.dart';

export '../domain/library_sort_mode.dart';
export 'permission_controller.dart';

/// Optional preloaded library sort mode from app bootstrap so cold launches
/// render the persisted sort order immediately on frame 1 without flicker.
final initialLibrarySortModeProvider = Provider<LibrarySortMode?>((ref) {
  return null;
});

class LibraryUiState {
  const LibraryUiState({
    this.sortMode = LibrarySortMode.recentlyAdded,
    this.isMultiSelect = false,
    this.isReorderMode = false,
    this.selectedTrackIds = const {},
  });

  final LibrarySortMode sortMode;
  final bool isMultiSelect;
  final bool isReorderMode;
  final Set<int> selectedTrackIds;

  LibraryUiState copyWith({
    LibrarySortMode? sortMode,
    bool? isMultiSelect,
    bool? isReorderMode,
    Set<int>? selectedTrackIds,
  }) {
    return LibraryUiState(
      sortMode: sortMode ?? this.sortMode,
      isMultiSelect: isMultiSelect ?? this.isMultiSelect,
      isReorderMode: isReorderMode ?? this.isReorderMode,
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
    final savedMode = await ref
        .read(libraryRepositoryProvider)
        .getLibrarySortMode();
    if (!ref.mounted || _userUpdatedSortMode || savedMode == null) return;
    if (state.sortMode != savedMode) {
      state = state.copyWith(sortMode: savedMode);
    }
  }

  void setSortMode(LibrarySortMode mode) {
    _userUpdatedSortMode = true;
    state = state.copyWith(sortMode: mode);
    unawaited(ref.read(libraryRepositoryProvider).setLibrarySortMode(mode));
  }

  void enterMultiSelect([int? initialTrackId]) {
    state = state.copyWith(
      isMultiSelect: true,
      isReorderMode: false,
      selectedTrackIds: initialTrackId == null ? const {} : {initialTrackId},
    );
  }

  void toggleReorderMode() {
    state = state.copyWith(
      isReorderMode: !state.isReorderMode,
      isMultiSelect: false,
      selectedTrackIds: const {},
    );
  }

  void exitReorderMode() {
    if (!state.isReorderMode) return;
    state = state.copyWith(isReorderMode: false);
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

  Future<int> addSelectedToQueue(List<Track> visibleTracks) async {
    final selectedIds = state.selectedTrackIds;
    if (selectedIds.isEmpty) return 0;

    final tracksToAdd = [
      for (final track in visibleTracks)
        if (selectedIds.contains(track.id) && track.isAvailable) track,
    ];
    exitMultiSelect();
    if (tracksToAdd.isEmpty) return 0;

    await ref.read(playbackHandlerProvider).addTracksToQueue(tracksToAdd);
    return tracksToAdd.length;
  }

  Future<void> triggerRescan() async {
    final status = await ref
        .read(permissionControllerProvider.notifier)
        .refreshStatus(scanIfGranted: false);
    if (!ref.mounted || !status.isGranted) return;
    await ref.read(scanCoordinatorProvider).scanLibrary();
  }

  /// Reorders the currently visible library list (switching to manual order
  /// seamlessly if the user dragged while viewing another sort mode) and
  /// persists manual order mode across restarts without touching playlists.
  Future<void> reorderVisibleLibrary(
    List<Track> visibleTracks,
    int oldIndex,
    int newIndex,
  ) async {
    final wasManual = state.sortMode == LibrarySortMode.manual;
    _userUpdatedSortMode = true;
    if (!wasManual) {
      // Flip UI sort mode BEFORE persisting so Drift's update renders directly
      // in manual order without a single-frame snap-back flicker.
      state = state.copyWith(sortMode: LibrarySortMode.manual);
    }

    final repo = ref.read(libraryRepositoryProvider);
    if (wasManual) {
      await repo.reorderLibrary(oldIndex, newIndex);
    } else {
      final reordered = reorderList(visibleTracks, oldIndex, newIndex);
      await repo.setAvailableLibraryOrder([for (final t in reordered) t.id]);
    }
    await repo.setLibrarySortMode(LibrarySortMode.manual);
    if (!ref.mounted) return;
    await _reconcileActiveLibraryQueue();
  }

  /// Manually includes or excludes a short (< 2 min) track in the library.
  Future<void> setTrackUserIncluded(int trackId, bool included) async {
    await ref
        .read(libraryRepositoryProvider)
        .setTrackUserIncluded(trackId, included);
    if (!ref.mounted) return;
    await _reconcileActiveLibraryQueue();
  }

  /// Renames a song's display title inside NYRO and updates any active queue
  /// or playback notification metadata immediately.
  Future<Track?> renameTrack(Track track, String newTitle) async {
    final updated = await ref
        .read(libraryRepositoryProvider)
        .renameTrack(track.id, newTitle);
    if (!ref.mounted) return updated;
    if (updated != null) {
      await ref.read(playbackHandlerProvider).updateTrackMetadata(updated);
    }
    return updated;
  }

  /// Hides a song from NYRO's main library while keeping it in playlists and
  /// leaving the audio file intact on device storage.
  Future<void> deleteTrackFromLibrary(Track track) async {
    await ref.read(libraryRepositoryProvider).deleteTrackFromLibrary(track.id);
    if (!ref.mounted) return;
    await _reconcileActiveLibraryQueue();
  }

  Future<void> _reconcileActiveLibraryQueue() async {
    final updated = await ref
        .read(libraryRepositoryProvider)
        .getOrderedTracks();
    if (!ref.mounted) return;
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
    if (!ref.mounted) return result;
    if (result == DeviceDeleteResult.deleted) {
      await ref
          .read(libraryRepositoryProvider)
          .deleteTrackPermanently(track.id);
      if (!ref.mounted) return result;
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
    return sortLibraryTracks(manualOrderedTracks, state.sortMode);
  }
}

final libraryControllerProvider =
    NotifierProvider<LibraryController, LibraryUiState>(LibraryController.new);

/// Memoized sorted library list so playback/selection rebuilds never re-sort
/// the library on every frame.
final visibleLibraryTracksProvider = Provider<List<Track>>((ref) {
  final rawTracks = ref.watch(libraryTracksProvider).value ?? const <Track>[];
  final sortMode = ref.watch(
    libraryControllerProvider.select((s) => s.sortMode),
  );
  return sortLibraryTracks(rawTracks, sortMode);
});
