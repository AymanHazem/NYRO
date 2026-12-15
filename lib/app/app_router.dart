import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/nyro_tokens.dart';
import '../features/library/presentation/library_screen.dart';
import '../features/player/presentation/full_player_screen.dart';
import '../features/player/presentation/mini_player.dart';
import '../features/playlists/presentation/playlist_detail_screen.dart';
import '../features/playlists/presentation/playlists_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/presentation/settings_screen.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

GoRouter createNyroRouter() {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/library',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _NyroAppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/library',
                name: 'library',
                builder: (context, state) => const LibraryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/playlists',
                name: 'playlists',
                builder: (context, state) => const PlaylistsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    name: 'playlistDetail',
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
                name: 'settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/search',
        name: 'search',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          return CustomTransitionPage<void>(
            key: state.pageKey,
            transitionDuration: NyroDurations.normal,
            reverseTransitionDuration: NyroDurations.fast,
            child: const SearchScreen(),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
                  if (MediaQuery.disableAnimationsOf(context)) {
                    return child;
                  }
                  final curved = CurvedAnimation(
                    parent: animation,
                    curve: NyroMotion.decelerate,
                    reverseCurve: NyroMotion.exit,
                  );
                  return FadeTransition(opacity: curved, child: child);
                },
          );
        },
      ),
      GoRoute(
        path: '/player',
        name: 'player',
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) {
          return CustomTransitionPage<void>(
            key: state.pageKey,
            transitionDuration: NyroDurations.emphasis,
            reverseTransitionDuration: NyroDurations.normal,
            child: const FullPlayerScreen(),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
                  if (MediaQuery.disableAnimationsOf(context)) {
                    return child;
                  }
                  final curved = CurvedAnimation(
                    parent: animation,
                    curve: NyroMotion.decelerate,
                    reverseCurve: NyroMotion.exit,
                  );
                  return SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.14),
                      end: Offset.zero,
                    ).animate(curved),
                    child: FadeTransition(opacity: curved, child: child),
                  );
                },
          );
        },
      ),
    ],
  );
}

class _NyroAppShell extends StatelessWidget {
  const _NyroAppShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onDestinationSelected(int index) {
    if (index != navigationShell.currentIndex) {
      HapticFeedback.selectionClick();
    }
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: navigationShell,
      bottomNavigationBar: _NyroBottomDock(
        selectedIndex: navigationShell.currentIndex,
        onSelect: _onDestinationSelected,
      ),
    );
  }
}

class _NyroBottomDock extends StatelessWidget {
  const _NyroBottomDock({required this.selectedIndex, required this.onSelect});

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const _items = [
    _NavItemData(
      label: 'Library',
      icon: Icons.library_music_outlined,
      selectedIcon: Icons.library_music_rounded,
    ),
    _NavItemData(
      label: 'Playlists',
      icon: Icons.playlist_play_rounded,
      selectedIcon: Icons.queue_music_rounded,
    ),
    _NavItemData(
      label: 'Settings',
      icon: Icons.tune_outlined,
      selectedIcon: Icons.tune_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const MiniPlayer(),
        DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.canvas,
            border: Border(top: BorderSide(color: tokens.hairline)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: NyroLayout.navBarHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: NyroSpacing.sm),
                child: Row(
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      Expanded(
                        child: _NyroNavButton(
                          data: _items[i],
                          selected: selectedIndex == i,
                          onTap: () => onSelect(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NavItemData {
  const _NavItemData({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _NyroNavButton extends StatelessWidget {
  const _NyroNavButton({
    required this.data,
    required this.selected,
    required this.onTap,
  });

  final _NavItemData data;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: selected ? tokens.inkPrimary : tokens.inkMuted,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      letterSpacing: 0.1,
    );

    return Semantics(
      selected: selected,
      button: true,
      label: data.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        splashColor: tokens.accentTint,
        highlightColor: tokens.surfaceHighlight,
        child: SizedBox(
          height: NyroLayout.navBarHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: disableAnimations
                    ? Duration.zero
                    : NyroDurations.fast,
                curve: NyroMotion.snappy,
                width: selected ? 22 : 0,
                height: 2.5,
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: selected ? tokens.accent : Colors.transparent,
                  borderRadius: BorderRadius.circular(NyroRadius.pill),
                ),
              ),
              Icon(
                selected ? data.selectedIcon : data.icon,
                size: 22,
                color: selected ? tokens.accentSoft : tokens.inkSecondary,
              ),
              const SizedBox(height: 3),
              Text(
                data.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
