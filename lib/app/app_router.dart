import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/nyro_tokens.dart';
import '../features/library/presentation/library_screen.dart';
import '../features/player/presentation/full_player_screen.dart';
import '../features/playlists/presentation/playlist_detail_screen.dart';
import '../features/playlists/presentation/playlists_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import 'nyro_bottom_dock.dart';

GoRouter createNyroRouter() {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/library',
    routes: [
      StatefulShellRoute(
        builder: (context, state, navigationShell) {
          return NyroAppShell(navigationShell: navigationShell);
        },
        navigatorContainerBuilder: (context, navigationShell, children) {
          return _AnimatedBranchContainer(
            currentIndex: navigationShell.currentIndex,
            children: children,
          );
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                builder: (context, state) => const LibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/playlists',
                builder: (context, state) => const PlaylistsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (context, state) {
                      final playlistId = state.pathParameters['id']!;
                      return PlaylistDetailScreen(playlistId: playlistId);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/search',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) => _buildTransitionPage(
          key: state.pageKey,
          duration: NyroDurations.normal,
          reverseDuration: NyroDurations.fast,
          child: const SearchScreen(),
        ),
      ),
      GoRoute(
        path: '/player',
        parentNavigatorKey: rootNavigatorKey,
        pageBuilder: (context, state) =>
            NyroPlayerPage(key: state.pageKey, child: const FullPlayerScreen()),
      ),
    ],
  );
}

final _nyroFadeCurveTween = CurveTween(curve: NyroMotion.decelerate);

/// Dual-layer depth zoom transition (matching Material 3 playlist push/pop)
/// between bottom-dock branches while preserving scroll/nav state and keeping
/// inactive branches offstage once settled.
class _AnimatedBranchContainer extends StatefulWidget {
  const _AnimatedBranchContainer({
    required this.currentIndex,
    required this.children,
  });

  final int currentIndex;
  final List<Widget> children;

  @override
  State<_AnimatedBranchContainer> createState() =>
      _AnimatedBranchContainerState();
}

