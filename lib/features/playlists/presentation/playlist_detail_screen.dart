import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_direction_utils.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/multi_select_app_bar.dart';
import '../../../shared/widgets/nyro_feedback.dart';
import '../../../shared/widgets/nyro_motion.dart';
import '../../../shared/widgets/nyro_skeleton.dart';
import '../../../shared/widgets/nyro_track_list.dart';
import '../../../shared/widgets/track_actions_sheet.dart';
import '../../library/domain/track.dart';
import '../../library/presentation/library_controller.dart';
import '../domain/playlist.dart';
import 'playlist_controller.dart';
import 'widgets/add_tracks_picker_sheet.dart';
import 'widgets/playlist_header.dart';
import 'widgets/playlist_menu_button.dart';

class PlaylistDetailScreen extends ConsumerStatefulWidget {
  const PlaylistDetailScreen({super.key, required this.playlistId});

  final String playlistId;

  @override
  ConsumerState<PlaylistDetailScreen> createState() =>
      _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends ConsumerState<PlaylistDetailScreen> {
  TrackListMode _mode = TrackListMode.browse;
  final Set<int> _selectedTrackIds = {};

  void _setMode(TrackListMode next) {
    setState(() {
      _mode = next;
      if (next != TrackListMode.multiSelect) {
        _selectedTrackIds.clear();
      }
    });
  }

  void _toggleReorderMode() {
    _setMode(
      _mode == TrackListMode.reorder
          ? TrackListMode.browse
          : TrackListMode.reorder,
    );
  }

  void _toggleSelection(int trackId) {
    setState(() {
      if (!_selectedTrackIds.remove(trackId)) {
        _selectedTrackIds.add(trackId);
      }
    });
  }

  Future<void> _openAddTracksSheet(
    Playlist playlist,
    List<PlaylistTrackItem> existingItems,
  ) async {
    final existingIds = {for (final item in existingItems) item.track.id};
    final picked = await showAddTracksPickerSheet(
      context: context,
      existingTrackIds: existingIds,
    );
    if (picked == null || picked.isEmpty) return;

    final added = await ref
        .read(playlistCommandsProvider)
        .addTracks(playlist.id, picked);
    if (mounted) {
      showNyroSnackBar(
        context,
        added == 0
            ? 'Selected tracks are already in “${playlist.name}”'
            : 'Added ${formatTrackCount(added)} to “${playlist.name}”',
      );
    }
  }

  Future<void> _removeSelectedTracks(
    Playlist playlist,
    Set<int> effectiveSelectedIds,
  ) async {
    if (effectiveSelectedIds.isEmpty) return;
    final ids = effectiveSelectedIds.toList();
    _setMode(TrackListMode.browse);
    final removed = await ref
        .read(playlistCommandsProvider)
        .removeTracks(playlist.id, ids);
    if (mounted && removed > 0) {
      showNyroSnackBar(
        context,
        'Removed ${formatTrackCount(removed)} from playlist',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final playlistAsync = ref.watch(playlistDetailProvider(widget.playlistId));
    final itemsAsync = ref.watch(playlistTracksProvider(widget.playlistId));
    final activePlayback = ref.watch(activePlaybackTrackProvider);
    final commands = ref.read(playlistCommandsProvider);

    final playlist = playlistAsync.value;
    if (playlistAsync.isLoading || playlistAsync.hasError || playlist == null) {
      final Widget body;
      if (playlistAsync.isLoading) {
        body = const TrackListSkeleton();
      } else if (playlistAsync.hasError) {
        body = EmptyStateView(
          icon: Icons.error_outline_rounded,
          title: 'Could not load playlist',
          message: 'This playlist could not be opened. Retry or go back to Playlists.',
          primaryActionLabel: 'Retry',
          onPrimaryAction: () =>
              ref.invalidate(playlistDetailProvider(widget.playlistId)),
          secondaryActionLabel: 'Back to Playlists',
          onSecondaryAction: () => context.pop(),
          isError: true,
        );
      } else {
        body = EmptyStateView(
          icon: Icons.queue_music_rounded,
          title: 'Playlist not found',
          message: 'This playlist may have been deleted.',
          primaryActionLabel: 'Back to playlists',
          onPrimaryAction: () => context.pop(),
        );
      }
      return Scaffold(
        backgroundColor: tokens.canvas,
        appBar: AppBar(),
        body: body,
      );
    }

    final items = itemsAsync.value ?? const <PlaylistTrackItem>[];
    final tracks = <Track>[];
    Track? firstPlayable;
    var totalMs = 0;
    for (final item in items) {
      tracks.add(item.track);
      totalMs += item.track.durationMs ?? 0;
      if (firstPlayable == null && item.track.isAvailable) {
        firstPlayable = item.track;
      }
    }

    final isMultiSelect = _mode == TrackListMode.multiSelect;
    final isReorderMode = _mode == TrackListMode.reorder;
    final canToggleReorder = isReorderMode || items.length > 1;
    final effectiveSelectedIds = isMultiSelect
        ? _selectedTrackIds.intersection({for (final t in tracks) t.id})
        : const <int>{};
    final playableStartTrack = firstPlayable;

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: isMultiSelect
          ? MultiSelectAppBar(
              selectedCount: effectiveSelectedIds.length,
              onCancel: () => _setMode(TrackListMode.browse),
              actions: [
                IconButton(
                  tooltip: 'Remove selected from playlist',
                  onPressed: effectiveSelectedIds.isEmpty
                      ? null
                      : () => _removeSelectedTracks(
                          playlist,
                          effectiveSelectedIds,
                        ),
                  icon: Icon(
                    Icons.remove_circle_outline_rounded,
                    color: effectiveSelectedIds.isEmpty ? null : tokens.error,
                  ),
                ),
              ],
            )
          : AppBar(
              backgroundColor: Colors.transparent,
              title: items.isEmpty
                  ? Tooltip(
                      message: playlist.name,
                      child: Text(
                        playlist.name,
                        textDirection: resolveTextDirection(
                          playlist.name,
                          fallback: Directionality.of(context),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    )
                  : null,
              actions: [
                IconButton(
                  tooltip: 'Add tracks',
                  onPressed: () => _openAddTracksSheet(playlist, items),
                  icon: const Icon(Icons.add_rounded),
                ),
                IconButton(
                  tooltip: isReorderMode
                      ? 'Done reordering'
                      : 'Reorder playlist',
                  onPressed: canToggleReorder ? _toggleReorderMode : null,
                  icon: Icon(
                    isReorderMode ? Icons.check_rounded : Icons.reorder_rounded,
                    color: isReorderMode ? tokens.accentSoft : null,
                  ),
                ),
                PlaylistMenuButton(
                  playlist: playlist,
                  tooltip: 'Playlist menu',
                  renameLabel: 'Rename playlist',
                  deleteLabel: 'Delete playlist',
                  onSelectTracks: items.isEmpty
                      ? null
                      : () => _setMode(TrackListMode.multiSelect),
                  onDeleted: () {
                    if (mounted) context.pop();
                  },
                ),
              ],
            ),
      body: itemsAsync.when(
        loading: () => const TrackListSkeleton(),
        error: (_, _) => EmptyStateView(
          icon: Icons.error_outline_rounded,
          title: 'Could not load tracks',
          message: 'NYRO could not read the tracks in this playlist. Retry to load them again.',
          primaryActionLabel: 'Retry',
          onPrimaryAction: () =>
              ref.invalidate(playlistTracksProvider(widget.playlistId)),
          isError: true,
        ),
        data: (_) {
          if (items.isEmpty) {
            return EmptyStateView(
              icon: Icons.playlist_add_rounded,
              title: 'This playlist is empty',
              message: 'Add tracks from your library. You can arrange them in any order without changing your main library.',
              primaryActionLabel: 'Add tracks',
              onPrimaryAction: () => _openAddTracksSheet(playlist, items),
            );
          }

          return Column(
            children: [
              PlaylistHeader(
                playlistName: playlist.name,
                trackCount: items.length,
                totalDurationMs: totalMs,
                coverTrack: playableStartTrack,
                onPlay: playableStartTrack == null
                    ? null
                    : () => commands.playFromPlaylist(
                        playlist: playlist,
                        items: items,
                        startTrackId: playableStartTrack.id,
                        shuffleOverride: false,
                      ),
                onShuffle: playableStartTrack == null
                    ? null
                    : () => commands.playFromPlaylist(
                        playlist: playlist,
                        items: items,
                        startTrackId: playableStartTrack.id,
                        shuffleOverride: true,
                      ),
              ),
              NyroCollapsibleBanner(
                child: isReorderMode
                    ? NyroReorderBanner(
                        key: const ValueKey('playlist_reorder_banner'),
                        icon: Icons.drag_indicator_rounded,
                        message:
                            'Reordering “${playlist.name}” only. Library and other playlists stay unchanged.',
                        onDone: _toggleReorderMode,
                      )
                    : null,
              ),
              const Divider(),
              Expanded(
                child: NyroTrackList(
                  tracks: tracks,
                  keyPrefix: 'pl_${playlist.id}',
                  currentTrackId: activePlayback.trackId,
                  isPlaying: activePlayback.isPlaying,
                  isMultiSelect: isMultiSelect,
                  isReorderMode: isReorderMode,
                  selectedTrackIds: effectiveSelectedIds,
                  onReorder: (oldIndex, legacyNewIndex) => commands
                      .reorderPlaylist(playlist.id, oldIndex, legacyNewIndex),
                  onTrackTap: (track) {
                    if (isMultiSelect) {
                      _toggleSelection(track.id);
                    } else if (!track.isAvailable) {
                      showNyroSnackBar(
                        context,
                        'This track is currently unavailable on your device.',
                      );
                    } else if (activePlayback.trackId == track.id) {
                      context.push('/player');
                    } else {
                      commands.playFromPlaylist(
                        playlist: playlist,
                        items: items,
                        startTrackId: track.id,
                      );
                    }
                  },
                  onTrackMorePressed: (track) => showTrackActionsSheet(
                    context: context,
                    ref: ref,
                    track: track,
                    onRemoveFromPlaylist: () async {
                      await commands.removeTracks(playlist.id, [track.id]);
                      if (!context.mounted) return;
                      showNyroSnackBar(
                        context,
                        'Removed “${track.displayTitle}” from “${playlist.name}”',
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
