import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';

const double nyroOpenRingGapCenter = -math.pi * 0.24;

/// Shared open-ring + accent-node painter used by [NyroEmblem] and [EmptyStateView].
void paintNyroOpenRing({
  required Canvas canvas,
  required Offset center,
  required double radius,
  required double strokeWidth,
  required double gapSweep,
  required double nodeRadius,
  required Color ringColor,
  required Color nodeColor,
}) {
  final ringPaint = Paint()
    ..color = ringColor
    ..style = PaintingStyle.stroke
    ..strokeWidth = strokeWidth
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = true;

  canvas.drawArc(
    Rect.fromCircle(center: center, radius: radius),
    nyroOpenRingGapCenter + gapSweep / 2,
    math.pi * 2 - gapSweep,
    false,
    ringPaint,
  );

  final nodeOffset = Offset(
    center.dx + radius * math.cos(nyroOpenRingGapCenter),
    center.dy + radius * math.sin(nyroOpenRingGapCenter),
  );
  canvas.drawCircle(
    nodeOffset,
    nodeRadius,
    Paint()
      ..color = nodeColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true,
  );
}

class NyroEmblem extends StatelessWidget {
  const NyroEmblem({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Semantics(
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _NyroEmblemPainter(
            ringColor: tokens.inkPrimary.withValues(alpha: 0.85),
            barColor: tokens.inkPrimary,
            nodeColor: tokens.accent,
          ),
        ),
      ),
    );
  }
}

class _NyroEmblemPainter extends CustomPainter {
  const _NyroEmblemPainter({
    required this.ringColor,
    required this.barColor,
    required this.nodeColor,
  });

  final Color ringColor;
  final Color barColor;
  final Color nodeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    final center = Offset(size.width / 2, size.height / 2);
    final strokeW = (side * 0.085).clamp(1.4, 3.2);
    final radius = (side - strokeW) / 2;

    paintNyroOpenRing(
      canvas: canvas,
      center: center,
      radius: radius,
      strokeWidth: strokeW,
      gapSweep: math.pi * 0.26,
      nodeRadius: strokeW * 0.92,
      ringColor: ringColor,
      nodeColor: nodeColor,
    );

    final barPaint = Paint()
      ..color = barColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    const heights = [0.16, 0.34, 0.52, 0.34, 0.16];
    final barW = (side * 0.068).clamp(1.2, 2.8);
    final pitch = side * 0.125;
    final startX = center.dx - pitch * 2;

    for (var i = 0; i < heights.length; i++) {
      final barH = side * heights[i];
      final x = startX + i * pitch - barW / 2;
      final y = center.dy - barH / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, barW, barH),
          Radius.circular(barW / 2),
        ),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _NyroEmblemPainter oldDelegate) {
    return oldDelegate.ringColor != ringColor ||
        oldDelegate.barColor != barColor ||
        oldDelegate.nodeColor != nodeColor;
  }
}

/// State-driven three-bar indicator for the active track (no continuous loop).
class NyroAcousticBars extends StatelessWidget {
  const NyroAcousticBars({
    super.key,
    required this.isPlaying,
    this.size = 14,
    this.color,
  });

  final bool isPlaying;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final activeColor = color ?? context.nyro.accentSoft;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : NyroDurations.normal;
    final fractions = isPlaying
        ? const [0.58, 0.96, 0.72]
        : const [0.34, 0.34, 0.34];
    final barW = (size * 0.22).clamp(2.0, 3.4);

    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final fraction in fractions)
              AnimatedContainer(
                duration: duration,
                curve: NyroMotion.snappy,
                width: barW,
                height: (size * fraction).clamp(3.0, size),
                decoration: BoxDecoration(
                  color: activeColor,
                  borderRadius: BorderRadius.circular(barW / 2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
