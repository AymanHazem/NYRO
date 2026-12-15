import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/platform/media_store_channel.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/nyro_emblem.dart';
import '../../../shared/widgets/nyro_motion.dart';
import '../../../shared/widgets/nyro_skeleton.dart';
import '../../../shared/widgets/track_actions_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../data/scan_coordinator.dart';
import '../domain/track.dart';
import 'library_controller.dart';
import 'widgets/filtered_tracks_sheet.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final permissionAsync = ref.watch(permissionControllerProvider);
    final tracksAsync = ref.watch(libraryTracksProvider);
    final visibleTracks = ref.watch(visibleLibraryTracksProvider);
    final filteredTracks =
        ref.watch(durationFilteredTracksProvider).value ?? const <Track>[];
    final scanProgress =
        ref.watch(scanProgressProvider).value ?? const ScanProgressState();
    final uiState = ref.watch(libraryControllerProvider);
    final controller = ref.read(libraryControllerProvider.notifier);

    final currentTrackId = ref.watch(
      playbackSnapshotProvider.select((s) => s.value?.currentTrack?.id),
    );
    final isPlaying = ref.watch(
      playbackSnapshotProvider.select((s) => s.value?.isPlaying ?? false),
    );

    final rawTracks = tracksAsync.value ?? const <Track>[];
    final allowDirectReorder = !uiState.isMultiSelect;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: uiState.isMultiSelect
          ? _buildMultiSelectAppBar(context, ref, uiState, visibleTracks)
          : _buildNormalAppBar(
              context,
              ref,
              uiState,
              rawTracks,
              permissionAsync.value?.isGranted ?? false,
              scanProgress.isScanning,
            ),
      body: Stack(
        children: [
          // Subtle nocturnal top-edge atmosphere, keeping >92% near-black.
          Positioned(
            top: -120,
            left: -40,
            right: -40,
            height: 220,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.45, -0.4),
                    radius: 0.9,
                    colors: [
                      tokens.accentStrong.withValues(alpha: 0.08),
                      tokens.canvas.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          permissionAsync.when(
            loading: () => const TrackListSkeleton(),
            error: (_, _) => EmptyStateView(
              icon: Icons.error_outline_rounded,
              title: 'Could not check audio access',
              message: 'NYRO could not verify Android media permission. Try checking again.',
              primaryActionLabel: 'Retry',
              onPrimaryAction: () => ref
                  .read(permissionControllerProvider.notifier)
                  .refreshStatus(),
              isError: true,
            ),
            data: (permissionStatus) {
              if (!permissionStatus.isGranted) {
                return _PermissionGateView(status: permissionStatus);
              }

              return Column(
                children: [
                  if (scanProgress.isScanning)
                    _ScanStatusBanner(scannedCount: scanProgress.scannedCount),
                  if (scanProgress.phase == ScanPhase.error &&
                      scanProgress.errorMessage != null)
                    _ScanErrorBanner(
                      message: scanProgress.errorMessage!,
                      onRetry: controller.triggerRescan,
                    ),
                  if (uiState.isReorderMode)
                    _ReorderModeBanner(onDone: controller.toggleReorderMode),
                  Expanded(
                    child: tracksAsync.when(
                      loading: () => const TrackListSkeleton(),
                      error: (_, _) => EmptyStateView(
                        icon: Icons.storage_rounded,
                        title: 'Could not load library',
                        message: 'NYRO could not read your local database. Try rescanning.',
                        primaryActionLabel: 'Rescan library',
                        onPrimaryAction: controller.triggerRescan,
                        isError: true,
                      ),
                      data: (_) {
                        if (visibleTracks.isEmpty) {
                          if (scanProgress.isScanning) {
                            return const TrackListSkeleton(itemCount: 6);
                          }
                          if (filteredTracks.isNotEmpty) {
                            return EmptyStateView(
                              icon: Icons.filter_alt_outlined,
                              title: 'All audio tracks were filtered',
                              message:
                                  '${formatTrackCount(filteredTracks.length)} on this phone are shorter than 2 minutes. Review them to add any track manually.',
                              primaryActionLabel: 'Review filtered tracks',
                              onPrimaryAction: () =>
                                  showFilteredTracksSheet(context),
                              secondaryActionLabel: 'Rescan library',
                              onSecondaryAction: controller.triggerRescan,
                            );
                          }
                          return EmptyStateView(
                            icon: Icons.library_music_outlined,
                            title: 'No audio files found',
                            message: 'NYRO did not find audio files in Android MediaStore. Add local audio to your phone, then rescan.',
                            primaryActionLabel: 'Rescan library',
                            onPrimaryAction: controller.triggerRescan,
                          );
                        }

                        return RefreshIndicator(
                          color: tokens.accent,
                          backgroundColor: tokens.deckElevated,
                          onRefresh: controller.triggerRescan,
                          child: allowDirectReorder
                              ? ReorderableListView.builder(
                                  padding: const EdgeInsets.only(
                                    top: NyroSpacing.xxs,
                                    bottom: NyroLayout.listBottomClearance,
                                  ),
                                  itemExtent: NyroLayout.trackRowHeight,
                                  scrollCacheExtent:
                                      const ScrollCacheExtent.pixels(600),
                                  buildDefaultDragHandles: false,
                                  proxyDecorator: nyroReorderProxyDecorator,
                                  itemCount: visibleTracks.length,
                                  onReorderItem: (oldIndex, newIndex) {
                                    HapticFeedback.selectionClick();
                                    final flutterTarget = oldIndex < newIndex
                                        ? newIndex + 1
                                        : newIndex;
                                    controller.reorderVisibleLibrary(
                                      visibleTracks,
                                      oldIndex,
                                      flutterTarget,
                                    );
                                  },
                                  itemBuilder: (context, index) {
                                    final track = visibleTracks[index];
                                    final isCurrent =
                                        track.id == currentTrackId;
                                    return TrackTile(
                                      key: ValueKey('lib_${track.id}'),
                                      track: track,
                                      isCurrent: isCurrent,
                                      isPlaying: isCurrent && isPlaying,
                                      isReorderMode: uiState.isReorderMode,
                                      enableDirectReorder: true,
                                      reorderIndex: index,
                                      onTap: () => controller.playFromLibrary(
                                        visibleTracks,
                                        track.id,
                                      ),
                                      onMorePressed: () => showTrackActionsSheet(
                                        context: context,
                                        ref: ref,
                                        track: track,
                                        onExcludeFromLibrary:
                                            track.userIncluded &&
                                                track.isOutsideAutoDurationRange
                                            ? () => controller
                                                  .setTrackUserIncluded(
                                                    track.id,
                                                    false,
                                                  )
                                            : null,
                                      ),
                                    );
                                  },
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.only(
                                    top: NyroSpacing.xxs,
                                    bottom: NyroLayout.listBottomClearance,
                                  ),
                                  itemExtent: NyroLayout.trackRowHeight,
                                  scrollCacheExtent:
                                      const ScrollCacheExtent.pixels(600),
                                  itemCount: visibleTracks.length,
                                  itemBuilder: (context, index) {
                                    final track = visibleTracks[index];
                                    final isCurrent =
                                        track.id == currentTrackId;
                                    final isSelected = uiState.selectedTrackIds
                                        .contains(track.id);
                                    return TrackTile(
                                      key: ValueKey('lib_${track.id}'),
                                      track: track,
                                      isCurrent: isCurrent,
                                      isPlaying: isCurrent && isPlaying,
                                      isMultiSelect: uiState.isMultiSelect,
                                      isSelected: isSelected,
                                      onTap: () {
                                        if (uiState.isMultiSelect) {
                                          controller.toggleTrackSelection(
                                            track.id,
                                          );
                                        } else {
                                          controller.playFromLibrary(
                                            visibleTracks,
                                            track.id,
                                          );
                                        }
                                      },
                                      onMorePressed: () => showTrackActionsSheet(
                                        context: context,
                                        ref: ref,
                                        track: track,
                                        onExcludeFromLibrary:
                                            track.userIncluded &&
                                                track.isOutsideAutoDurationRange
                                            ? () => controller
                                                  .setTrackUserIncluded(
                                                    track.id,
                                                    false,
                                                  )
                                            : null,
                                      ),
                                    );
                                  },
                                ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildNormalAppBar(
    BuildContext context,
    WidgetRef ref,
    LibraryUiState uiState,
    List<Track> rawTracks,
    bool hasPermission,
    bool isScanning,
  ) {
    final tokens = context.nyro;
    final controller = ref.read(libraryControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;
    final trackCount = rawTracks.length;

    return AppBar(
      backgroundColor: Colors.transparent,
      titleSpacing: NyroSpacing.md,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const NyroEmblem(size: 24),
          const SizedBox(width: 10),
          Text(
            'NYRO',
            style: textTheme.titleLarge?.copyWith(
              letterSpacing: 2.2,
              fontWeight: FontWeight.w700,
              color: tokens.inkPrimary,
            ),
          ),
        ],
      ),
      actions: [
        if (hasPermission) ...[
          IconButton(
            tooltip: 'Search library',
            onPressed: () => context.push('/search'),
            icon: const Icon(Icons.search_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'Library options',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              switch (value) {
                case 'rescan':
                  controller.triggerRescan();
                case 'select':
                  if (rawTracks.isNotEmpty) {
                    controller.enterMultiSelect();
                  }
                case 'sort_manual':
                  controller.setSortMode(LibrarySortMode.manual);
                case 'sort_title':
                  controller.setSortMode(LibrarySortMode.title);
                case 'sort_recent':
                  controller.setSortMode(LibrarySortMode.recentlyAdded);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'rescan',
                enabled: !isScanning,
                child: Row(
                  children: [
                    const Icon(Icons.refresh_rounded, size: 18),
                    const SizedBox(width: 10),
                    Text(isScanning ? 'Scanning...' : 'Rescan library'),
                  ],
                ),
              ),
              if (trackCount > 0)
                const PopupMenuItem(
                  value: 'select',
                  child: Row(
                    children: [
                      Icon(Icons.checklist_rounded, size: 18),
                      SizedBox(width: 10),
                      Text('Select tracks'),
                    ],
                  ),
                ),
              const PopupMenuDivider(),
              for (final mode in LibrarySortMode.values)
                PopupMenuItem(
                  value: switch (mode) {
                    LibrarySortMode.manual => 'sort_manual',
                    LibrarySortMode.title => 'sort_title',
                    LibrarySortMode.recentlyAdded => 'sort_recent',
                  },
                  child: Row(
                    children: [
                      Icon(
                        uiState.sortMode == mode
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        size: 18,
                        color: uiState.sortMode == mode
                            ? tokens.accentSoft
                            : tokens.inkMuted,
                      ),
                      const SizedBox(width: 10),
                      Text(mode.label),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  PreferredSizeWidget _buildMultiSelectAppBar(
    BuildContext context,
    WidgetRef ref,
    LibraryUiState uiState,
    List<Track> visibleTracks,
  ) {
    final tokens = context.nyro;
    final controller = ref.read(libraryControllerProvider.notifier);
    final selectedIds = uiState.selectedTrackIds.toList();

    return AppBar(
      backgroundColor: tokens.deck,
      leading: IconButton(
        tooltip: 'Cancel selection',
        onPressed: controller.exitMultiSelect,
        icon: const Icon(Icons.close_rounded),
      ),
      title: Text('${selectedIds.length} selected'),
      actions: [
        IconButton(
          tooltip: 'Select all',
          onPressed: () => controller.selectAll(visibleTracks),
          icon: const Icon(Icons.select_all_rounded),
        ),
        IconButton(
          tooltip: 'Add selected to playlist',
          onPressed: selectedIds.isEmpty
              ? null
              : () {
                  controller.exitMultiSelect();
                  showAddToPlaylistSheet(
                    context: context,
                    ref: ref,
                    trackIds: selectedIds,
                  );
                },
          icon: const Icon(Icons.playlist_add_rounded),
        ),
        IconButton(
          tooltip: 'Add selected to queue',
          onPressed: selectedIds.isEmpty
              ? null
              : () async {
                  final byId = {for (final t in visibleTracks) t.id: t};
                  final handler = ref.read(playbackHandlerProvider);
                  for (final id in selectedIds) {
                    final track = byId[id];
                    if (track != null) {
                      await handler.addToQueue(track);
                    }
                  }
                  controller.exitMultiSelect();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Added ${formatTrackCount(selectedIds.length)} to queue',
                        ),
                      ),
                    );
                  }
                },
          icon: const Icon(Icons.queue_music_rounded),
        ),
      ],
    );
  }
}

class _PermissionGateView extends ConsumerWidget {
  const _PermissionGateView({required this.status});

  final AudioPermissionStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(permissionControllerProvider.notifier);

    if (status == AudioPermissionStatus.notDetermined) {
      return EmptyStateView(
        icon: Icons.audio_file_rounded,
        title: 'Access your local music',
        message: 'NYRO reads audio files directly from Android MediaStore so your music stays on your phone, completely offline. No files are copied, uploaded, or modified.',
        primaryActionLabel: 'Allow audio access',
        onPrimaryAction: notifier.requestPermission,
      );
    }

    if (status == AudioPermissionStatus.permanentlyDenied) {
      return EmptyStateView(
        icon: Icons.lock_outline_rounded,
        title: 'Audio permission is turned off',
        message: 'Android blocked the permission prompt. Open App Settings, allow Music and Audio access for NYRO, then return here.',
        primaryActionLabel: 'Open app settings',
        onPrimaryAction: notifier.openSettings,
        secondaryActionLabel: 'Check permission again',
        onSecondaryAction: notifier.refreshStatus,
        isError: true,
      );
    }

    return EmptyStateView(
      icon: Icons.folder_off_outlined,
      title: 'Audio permission needed',
      message: 'NYRO cannot scan or play your local music without audio access. Grant permission to load your library.',
      primaryActionLabel: 'Grant audio access',
      onPrimaryAction: notifier.requestPermission,
      secondaryActionLabel: 'Open app settings',
      onSecondaryAction: notifier.openSettings,
      isError: true,
    );
  }
}

class _ScanStatusBanner extends StatelessWidget {
  const _ScanStatusBanner({required this.scannedCount});

  final int scannedCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.deck,
        border: Border(bottom: BorderSide(color: tokens.hairline)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: NyroSpacing.md,
        vertical: NyroSpacing.xs,
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: NyroSpacing.sm),
          Expanded(
            child: Text(
              scannedCount > 0
                  ? 'Scanning device audio ($scannedCount found)...'
                  : 'Scanning Android MediaStore...',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.inkPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanErrorBanner extends StatelessWidget {
  const _ScanErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(
        NyroSpacing.md,
        NyroSpacing.xs,
        NyroSpacing.md,
        NyroSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: tokens.errorTint,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: tokens.error.withValues(alpha: 0.45)),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(
        NyroSpacing.sm,
        NyroSpacing.xxs,
        NyroSpacing.xxs,
        NyroSpacing.xxs,
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: tokens.error),
          const SizedBox(width: NyroSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.inkPrimary),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _ReorderModeBanner extends StatelessWidget {
  const _ReorderModeBanner({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.accentTint,
        border: Border(bottom: BorderSide(color: tokens.accentBorder)),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(
        NyroSpacing.md,
        NyroSpacing.xxs,
        NyroSpacing.xs,
        NyroSpacing.xxs,
      ),
      child: Row(
        children: [
          Icon(
            Icons.drag_indicator_rounded,
            size: 18,
            color: tokens.accentSoft,
          ),
          const SizedBox(width: NyroSpacing.xs),
          Expanded(
            child: Text(
              'Manual library order. Hold and drag tracks to rearrange; playlists stay untouched.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.inkPrimary),
            ),
          ),
          TextButton(onPressed: onDone, child: const Text('Done')),
        ],
      ),
    );
  }
}
