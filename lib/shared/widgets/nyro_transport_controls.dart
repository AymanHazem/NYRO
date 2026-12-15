import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';
import 'nyro_transport_icons.dart';

export 'nyro_transport_icons.dart' show NyroTransportGlyph;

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
      _pressed = false;
      _focused = false;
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

class _TransportGlyphContent extends StatelessWidget {
  const _TransportGlyphContent({
    required this.glyph,
    required this.isBuffering,
    required this.disableAnimations,
    required this.iconSize,
    required this.spinnerSize,
    required this.spinnerStrokeWidth,
    required this.color,
  });

  final NyroTransportGlyph glyph;
  final bool isBuffering;
  final bool disableAnimations;
  final double iconSize;
  final double spinnerSize;
  final double spinnerStrokeWidth;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (isBuffering) {
      return SizedBox(
        width: spinnerSize,
        height: spinnerSize,
        child: CircularProgressIndicator(
          strokeWidth: spinnerStrokeWidth,
          color: color,
        ),
      );
    }

    return AnimatedSwitcher(
      duration: disableAnimations ? Duration.zero : NyroDurations.fast,
      switchInCurve: NyroMotion.snappy,
      switchOutCurve: NyroMotion.exit,
      transitionBuilder: (child, anim) {
        final faded = FadeTransition(opacity: anim, child: child);
        if (disableAnimations) return faded;
        return ScaleTransition(
          scale: Tween<double>(begin: 0.84, end: 1.0).animate(anim),
          child: faded,
        );
      },
      child: NyroTransportIcon(
        key: ValueKey(glyph),
        glyph: glyph,
        size: iconSize,
        color: color,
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
            child: _TransportGlyphContent(
              glyph: isPlaying
                  ? NyroTransportGlyph.pause
                  : NyroTransportGlyph.play,
              isBuffering: isBuffering,
              disableAnimations: disableAnimations,
              iconSize: 21,
              spinnerSize: 20,
              spinnerStrokeWidth: 2.2,
              color: tokens.canvas,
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
            child: NyroTransportIcon(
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
            child: _TransportGlyphContent(
              glyph: glyph,
              isBuffering: isBuffering,
              disableAnimations: disableAnimations,
              iconSize: filled ? 13 : 14,
              spinnerSize: 14,
              spinnerStrokeWidth: 2.0,
              color: fg,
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
