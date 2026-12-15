import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../core/theme/nyro_tokens.dart';

/// Pre-allocates all metallic shaders and Paint instances once per emblem size
/// so every 60/120Hz frame performs zero shader creation and minimal GC churn.
class NyroMetallicShaderCache {
  Size? _size;
  late double side;
  late Offset center;
  late double strokeW;
  late double dotRadius;
  late double radius;
  late Rect ringRect;
  late double barW;
  late double pitch;
  late double startX;
  late double glowRadius;

  late Paint ringPaint;
  late Paint bevelPaint;
  late Paint glowPaint;
  late Paint dotFillPaint;
  late Paint dotRimPaint;
  late Paint barFillPaint;
  late Paint barEdgePaint;

  void ensureForSize(Size size) {
    if (_size == size) return;
    _size = size;

    side = math.min(size.width, size.height);
    center = Offset(size.width / 2, size.height / 2);
    strokeW = side * 0.054;
    dotRadius = strokeW * 1.05;
    radius = (side - dotRadius * 2.6) / 2;
    ringRect = Rect.fromCircle(center: center, radius: radius);
    barW = side * 0.056;
    pitch = side * 0.122;
    startX = center.dx - pitch * 2;
    glowRadius = dotRadius * 2.8;

    ringPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.85, -0.85),
        end: Alignment(0.85, 0.85),
        colors: [
          Color(0xFFF2F4FA),
          Color(0xFFA7ACB9),
          Color(0xFF565B69),
          Color(0xFFA2A8B8),
        ],
        stops: [0.0, 0.38, 0.72, 1.0],
      ).createShader(ringRect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    bevelPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.9, -0.9),
        end: Alignment(0.7, 0.7),
        colors: [Color(0x52FFFFFF), Color(0x00FFFFFF), Color(0x22C4B5FD)],
        stops: [0.0, 0.55, 1.0],
      ).createShader(ringRect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW * 0.34
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          NyroColors.accentSoft.withValues(alpha: 0.26),
          NyroColors.accent.withValues(alpha: 0.09),
          const Color(0x00A78BFA),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: glowRadius))
      ..isAntiAlias = true;

    dotFillPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.34, -0.34),
        radius: 0.92,
        colors: [
          Color(0xFFFAFBFD),
          Color(0xFFC5CAD6),
          Color(0xFF6B7080),
          Color(0xFF282B36),
        ],
        stops: [0.0, 0.32, 0.72, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: dotRadius))
      ..isAntiAlias = true;

    dotRimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..isAntiAlias = true;

    final barsBounds = Rect.fromCenter(
      center: center,
      width: pitch * 5,
      height: side * 0.62,
    );
    barFillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.35, -1.0),
        end: Alignment(0.45, 1.0),
        colors: [Color(0xFFEEEFF6), Color(0xFFA2A7B6), Color(0xFF626776)],
        stops: [0.0, 0.48, 1.0],
      ).createShader(barsBounds)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    barEdgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..isAntiAlias = true;
  }
}

class NyroMetallicEmblemPainter extends CustomPainter {
  NyroMetallicEmblemPainter({
    required this.progressListenable,
    required this.reducedMotion,
    required this.cache,
  }) : super(repaint: progressListenable);

  final Animation<double> progressListenable;
  final bool reducedMotion;
  final NyroMetallicShaderCache cache;

  static const double _gapCenter = -math.pi * 0.24;
  static const double _halfGap = math.pi * 0.125;
  static const double _arcStart = _gapCenter + _halfGap;
  static const double _fullSweep = math.pi * 2 - _halfGap * 2;
  static const List<double> _barHeights = [0.15, 0.33, 0.50, 0.33, 0.15];
  static const List<double> _staggerStarts = [0.16, 0.11, 0.06, 0.11, 0.16];
  static const List<double> _staggerEnds = [0.84, 0.79, 0.74, 0.79, 0.84];

  static double _interval(double t, double start, double end) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return (t - start) / (end - start);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final progress = progressListenable.value;
    if (!reducedMotion && progress <= 0.0001) return;

    cache.ensureForSize(size);
    final side = cache.side;
    final center = cache.center;

