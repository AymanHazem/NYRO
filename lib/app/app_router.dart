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
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return NyroAppShell(navigationShell: navigationShell);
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
        pageBuilder: (context, state) => _buildTransitionPage(
          key: state.pageKey,
          duration: NyroDurations.emphasis,
          reverseDuration: NyroDurations.normal,
          slideBegin: const Offset(0, 0.14),
          child: const FullPlayerScreen(),
        ),
      ),
    ],
  );
}

final _nyroFadeCurveTween = CurveTween(curve: NyroMotion.decelerate);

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
