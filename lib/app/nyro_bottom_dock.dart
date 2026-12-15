import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/nyro_tokens.dart';
import '../features/player/presentation/mini_player.dart';

class NyroAppShell extends StatelessWidget {
  const NyroAppShell({super.key, required this.navigationShell});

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
    return Scaffold(
      backgroundColor: context.nyro.canvas,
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
      icon: Icons.queue_music_outlined,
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
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: NyroLayout.navBarHeight,
              ),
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
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: NyroLayout.navBarHeight),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
      ),
    );
  }
}
