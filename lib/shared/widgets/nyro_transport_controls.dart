import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';

enum NyroTransportGlyph { play, pause, previous, next }

class _NyroTransportIcon extends StatelessWidget {
  const _NyroTransportIcon({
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

/// Shared tactile press & keyboard-focus shell for transport buttons
/// (Play/Pause, Skip, Mini).
class _NyroTransportButtonShell extends StatefulWidget {
  const _NyroTransportButtonShell({
    required this.tooltip,
    required this.onPressed,
    required this.pressedScale,
    required this.builder,
    this.touchSize,
    this.focusBorderRadius,
    this.isCircle = false,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final double pressedScale;
  final double? touchSize;
  final BorderRadius? focusBorderRadius;
  final bool isCircle;
  final Widget Function(
    BuildContext context,
    bool pressed,
    bool focused,
    bool disableAnimations,
  )
  builder;

  @override
  State<_NyroTransportButtonShell> createState() =>
      _NyroTransportButtonShellState();
}

class _NyroTransportButtonShellState extends State<_NyroTransportButtonShell> {
  bool _pressed = false;
  bool _focused = false;

  @override
  void didUpdateWidget(covariant _NyroTransportButtonShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onPressed == null) {
      if (_pressed) _pressed = false;
      if (_focused) _focused = false;
    }
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _setFocused(bool value) {
    if (_focused == value) return;
    setState(() => _focused = value);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.onPressed != null;

    Widget content = AnimatedScale(
      scale: _pressed && !disableAnimations ? widget.pressedScale : 1.0,
      duration: disableAnimations ? Duration.zero : NyroDurations.fast,
      curve: NyroMotion.snappy,
      child: widget.builder(context, _pressed, _focused, disableAnimations),
    );

    if (widget.touchSize != null) {
      content = SizedBox(
        width: widget.touchSize,
        height: widget.touchSize,
        child: Center(child: content),
      );
    }

    final shapeBorder = widget.isCircle
        ? const CircleBorder()
        : RoundedRectangleBorder(
            borderRadius:
                widget.focusBorderRadius ??
                BorderRadius.circular(tokens.radiusMd),
          );

    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.tooltip,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            canRequestFocus: enabled,
            customBorder: shapeBorder,
            splashColor: tokens.accentTint,
            highlightColor: tokens.surfaceHighlight,
            focusColor: Colors.transparent,
            onFocusChange: _setFocused,
            onTapDown: enabled ? (_) => _setPressed(true) : null,
            onTapCancel: enabled ? () => _setPressed(false) : null,
            onTapUp: enabled ? (_) => _setPressed(false) : null,
            onTap: widget.onPressed,
            child: content,
          ),
        ),
      ),
    );
  }
}

class NyroPlayPauseButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final label = isPlaying ? 'Pause' : 'Play';
    final borderRadius = BorderRadius.circular(isPlaying ? 32 : 20);

