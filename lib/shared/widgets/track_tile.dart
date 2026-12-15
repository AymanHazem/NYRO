import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_theme.dart';
import '../../core/theme/nyro_tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../features/library/domain/track.dart';
import 'artwork_thumbnail.dart';
import 'nyro_emblem.dart';

/// High-performance, fixed-extent track row for Library, Playlist Detail,
/// Search, and Queue lists. Supports RTL mirroring, direct long-press drag
/// reorder, multi-select, and active acoustic-bar state indication.
class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    this.isCurrent = false,
    this.isPlaying = false,
    this.isSelected = false,
    this.isMultiSelect = false,
    this.isReorderMode = false,
    this.enableDirectReorder = false,
    this.reorderIndex,
    this.onTap,
    this.onLongPress,
    this.onMorePressed,
    this.trailing,
  });

  final Track track;
  final bool isCurrent;
  final bool isPlaying;
  final bool isSelected;
  final bool isMultiSelect;
  final bool isReorderMode;
  final bool enableDirectReorder;
  final int? reorderIndex;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onMorePressed;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    final ambientDirection = Directionality.of(context);
    final unavailable = !track.isAvailable;
    final canDirectDrag =
        (enableDirectReorder || isReorderMode) &&
        reorderIndex != null &&
        !isMultiSelect;
    final hasTrailingControl =
        trailing != null ||
        (!isMultiSelect && !isReorderMode && onMorePressed != null);

    final backgroundColor = isSelected
        ? tokens.accentTint
        : isCurrent
        ? tokens.accentRowTint
        : Colors.transparent;

    final hasDuration = track.durationMs != null && track.durationMs! > 0;

    final songMetadataBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          track.displayTitle,
          textDirection: resolveTextDirection(
            track.displayTitle,
            fallback: ambientDirection,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodyLarge?.copyWith(
            color: unavailable
                ? tokens.inkMuted
                : isCurrent
                ? tokens.accentSoft
                : tokens.inkPrimary,
            fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        if (unavailable || hasDuration) ...[
          const SizedBox(height: 3),
          Row(
            children: [
              if (unavailable)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  margin: const EdgeInsetsDirectional.only(end: 6),
                  decoration: BoxDecoration(
                    color: tokens.errorTint,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Unavailable',
                    style: textTheme.labelSmall?.copyWith(color: tokens.error),
                  ),
                ),
              if (hasDuration)
                Text(
                  formatDurationMs(track.durationMs),
                  textDirection: TextDirection.ltr,
                  style: textTheme.labelSmall
                      ?.merge(NyroTheme.tabularStyle)
                      .copyWith(
                        color: isCurrent
                            ? tokens.accentSoft.withValues(alpha: 0.85)
                            : tokens.inkMuted,
                      ),
                ),
            ],
          ),
        ],
      ],
    );

    Widget dragContent = Row(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Opacity(
              opacity: unavailable ? 0.45 : 1.0,
              child: ArtworkThumbnail(
                contentUri: track.contentUri,
                albumId: track.albumId,
                size: 48,
                borderRadius: tokens.radiusSm,
                isActive: isCurrent,
              ),
            ),
            if (isCurrent)
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: tokens.canvas.withValues(alpha: 0.82),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: tokens.accent.withValues(alpha: 0.45),
                  ),
                ),
                child: Center(
                  child: NyroAcousticBars(
                    isPlaying: isPlaying,
                    size: 13,
                    color: tokens.accentSoft,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: NyroSpacing.sm),
        Expanded(child: songMetadataBlock),
      ],
    );

    if (canDirectDrag) {
      dragContent = ReorderableDelayedDragStartListener(
        index: reorderIndex!,
        child: dragContent,
      );
    }

    return SizedBox(
      height: NyroLayout.trackRowHeight,
      child: Material(
        color: backgroundColor,
        child: InkWell(
          onTap: isReorderMode ? null : onTap,
          onLongPress: (isReorderMode || canDirectDrag) ? null : onLongPress,
          splashColor: tokens.accentTint,
          highlightColor: tokens.surfaceHighlight,
          child: Stack(
            children: [
              // Active-state directional rail marks the currently loaded track.
              if (isCurrent)
                PositionedDirectional(
                  start: 0,
                  top: 16,
                  bottom: 16,
                  width: 3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: tokens.accent,
                      borderRadius: const BorderRadiusDirectional.horizontal(
                        end: Radius.circular(3),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  NyroSpacing.md,
                  10,
                  hasTrailingControl ? NyroSpacing.xxs : NyroSpacing.md,
                  10,
                ),
                child: Row(
                  children: [
                    if (isMultiSelect) ...[
                      SizedBox(
                        width: NyroLayout.compactTouchTarget,
                        height: NyroLayout.compactTouchTarget,
                        child: Checkbox(
                          value: isSelected,
                          onChanged: (_) => onTap?.call(),
                        ),
                      ),
                      const SizedBox(width: NyroSpacing.xxs),
                    ],
                    Expanded(child: dragContent),
                    if (trailing != null)
                      trailing!
                    else if (!isMultiSelect &&
                        !isReorderMode &&
                        onMorePressed != null)
                      IconButton(
                        onPressed: onMorePressed,
                        style: IconButton.styleFrom(
                          minimumSize: const Size(
                            NyroLayout.compactTouchTarget,
                            NyroLayout.minTouchTarget,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: EdgeInsets.zero,
                        ),
                        icon: Icon(
                          Icons.more_vert_rounded,
                          size: 20,
                          color: tokens.inkSecondary,
                        ),
                        tooltip: 'Track options',
                      ),
                  ],
                ),
              ),
              PositionedDirectional(
                start: NyroSpacing.md + 48 + NyroSpacing.sm,
                end: NyroSpacing.md,
                bottom: 0,
                height: 1,
                child: ColoredBox(color: tokens.hairlineFaint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
