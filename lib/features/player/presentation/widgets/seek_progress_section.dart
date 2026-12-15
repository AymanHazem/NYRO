import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';
import '../../../../core/utils/formatters.dart';

/// Precision-milled harmonic seek bar for NYRO's full player.
///
/// Renders a flowing acoustic wave on the played rail while audio is playing,
/// collapsing smoothly to a taut rail when paused, scrubbing, or under reduced
/// motion, paired with a sculpted vertical capsule playhead and floating scrub
/// readout.
class SeekProgressSection extends ConsumerStatefulWidget {
  const SeekProgressSection({
    super.key,
    required this.trackId,
    required this.duration,
    required this.isPlaying,
    required this.onSeek,
  });

  final int trackId;
  final Duration duration;
  final bool isPlaying;
  final Future<void> Function(Duration position) onSeek;

  @override
  ConsumerState<SeekProgressSection> createState() =>
      _SeekProgressSectionState();
}

class _SeekProgressSectionState extends ConsumerState<SeekProgressSection>
    with TickerProviderStateMixin {
  static const double _waveRadiansPerSecond = (2 * math.pi) / 1.35;
  static const double _trackHorizontalInset = 2.5;

  late final AnimationController _waveAmpController;
  late final AnimationController _dragController;
  late final AnimationController _phaseController;
  late final Listenable _visualRepaintListenable;
  late final FocusNode _focusNode;

  double? _dragMs;
  bool _isFocused = false;
  bool _disableAnimations = false;
  Duration? _lastObservedPosition;

  bool get _isDragging => _dragMs != null;
  bool get _hasDuration => widget.duration.inMilliseconds > 0;
  bool get _shouldWave =>
      widget.isPlaying && !_isDragging && _hasDuration && !_disableAnimations;

  @override
  void initState() {
    super.initState();
    _waveAmpController = AnimationController(
      vsync: this,
      value: widget.isPlaying && _hasDuration ? 1.0 : 0.0,
    );
    _dragController = AnimationController(vsync: this, value: 0.0);
    _phaseController = AnimationController.unbounded(vsync: this, value: 0.0);
    _visualRepaintListenable = Listenable.merge([
      _waveAmpController,
      _dragController,
      _phaseController,
    ]);
    _focusNode = FocusNode()..addListener(_handleFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextDisable = MediaQuery.disableAnimationsOf(context);
    if (nextDisable != _disableAnimations) {
      _disableAnimations = nextDisable;
      if (_disableAnimations) {
        _phaseController.stop();
        _waveAmpController.value = 0.0;
      } else {
        _syncWaveAmplitude(animate: false);
      }
    }
  }

  @override
  void didUpdateWidget(covariant SeekProgressSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackId != widget.trackId) {
      _dragMs = null;
      _lastObservedPosition = null;
      _phaseController.stop();
      _phaseController.value = 0.0;
      _dragController.value = 0.0;
    }

    final resumedPlaying = !oldWidget.isPlaying && widget.isPlaying;
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.duration != widget.duration ||
        oldWidget.trackId != widget.trackId) {
      _syncWaveAmplitude(animate: true);
      if (resumedPlaying && _shouldWave) {
        _advancePhaseForDeltaMs(220);
      } else if (!_shouldWave) {
        _phaseController.stop();
      }
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChanged)
      ..dispose();
    _waveAmpController.dispose();
    _dragController.dispose();
    _phaseController.dispose();
    super.dispose();
  }

  void _handleFocusChanged() {
    final focused = _focusNode.hasFocus;
    if (_isFocused == focused) return;
    setState(() => _isFocused = focused);
  }

  void _syncWaveAmplitude({required bool animate, Duration? duration}) {
    final target = _shouldWave ? 1.0 : 0.0;
    if (!animate || _disableAnimations) {
      _waveAmpController.value = target;
      return;
    }
    _waveAmpController.animateTo(
      target,
      duration: duration ?? NyroDurations.normal,
      curve: NyroMotion.smoothOut,
    );
  }

  void _advancePhaseForDeltaMs(int deltaMs) {
    final deltaRad = (deltaMs / 1000.0) * _waveRadiansPerSecond;
    // Slight overlap beyond the ~200ms audio tick keeps wave flow seamless
    // while still settling cleanly if playback pauses or stalls.
    final durationMs = (deltaMs + 40).clamp(120, 400);
    _phaseController.animateTo(
      _phaseController.value + deltaRad,
      duration: Duration(milliseconds: durationMs),
      curve: Curves.linear,
    );
  }

  void _handleDragStart(double value) {
    HapticFeedback.selectionClick();
    setState(() => _dragMs = value);
    _phaseController.stop();
    _syncWaveAmplitude(animate: true, duration: NyroDurations.fast);
    _dragController.animateTo(
      1.0,
      duration: _disableAnimations ? NyroDurations.instant : NyroDurations.fast,
      curve: NyroMotion.snappy,
    );
  }

  void _handleDragUpdate(double value) {
    final wasDragging = _isDragging;
    setState(() => _dragMs = value);
    if (!wasDragging) {
      _phaseController.stop();
      _syncWaveAmplitude(animate: true, duration: NyroDurations.fast);
      _dragController.animateTo(
        1.0,
        duration: _disableAnimations
            ? NyroDurations.instant
            : NyroDurations.fast,
        curve: NyroMotion.snappy,
      );
    }
  }

  void _handleDragEnd(double value) {
    HapticFeedback.selectionClick();
    setState(() => _dragMs = null);
    _dragController.animateTo(
      0.0,
      duration: _disableAnimations ? NyroDurations.instant : NyroDurations.fast,
      curve: NyroMotion.snappy,
    );
    _syncWaveAmplitude(animate: true, duration: NyroDurations.fast);
    widget.onSeek(Duration(milliseconds: value.round()));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<Duration>>(playbackPositionProvider, (_, next) {
      final nextPos = next.value;
      if (nextPos == null) return;
      final prevPos = _lastObservedPosition;
      _lastObservedPosition = nextPos;
      if (prevPos == null || !_shouldWave) return;

      final deltaMs = nextPos.inMilliseconds - prevPos.inMilliseconds;
      if (deltaMs > 0 && deltaMs <= 1500) {
        _advancePhaseForDeltaMs(deltaMs);
      }
    });

    final tokens = context.nyro;
    final livePosition =
        ref.watch(playbackPositionProvider).value ?? Duration.zero;
    _lastObservedPosition ??= livePosition;

    final totalMs = widget.duration.inMilliseconds.toDouble();
    final safeMax = totalMs > 0 ? totalMs : 1.0;
    final currentMs = (_dragMs ?? livePosition.inMilliseconds.toDouble()).clamp(
      0.0,
      safeMax,
    );
    final progress = totalMs > 0 ? (currentMs / safeMax).clamp(0.0, 1.0) : 0.0;
    final displayedPosition = Duration(milliseconds: currentMs.round());
    final isDragging = _isDragging;
    final disableAnimations = _disableAnimations;

    final labelMedium = Theme.of(context).textTheme.labelMedium
        ?.merge(NyroTheme.tabularStyle);

    return RepaintBoundary(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _visualRepaintListenable,
              builder: (context, _) {
                final dragT = _dragController.value;
                final waveAmp = disableAnimations
                    ? 0.0
                    : _waveAmpController.value;
                final wavePhase = disableAnimations
                    ? 0.0
                    : _phaseController.value;
                final activeStroke = disableAnimations
                    ? 3.2
                    : lerpDouble(3.2, 4.6, dragT)!;
                final inactiveStroke = disableAnimations
                    ? 2.6
                    : lerpDouble(2.6, 3.6, dragT)!;

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: activeStroke,
                        trackShape: _HarmonicSliderTrackShape(
                          horizontalInset: _trackHorizontalInset,
                          waveAmplitude: waveAmp,
                          wavePhase: wavePhase,
                          dragT: disableAnimations ? 0.0 : dragT,
                          inactiveStrokeWidth: inactiveStroke,
                          activeStartColor: tokens.accentStrong,
                          activeMidColor: Color.lerp(
                            tokens.accent,
                            tokens.accentSoft,
                            dragT * 0.65,
                          )!,
                          activeTipColor: tokens.accentSoft,
                          inactiveColor: tokens.controlBorder,
                        ),
                        thumbShape: _CapsulePlayheadThumbShape(
                          dragT: disableAnimations ? 0.0 : dragT,
                          isFocused: _isFocused,
                          thumbColor: tokens.inkPrimary,
                          disabledThumbColor: tokens.inkMuted,
                          haloColor: tokens.accentTint,
                          focusColor: tokens.accentSoft,
                        ),
                        overlayShape: SliderComponentShape.noOverlay,
                        activeTrackColor: tokens.accent,
                        inactiveTrackColor: tokens.controlBorder,
                      ),
                      child: Semantics(
                        label: 'Playback position',
                        child: Slider(
                          focusNode: _focusNode,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          value: currentMs,
                          min: 0,
                          max: safeMax,
                          semanticFormatterCallback: (ms) {
                            final current = formatDuration(
                              Duration(milliseconds: ms.round()),
                            );
                            if (totalMs <= 0) return current;
                            return '$current of ${formatDuration(widget.duration)}';
                          },
                          onChangeStart: totalMs > 0 ? _handleDragStart : null,
                          onChanged: totalMs > 0 ? _handleDragUpdate : null,
                          onChangeEnd: totalMs > 0 ? _handleDragEnd : null,
                        ),
                      ),
                    ),
                    if (dragT > 0.001)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: -22,
                        child: IgnorePointer(
                          child: Align(
                            alignment: Alignment(progress * 2.0 - 1.0, 0.0),
                            child: _ScrubReadoutPill(
                              label: formatDuration(displayedPosition),
                              dragT: dragT,
                              disableAnimations: disableAnimations,
                              textStyle: labelMedium,
                            ),
                          ),
                        ),
                      ),
                  ],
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

