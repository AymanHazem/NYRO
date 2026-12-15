import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';

/// Consistently dismisses any active snackbar before displaying [message].
void showNyroSnackBar(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Standard icon + label row for [PopupMenuItem] entries across NYRO.
class NyroMenuRow extends StatelessWidget {
  const NyroMenuRow({
    super.key,
    required this.icon,
    required this.label,
    this.iconColor,
    this.textColor,
  });

  final IconData icon;
  final String label;
  final Color? iconColor;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 10),
        Text(
          label,
          style: textColor == null ? null : TextStyle(color: textColor),
        ),
      ],
    );
  }
}

/// Shared dark error banner used by Library scan errors and FullPlayer errors.
class NyroErrorBanner extends StatelessWidget {
  const NyroErrorBanner({
    super.key,
    required this.message,
    this.actions = const [],
    this.inlineAction,
    this.onDismiss,
    this.margin,
  });

  final String message;
  final List<Widget> actions;
  final Widget? inlineAction;
  final VoidCallback? onDismiss;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Container(
      width: double.infinity,
      margin: margin,
      padding: EdgeInsetsDirectional.fromSTEB(
        NyroSpacing.sm,
        actions.isEmpty ? NyroSpacing.xxs : NyroSpacing.xs,
        NyroSpacing.xxs,
        actions.isEmpty ? NyroSpacing.xxs : NyroSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: tokens.errorTint,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: tokens.error.withValues(alpha: 0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 18, color: tokens.error),
              const SizedBox(width: NyroSpacing.xs),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: tokens.inkPrimary),
                ),
              ),
              ?inlineAction,
              if (onDismiss != null)
                IconButton(
                  tooltip: 'Dismiss error',
                  constraints: const BoxConstraints(
                    minWidth: NyroLayout.compactTouchTarget,
                    minHeight: NyroLayout.compactTouchTarget,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onDismiss,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: tokens.inkSecondary,
                  ),
                ),
            ],
          ),
          if (actions.isNotEmpty) Row(children: actions),
        ],
      ),
    );
  }
}

/// Shared accent banner shown while reordering Library or a playlist.
class NyroReorderBanner extends StatelessWidget {
  const NyroReorderBanner({
    super.key,
    required this.icon,
    required this.message,
    required this.onDone,
  });

  final IconData icon;
  final String message;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.accentTint,
        border: Border(bottom: BorderSide(color: tokens.accentBorder)),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(
        NyroSpacing.md,
        NyroSpacing.xxs,
        NyroSpacing.xs,
        NyroSpacing.xxs,
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: tokens.accentSoft),
          const SizedBox(width: NyroSpacing.xs),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.inkPrimary),
            ),
          ),
          TextButton(onPressed: onDone, child: const Text('Done')),
        ],
      ),
    );
  }
}
