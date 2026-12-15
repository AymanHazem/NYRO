import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';
import '../../features/playlists/domain/playlist.dart';
import '../../features/playlists/presentation/playlist_controller.dart';
import 'nyro_text_input_dialog.dart';

Future<Playlist?> showCreatePlaylistDialog({
  required BuildContext context,
  required WidgetRef ref,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  return showDialog<Playlist>(
    context: context,
    builder: (_) => NyroTextInputDialog<Playlist>(
      title: 'New playlist',
      labelText: 'Playlist name',
      hintText: 'Late night drive',
      confirmLabel: 'Create',
      emptyErrorText: 'Enter a playlist name.',
      genericErrorText: 'Could not save playlist. Try again.',
      onSubmit: (name) =>
          container.read(playlistCommandsProvider).createPlaylist(name),
    ),
  );
}

Future<bool?> showRenamePlaylistDialog({
  required BuildContext context,
  required WidgetRef ref,
  required Playlist playlist,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  return showDialog<bool>(
    context: context,
    builder: (_) => NyroTextInputDialog<bool>(
      title: 'Rename playlist',
      labelText: 'Playlist name',
      hintText: 'Late night drive',
      confirmLabel: 'Save',
      initialValue: playlist.name,
      emptyErrorText: 'Enter a playlist name.',
      genericErrorText: 'Could not save playlist. Try again.',
      onSubmit: (name) async {
        await container
            .read(playlistCommandsProvider)
            .renamePlaylist(playlist.id, name);
        return true;
      },
    ),
  );
}

Future<bool> showDeletePlaylistDialog({
  required BuildContext context,
  required WidgetRef ref,
  required Playlist playlist,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Delete playlist?'),
        content: Text(
          'Delete “${playlist.name}”? Your audio files stay untouched in your library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: dialogContext.nyro.error,
              foregroundColor: dialogContext.nyro.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete playlist'),
          ),
        ],
      );
    },
  );

  if (confirmed == true) {
    await container.read(playlistCommandsProvider).deletePlaylist(playlist.id);
    return true;
  }
  return false;
}
