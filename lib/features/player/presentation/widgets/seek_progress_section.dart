import 'dart:ui' show lerpDouble;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';
import '../../../../core/utils/formatters.dart';

class SeekProgressSection extends ConsumerStatefulWidget {
  const SeekProgressSection({
    super.key,
    required this.trackId,
    required this.duration,
    required this.onSeek,
  });

  final int trackId;
  final Duration duration;
  final Future<void> Function(Duration position) onSeek;

  @override
  ConsumerState<SeekProgressSection> createState() =>
      _SeekProgressSectionState();
}

class _SeekProgressSectionState extends ConsumerState<SeekProgressSection> {
  double? _dragMs;

  @override
  void didUpdateWidget(covariant SeekProgressSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackId != widget.trackId && _dragMs != null) {
      _dragMs = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final livePosition =
        ref.watch(playbackPositionProvider).value ?? Duration.zero;
    final totalMs = widget.duration.inMilliseconds.toDouble();
    final safeMax = totalMs > 0 ? totalMs : 1.0;
    final currentMs = (_dragMs ?? livePosition.inMilliseconds.toDouble()).clamp(
      0.0,
      safeMax,
    );
    final displayedPosition = Duration(milliseconds: currentMs.round());
    final isDragging = _dragMs != null;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final labelMedium = Theme.of(context).textTheme.labelMedium
        ?.merge(NyroTheme.tabularStyle);

    return RepaintBoundary(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: isDragging ? 1.0 : 0.0),
              duration: disableAnimations
                  ? NyroDurations.instant
                  : NyroDurations.fast,
              curve: NyroMotion.smoothOut,
              builder: (context, dragT, _) {
                final trackHeight = disableAnimations
                    ? 3.5
                    : lerpDouble(3.5, 5.0, dragT)!;
                final thumbRadius = disableAnimations
                    ? 6.0
                    : lerpDouble(6.0, 8.0, dragT)!;
                final activeTrackColor = Color.lerp(
                  tokens.accent,
                  tokens.accentSoft,
                  dragT,
                )!;
                return SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: trackHeight,
                    trackShape: const _FlushSliderTrackShape(),
                    thumbShape: RoundSliderThumbShape(
                      enabledThumbRadius: thumbRadius,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 16,
                    ),
                    activeTrackColor: activeTrackColor,
                    inactiveTrackColor: tokens.hairlineStrong,
                  ),
                  child: Slider(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    value: currentMs,
                    min: 0,
                    max: safeMax,
                    onChanged: totalMs > 0
                        ? (val) => setState(() => _dragMs = val)
                        : null,
                    onChangeEnd: totalMs > 0
                        ? (val) {
                            setState(() => _dragMs = null);
                            widget.onSeek(Duration(milliseconds: val.round()));
                          }
                        : null,
                  ),
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formatDuration(displayedPosition),
                  style: labelMedium?.copyWith(
                    color: isDragging ? tokens.inkPrimary : tokens.inkSecondary,
                  ),
                ),
                Text(
                  totalMs > 0 ? formatDuration(widget.duration) : '--:--',
                  style: labelMedium?.copyWith(color: tokens.inkMuted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FlushSliderTrackShape extends RoundedRectSliderTrackShape {
  const _FlushSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 3.5;
    final trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2;
    return Rect.fromLTWH(
      offset.dx,
      trackTop,
      parentBox.size.width,
      trackHeight,
    );
  }
}
