import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';
import '../../core/utils/list_reorder.dart';
import '../../features/library/domain/track.dart';
import 'nyro_motion.dart';
import 'track_tile.dart';

/// Canonical fixed-extent track list supporting plain browsing, multi-select,
/// and direct hold-and-drag reordering while adapting `material_ui`'s
/// post-removal `onReorderItem` index to NYRO's legacy reorder contract.
class NyroTrackList extends StatelessWidget {
  const NyroTrackList({
    super.key,
    required this.tracks,
    required this.keyPrefix,
    this.currentTrackId,
    this.isPlaying = false,
    this.isMultiSelect = false,
    this.isReorderMode = false,
    this.selectedTrackIds = const {},
    this.onTrackTap,
    this.onTrackMorePressed,
    this.onReorder,
    this.padding = const EdgeInsets.only(
      top: NyroSpacing.xxs,
      bottom: NyroLayout.listBottomClearance,
    ),
  });

  final List<Track> tracks;
  final String keyPrefix;
  final int? currentTrackId;
  final bool isPlaying;
  final bool isMultiSelect;
  final bool isReorderMode;
  final Set<int> selectedTrackIds;
  final void Function(Track track)? onTrackTap;
  final void Function(Track track)? onTrackMorePressed;

  /// Receives `(oldIndex, legacyNewIndex)` normalized for [reorderList] / DAOs.
  final void Function(int oldIndex, int legacyNewIndex)? onReorder;
  final EdgeInsets padding;

  Widget _buildTile(Track track, int index, {required bool reorderable}) {
    final isCurrent = track.id == currentTrackId;
    final reorderCallback = onReorder;
    final tapCallback = onTrackTap;
    final moreCallback = onTrackMorePressed;
    final canMove = reorderable && reorderCallback != null;
    return TrackTile(
      key: ValueKey('${keyPrefix}_${track.id}'),
      track: track,
      isCurrent: isCurrent,
      isPlaying: isCurrent && isPlaying,
      isMultiSelect: isMultiSelect,
      isSelected: isMultiSelect && selectedTrackIds.contains(track.id),
      isReorderMode: isReorderMode,
      reorderIndex: reorderable ? index : null,
      onMoveUp: canMove && index > 0
          ? () {
              HapticFeedback.selectionClick();
              reorderCallback(index, toLegacyReorderIndex(index, index - 1));
            }
          : null,
      onMoveDown: canMove && index < tracks.length - 1
          ? () {
              HapticFeedback.selectionClick();
              reorderCallback(index, toLegacyReorderIndex(index, index + 1));
            }
          : null,
      onTap: tapCallback == null ? null : () => tapCallback(track),
      onMorePressed: isMultiSelect || moreCallback == null
          ? null
          : () => moreCallback(track),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reorderCallback = onReorder;
    final rowExtent = NyroLayout.scaledTrackRowHeight(context);
    if (reorderCallback != null) {
      // Keep the same ReorderableListView across browse/reorder/multi-select so
      // entering or exiting multi-select preserves scroll position.
      return ReorderableListView.builder(
        padding: padding,
        itemExtent: rowExtent,
        scrollCacheExtent: const ScrollCacheExtent.pixels(
          NyroLayout.trackListCacheExtent,
        ),
        buildDefaultDragHandles: false,
        proxyDecorator: nyroReorderProxyDecorator,
        itemCount: tracks.length,
        onReorderItem: (oldIndex, newIndex) {
          if (isMultiSelect) return;
          HapticFeedback.selectionClick();
          reorderCallback(oldIndex, toLegacyReorderIndex(oldIndex, newIndex));
        },
        itemBuilder: (context, index) =>
            _buildTile(tracks[index], index, reorderable: !isMultiSelect),
      );
    }

    return ListView.builder(
      padding: padding,
      itemExtent: rowExtent,
      scrollCacheExtent: const ScrollCacheExtent.pixels(
        NyroLayout.trackListCacheExtent,
      ),
      itemCount: tracks.length,
      itemBuilder: (context, index) =>
          _buildTile(tracks[index], index, reorderable: false),
    );
  }
}
