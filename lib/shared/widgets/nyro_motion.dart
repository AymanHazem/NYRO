import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';

const String nyroActiveArtworkHeroTag = 'nyro_active_artwork_hero';

RectTween nyroArtworkHeroRectTween(Rect? begin, Rect? end) {
  return MaterialRectCenterArcTween(begin: begin, end: end);
}

class NyroPressScale extends StatefulWidget {
  const NyroPressScale({
    super.key,
    required this.child,
    this.pressedScale = 0.96,
    this.enabled = true,
  });

  final Widget child;
  final double pressedScale;
  final bool enabled;

  @override
  State<NyroPressScale> createState() => _NyroPressScaleState();
}

class _NyroPressScaleState extends State<NyroPressScale> {
  bool _pressed = false;

  @override
  void didUpdateWidget(covariant NyroPressScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _pressed) {
      _pressed = false;
    }
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: NyroDurations.fast,
        curve: NyroMotion.snappy,
        child: widget.child,
      ),
    );
  }
}

/// Smoothly expands and collapses conditional banners without snapping list
/// content below them.
class NyroCollapsibleBanner extends StatelessWidget {
  const NyroCollapsibleBanner({super.key, required this.child});

  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return ClipRect(
      child: AnimatedSize(
        alignment: Alignment.topCenter,
        duration: disableAnimations ? Duration.zero : NyroDurations.normal,
        reverseDuration: disableAnimations ? Duration.zero : NyroDurations.fast,
        curve: NyroMotion.smoothOut,
        child: AnimatedSwitcher(
          duration: disableAnimations
              ? NyroDurations.instant
              : NyroDurations.normal,
          reverseDuration: disableAnimations
              ? NyroDurations.instant
              : NyroDurations.fast,
          switchInCurve: NyroMotion.smoothOut,
          switchOutCurve: NyroMotion.exit,
          child: child ?? const SizedBox.shrink(key: ValueKey('banner_empty')),
        ),
      ),
    );
  }
}

Widget nyroReorderProxyDecorator(
  Widget child,
  int index,
  Animation<double> animation,
) {
  return AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final tokens = context.nyro;
      final disableAnimations = MediaQuery.disableAnimationsOf(context);
      final t = disableAnimations
          ? (animation.value > 0 ? 1.0 : 0.0)
          : NyroMotion.decelerate.transform(animation.value);
      final scale = disableAnimations ? 1.0 : 1.0 + 0.015 * t;
      return Transform.scale(
        scale: scale,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color.lerp(Colors.transparent, tokens.deckElevated, t),
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: Color.lerp(Colors.transparent, tokens.accentBorder, t)!,
            ),
            boxShadow: [
              BoxShadow(
                color: Color.fromRGBO(0, 0, 0, 0.45 * t),
                blurRadius: 20 * t,
                offset: Offset(0, 8 * t),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
        ),
      );
    },
    child: child,
  );
}