    final introT = reducedMotion
        ? 1.0
        : NyroMotion.smoothOut.transform(_interval(progress, 0.0, 0.22));
    final masterScale = reducedMotion ? 1.0 : lerpDouble(0.94, 1.0, introT)!;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(masterScale);
    canvas.translate(-center.dx, -center.dy);

    final ringT = reducedMotion
        ? 1.0
        : NyroMotion.smoothInOut.transform(_interval(progress, 0.0, 0.84));
    final currentSweep = _fullSweep * ringT;
    final ringAlpha = reducedMotion
        ? 1.0
        : NyroMotion.smoothOut.transform(_interval(progress, 0.0, 0.14));

    if (currentSweep > 0.005) {
      cache.ringPaint.color = Colors.white.withValues(alpha: ringAlpha);
      canvas.drawArc(
        cache.ringRect,
        _arcStart,
        currentSweep,
        false,
        cache.ringPaint,
      );

      cache.bevelPaint.color = Colors.white.withValues(alpha: ringAlpha);
      canvas.drawArc(
        cache.ringRect,
        _arcStart,
        currentSweep,
        false,
        cache.bevelPaint,
      );
    }

    final dotAngle = _arcStart + currentSweep + _halfGap;
    final dotCenter = Offset(
      center.dx + cache.radius * math.cos(dotAngle),
      center.dy + cache.radius * math.sin(dotAngle),
    );
    final dotEnterT = reducedMotion
        ? 1.0
        : NyroMotion.smoothOut.transform(_interval(progress, 0.0, 0.18));
    final dotScale = lerpDouble(0.84, 1.0, dotEnterT)!;

    final settleGlintT = reducedMotion
        ? 0.25
        : math.sin(_interval(progress, 0.68, 1.0) * math.pi * 0.78);

    canvas.save();
    canvas.translate(dotCenter.dx, dotCenter.dy);

    if (settleGlintT > 0.01) {
      cache.glowPaint.color = Colors.white.withValues(alpha: settleGlintT);
      canvas.drawCircle(Offset.zero, cache.glowRadius, cache.glowPaint);
    }

    canvas.scale(dotScale);
    cache.dotFillPaint.color = Colors.white.withValues(alpha: dotEnterT);
    canvas.drawCircle(Offset.zero, cache.dotRadius, cache.dotFillPaint);

    cache.dotRimPaint.color = Colors.white.withValues(alpha: 0.26 * dotEnterT);
    canvas.drawCircle(Offset.zero, cache.dotRadius - 0.4, cache.dotRimPaint);
    canvas.restore();

    final barW = cache.barW;
    final barRadius = Radius.circular(barW / 2);

    for (var i = 0; i < _barHeights.length; i++) {
      final rawU = reducedMotion
          ? 1.0
          : _interval(progress, _staggerStarts[i], _staggerEnds[i]);
      if (rawU <= 0.0) continue;

      final u = reducedMotion ? 1.0 : NyroMotion.smoothOut.transform(rawU);
      final barAlpha = reducedMotion ? 1.0 : (rawU / 0.22).clamp(0.0, 1.0);

      final harmonicBreath = reducedMotion
          ? 0.0
          : math.sin(u * math.pi) * (1.0 - u) * 0.28;
      final heightScale = lerpDouble(0.14, 1.0, u)! + harmonicBreath;

      final barH = (side * _barHeights[i] * heightScale).clamp(barW, side);
      final x = cache.startX + i * cache.pitch - barW / 2;
      final y = center.dy - barH / 2;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barW, barH),
        barRadius,
      );

      cache.barFillPaint.color = Colors.white.withValues(alpha: barAlpha);
      canvas.drawRRect(rrect, cache.barFillPaint);

      cache.barEdgePaint.color = Colors.white.withValues(
        alpha: 0.22 * barAlpha,
      );
      canvas.drawRRect(rrect.deflate(0.35), cache.barEdgePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant NyroMetallicEmblemPainter oldDelegate) {
    return oldDelegate.reducedMotion != reducedMotion ||
        oldDelegate.progressListenable != progressListenable;
  }
}
