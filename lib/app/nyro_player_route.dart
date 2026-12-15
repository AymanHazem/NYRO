import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/nyro_tokens.dart';

final CurveTween nyroFadeCurveTween = CurveTween(curve: NyroMotion.decelerate);

/// Opaque when settled (avoiding background overdraw and duplicate semantics),
/// while supporting live 1:1 vertical drag-to-dismiss that reveals the route
/// underneath as soon as the gesture starts.
class NyroPlayerPage extends Page<void> {
  const NyroPlayerPage({super.key, required this.child});

  final Widget child;

  @override
  Route<void> createRoute(BuildContext context) {
    return NyroPlayerRoute(page: this);
  }
}

class NyroPlayerRoute extends PageRoute<void> {
  NyroPlayerRoute({required NyroPlayerPage page}) : super(settings: page);

  static const SpringDescription _snapSpring = SpringDescription(
    mass: 1.0,
    stiffness: 320.0,
    damping: 28.0,
  );

  static final Animatable<Offset> _entrySlideTween = Tween<Offset>(
    begin: const Offset(0, 0.14),
    end: Offset.zero,
  ).chain(nyroFadeCurveTween);

  bool _interactiveDismiss = false;
  bool _gestureActive = false;

  NyroPlayerPage get _page => settings as NyroPlayerPage;

  @override
  bool get opaque => true;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => NyroDurations.emphasis;

  @override
  Duration get reverseTransitionDuration => NyroDurations.normal;

  @override
  AnimationController createAnimationController() {
    final ctrl = super.createAnimationController();
    ctrl.addStatusListener(_handleControllerStatus);
    return ctrl;
  }

  void _handleControllerStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _resetInteractiveDismiss();
    } else if (status == AnimationStatus.dismissed) {
      _endUserGestureIfNeeded();
    }
  }

  void _resetInteractiveDismiss() {
    if (_interactiveDismiss) {
      _interactiveDismiss = false;
      changedInternalState();
    }
    _endUserGestureIfNeeded();
  }

  void _endUserGestureIfNeeded() {
    if (_gestureActive) {
      _gestureActive = false;
      navigator?.didStopUserGesture();
    }
  }

  @override
  void dispose() {
    _endUserGestureIfNeeded();
    super.dispose();
  }

  void startInteractiveDismiss() {
    final ctrl = controller;
    if (ctrl == null) return;
    if (!_gestureActive) {
      _gestureActive = true;
      navigator?.didStartUserGesture();
    }
    if (!_interactiveDismiss) {
      _interactiveDismiss = true;
      changedInternalState();
    }
    ctrl.stop();
  }

  void updateInteractiveDismiss(double deltaDy, double screenHeight) {
    final ctrl = controller;
    if (ctrl == null || screenHeight <= 0) return;
    ctrl.value = (ctrl.value - deltaDy / screenHeight).clamp(0.0, 1.0);
  }

  void endInteractiveDismiss({
    required double velocityPxPerSec,
    required double screenHeight,
    required bool disableAnimations,
    required VoidCallback onDismiss,
  }) {
    final ctrl = controller;
    if (ctrl == null) {
      _resetInteractiveDismiss();
      return;
    }

    final draggedFraction = 1.0 - ctrl.value;
    final shouldDismiss = velocityPxPerSec > 450.0 || draggedFraction > 0.22;

    if (shouldDismiss) {
      HapticFeedback.selectionClick();
      _endUserGestureIfNeeded();
      onDismiss();
      return;
    }

    if (ctrl.value >= 1.0) {
      _resetInteractiveDismiss();
      return;
    }

    if (disableAnimations) {
      ctrl.value = 1.0;
      _resetInteractiveDismiss();
      return;
    }

    final normalizedVelocity = screenHeight > 0
        ? -velocityPxPerSec / screenHeight
        : 0.0;
    ctrl.animateWith(
      SpringSimulation(_snapSpring, ctrl.value, 1.0, normalizedVelocity),
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _page.child;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_interactiveDismiss) {
      final screenHeight = MediaQuery.sizeOf(context).height;
      final scrimBaseColor = context.nyro.canvas;
      return AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final value = animation.value.clamp(0.0, 1.0);
          final dy = (1.0 - value) * screenHeight;
          final scrimAlpha = (value * 0.85).clamp(0.0, 0.85);
          return Stack(
            children: [
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: scrimBaseColor.withValues(alpha: scrimAlpha),
                  ),
                ),
              ),
              Transform.translate(offset: Offset(0, dy), child: child),
            ],
          );
        },
      );
    }

    if (MediaQuery.disableAnimationsOf(context)) {
      return child;
    }

    return SlideTransition(
      position: animation.drive(_entrySlideTween),
      child: FadeTransition(
        opacity: animation.drive(nyroFadeCurveTween),
        child: child,
      ),
    );
  }
}
