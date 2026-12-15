import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';

enum NyroTransportGlyph { play, pause, previous, next }

/// Crisp, slender, optically centered geometric transport glyph for NYRO.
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
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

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
        final path = _roundedTrianglePath(
          a: Offset(w * 0.22, h * 0.14),
          b: Offset(w * 0.86, h * 0.50),
          c: Offset(w * 0.22, h * 0.86),
          cornerRadius: w * 0.12,
        );
        canvas.drawPath(path, paint);

      case NyroTransportGlyph.next:
        final barW = w * 0.13;
        final barH = h * 0.68;
        final barTop = (h - barH) / 2;
        final barX = w * 0.76;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(barX, barTop, barW, barH),
            Radius.circular(barW / 2),
          ),
          paint,
        );
        final path = _roundedTrianglePath(
          a: Offset(w * 0.14, h * 0.18),
          b: Offset(w * 0.70, h * 0.50),
          c: Offset(w * 0.14, h * 0.82),
          cornerRadius: w * 0.10,
        );
        canvas.drawPath(path, paint);

      case NyroTransportGlyph.previous:
        final barW = w * 0.13;
        final barH = h * 0.68;
        final barTop = (h - barH) / 2;
        final barX = w * 0.11;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(barX, barTop, barW, barH),
            Radius.circular(barW / 2),
          ),
          paint,
        );
        final path = _roundedTrianglePath(
          a: Offset(w * 0.86, h * 0.18),
          b: Offset(w * 0.30, h * 0.50),
          c: Offset(w * 0.86, h * 0.82),
          cornerRadius: w * 0.10,
        );
        canvas.drawPath(path, paint);
    }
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

/// Tactile morphing Play/Pause control for NYRO's full player.
/// Morphs between crisp circular (playing) and sculpted squircle (paused).
class NyroPlayPauseButton extends StatefulWidget {
  const NyroPlayPauseButton({
    super.key,
    required this.isPlaying,
    required this.isBuffering,
    required this.onPressed,
  });

  final bool isPlaying;
  final bool isBuffering;
  final VoidCallback onPressed;

  @override
  State<NyroPlayPauseButton> createState() => _NyroPlayPauseButtonState();
}

class _NyroPlayPauseButtonState extends State<NyroPlayPauseButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final label = widget.isPlaying ? 'Pause' : 'Play';
    final borderRadius = BorderRadius.circular(widget.isPlaying ? 32 : 20);

    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: FocusableActionDetector(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => setState(() => _pressed = true),
            onTapCancel: () => setState(() => _pressed = false),
            onTapUp: (_) => setState(() => _pressed = false),
            onTap: widget.onPressed,
            child: AnimatedScale(
              scale: _pressed && !disableAnimations ? 0.92 : 1.0,
              duration: disableAnimations ? Duration.zero : NyroDurations.fast,
              curve: NyroMotion.snappy,
              child: AnimatedContainer(
                duration: disableAnimations
                    ? Duration.zero
                    : NyroDurations.normal,
                curve: NyroMotion.snappy,
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: tokens.inkPrimary,
                  borderRadius: borderRadius,
                  boxShadow: [
                    const BoxShadow(
                      color: Color(0x73000000),
                      blurRadius: 20,
                      offset: Offset(0, 10),
                    ),
                    BoxShadow(
                      color: tokens.accentStrong.withValues(
                        alpha: widget.isPlaying ? 0.20 : 0.08,
                      ),
                      blurRadius: widget.isPlaying ? 26 : 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Center(
                  child: widget.isBuffering
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: tokens.canvas,
                          ),
                        )
                      : AnimatedSwitcher(
                          duration: disableAnimations
                              ? Duration.zero
                              : NyroDurations.fast,
                          switchInCurve: NyroMotion.snappy,
                          switchOutCurve: NyroMotion.exit,
                          transitionBuilder: (child, anim) => ScaleTransition(
                            scale: Tween<double>(
                              begin: 0.82,
                              end: 1.0,
                            ).animate(anim),
                            child: FadeTransition(opacity: anim, child: child),
                          ),
                          child: NyroTransportIcon(
                            key: ValueKey(widget.isPlaying),
                            glyph: widget.isPlaying
                                ? NyroTransportGlyph.pause
                                : NyroTransportGlyph.play,
                            size: 21,
                            color: tokens.canvas,
                          ),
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

/// Sculpted obsidian Previous/Next control for NYRO's full player.
class NyroSkipButton extends StatefulWidget {
  const NyroSkipButton({
    super.key,
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
  });

  final NyroTransportGlyph glyph;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  State<NyroSkipButton> createState() => _NyroSkipButtonState();
}

class _NyroSkipButtonState extends State<NyroSkipButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onPressed != null;

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTap: widget.onPressed,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Center(
              child: AnimatedScale(
                scale: _pressed && !disableAnimations ? 0.90 : 1.0,
                duration: disableAnimations
                    ? Duration.zero
                    : NyroDurations.fast,
                curve: NyroMotion.snappy,
                child: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : NyroDurations.fast,
                  curve: NyroMotion.snappy,
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _pressed
                        ? tokens.deckPressed
                        : tokens.deckElevated.withValues(
                            alpha: enabled ? 0.92 : 0.42,
                          ),
                    border: Border.all(
                      color: enabled
                          ? tokens.hairlineStrong
                          : tokens.hairline.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Center(
                    child: NyroTransportIcon(
                      glyph: widget.glyph,
                      size: 17,
                      color: enabled
                          ? tokens.inkPrimary
                          : tokens.inkMuted.withValues(alpha: 0.55),
                    ),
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

/// Compact transport button used in NYRO's MiniPlayer.
/// Enforces a minimum 44x44dp touch target while keeping a sleek 36x36 visual cap.
class NyroMiniTransportButton extends StatefulWidget {
  const NyroMiniTransportButton({
    super.key,
    required this.glyph,
    required this.tooltip,
    required this.onPressed,
    this.filled = false,
    this.isBuffering = false,
  });

  final NyroTransportGlyph glyph;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool filled;
  final bool isBuffering;

  @override
  State<NyroMiniTransportButton> createState() =>
      _NyroMiniTransportButtonState();
}

class _NyroMiniTransportButtonState extends State<NyroMiniTransportButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onPressed != null;
    final fg = widget.filled
        ? tokens.canvas
        : (enabled
              ? tokens.inkPrimary
              : tokens.inkMuted.withValues(alpha: 0.55));

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTap: widget.onPressed,
          child: SizedBox(
            width: NyroLayout.compactTouchTarget,
            height: NyroLayout.compactTouchTarget,
            child: Center(
              child: AnimatedScale(
                scale: _pressed && !disableAnimations ? 0.90 : 1.0,
                duration: disableAnimations
                    ? Duration.zero
                    : NyroDurations.fast,
                curve: NyroMotion.snappy,
                child: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : NyroDurations.fast,
                  curve: NyroMotion.snappy,
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: widget.filled
                        ? tokens.inkPrimary
                        : (_pressed
                              ? tokens.deckPressed
                              : tokens.surfaceHighlight),
                    borderRadius: BorderRadius.circular(
                      widget.filled ? 12 : 11,
                    ),
                    border: widget.filled
                        ? null
                        : Border.all(color: tokens.hairline),
                  ),
                  child: Center(
                    child: widget.isBuffering
                        ? SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: fg,
                            ),
                          )
                        : NyroTransportIcon(
                            glyph: widget.glyph,
                            size: widget.filled ? 13 : 14,
                            color: fg,
                          ),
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
