import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';

/// Shared Hero tag for seamless artwork flight between MiniPlayer and FullPlayer.
const String nyroActiveArtworkHeroTag = 'nyro_active_artwork_hero';

/// Custom curved arc tween for album artwork shared-element transitions.
RectTween nyroArtworkHeroRectTween(Rect? begin, Rect? end) {
  return MaterialRectCenterArcTween(begin: begin, end: end);
}

/// Tactile press-scale micro-interaction with zero layout shift.
class NyroPressScale extends StatefulWidget {
  const NyroPressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.pressedScale = 0.97,
  });

  final Widget child;
  final bool enabled;
  final double pressedScale;

  @override
  State<NyroPressScale> createState() => _NyroPressScaleState();
}

class _NyroPressScaleState extends State<NyroPressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (!widget.enabled || disableAnimations) {
      return widget.child;
    }

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: NyroDurations.instant,
        curve: NyroMotion.snappy,
        child: widget.child,
      ),
    );
  }
}

/// Elevated dark-obsidian proxy decorator for smooth, legible drag-to-reorder.
Widget nyroReorderProxyDecorator(
  Widget child,
  int index,
  Animation<double> animation,
) {
  return AnimatedBuilder(
    animation: animation,
    builder: (context, child) {
      final tokens = context.nyro;
      final t = NyroMotion.decelerate.transform(animation.value);
      return Transform.scale(
        scale: 1.0 + 0.015 * t,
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