    return _NyroTransportButtonShell(
      tooltip: label,
      onPressed: onPressed,
      pressedScale: 0.96,
      focusBorderRadius: borderRadius,
      builder: (context, pressed, focused, disableAnimations) {
        return AnimatedContainer(
          duration: disableAnimations ? Duration.zero : NyroDurations.normal,
          curve: NyroMotion.snappy,
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: tokens.inkPrimary,
            borderRadius: borderRadius,
            border: focused
                ? Border.all(
                    color: tokens.accentSoft,
                    width: 2.5,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  )
                : null,
            boxShadow: [
              const BoxShadow(
                color: Color(0x73000000),
                blurRadius: 20,
                offset: Offset(0, 10),
              ),
              BoxShadow(
                color: tokens.accentStrong.withValues(
                  alpha: isPlaying ? 0.20 : 0.08,
                ),
                blurRadius: isPlaying ? 26 : 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Center(
            child: isBuffering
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
                      scale: Tween<double>(begin: 0.82, end: 1.0).animate(anim),
                      child: FadeTransition(opacity: anim, child: child),
                    ),
                    child: _NyroTransportIcon(
                      key: ValueKey(isPlaying),
                      glyph: isPlaying
                          ? NyroTransportGlyph.pause
                          : NyroTransportGlyph.play,
                      size: 21,
                      color: tokens.canvas,
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class NyroSkipButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final enabled = onPressed != null;

    return _NyroTransportButtonShell(
      tooltip: tooltip,
      onPressed: onPressed,
      pressedScale: 0.96,
      touchSize: 52,
      isCircle: true,
      builder: (context, pressed, focused, disableAnimations) {
        return AnimatedContainer(
          duration: disableAnimations ? Duration.zero : NyroDurations.fast,
          curve: NyroMotion.snappy,
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: pressed
                ? tokens.deckPressed
                : tokens.deckElevated.withValues(alpha: enabled ? 0.92 : 0.42),
            border: Border.all(
              color: focused
                  ? tokens.accentSoft
                  : enabled
                  ? tokens.controlBorder
                  : tokens.hairline.withValues(alpha: 0.45),
              width: focused ? 2.0 : 1.0,
            ),
          ),
          child: Center(
            child: _NyroTransportIcon(
              glyph: glyph,
              size: 17,
              color: enabled
                  ? tokens.inkPrimary
                  : tokens.inkMuted.withValues(alpha: 0.55),
            ),
          ),
        );
      },
    );
  }
}

/// Compact transport button for MiniPlayer (44x44dp touch target, 36x36 visual).
class NyroMiniTransportButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final enabled = onPressed != null;
    final fg = filled
        ? tokens.canvas
        : (enabled
              ? tokens.inkPrimary
              : tokens.inkMuted.withValues(alpha: 0.55));
    final radius = BorderRadius.circular(tokens.radiusSm);

    return _NyroTransportButtonShell(
      tooltip: tooltip,
      onPressed: onPressed,
      pressedScale: 0.96,
      touchSize: NyroLayout.compactTouchTarget,
      focusBorderRadius: radius,
      builder: (context, pressed, focused, disableAnimations) {
        return AnimatedContainer(
          duration: disableAnimations ? Duration.zero : NyroDurations.fast,
          curve: NyroMotion.snappy,
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: filled
                ? tokens.inkPrimary
                : (pressed ? tokens.deckPressed : tokens.surfaceHighlight),
            borderRadius: radius,
            border: focused
                ? Border.all(
                    color: tokens.accentSoft,
                    width: 2.0,
                    strokeAlign: filled
                        ? BorderSide.strokeAlignOutside
                        : BorderSide.strokeAlignInside,
                  )
                : (filled ? null : Border.all(color: tokens.controlBorder)),
          ),
          child: Center(
            child: isBuffering
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: fg),
                  )
                : AnimatedSwitcher(
                    duration: disableAnimations
                        ? NyroDurations.instant
                        : NyroDurations.fast,
                    switchInCurve: NyroMotion.smoothOut,
                    switchOutCurve: NyroMotion.exit,
                    transitionBuilder: (child, anim) {
                      final faded = FadeTransition(opacity: anim, child: child);
                      if (disableAnimations) return faded;
                      return ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.85,
                          end: 1.0,
                        ).animate(anim),
                        child: faded,
                      );
                    },
                    child: _NyroTransportIcon(
                      key: ValueKey(glyph),
                      glyph: glyph,
                      size: filled ? 13 : 14,
                      color: fg,
                    ),
                  ),
          ),
        );
      },
    );
  }
}

/// Shared toggle icon button pairing accent color with a shape indicator bar
/// and toggled semantics so active state never relies on color alone.
class NyroModeToggleButton extends StatelessWidget {
  const NyroModeToggleButton({
    super.key,
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      toggled: active,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 21,
              color: active ? tokens.accentSoft : tokens.inkSecondary,
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: disableAnimations ? Duration.zero : NyroDurations.fast,
              curve: NyroMotion.snappy,
              width: active ? 14 : 0,
              height: 2.5,
              decoration: BoxDecoration(
                color: tokens.accent,
                borderRadius: BorderRadius.circular(NyroRadius.pill),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
