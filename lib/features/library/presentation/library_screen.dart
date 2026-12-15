import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/multi_select_app_bar.dart';
import '../../../shared/widgets/nyro_emblem.dart';
import '../../../shared/widgets/nyro_feedback.dart';
import '../../../shared/widgets/nyro_motion.dart';
import '../../../shared/widgets/nyro_skeleton.dart';
import '../../../shared/widgets/nyro_track_list.dart';
import '../../../shared/widgets/track_actions_sheet.dart';
import '../data/scan_coordinator.dart';
import '../domain/track.dart';
import 'library_controller.dart';
import 'widgets/library_banners.dart';

enum _LibraryMenuAction {
  rescan,
  select,
  reorder,
  sortTitle,
  sortRecentlyAdded,
}

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final permissionAsync = ref.watch(permissionControllerProvider);
    final tracksAsync = ref.watch(libraryTracksProvider);
    final visibleTracks = ref.watch(visibleLibraryTracksProvider);
    final scanProgress =
        ref.watch(scanProgressProvider).value ?? const ScanProgressState();
    final uiState = ref.watch(libraryControllerProvider);
    final controller = ref.read(libraryControllerProvider.notifier);
    final activePlayback = ref.watch(activePlaybackTrackProvider);
    final scanErrorMessage = scanProgress.errorMessage;

    final visibleIds = uiState.isMultiSelect
        ? {for (final track in visibleTracks) track.id}
        : const <int>{};
    final effectiveSelectedIds = uiState.isMultiSelect
        ? uiState.selectedTrackIds.intersection(visibleIds)
        : const <int>{};

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: uiState.isMultiSelect
          ? _buildMultiSelectAppBar(
              context,
              ref,
              effectiveSelectedIds,
              visibleTracks,
            )
          : _buildNormalAppBar(
              context,
              ref,
              uiState,
              hasTracks: visibleTracks.isNotEmpty,
              canReorder: visibleTracks.length > 1,
              hasPermission: permissionAsync.value?.isGranted ?? false,
              isScanning: scanProgress.isScanning,
            ),
      body: Stack(
        children: [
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
                return PermissionGateView(status: permissionStatus);
              }

              return Column(
                children: [
                  NyroCollapsibleBanner(
                    child: scanProgress.isScanning
                        ? ScanStatusBanner(
                            key: const ValueKey('scan_status_banner'),
                            scannedCount: scanProgress.scannedCount,
                          )
                        : null,
                  ),
                  NyroCollapsibleBanner(
                    child:
                        scanProgress.phase == ScanPhase.error &&
                            scanErrorMessage != null
                        ? NyroErrorBanner(
                            key: const ValueKey('scan_error_banner'),
                            message: scanErrorMessage,
                            margin: const EdgeInsets.fromLTRB(
                              NyroSpacing.md,
                              NyroSpacing.xs,
                              NyroSpacing.md,
                              NyroSpacing.xs,
                            ),
                            inlineAction: TextButton(
                              onPressed: controller.triggerRescan,
                              child: const Text('Retry'),
                            ),
                          )
                        : null,
                  ),
                  NyroCollapsibleBanner(
                    child: uiState.isReorderMode
                        ? NyroReorderBanner(
                            key: const ValueKey('library_reorder_banner'),
                            icon: Icons.reorder_rounded,
                            message: 'Use the arrows or hold and drag to reorder Library. Playlists stay unchanged.',
                            onDone: controller.exitReorderMode,
                          )
                        : null,
                  ),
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
                          return LibraryEmptyState(
                            onRescan: controller.triggerRescan,
                          );
                        }

                        return RefreshIndicator(
                          color: tokens.accent,
                          backgroundColor: tokens.deckElevated,
                          onRefresh: controller.triggerRescan,
                          child: NyroTrackList(
                            tracks: visibleTracks,
                            keyPrefix: 'lib',
                            currentTrackId: activePlayback.trackId,
                            isPlaying: activePlayback.isPlaying,
                            isMultiSelect: uiState.isMultiSelect,
                            isReorderMode: uiState.isReorderMode,
                            selectedTrackIds: effectiveSelectedIds,
                            onReorder: (oldIndex, legacyNewIndex) =>
                                controller.reorderVisibleLibrary(
                                  visibleTracks,
                                  oldIndex,
                                  legacyNewIndex,
                                ),
                            onTrackTap: (track) {
                              if (uiState.isMultiSelect) {
                                controller.toggleTrackSelection(track.id);
                              } else if (activePlayback.trackId == track.id) {
                                context.push('/player');
                              } else {
                                controller.playFromLibrary(
                                  visibleTracks,
                                  track.id,
                                );
                              }
                            },
                            onTrackMorePressed: (track) =>
                                showTrackActionsSheet(
                                  context: context,
                                  ref: ref,
                                  track: track,
                                  onExcludeFromLibrary:
                                      track.userIncluded && track.isTooShort
                                      ? () => controller.setTrackUserIncluded(
                                          track.id,
                                          false,
                                        )
                                      : null,
                                ),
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
    LibraryUiState uiState, {
    required bool hasTracks,
    required bool canReorder,
    required bool hasPermission,
    required bool isScanning,
  }) {
    final tokens = context.nyro;
    final controller = ref.read(libraryControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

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
        if (hasPermission && uiState.isReorderMode)
          TextButton(
            onPressed: controller.exitReorderMode,
            child: const Text('Done'),
          )
        else if (hasPermission) ...[
          IconButton(
            tooltip: 'Search library',
            onPressed: () => context.push('/search'),
            icon: const Icon(Icons.search_rounded),
          ),
          PopupMenuButton<_LibraryMenuAction>(
            tooltip: 'Library options',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (action) {
              switch (action) {
                case _LibraryMenuAction.rescan:
                  controller.triggerRescan();
                case _LibraryMenuAction.select:
                  if (hasTracks) controller.enterMultiSelect();
                case _LibraryMenuAction.reorder:
                  if (canReorder) controller.toggleReorderMode();
                case _LibraryMenuAction.sortTitle:
                  controller.setSortMode(LibrarySortMode.title);
                case _LibraryMenuAction.sortRecentlyAdded:
                  controller.setSortMode(LibrarySortMode.recentlyAdded);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<_LibraryMenuAction>(
                value: _LibraryMenuAction.rescan,
                enabled: !isScanning,
                child: NyroMenuRow(
                  icon: Icons.refresh_rounded,
                  label: isScanning ? 'Scanning…' : 'Rescan library',
                ),
              ),
              if (hasTracks)
                const PopupMenuItem<_LibraryMenuAction>(
                  value: _LibraryMenuAction.select,
                  child: NyroMenuRow(
                    icon: Icons.checklist_rounded,
                    label: 'Select tracks',
                  ),
                ),
              if (canReorder)
                const PopupMenuItem<_LibraryMenuAction>(
                  value: _LibraryMenuAction.reorder,
                  child: NyroMenuRow(
                    icon: Icons.reorder_rounded,
                    label: 'Reorder tracks',
                  ),
                ),
              const PopupMenuDivider(),
              // Manual order is entered only by dragging/reordering, not via sort menu.
              for (final (action, mode) in const [
                (_LibraryMenuAction.sortTitle, LibrarySortMode.title),
                (
                  _LibraryMenuAction.sortRecentlyAdded,
                  LibrarySortMode.recentlyAdded,
                ),
              ])
                PopupMenuItem<_LibraryMenuAction>(
                  value: action,
                  child: NyroMenuRow(
                    icon: uiState.sortMode == mode
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    iconColor: uiState.sortMode == mode
                        ? tokens.accentSoft
                        : tokens.inkMuted,
                    label: mode.label,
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
    Set<int> effectiveSelectedIds,
    List<Track> visibleTracks,
  ) {
    final controller = ref.read(libraryControllerProvider.notifier);
    final selectedIds = effectiveSelectedIds.toList();

    return MultiSelectAppBar(
      selectedCount: selectedIds.length,
      onCancel: controller.exitMultiSelect,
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
                  final addedCount = await controller.addSelectedToQueue(
                    visibleTracks,
                  );
                  if (addedCount > 0 && context.mounted) {
                    showNyroSnackBar(
                      context,
                      'Added ${formatTrackCount(addedCount)} to queue',
                    );
                  }
                },
          icon: const Icon(Icons.queue_music_rounded),
        ),
      ],
    );
  }
}
