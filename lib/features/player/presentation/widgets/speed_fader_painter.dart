import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/nyro_tokens.dart';

double _lerp(double a, double b, double t) => a + (b - a) * t;

class VerticalSpeedFaderPainter extends CustomPainter {
  const VerticalSpeedFaderPainter({
    required this.thumbT,
    required this.dragT,
    required this.snappedSpeed,
    required this.verticalInset,
    required this.numeralStyle,
    required this.tokens,
  });

  final double thumbT;
  final double dragT;
  final double snappedSpeed;
  final double verticalInset;
  final TextStyle numeralStyle;
  final NyroDesignTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final trackTop = verticalInset;
    final trackBottom = size.height - verticalInset;
    final trackHeight = math.max(1.0, trackBottom - trackTop);

    final railX = size.width - 21.0;
    final tickRightX = railX - 13.0;
    const labelCenterX = 16.0;

    final stepCount = AppConstants.speedPresets.length - 1;
    final snappedIndex =
        ((snappedSpeed - AppConstants.minPlaybackSpeed) /
                AppConstants.playbackSpeedStep)
            .round()
            .clamp(0, stepCount);
    final thumbY = trackBottom - thumbT.clamp(0.0, 1.0) * trackHeight;

    // 1. Calibrated vernier ticks + major numerals (1, 2, 3).
    for (var i = 0; i <= stepCount; i++) {
      final y = trackBottom - (i / stepCount) * trackHeight;
      final isMajor = i % 4 == 0;
      final isHalf = i % 4 == 2;
      final isCurrent = i == snappedIndex;
      final isReached = i <= snappedIndex;

      final (tickLen, strokeWidth) = isMajor
          ? (isCurrent ? 12.0 : 10.5, isCurrent ? 2.0 : 1.5)
          : isHalf
          ? (isCurrent ? 9.5 : 7.5, isCurrent ? 1.8 : 1.3)
          : (isCurrent ? 6.5 : 4.5, isCurrent ? 1.6 : 1.1);

      final Color tickColor;
      if (isCurrent) {
        tickColor = tokens.accentSoft;
      } else if (isReached) {
        tickColor = isMajor
            ? tokens.inkSecondary
            : tokens.accent.withValues(alpha: 0.72);
      } else if (isMajor) {
        tickColor = tokens.inkMuted;
      } else if (isHalf) {
        tickColor = tokens.controlBorder;
      } else {
        tickColor = tokens.controlBorder.withValues(alpha: 0.55);
      }

      canvas.drawLine(
        Offset(tickRightX - tickLen, y),
        Offset(tickRightX, y),
        Paint()
          ..color = tickColor
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round,
      );

      if (isMajor) {
        final label = '${1 + (i ~/ 4)}';
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: numeralStyle.copyWith(
              fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w600,
              color: isCurrent
                  ? tokens.accentSoft
                  : (isReached ? tokens.inkPrimary : tokens.inkMuted),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(
          canvas,
          Offset(labelCenterX - painter.width / 2, y - painter.height / 2),
        );
      }
    }

    // 2. Milled vertical channel with machined gap around the capsule handle.
    final gapHalf = _lerp(5.5, 6.8, dragT);

    final inactiveEnd = thumbY - gapHalf;
    if (inactiveEnd > trackTop + 1.0) {
      canvas.drawLine(
        Offset(railX, trackTop),
        Offset(railX, inactiveEnd),
        Paint()
          ..color = tokens.controlBorder.withValues(alpha: 0.72)
          ..strokeWidth = _lerp(3.0, 3.6, dragT)
          ..strokeCap = StrokeCap.round,
      );
    }

    final activeStart = thumbY + gapHalf;
    if (trackBottom > activeStart + 1.0) {
      final activeStroke = _lerp(3.6, 4.6, dragT);
      final activeRect = Rect.fromLTRB(
        railX - activeStroke,
        activeStart,
        railX + activeStroke,
        trackBottom,
      );
      canvas.drawLine(
        Offset(railX, trackBottom),
        Offset(railX, activeStart),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              tokens.accentStrong,
              Color.lerp(tokens.accent, tokens.accentSoft, dragT * 0.6)!,
              tokens.accentSoft,
            ],
            stops: const [0.0, 0.72, 1.0],
          ).createShader(activeRect)
          ..strokeWidth = activeStroke
          ..strokeCap = StrokeCap.round,
      );
    }

    // 3. Horizontal milled capsule fader handle.
    final handleWidth = _lerp(16.0, 19.5, dragT);
    final handleHeight = _lerp(4.2, 5.4, dragT);

    if (dragT > 0.01) {
      final haloRect = Rect.fromCenter(
        center: Offset(railX, thumbY),
        width: handleWidth + 8.0 * dragT,
        height: handleHeight + 8.0 * dragT,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(haloRect, Radius.circular(haloRect.height / 2)),
        Paint()
          ..color = tokens.accentTint.withValues(
            alpha: tokens.accentTint.a * dragT,
          ),
      );
    }

    final handleRect = Rect.fromCenter(
      center: Offset(railX, thumbY),
      width: handleWidth,
      height: handleHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(handleRect, Radius.circular(handleHeight / 2)),
      Paint()..color = tokens.inkPrimary,
    );
  }

  @override
  bool shouldRepaint(covariant VerticalSpeedFaderPainter oldDelegate) {
    return oldDelegate.thumbT != thumbT ||
        oldDelegate.dragT != dragT ||
        oldDelegate.snappedSpeed != snappedSpeed ||
        oldDelegate.verticalInset != verticalInset ||
        oldDelegate.numeralStyle != numeralStyle ||
        oldDelegate.tokens != tokens;
  }
}
