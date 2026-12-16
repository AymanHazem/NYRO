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
import 'nyro_player_route.dart';

export 'nyro_player_route.dart' show NyroPlayerPage, NyroPlayerRoute;

GoRouter createNyroRouter() {
  final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/library',
    onException: (_, _, router) => router.go('/library'),
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/library'),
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
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: NyroDurations.normal,
          reverseTransitionDuration: NyroDurations.fast,
          child: const SearchScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (MediaQuery.disableAnimationsOf(context)) {
              return child;
            }
            return FadeTransition(
              opacity: animation.drive(nyroFadeCurveTween),
              child: child,
            );
          },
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

/// Fast opacity crossfade (`<= 150ms`) between bottom-dock branches while
/// preserving scroll/nav state and keeping inactive branches offstage once
/// settled.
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
  static final Animatable<double> _incomingFade = Tween<double>(
    begin: 0.0,
    end: 1.0,
  ).chain(CurveTween(curve: NyroMotion.smoothOut));

  static final Animatable<double> _outgoingFade = Tween<double>(
    begin: 1.0,
    end: 0.0,
  ).chain(CurveTween(curve: NyroMotion.smoothOut));

  late final AnimationController _controller;
  int? _outgoingIndex;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: NyroDurations.fast,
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
      if (MediaQuery.disableAnimationsOf(context)) {
        _outgoingIndex = null;
        _controller.value = 1.0;
        return;
      }
      _outgoingIndex = oldWidget.currentIndex;
      _controller.duration = NyroDurations.fast;
      _controller.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleStatusChanged);
    _controller.dispose();
    super.dispose();
  }

  Widget _buildBranchLayer(int index) {
    final isIncoming = index == widget.currentIndex;
    final isOutgoing = index == _outgoingIndex && _controller.isAnimating;
    final isVisible = isIncoming || isOutgoing;

    Animation<double> opacity = const AlwaysStoppedAnimation<double>(1.0);
    if (_outgoingIndex != null && _controller.isAnimating) {
      if (isIncoming) {
        opacity = _controller.drive(_incomingFade);
      } else if (isOutgoing) {
        opacity = _controller.drive(_outgoingFade);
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
                child: widget.children[index],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final outgoing = _outgoingIndex;
    final order = <int>[
      for (var i = 0; i < widget.children.length; i++)
        if (i != widget.currentIndex && i != outgoing) i,
      ?outgoing,
      widget.currentIndex,
    ];

    return Stack(
      children: [for (final index in order) _buildBranchLayer(index)],
    );
  }
}
