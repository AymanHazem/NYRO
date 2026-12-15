import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/nyro_tokens.dart';
import '../../../../shared/widgets/nyro_feedback.dart';
import '../../../../shared/widgets/playlist_dialogs.dart';
import '../../domain/playlist.dart';

enum _PlaylistMenuAction { select, rename, delete }

class PlaylistMenuButton extends ConsumerWidget {
  const PlaylistMenuButton({
    super.key,
    required this.playlist,
    this.tooltip = 'Playlist options',
    this.renameLabel = 'Rename',
    this.deleteLabel = 'Delete',
    this.iconColor,
    this.onSelectTracks,
    this.onDeleted,
  });

  final Playlist playlist;
  final String tooltip;
  final String renameLabel;
  final String deleteLabel;
  final Color? iconColor;
  final VoidCallback? onSelectTracks;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    return PopupMenuButton<_PlaylistMenuAction>(
      tooltip: tooltip,
      icon: Icon(Icons.more_vert_rounded, color: iconColor),
      onSelected: (action) async {
        switch (action) {
          case _PlaylistMenuAction.select:
            onSelectTracks?.call();
          case _PlaylistMenuAction.rename:
            await showRenamePlaylistDialog(
              context: context,
              ref: ref,
              playlist: playlist,
            );
          case _PlaylistMenuAction.delete:
            final deleted = await showDeletePlaylistDialog(
              context: context,
              ref: ref,
              playlist: playlist,
            );
            if (deleted) {
              onDeleted?.call();
            }
        }
      },
      itemBuilder: (context) => [
        if (onSelectTracks != null)
          const PopupMenuItem<_PlaylistMenuAction>(
            value: _PlaylistMenuAction.select,
            child: NyroMenuRow(
              icon: Icons.checklist_rounded,
              label: 'Select tracks',
            ),
          ),
        PopupMenuItem<_PlaylistMenuAction>(
          value: _PlaylistMenuAction.rename,
          child: NyroMenuRow(icon: Icons.edit_outlined, label: renameLabel),
        ),
        PopupMenuItem<_PlaylistMenuAction>(
          value: _PlaylistMenuAction.delete,
          child: NyroMenuRow(
            icon: Icons.delete_outline_rounded,
            iconColor: tokens.error,
            label: deleteLabel,
            textColor: tokens.error,
          ),
        ),
      ],
    );
  }
}
