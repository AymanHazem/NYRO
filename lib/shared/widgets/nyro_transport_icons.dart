import 'package:material_ui/material_ui.dart';

enum NyroTransportGlyph { play, pause, previous, next }

class NyroTransportIcon extends StatelessWidget {
  const NyroTransportIcon({
    super.key,
    required this.glyph,
    required this.size,
    required this.color,
  });

  final NyroTransportGlyph glyph;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _NyroTransportIconPainter(glyph: glyph, color: color),
      ),
    );
  }
}

class _NyroTransportIconPainter extends CustomPainter {
  const _NyroTransportIconPainter({required this.glyph, required this.color});

  final NyroTransportGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final w = size.width;
    final h = size.height;

    switch (glyph) {
      case NyroTransportGlyph.pause:
        final barW = w * 0.24;
        final barH = h * 0.78;
        final gap = w * 0.20;
        final top = (h - barH) / 2;
        final leftX = (w - (barW * 2 + gap)) / 2;
        final rightX = leftX + barW + gap;
        final radius = Radius.circular(barW / 2);

        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(leftX, top, barW, barH),
            radius,
          ),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(rightX, top, barW, barH),
            radius,
          ),
          paint,
        );

      case NyroTransportGlyph.play:
        // Optically nudge right so triangle weight centers visually.
        canvas.drawPath(
          _roundedTrianglePath(
            a: Offset(w * 0.22, h * 0.14),
            b: Offset(w * 0.86, h * 0.50),
            c: Offset(w * 0.22, h * 0.86),
            cornerRadius: w * 0.12,
          ),
          paint,
        );

      case NyroTransportGlyph.next:
        _drawSkipForward(canvas, w, h, paint);

      case NyroTransportGlyph.previous:
        canvas.save();
        canvas.translate(w, 0);
        canvas.scale(-1, 1);
        _drawSkipForward(canvas, w, h, paint);
        canvas.restore();
    }
  }

  void _drawSkipForward(Canvas canvas, double w, double h, Paint paint) {
    final barW = w * 0.13;
    final barH = h * 0.68;
    final barTop = (h - barH) / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.76, barTop, barW, barH),
        Radius.circular(barW / 2),
      ),
      paint,
    );
    canvas.drawPath(
      _roundedTrianglePath(
        a: Offset(w * 0.14, h * 0.18),
        b: Offset(w * 0.70, h * 0.50),
        c: Offset(w * 0.14, h * 0.82),
        cornerRadius: w * 0.10,
      ),
      paint,
    );
  }

  Path _roundedTrianglePath({
    required Offset a,
    required Offset b,
    required Offset c,
    required double cornerRadius,
  }) {
    final pts = [a, b, c];
    final path = Path();
    for (var i = 0; i < 3; i++) {
      final prev = pts[(i + 2) % 3];
      final curr = pts[i];
      final next = pts[(i + 1) % 3];

      final v1 = prev - curr;
      final v2 = next - curr;
      final d1 = v1.distance;
      final d2 = v2.distance;
      final r = cornerRadius.clamp(0.0, (d1 < d2 ? d1 : d2) * 0.4);

      final start = curr + v1 / d1 * r;
      final end = curr + v2 / d2 * r;
      if (i == 0) {
        path.moveTo(start.dx, start.dy);
      } else {
        path.lineTo(start.dx, start.dy);
      }
      path.quadraticBezierTo(curr.dx, curr.dy, end.dx, end.dy);
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant _NyroTransportIconPainter oldDelegate) {
    return oldDelegate.glyph != glyph || oldDelegate.color != color;
  }
}