class _ScrubReadoutPill extends StatelessWidget {
  const _ScrubReadoutPill({
    required this.label,
    required this.dragT,
    required this.disableAnimations,
    required this.textStyle,
  });

  final String label;
  final double dragT;
  final bool disableAnimations;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final scale = disableAnimations ? 1.0 : lerpDouble(0.92, 1.0, dragT)!;
    final dy = disableAnimations ? 0.0 : lerpDouble(5.0, 0.0, dragT)!;

    return ExcludeSemantics(
      child: Opacity(
        opacity: dragT.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, dy),
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.bottomCenter,
            child: DecoratedBox(
              key: const ValueKey('seek_scrub_pill'),
              decoration: BoxDecoration(
                color: tokens.deckElevated,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                border: Border.all(color: tokens.hairlineStrong),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  label,
                  style: textStyle?.copyWith(
                    color: tokens.inkPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HarmonicSliderTrackShape extends SliderTrackShape {
  const _HarmonicSliderTrackShape({
    required this.horizontalInset,
    required this.waveAmplitude,
    required this.wavePhase,
    required this.dragT,
    required this.inactiveStrokeWidth,
    required this.activeStartColor,
    required this.activeMidColor,
    required this.activeTipColor,
    required this.inactiveColor,
  });

  static const double _maxWaveAmplitude = 3.2;
  static const double _waveLength = 28.0;
  static const double _waveStep = 2.0;
  static const double _edgeTaper = 12.0;

  final double horizontalInset;
  final double waveAmplitude;
  final double wavePhase;
  final double dragT;
  final double inactiveStrokeWidth;
  final Color activeStartColor;
  final Color activeMidColor;
  final Color activeTipColor;
  final Color inactiveColor;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 3.2;
    final trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2;
    final trackWidth = math.max(
      0.0,
      parentBox.size.width - horizontalInset * 2,
    );
    return Rect.fromLTWH(
      offset.dx + horizontalInset,
      trackTop,
      trackWidth,
      trackHeight,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
  }) {
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (trackRect.width <= 0) return;

    final canvas = context.canvas;
    final centerY = trackRect.center.dy;
    final left = trackRect.left;
    final right = trackRect.right;
    final thumbX = thumbCenter.dx.clamp(left, right);
    final gapHalf = lerpDouble(5.5, 7.0, dragT)!;

    // 1. Played rail: flowing harmonic wave while playing, taut bar otherwise.
    final activeEnd = thumbX - gapHalf;
    if (activeEnd > left + 1.0) {
      final activeWidth = activeEnd - left;
      final activeStroke = sliderTheme.trackHeight ?? 3.2;
      final activePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = activeStroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;

      if (isEnabled) {
        activePaint.shader =
            LinearGradient(
              colors: [activeStartColor, activeMidColor, activeTipColor],
              stops: const [0.0, 0.72, 1.0],
            ).createShader(
              Rect.fromLTWH(
                left,
                centerY - _maxWaveAmplitude - activeStroke,
                math.max(activeWidth, 1.0),
                (_maxWaveAmplitude + activeStroke) * 2,
              ),
            );
      } else {
        activePaint.color = inactiveColor.withValues(alpha: 0.45);
      }

      final amp = _maxWaveAmplitude * waveAmplitude;
      if (isEnabled && amp > 0.06 && activeWidth > 6.0) {
        const waveK = (2 * math.pi) / _waveLength;
        final path = Path()..moveTo(left, centerY);
        var x = left + _waveStep;
        while (x < activeEnd) {
          final rawEnv = math.min(
            ((x - left) / _edgeTaper).clamp(0.0, 1.0),
            ((activeEnd - x) / _edgeTaper).clamp(0.0, 1.0),
          );
          final env = rawEnv * rawEnv * (3.0 - 2.0 * rawEnv);
          final y =
              centerY + math.sin((x - left) * waveK - wavePhase) * amp * env;
          path.lineTo(x, y);
          x += _waveStep;
        }
        path.lineTo(activeEnd, centerY);
        canvas.drawPath(path, activePaint);
      } else {
        canvas.drawLine(
          Offset(left, centerY),
          Offset(activeEnd, centerY),
          activePaint,
        );
      }
    }

    // 2. Remaining rail: milled deck track + subtle end-cap pip.
    final inactiveStart = thumbX + gapHalf;
    if (right > inactiveStart + 1.0) {
      final remainingColor = isEnabled
          ? inactiveColor
          : inactiveColor.withValues(alpha: 0.45);
      final inactivePaint = Paint()
        ..color = remainingColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = inactiveStrokeWidth
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true;

      canvas.drawLine(
        Offset(inactiveStart, centerY),
        Offset(right, centerY),
        inactivePaint,
      );

      final remainingLen = right - inactiveStart;
      if (remainingLen > 8.0) {
        final pipAlpha = ((remainingLen - 8.0) / 10.0).clamp(0.0, 1.0);
        canvas.drawCircle(
          Offset(right, centerY),
          2.2,
          Paint()
            ..color = remainingColor.withValues(
              alpha: remainingColor.a * pipAlpha,
            )
            ..style = PaintingStyle.fill
            ..isAntiAlias = true,
        );
      }
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is _HarmonicSliderTrackShape &&
        other.horizontalInset == horizontalInset &&
        other.waveAmplitude == waveAmplitude &&
        other.wavePhase == wavePhase &&
        other.dragT == dragT &&
        other.inactiveStrokeWidth == inactiveStrokeWidth &&
        other.activeStartColor == activeStartColor &&
        other.activeMidColor == activeMidColor &&
        other.activeTipColor == activeTipColor &&
        other.inactiveColor == inactiveColor;
  }

  @override
  int get hashCode => Object.hash(
    horizontalInset,
    waveAmplitude,
    wavePhase,
    dragT,
    inactiveStrokeWidth,
    activeStartColor,
    activeMidColor,
    activeTipColor,
    inactiveColor,
  );
}

class _CapsulePlayheadThumbShape extends SliderComponentShape {
  const _CapsulePlayheadThumbShape({
    required this.dragT,
    required this.isFocused,
    required this.thumbColor,
    required this.disabledThumbColor,
    required this.haloColor,
    required this.focusColor,
  });

  final double dragT;
  final bool isFocused;
  final Color thumbColor;
  final Color disabledThumbColor;
  final Color haloColor;
  final Color focusColor;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) {
    // Fixed layout extent prevents vertical shift while scrubbing and keeps
    // FullPlayerScreen comfortably within compact viewports.
    return const Size(12.0, 12.0);
  }

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    final enabled = enableAnimation.value > 0.5;
    final width = lerpDouble(3.5, 5.0, dragT)!;
    final height = lerpDouble(16.0, 22.0, dragT)!;

    if (enabled && dragT > 0.01) {
      final haloRect = Rect.fromCenter(
        center: center,
        width: width + 10.0 * dragT,
        height: height + 8.0 * dragT,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(haloRect, Radius.circular(haloRect.width / 2)),
        Paint()
          ..color = haloColor.withValues(alpha: haloColor.a * dragT)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
    }

    if (enabled && isFocused) {
      final focusRect = Rect.fromCenter(
        center: center,
        width: width + 7.0,
        height: height + 7.0,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          focusRect,
          Radius.circular(focusRect.width / 2),
        ),
        Paint()
          ..color = focusColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..isAntiAlias = true,
      );
    }

    final capsuleRect = Rect.fromCenter(
      center: center,
      width: width,
      height: height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(capsuleRect, Radius.circular(width / 2)),
      Paint()
        ..color = enabled ? thumbColor : disabledThumbColor
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is _CapsulePlayheadThumbShape &&
        other.dragT == dragT &&
        other.isFocused == isFocused &&
        other.thumbColor == thumbColor &&
        other.disabledThumbColor == disabledThumbColor &&
        other.haloColor == haloColor &&
        other.focusColor == focusColor;
  }

  @override
  int get hashCode => Object.hash(
    dragT,
    isFocused,
    thumbColor,
    disabledThumbColor,
    haloColor,
    focusColor,
  );
}
