import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Flowing harmonic wave played rail paired with a milled remaining rail.
class HarmonicSliderTrackShape extends SliderTrackShape {
  const HarmonicSliderTrackShape({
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
    final gapHalf = _lerp(5.5, 7.0, dragT);

    // 1. Played rail: flowing harmonic wave while playing, taut bar otherwise.
    final activeEnd = thumbX - gapHalf;
    if (activeEnd > left + 1.0) {
      final activeWidth = activeEnd - left;
      final activeStroke = sliderTheme.trackHeight ?? 3.2;
      final activePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = activeStroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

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
        ..strokeCap = StrokeCap.round;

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
            ),
        );
      }
    }
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HarmonicSliderTrackShape &&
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

/// Sculpted vertical capsule playhead thumb for the harmonic seek bar.
class CapsulePlayheadThumbShape extends SliderComponentShape {
  const CapsulePlayheadThumbShape({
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
    final width = _lerp(3.5, 5.0, dragT);
    final height = _lerp(16.0, 22.0, dragT);

    if (enabled && dragT > 0.01) {
      final haloRect = Rect.fromCenter(
        center: center,
        width: width + 10.0 * dragT,
        height: height + 8.0 * dragT,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(haloRect, Radius.circular(haloRect.width / 2)),
        Paint()..color = haloColor.withValues(alpha: haloColor.a * dragT),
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
          ..strokeWidth = 2.0,
      );
    }

    final capsuleRect = Rect.fromCenter(
      center: center,
      width: width,
      height: height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(capsuleRect, Radius.circular(width / 2)),
      Paint()..color = enabled ? thumbColor : disabledThumbColor,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CapsulePlayheadThumbShape &&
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
