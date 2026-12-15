import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_theme.dart';
import '../../core/theme/nyro_tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../features/library/domain/track.dart';
import 'artwork_thumbnail.dart';
import 'nyro_emblem.dart';

class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    this.isCurrent = false,
    this.isPlaying = false,
    this.isSelected = false,
    this.isMultiSelect = false,
    this.isReorderMode = false,
    this.reorderIndex,
    this.onMoveUp,
    this.onMoveDown,
    this.onTap,
    this.onMorePressed,
    this.trailing,
  });

  final Track track;
  final bool isCurrent;
  final bool isPlaying;
  final bool isSelected;
  final bool isMultiSelect;
  final bool isReorderMode;
  final int? reorderIndex;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback? onTap;
  final VoidCallback? onMorePressed;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    final ambientDirection = Directionality.of(context);
    final unavailable = !track.isAvailable;
    final canDirectDrag = reorderIndex != null && !isMultiSelect;
    final showReorderButtons =
        trailing == null &&
        isReorderMode &&
        !isMultiSelect &&
        (onMoveUp != null || onMoveDown != null);
    final hasTrailingControl =
        trailing != null ||
        showReorderButtons ||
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
                Flexible(
                  child: Container(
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: tokens.error,
                      ),
                    ),
                  ),
                ),
              if (hasDuration)
                Flexible(
                  child: Text(
                    formatDurationMs(track.durationMs),
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall
                        ?.merge(NyroTheme.tabularStyle)
                        .copyWith(
                          color: isCurrent
                              ? tokens.accentSoft.withValues(alpha: 0.85)
                              : tokens.inkMuted,
                        ),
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
                size: NyroLayout.trackArtworkSize,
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

    final customSemanticsActions = <CustomSemanticsAction, VoidCallback>{
      const CustomSemanticsAction(label: 'Move up'): ?onMoveUp,
      const CustomSemanticsAction(label: 'Move down'): ?onMoveDown,
    };

    return Semantics(
      checked: isMultiSelect ? isSelected : null,
      selected: isMultiSelect ? isSelected : null,
      customSemanticsActions: customSemanticsActions.isEmpty
          ? null
          : customSemanticsActions,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: NyroLayout.trackRowHeight),
        child: Material(
          color: backgroundColor,
          child: InkWell(
            onTap: isReorderMode ? null : onTap,
            splashColor: tokens.accentTint,
            highlightColor: tokens.surfaceHighlight,
            child: Stack(
              children: [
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
                        ExcludeSemantics(
                          child: Focus(
                            canRequestFocus: false,
                            descendantsAreFocusable: false,
                            child: SizedBox(
                              width: NyroLayout.compactTouchTarget,
                              height: NyroLayout.compactTouchTarget,
                              child: Checkbox(
                                value: isSelected,
                                onChanged: (_) => onTap?.call(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: NyroSpacing.xxs),
                      ],
                      Expanded(child: dragContent),
                      if (trailing != null)
                        trailing!
                      else if (showReorderButtons)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Move up',
                              style: NyroTheme.compactIconButtonStyle,
                              onPressed: onMoveUp,
                              icon: Icon(
                                Icons.keyboard_arrow_up_rounded,
                                size: 20,
                                color: onMoveUp == null
                                    ? tokens.inkMuted.withValues(alpha: 0.35)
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
                                    ? tokens.inkMuted.withValues(alpha: 0.35)
                                    : tokens.inkSecondary,
                              ),
                            ),
                          ],
                        )
                      else if (!isMultiSelect &&
                          !isReorderMode &&
                          onMorePressed != null)
                        IconButton(
                          onPressed: onMorePressed,
                          style: NyroTheme.compactIconButtonStyle,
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
                  start:
                      NyroSpacing.md +
                      NyroLayout.trackArtworkSize +
                      NyroSpacing.sm,
                  end: NyroSpacing.md,
                  bottom: 0,
                  height: 1,
                  child: ColoredBox(color: tokens.hairlineFaint),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
