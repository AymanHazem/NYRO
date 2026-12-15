import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/nyro_theme.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_direction_utils.dart';
import '../../../shared/widgets/artwork_thumbnail.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/nyro_motion.dart';
import '../../../shared/widgets/nyro_skeleton.dart';
import '../../../shared/widgets/playlist_dialogs.dart';
import '../../../shared/widgets/track_actions_sheet.dart';
import '../../../shared/widgets/track_tile.dart';
import '../../library/domain/track.dart';
import '../domain/playlist.dart';
import 'playlist_controller.dart';

class PlaylistDetailScreen extends ConsumerStatefulWidget {
  const PlaylistDetailScreen({super.key, required this.playlistId});

  final String playlistId;

  @override
  ConsumerState<PlaylistDetailScreen> createState() =>
      _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  bool _isReorderMode = false;
  bool _isMultiSelect = false;
  final Set<int> _selectedTrackIds = {};

  void _toggleReorderMode() {
    setState(() {
      _isReorderMode = !_isReorderMode;
      _isMultiSelect = false;
      _selectedTrackIds.clear();
    });
  }

  void _enterMultiSelect([int? trackId]) {
    setState(() {
      _isReorderMode = false;
      _isMultiSelect = true;
      _selectedTrackIds.clear();
      if (trackId != null) {
        _selectedTrackIds.add(trackId);
      }
    });
  }

  void _toggleSelection(int trackId) {
    setState(() {
      if (!_selectedTrackIds.remove(trackId)) {
        _selectedTrackIds.add(trackId);
      }
    });
  }

  void _exitMultiSelect() {
    setState(() {
      _isMultiSelect = false;
      _selectedTrackIds.clear();
    });
  }

  Future<void> _openAddTracksSheet(
    BuildContext context,
    Playlist playlist,
    List<PlaylistTrackItem> existingItems,
  ) async {
    final existingIds = {for (final item in existingItems) item.track.id};
    final picked = await showModalBottomSheet<List<int>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddTracksPickerSheet(existingTrackIds: existingIds),
    );
    if (picked == null || picked.isEmpty) return;

    final added = await ref
        .read(playlistCommandsProvider)
        .addTracks(playlist.id, picked);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added == 0
                ? 'Selected tracks are already in "${playlist.name}"'
                : 'Added ${formatTrackCount(added)} to "${playlist.name}"',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final playlistAsync = ref.watch(playlistDetailProvider(widget.playlistId));
    final itemsAsync = ref.watch(playlistTracksProvider(widget.playlistId));
    final currentTrackId = ref.watch(
      playbackSnapshotProvider.select((s) => s.value?.currentTrack?.id),
    );
    final isPlaying = ref.watch(
      playbackSnapshotProvider.select((s) => s.value?.isPlaying ?? false),
    );

    final commands = ref.read(playlistCommandsProvider);

