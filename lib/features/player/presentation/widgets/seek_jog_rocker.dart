import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';

/// Recessed obsidian split jog rocker (`« 10 | 10 »`) nested in the seek bar's
/// timestamp row so ±10s stepping adds zero vertical clutter.
class SeekJogRocker extends StatelessWidget {
  const SeekJogRocker({
    super.key,
    required this.enabled,
    required this.stepSeconds,
    required this.disableAnimations,
    required this.onBackward,
    required this.onForward,
  });

  final bool enabled;
  final int stepSeconds;
  final bool disableAnimations;
  final VoidCallback onBackward;
  final VoidCallback onForward;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.42,
        child: SizedBox(
          height: NyroLayout.compactTouchTarget,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                top: 7,
                bottom: 7,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: const ValueKey('seek_jog_rocker'),
                    decoration: BoxDecoration(
                      color: tokens.deck,
                      borderRadius: BorderRadius.circular(NyroRadius.pill),
                      border: Border.all(color: tokens.hairline),
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _SeekJogHalf(
                    isForward: false,
                    stepSeconds: stepSeconds,
                    enabled: enabled,
                    disableAnimations: disableAnimations,
                    onTap: onBackward,
                  ),
                  SizedBox(
                    width: 1,
                    height: 14,
                    child: ColoredBox(color: tokens.hairline),
                  ),
                  _SeekJogHalf(
                    isForward: true,
                    stepSeconds: stepSeconds,
                    enabled: enabled,
                    disableAnimations: disableAnimations,
                    onTap: onForward,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SeekJogHalf extends StatefulWidget {
  const _SeekJogHalf({
    required this.isForward,
    required this.stepSeconds,
    required this.enabled,
    required this.disableAnimations,
    required this.onTap,
  });

  final bool isForward;
  final int stepSeconds;
  final bool enabled;
  final bool disableAnimations;
  final VoidCallback onTap;

  @override
  State<_SeekJogHalf> createState() => _SeekJogHalfState();
}

class _SeekJogHalfState extends State<_SeekJogHalf>
    with SingleTickerProviderStateMixin {
  late final AnimationController _kickController;
  bool _pressed = false;
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _kickController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
  }

  @override
  void didUpdateWidget(covariant _SeekJogHalf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) {
      _pressed = false;
      _focused = false;
    }
  }

  @override
  void dispose() {
    _kickController.dispose();
    super.dispose();
  }

  double _impulseValue(double t) {
    if (t <= 0.0 || t >= 1.0) return 0.0;
    if (t < 0.30) {
      return NyroMotion.snappy.transform(t / 0.30);
    }
    return 1.0 - NyroMotion.smoothOut.transform((t - 0.30) / 0.70);
  }

  void _handleTap() {
    if (!widget.enabled) return;
    HapticFeedback.selectionClick();
    if (!widget.disableAnimations) {
      _kickController.forward(from: 0.0);
    }
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final tooltip = widget.isForward
        ? 'Forward ${widget.stepSeconds} seconds'
        : 'Back ${widget.stepSeconds} seconds';
    final borderRadius = widget.isForward
        ? const BorderRadius.horizontal(right: Radius.circular(NyroRadius.pill))
        : const BorderRadius.horizontal(left: Radius.circular(NyroRadius.pill));
    final labelStyle = Theme.of(context).textTheme.labelMedium
        ?.merge(NyroTheme.tabularStyle)
        .copyWith(fontSize: 12, fontWeight: FontWeight.w600, height: 1.0);

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            canRequestFocus: widget.enabled,
            borderRadius: borderRadius,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            focusColor: Colors.transparent,
            onFocusChange: (focused) {
              if (_focused != focused) setState(() => _focused = focused);
            },
            onTapDown: widget.enabled
                ? (_) => setState(() => _pressed = true)
                : null,
            onTapCancel: widget.enabled
                ? () => setState(() => _pressed = false)
                : null,
            onTapUp: widget.enabled
                ? (_) => setState(() => _pressed = false)
                : null,
            onTap: widget.enabled ? _handleTap : null,
            child: AnimatedBuilder(
              animation: _kickController,
              builder: (context, _) {
                final kick = widget.disableAnimations
                    ? 0.0
                    : _impulseValue(_kickController.value);
                final dir = widget.isForward ? 1.0 : -1.0;
                final chevronColor = Color.lerp(
                  tokens.inkMuted,
                  tokens.accentSoft,
                  kick,
                )!;
                final numeralColor = Color.lerp(
                  tokens.inkSecondary,
                  tokens.accentSoft,
                  kick,
                )!;
                final bgColor = _pressed
                    ? tokens.deckPressed
                    : tokens.accentTint.withValues(
                        alpha: tokens.accentTint.a * kick * 0.8,
                      );

                final chevrons = SizedBox(
                  width: 12,
                  height: 10,
                  child: CustomPaint(
                    painter: _SeekStepChevronsPainter(
                      isForward: widget.isForward,
                      kick: kick,
                      color: chevronColor,
                    ),
                  ),
                );
                final numeral = Text(
                  '${widget.stepSeconds}',
                  style: labelStyle?.copyWith(color: numeralColor),
                );

                return SizedBox(
                  width: NyroLayout.minTouchTarget,
                  height: NyroLayout.compactTouchTarget,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      widget.isForward ? 0 : 1,
                      8,
                      widget.isForward ? 1 : 0,
                      8,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: borderRadius,
                        border: _focused
                            ? Border.all(color: tokens.accentSoft, width: 1.5)
                            : null,
                      ),
                      child: Transform.translate(
                        offset: Offset(dir * 2.5 * kick, 0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: widget.isForward
                              ? [numeral, const SizedBox(width: 3), chevrons]
                              : [chevrons, const SizedBox(width: 3), numeral],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SeekStepChevronsPainter extends CustomPainter {
  const _SeekStepChevronsPainter({
    required this.isForward,
    required this.kick,
    required this.color,
  });

  final bool isForward;
  final double kick;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final dir = isForward ? 1.0 : -1.0;
    const armY = 3.2;
    const armX = 3.2;
    const spacing = 4.2;

    void drawChevron(double tipX, double alpha) {
      final paint = Paint()
        ..color = color.withValues(alpha: color.a * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.55
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final backX = tipX - dir * armX;
      final path = Path()
        ..moveTo(backX, cy - armY)
        ..lineTo(tipX, cy)
        ..lineTo(backX, cy + armY);
      canvas.drawPath(path, paint);
    }

    final baseLead = isForward ? size.width - 1.5 : 1.5;
    final leadTip = baseLead + dir * 1.2 * kick;
    final trailTip = leadTip - dir * (spacing + 0.6 * kick);
    drawChevron(trailTip, 0.58 + 0.42 * kick);
    drawChevron(leadTip, 1.0);
  }

  @override
  bool shouldRepaint(covariant _SeekStepChevronsPainter oldDelegate) {
    return oldDelegate.isForward != isForward ||
        oldDelegate.kick != kick ||
        oldDelegate.color != color;
  }
}