class _AnimatedBranchContainerState extends State<_AnimatedBranchContainer>
    with SingleTickerProviderStateMixin {
  static final Animatable<double> _forwardIncomingScale = Tween<double>(
    begin: 0.92,
    end: 1.0,
  ).chain(CurveTween(curve: NyroMotion.smoothOut));

  static final Animatable<double> _forwardIncomingFade = Tween<double>(
    begin: 0.0,
    end: 1.0,
  ).chain(CurveTween(curve: const Interval(0.08, 0.40, curve: Curves.easeOut)));

  static final Animatable<double> _forwardOutgoingScale = Tween<double>(
    begin: 1.0,
    end: 1.04,
  ).chain(CurveTween(curve: NyroMotion.smoothOut));

  static final Animatable<double> _backwardIncomingScale = Tween<double>(
    begin: 1.05,
    end: 1.0,
  ).chain(CurveTween(curve: NyroMotion.smoothOut));

  static final Animatable<double> _backwardOutgoingScale = Tween<double>(
    begin: 1.0,
    end: 0.92,
  ).chain(CurveTween(curve: NyroMotion.smoothOut));

  static final Animatable<double> _backwardOutgoingFade = Tween<double>(
    begin: 1.0,
    end: 0.0,
  ).chain(CurveTween(curve: const Interval(0.0, 0.45, curve: Curves.easeOut)));

  static final Animatable<double> _reducedIncomingFade = Tween<double>(
    begin: 0.0,
    end: 1.0,
  ).chain(CurveTween(curve: NyroMotion.smoothOut));

  static final Animatable<double> _reducedOutgoingFade = Tween<double>(
    begin: 1.0,
    end: 0.0,
  ).chain(CurveTween(curve: NyroMotion.smoothOut));

  late final AnimationController _controller;
  int? _outgoingIndex;
  bool _isForward = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: NyroDurations.normal,
      value: 1.0,
    )..addStatusListener(_handleStatusChanged);
  }

  void _handleStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed && _outgoingIndex != null) {
      setState(() => _outgoingIndex = null);
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedBranchContainer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentIndex != oldWidget.currentIndex) {
      _outgoingIndex = oldWidget.currentIndex;
      _isForward = widget.currentIndex > oldWidget.currentIndex;
      _controller.duration = MediaQuery.disableAnimationsOf(context)
          ? NyroDurations.instant
          : NyroDurations.normal;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleStatusChanged);
    _controller.dispose();
    super.dispose();
  }

  Widget _buildBranchLayer(int index, {required bool disableAnimations}) {
    final isIncoming = index == widget.currentIndex;
    final isOutgoing = index == _outgoingIndex && _controller.isAnimating;
    final isVisible = isIncoming || isOutgoing;

    Animation<double> opacity = const AlwaysStoppedAnimation<double>(1.0);
    Animation<double> scale = const AlwaysStoppedAnimation<double>(1.0);

    if (_outgoingIndex != null && _controller.isAnimating) {
      if (disableAnimations) {
        if (isIncoming) {
          opacity = _controller.drive(_reducedIncomingFade);
        } else if (isOutgoing) {
          opacity = _controller.drive(_reducedOutgoingFade);
        }
      } else if (_isForward) {
        if (isIncoming) {
          opacity = _controller.drive(_forwardIncomingFade);
          scale = _controller.drive(_forwardIncomingScale);
        } else if (isOutgoing) {
          scale = _controller.drive(_forwardOutgoingScale);
        }
      } else {
        if (isIncoming) {
          scale = _controller.drive(_backwardIncomingScale);
        } else if (isOutgoing) {
          opacity = _controller.drive(_backwardOutgoingFade);
          scale = _controller.drive(_backwardOutgoingScale);
        }
      }
    }

    return KeyedSubtree(
      key: ValueKey<int>(index),
      child: Offstage(
        offstage: !isVisible,
        child: TickerMode(
          enabled: isIncoming,
          child: IgnorePointer(
            ignoring: !isIncoming,
            child: RepaintBoundary(
              child: FadeTransition(
                opacity: opacity,
                child: ScaleTransition(
                  scale: scale,
                  filterQuality: FilterQuality.medium,
                  child: widget.children[index],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final outgoing = _outgoingIndex;
    final order = <int>[
      for (var i = 0; i < widget.children.length; i++)
        if (i != widget.currentIndex && i != outgoing) i,
      if (outgoing != null && _isForward) outgoing,
      widget.currentIndex,
      if (outgoing != null && !_isForward) outgoing,
    ];

    return Stack(
      children: [
        for (final index in order)
          _buildBranchLayer(index, disableAnimations: disableAnimations),
      ],
    );
  }
}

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
  ).chain(_nyroFadeCurveTween);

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
      if (_interactiveDismiss) {
        _interactiveDismiss = false;
        changedInternalState();
      }
      _endUserGestureIfNeeded();
    } else if (status == AnimationStatus.dismissed) {
      _endUserGestureIfNeeded();
    }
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
      if (_interactiveDismiss) {
        _interactiveDismiss = false;
        changedInternalState();
      }
      _endUserGestureIfNeeded();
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
      if (_interactiveDismiss) {
        _interactiveDismiss = false;
        changedInternalState();
      }
      _endUserGestureIfNeeded();
      return;
    }

    if (disableAnimations) {
      ctrl.animateTo(
        1.0,
        duration: NyroDurations.instant,
        curve: NyroMotion.smoothOut,
      );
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
                    color: context.nyro.canvas.withValues(alpha: scrimAlpha),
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
        opacity: animation.drive(_nyroFadeCurveTween),
        child: child,
      ),
    );
  }
}

CustomTransitionPage<void> _buildTransitionPage({
  required LocalKey key,
  required Duration duration,
  required Duration reverseDuration,
  required Widget child,
  Offset? slideBegin,
}) {
  final slideTween = slideBegin == null
      ? null
      : Tween<Offset>(
          begin: slideBegin,
          end: Offset.zero,
        ).chain(_nyroFadeCurveTween);

  return CustomTransitionPage<void>(
    key: key,
    transitionDuration: duration,
    reverseTransitionDuration: reverseDuration,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) {
        return child;
      }
      final faded = FadeTransition(
        opacity: animation.drive(_nyroFadeCurveTween),
        child: child,
      );
      if (slideTween == null) return faded;
      return SlideTransition(
        position: animation.drive(slideTween),
        child: faded,
      );
    },
  );
}
