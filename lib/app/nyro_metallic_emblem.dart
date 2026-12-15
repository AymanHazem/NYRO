import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/theme/nyro_tokens.dart';

class _EmblemGeometry {
  _EmblemGeometry(this.size) {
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
      ..strokeCap = StrokeCap.round;

    bevelPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.9, -0.9),
        end: Alignment(0.7, 0.7),
        colors: [Color(0x52FFFFFF), Color(0x00FFFFFF), Color(0x22C4B5FD)],
        stops: [0.0, 0.55, 1.0],
      ).createShader(ringRect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW * 0.34
      ..strokeCap = StrokeCap.round;

    glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          NyroColors.accentSoft.withValues(alpha: 0.26),
          NyroColors.accent.withValues(alpha: 0.09),
          const Color(0x00A78BFA),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: glowRadius));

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
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: dotRadius));

    dotRimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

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
      ).createShader(barsBounds);

    barEdgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7;
  }

  final Size size;
  late final double side;
  late final Offset center;
  late final double strokeW;
  late final double dotRadius;
  late final double radius;
  late final Rect ringRect;
  late final double barW;
  late final double pitch;
  late final double startX;
  late final double glowRadius;
  late final Paint ringPaint;
  late final Paint bevelPaint;
  late final Paint glowPaint;
  late final Paint dotFillPaint;
  late final Paint dotRimPaint;
  late final Paint barFillPaint;
  late final Paint barEdgePaint;
}

/// Pre-allocates metallic shaders and Paint instances once per emblem size so
/// every 60/120Hz frame performs zero shader creation.
class NyroMetallicShaderCache {
  _EmblemGeometry? _cached;

  _EmblemGeometry _forSize(Size size) {
    final existing = _cached;
    if (existing != null && existing.size == size) return existing;
    return _cached = _EmblemGeometry(size);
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
    final rawProgress = progressListenable.value;
    if (!reducedMotion && rawProgress <= 0.0001) return;

    final progress = reducedMotion ? 1.0 : rawProgress;
    final g = cache._forSize(size);
    final side = g.side;
    final center = g.center;

    final introT = NyroMotion.smoothOut.transform(
      _interval(progress, 0.0, 0.22),
    );
    final masterScale = 0.94 + 0.06 * introT;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(masterScale);
    canvas.translate(-center.dx, -center.dy);

    final ringT = NyroMotion.smoothInOut.transform(
      _interval(progress, 0.0, 0.84),
    );
    final currentSweep = _fullSweep * ringT;
    final ringAlpha = NyroMotion.smoothOut.transform(
      _interval(progress, 0.0, 0.14),
    );

    if (currentSweep > 0.005) {
      g.ringPaint.color = Colors.white.withValues(alpha: ringAlpha);
      canvas.drawArc(g.ringRect, _arcStart, currentSweep, false, g.ringPaint);

      g.bevelPaint.color = Colors.white.withValues(alpha: ringAlpha);
      canvas.drawArc(g.ringRect, _arcStart, currentSweep, false, g.bevelPaint);
    }

    final dotAngle = _arcStart + currentSweep + _halfGap;
    final dotCenter = Offset(
      center.dx + g.radius * math.cos(dotAngle),
      center.dy + g.radius * math.sin(dotAngle),
    );
    final dotEnterT = NyroMotion.smoothOut.transform(
      _interval(progress, 0.0, 0.18),
    );
    final dotScale = 0.84 + 0.16 * dotEnterT;
    final settleGlintT = reducedMotion
        ? 0.25
        : math.sin(_interval(progress, 0.68, 1.0) * math.pi * 0.78);

    canvas.save();
    canvas.translate(dotCenter.dx, dotCenter.dy);

    if (settleGlintT > 0.01) {
      g.glowPaint.color = Colors.white.withValues(alpha: settleGlintT);
      canvas.drawCircle(Offset.zero, g.glowRadius, g.glowPaint);
    }

    canvas.scale(dotScale);
    g.dotFillPaint.color = Colors.white.withValues(alpha: dotEnterT);
    canvas.drawCircle(Offset.zero, g.dotRadius, g.dotFillPaint);

    g.dotRimPaint.color = Colors.white.withValues(alpha: 0.26 * dotEnterT);
    canvas.drawCircle(Offset.zero, g.dotRadius - 0.4, g.dotRimPaint);
    canvas.restore();

    final barW = g.barW;
    final barRadius = Radius.circular(barW / 2);

    for (var i = 0; i < _barHeights.length; i++) {
      final rawU = _interval(progress, _staggerStarts[i], _staggerEnds[i]);
      if (rawU <= 0.0) continue;

      final u = NyroMotion.smoothOut.transform(rawU);
      final barAlpha = (rawU / 0.22).clamp(0.0, 1.0);
      final harmonicBreath = math.sin(u * math.pi) * (1.0 - u) * 0.28;
      final heightScale = 0.14 + 0.86 * u + harmonicBreath;

      final barH = (side * _barHeights[i] * heightScale).clamp(barW, side);
      final x = g.startX + i * g.pitch - barW / 2;
      final y = center.dy - barH / 2;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barW, barH),
        barRadius,
      );

      g.barFillPaint.color = Colors.white.withValues(alpha: barAlpha);
      canvas.drawRRect(rrect, g.barFillPaint);

      g.barEdgePaint.color = Colors.white.withValues(alpha: 0.22 * barAlpha);
      canvas.drawRRect(rrect.deflate(0.35), g.barEdgePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant NyroMetallicEmblemPainter oldDelegate) {
    return oldDelegate.reducedMotion != reducedMotion ||
        oldDelegate.progressListenable != progressListenable;
  }
}
