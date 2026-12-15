import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';
import 'nyro_emblem.dart';

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.primaryActionLabel,
    this.onPrimaryAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.isError = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? primaryActionLabel;
  final VoidCallback? onPrimaryAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    final accentColor = isError ? tokens.error : tokens.accentSoft;
    final ringTone = isError
        ? tokens.error.withValues(alpha: 0.48)
        : tokens.accent.withValues(alpha: 0.42);
    final auraTone = isError
        ? tokens.error.withValues(alpha: 0.14)
        : tokens.accentStrong.withValues(alpha: 0.14);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: NyroSpacing.xl,
          vertical: NyroSpacing.xl,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 84,
                height: 84,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [auraTone, Colors.transparent],
                        ),
                      ),
                      child: const SizedBox.expand(),
                    ),
                    CustomPaint(
                      size: const Size.square(76),
                      painter: _OpenRingMarkPainter(
                        ringColor: ringTone,
                        nodeColor: accentColor,
                      ),
                    ),
                    Icon(icon, size: 28, color: accentColor),
                  ],
                ),
              ),
              const SizedBox(height: NyroSpacing.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge,
              ),
              const SizedBox(height: NyroSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: tokens.inkSecondary,
                  height: 1.48,
                ),
              ),
              if (primaryActionLabel != null && onPrimaryAction != null) ...[
                const SizedBox(height: NyroSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onPrimaryAction,
                    child: Text(primaryActionLabel!),
                  ),
                ),
              ],
              if (secondaryActionLabel != null &&
                  onSecondaryAction != null) ...[
                const SizedBox(height: NyroSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: onSecondaryAction,
                    child: Text(secondaryActionLabel!),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OpenRingMarkPainter extends CustomPainter {
  const _OpenRingMarkPainter({
    required this.ringColor,
    required this.nodeColor,
  });

  final Color ringColor;
  final Color nodeColor;

  @override
  void paint(Canvas canvas, Size size) {
    paintNyroOpenRing(
      canvas: canvas,
      center: Offset(size.width / 2, size.height / 2),
      radius: (size.shortestSide - 2) / 2,
      strokeWidth: 1.4,
      gapSweep: math.pi * 0.28,
      nodeRadius: 3.0,
      ringColor: ringColor,
      nodeColor: nodeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _OpenRingMarkPainter oldDelegate) {
    return oldDelegate.ringColor != ringColor ||
        oldDelegate.nodeColor != nodeColor;
  }
}
