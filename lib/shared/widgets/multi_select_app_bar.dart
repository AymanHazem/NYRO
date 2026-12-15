import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_theme.dart';
import '../../core/theme/nyro_tokens.dart';

/// Shared multi-select top bar used by Library and Playlist Detail screens.
class MultiSelectAppBar extends StatelessWidget implements PreferredSizeWidget {
  const MultiSelectAppBar({
    super.key,
    required this.selectedCount,
    required this.onCancel,
    required this.actions,
  });

  final int selectedCount;
  final VoidCallback onCancel;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: context.nyro.deck,
      leading: IconButton(
        tooltip: 'Cancel selection',
        onPressed: onCancel,
        icon: const Icon(Icons.close_rounded),
      ),
      title: Text(
        '$selectedCount selected',
        style: Theme.of(context).textTheme.titleLarge
            ?.merge(NyroTheme.displayTabularStyle),
      ),
      actions: actions,
    );
  }
}
