import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/nyro_theme.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_direction_utils.dart';
import '../../../shared/widgets/nyro_motion.dart';
import '../../../shared/widgets/nyro_transport_controls.dart';
import '../../../shared/widgets/track_tile.dart';

Future<void> showQueueSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _QueueSheetBody(),
  );
}

class _QueueSheetBody extends ConsumerWidget {
  const _QueueSheetBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final snapshot = ref.watch(playbackSnapshotProvider).value;
    final handler = ref.read(playbackHandlerProvider);
    final textTheme = Theme.of(context).textTheme;

    if (snapshot == null || snapshot.queue.isEmpty) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            NyroSpacing.lg,
            NyroSpacing.sm,
            NyroSpacing.lg,
            NyroSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Up next', style: textTheme.titleLarge),
              const SizedBox(height: NyroSpacing.sm),
              Text(
                'Queue is empty.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      );
    }

    final queue = snapshot.queue;
    final upNextStartIndex = queue.currentIndex + 1;
    final upNextCount = (queue.length - upNextStartIndex).clamp(
      0,
      queue.length,
    );
    final contextName = queue.context.displayLabel;

    // Assign stable per-occurrence keys so duplicate tracks in a queue remain
    // distinct without tying keys to mutable queue indices during reorder.
    final occurrenceCounts = <int, int>{};
    final upNextKeys = <ValueKey<String>>[
      for (var i = 0; i < upNextCount; i++)
        () {
          final id = queue.tracks[upNextStartIndex + i].id;
          final occ = occurrenceCounts[id] = (occurrenceCounts[id] ?? 0) + 1;
          return ValueKey('queue_${id}_$occ');
        }(),
    ];

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                NyroSpacing.md,
                NyroSpacing.xs,
                NyroSpacing.xs,
                NyroSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('Up next', style: textTheme.titleLarge),
                            const SizedBox(width: NyroSpacing.xs),
                            Text(
                              '($upNextCount)',
                              style: textTheme.titleSmall
                                  ?.merge(NyroTheme.tabularStyle)
                                  .copyWith(color: tokens.inkMuted),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$contextName · ${formatTrackCount(queue.length)}',
                          textDirection: resolveTextDirection(
                            contextName,
                            fallback: Directionality.of(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  NyroModeToggleButton(
                    icon: Icons.shuffle_rounded,
                    active: snapshot.isShuffled,
                    tooltip: snapshot.isShuffled
                        ? 'Disable shuffle'
                        : 'Shuffle queue',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      handler.toggleShuffle();
                    },
                  ),
                ],
              ),
            ),
            if (upNextCount > 1)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  NyroSpacing.md,
                  0,
                  NyroSpacing.md,
                  NyroSpacing.xs,
                ),
                child: Text(
                  'Hold and drag to reorder',
                  style: textTheme.labelSmall?.copyWith(color: tokens.inkMuted),
                ),
              ),
            const Divider(),
            Expanded(
              child: upNextCount == 0
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(NyroSpacing.xl),
                        child: Text(
                          queue.length == 1
                              ? 'Single track in queue. Use “Add to queue” from any track menu.'
                              : 'End of queue reached.',
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium,
                        ),
                      ),
                    )
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.only(bottom: NyroSpacing.lg),
                      itemExtent: NyroLayout.scaledTrackRowHeight(context),
                      scrollCacheExtent: const ScrollCacheExtent.pixels(500),
                      buildDefaultDragHandles: false,
                      proxyDecorator: nyroReorderProxyDecorator,
                      itemCount: upNextCount,
                      onReorderItem: (oldLocal, newLocal) {
                        HapticFeedback.selectionClick();
                        handler.reorderQueue(
                          upNextStartIndex + oldLocal,
                          upNextStartIndex +
                              toLegacyReorderIndex(oldLocal, newLocal),
                        );
                      },
                      itemBuilder: (context, localIndex) {
                        final queueIndex = upNextStartIndex + localIndex;
                        final track = queue.tracks[queueIndex];
                        final onMoveUp = localIndex > 0
                            ? () {
                                HapticFeedback.selectionClick();
                                handler.reorderQueue(
                                  queueIndex,
                                  upNextStartIndex +
                                      toLegacyReorderIndex(
                                        localIndex,
                                        localIndex - 1,
                                      ),
                                );
                              }
                            : null;
                        final onMoveDown = localIndex < upNextCount - 1
                            ? () {
                                HapticFeedback.selectionClick();
                                handler.reorderQueue(
                                  queueIndex,
                                  upNextStartIndex +
                                      toLegacyReorderIndex(
                                        localIndex,
                                        localIndex + 1,
                                      ),
                                );
                              }
                            : null;
                        return TrackTile(
                          key: upNextKeys[localIndex],
                          track: track,
                          reorderIndex: localIndex,
                          onMoveUp: onMoveUp,
                          onMoveDown: onMoveDown,
                          onTap: () => handler.skipToQueueIndex(queueIndex),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (upNextCount > 1) ...[
                                IconButton(
                                  tooltip: 'Move up',
                                  style: NyroTheme.compactIconButtonStyle,
                                  onPressed: onMoveUp,
                                  icon: Icon(
                                    Icons.keyboard_arrow_up_rounded,
                                    size: 20,
                                    color: onMoveUp == null
                                        ? tokens.inkMuted.withValues(
                                            alpha: 0.35,
                                          )
                                        : tokens.inkSecondary,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Move down',
                                  style: NyroTheme.compactIconButtonStyle,
                                  onPressed: onMoveDown,
                                  icon: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 20,
                                    color: onMoveDown == null
                                        ? tokens.inkMuted.withValues(
                                            alpha: 0.35,
                                          )
                                        : tokens.inkSecondary,
                                  ),
                                ),
                              ],
                              IconButton(
                                tooltip: 'Remove from queue',
                                style: NyroTheme.compactIconButtonStyle,
                                onPressed: () =>
                                    handler.removeFromQueue(queueIndex),
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: tokens.inkMuted,
                                ),
                              ),
                            ],
                          ),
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