    return playlistAsync.when(
      loading: () => Scaffold(
        backgroundColor: tokens.canvas,
        appBar: AppBar(),
        body: const TrackListSkeleton(),
      ),
      error: (_, _) => Scaffold(
        backgroundColor: tokens.canvas,
        appBar: AppBar(),
        body: const EmptyStateView(
          icon: Icons.error_outline_rounded,
          title: 'Could not load playlist',
          message: 'This playlist could not be opened.',
          isError: true,
        ),
      ),
      data: (playlist) {
        if (playlist == null) {
          return Scaffold(
            backgroundColor: tokens.canvas,
            appBar: AppBar(),
            body: EmptyStateView(
              icon: Icons.queue_music_rounded,
              title: 'Playlist not found',
              message: 'This playlist may have been deleted.',
              primaryActionLabel: 'Back to Playlists',
              onPrimaryAction: () => context.pop(),
            ),
          );
        }

        final items = itemsAsync.value ?? const <PlaylistTrackItem>[];
        final playableItems = items.where((i) => i.track.isAvailable).toList();
        final totalMs = items.fold<int>(
          0,
          (sum, item) => sum + (item.track.durationMs ?? 0),
        );
        final coverTrack = playableItems.isNotEmpty
            ? playableItems.first.track
            : null;

        return Scaffold(
          backgroundColor: tokens.canvas,
          appBar: _isMultiSelect
              ? AppBar(
                  backgroundColor: tokens.deck,
                  leading: IconButton(
                    tooltip: 'Cancel selection',
                    onPressed: _exitMultiSelect,
                    icon: const Icon(Icons.close_rounded),
                  ),
                  title: Text('${_selectedTrackIds.length} selected'),
                  actions: [
                    IconButton(
                      tooltip: 'Remove selected from playlist',
                      onPressed: _selectedTrackIds.isEmpty
                          ? null
                          : () async {
                              final ids = _selectedTrackIds.toList();
                              await commands.removeTracks(playlist.id, ids);
                              _exitMultiSelect();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Removed ${formatTrackCount(ids.length)} from playlist',
                                    ),
                                  ),
                                );
                              }
                            },
                      icon: Icon(
                        Icons.remove_circle_outline_rounded,
                        color: _selectedTrackIds.isEmpty ? null : tokens.error,
                      ),
                    ),
                  ],
                )
              : AppBar(
                  backgroundColor: Colors.transparent,
                  title: Text(
                    playlist.name,
                    textDirection: resolveTextDirection(
                      playlist.name,
                      fallback: Directionality.of(context),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  actions: [
                    IconButton(
                      tooltip: 'Add tracks',
                      onPressed: () =>
                          _openAddTracksSheet(context, playlist, items),
                      icon: const Icon(Icons.add_rounded),
                    ),
                    IconButton(
                      tooltip: _isReorderMode
                          ? 'Done reordering'
                          : 'Reorder playlist',
                      onPressed: items.length > 1 ? _toggleReorderMode : null,
                      icon: Icon(
                        _isReorderMode
                            ? Icons.check_rounded
                            : Icons.reorder_rounded,
                        color: _isReorderMode
                            ? tokens.accentSoft
                            : tokens.inkPrimary,
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: 'Playlist menu',
                      onSelected: (action) async {
                        if (action == 'select' && items.isNotEmpty) {
                          _enterMultiSelect();
                        } else if (action == 'rename') {
                          await showRenamePlaylistDialog(
                            context: context,
                            ref: ref,
                            playlist: playlist,
                          );
                        } else if (action == 'delete') {
                          final deleted = await showDeletePlaylistDialog(
                            context: context,
                            ref: ref,
                            playlist: playlist,
                          );
                          if (deleted && context.mounted) {
                            context.pop();
                          }
                        }
                      },
                      itemBuilder: (context) => [
                        if (items.isNotEmpty)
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
                        const PopupMenuItem(
                          value: 'rename',
                          child: Row(
                            children: [
                              Icon(Icons.edit_outlined, size: 18),
                              SizedBox(width: 10),
                              Text('Rename playlist'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: tokens.error,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Delete playlist',
                                style: TextStyle(color: tokens.error),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
          body: itemsAsync.when(
            loading: () => const TrackListSkeleton(),
            error: (_, _) => const EmptyStateView(
              icon: Icons.error_outline_rounded,
              title: 'Could not load tracks',
              message: 'Try reopening this playlist.',
              isError: true,
            ),
            data: (_) {
              if (items.isEmpty) {
                return EmptyStateView(
                  icon: Icons.playlist_add_rounded,
                  title: 'This playlist is empty',
                  message: 'Add tracks from your library. You can arrange them in any order without changing your main Library.',
                  primaryActionLabel: 'Add tracks',
                  onPrimaryAction: () =>
                      _openAddTracksSheet(context, playlist, items),
                );
              }

              return Column(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          tokens.accentStrong.withValues(alpha: 0.08),
                          tokens.canvas,
                        ],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        NyroSpacing.md,
                        NyroSpacing.xs,
                        NyroSpacing.md,
                        NyroSpacing.md,
                      ),
                      child: Row(
                        children: [
                          ArtworkThumbnail(
                            contentUri: coverTrack?.contentUri,
                            albumId: coverTrack?.albumId,
                            size: 80,
                            borderRadius: tokens.radiusMd,
                          ),
                          const SizedBox(width: NyroSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${formatTrackCount(items.length)}${totalMs > 0 ? ' · ${formatDurationMs(totalMs)}' : ''}',
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.merge(NyroTheme.tabularStyle)
                                      .copyWith(color: tokens.inkSecondary),
                                ),
                                const SizedBox(height: NyroSpacing.sm),
                                Wrap(
                                  spacing: NyroSpacing.xs,
                                  runSpacing: NyroSpacing.xs,
                                  children: [
                                    FilledButton.icon(
                                      onPressed: playableItems.isEmpty
                                          ? null
                                          : () => commands.playFromPlaylist(
                                              playlist: playlist,
                                              items: items,
                                              startTrackId:
                                                  playableItems.first.track.id,
                                              shuffleOverride: false,
                                            ),
                                      icon: const Icon(
                                        Icons.play_arrow_rounded,
                                        size: 20,
                                      ),
                                      label: const Text('Play'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: playableItems.isEmpty
                                          ? null
                                          : () => commands.playFromPlaylist(
                                              playlist: playlist,
                                              items: items,
                                              startTrackId:
                                                  playableItems.first.track.id,
                                              shuffleOverride: true,
                                            ),
                                      icon: const Icon(
                                        Icons.shuffle_rounded,
                                        size: 18,
                                      ),
                                      label: const Text('Shuffle'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_isReorderMode)
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: tokens.accentTint,
                        border: Border(
                          bottom: BorderSide(color: tokens.accentBorder),
                        ),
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
                              'Reordering "${playlist.name}" only. Library and other playlists stay unchanged.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.inkPrimary),
                            ),
                          ),
                          TextButton(
                            onPressed: _toggleReorderMode,
                            child: const Text('Done'),
                          ),
                        ],
                      ),
                    ),
                  const Divider(),
                  Expanded(
                    child: !_isMultiSelect
                        ? ReorderableListView.builder(
                            padding: const EdgeInsets.only(
                              top: NyroSpacing.xxs,
                              bottom: NyroLayout.listBottomClearance,
                            ),
                            itemExtent: NyroLayout.trackRowHeight,
                            scrollCacheExtent: const ScrollCacheExtent.pixels(
                              600,
                            ),
                            buildDefaultDragHandles: false,
                            proxyDecorator: nyroReorderProxyDecorator,
                            itemCount: items.length,
                            onReorderItem: (oldIndex, newIndex) {
                              HapticFeedback.selectionClick();
                              final flutterTarget = oldIndex < newIndex
                                  ? newIndex + 1
                                  : newIndex;
                              commands.reorderPlaylist(
                                playlist.id,
                                oldIndex,
                                flutterTarget,
                              );
                            },
                            itemBuilder: (context, index) {
                              final track = items[index].track;
                              final isCurrent = track.id == currentTrackId;
                              return TrackTile(
                                key: ValueKey('pl_${playlist.id}_${track.id}'),
                                track: track,
                                isCurrent: isCurrent,
                                isPlaying: isCurrent && isPlaying,
                                isReorderMode: _isReorderMode,
                                enableDirectReorder: true,
                                reorderIndex: index,
                                onTap: () {
                                  if (track.isAvailable) {
                                    commands.playFromPlaylist(
                                      playlist: playlist,
                                      items: items,
                                      startTrackId: track.id,
                                    );
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'This track is currently unavailable on your device.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                onMorePressed: () => showTrackActionsSheet(
                                  context: context,
                                  ref: ref,
                                  track: track,
                                  onRemoveFromPlaylist: () async {
                                    await commands.removeTracks(playlist.id, [
                                      track.id,
                                    ]);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Removed "${track.displayTitle}" from "${playlist.name}"',
                                          ),
                                        ),
                                      );
                                    }
                                  },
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
                            scrollCacheExtent: const ScrollCacheExtent.pixels(
                              600,
                            ),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final track = items[index].track;
                              final isCurrent = track.id == currentTrackId;
                              final isSelected = _selectedTrackIds.contains(
                                track.id,
                              );

                              return TrackTile(
                                key: ValueKey('pl_${playlist.id}_${track.id}'),
                                track: track,
                                isCurrent: isCurrent,
                                isPlaying: isCurrent && isPlaying,
                                isMultiSelect: true,
                                isSelected: isSelected,
                                onTap: () => _toggleSelection(track.id),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

/// Cached recently-added track ordering for the Add Tracks picker so keystrokes
/// and checkbox toggles never re-sort the full library on every frame.
final _recentlyAddedLibraryTracksProvider = Provider<AsyncValue<List<Track>>>((
  ref,
) {
  return ref.watch(libraryTracksProvider).whenData((allTracks) {
    final sorted = List<Track>.of(allTracks)
      ..sort((a, b) {
        final bAdded = b.dateAddedSeconds ?? 0;
        final aAdded = a.dateAddedSeconds ?? 0;
        final cmp = bAdded.compareTo(aAdded);
        return cmp != 0 ? cmp : b.id.compareTo(a.id);
      });
    return sorted;
  });
});

class _AddTracksPickerSheet extends ConsumerStatefulWidget {
  const _AddTracksPickerSheet({required this.existingTrackIds});

  final Set<int> existingTrackIds;

  @override
  ConsumerState<_AddTracksPickerSheet> createState() =>
      _AddTracksPickerSheetState();
}

class _AddTracksPickerSheetState extends ConsumerState<_AddTracksPickerSheet> {
  final Set<int> _selectedIds = {};
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final orderedTracksAsync = ref.watch(_recentlyAddedLibraryTracksProvider);

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                NyroSpacing.md,
                NyroSpacing.xs,
                NyroSpacing.md,
                NyroSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Add tracks from Library',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  FilledButton(
                    onPressed: _selectedIds.isEmpty
                        ? null
                        : () => Navigator.pop(context, _selectedIds.toList()),
                    child: Text(
                      _selectedIds.isEmpty
                          ? 'Add'
                          : 'Add (${_selectedIds.length})',
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                NyroSpacing.md,
                0,
                NyroSpacing.md,
                NyroSpacing.sm,
              ),
              child: TextField(
                textDirection: resolveTextDirection(
                  _filter,
                  fallback: Directionality.of(context),
                ),
                onChanged: (value) =>
                    setState(() => _filter = value.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Filter tracks',
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                ),
              ),
            ),
            const Divider(),
            Expanded(
              child: orderedTracksAsync.when(
                loading: () => const TrackListSkeleton(itemCount: 6),
                error: (_, _) =>
                    const Center(child: Text('Could not load library tracks.')),
                data: (orderedTracks) {
                  final filtered = _filter.isEmpty
                      ? orderedTracks
                      : orderedTracks
                            .where(
                              (Track t) => t.displayTitle
                                  .toLowerCase()
                                  .contains(_filter),
                            )
                            .toList();

                  if (filtered.isEmpty) {
                    return const Center(child: Text('No tracks available.'));
                  }

                  return ListView.builder(
                    itemCount: filtered.length,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(500),
                    itemBuilder: (context, index) {
                      final track = filtered[index];
                      final alreadyIn = widget.existingTrackIds.contains(
                        track.id,
                      );
                      final selected = _selectedIds.contains(track.id);

                      final hasDuration =
                          track.durationMs != null && track.durationMs! > 0;
                      final subtitleWidget = (!hasDuration && !alreadyIn)
                          ? null
                          : Row(
                              children: [
                                if (hasDuration)
                                  Text(
                                    formatDurationMs(track.durationMs),
                                    textDirection: TextDirection.ltr,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.merge(NyroTheme.tabularStyle)
                                        .copyWith(color: tokens.inkMuted),
                                  ),
                                if (hasDuration && alreadyIn)
                                  Text(
                                    ' · ',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: tokens.inkMuted),
                                  ),
                                if (alreadyIn)
                                  Text(
                                    'Already added',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: tokens.inkMuted),
                                  ),
                              ],
                            );

                      return ListTile(
                        enabled: !alreadyIn,
                        leading: Checkbox(
                          value: alreadyIn || selected,
                          onChanged: alreadyIn
                              ? null
                              : (_) {
                                  setState(() {
                                    if (!_selectedIds.remove(track.id)) {
                                      _selectedIds.add(track.id);
                                    }
                                  });
                                },
                        ),
                        title: Text(
                          track.displayTitle,
                          textDirection: resolveTextDirection(
                            track.displayTitle,
                            fallback: Directionality.of(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: alreadyIn
                                ? tokens.inkMuted
                                : tokens.inkPrimary,
                          ),
                        ),
                        subtitle: subtitleWidget,
                        onTap: alreadyIn
                            ? null
                            : () {
                                setState(() {
                                  if (!_selectedIds.remove(track.id)) {
                                    _selectedIds.add(track.id);
                                  }
                                });
                              },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
