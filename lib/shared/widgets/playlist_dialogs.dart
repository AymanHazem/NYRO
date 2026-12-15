import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors/app_failure.dart';
import '../../core/theme/nyro_tokens.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../features/playlists/domain/playlist.dart';
import '../../features/playlists/presentation/playlist_controller.dart';

Future<Playlist?> showCreatePlaylistDialog({
  required BuildContext context,
  required WidgetRef ref,
}) {
  return showDialog<Playlist>(
    context: context,
    builder: (dialogContext) => _PlaylistNameDialog(
      title: 'New playlist',
      confirmLabel: 'Create',
      onSubmit: (name) =>
          ref.read(playlistCommandsProvider).createPlaylist(name),
    ),
  );
}

Future<bool?> showRenamePlaylistDialog({
  required BuildContext context,
  required WidgetRef ref,
  required Playlist playlist,
}) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => _PlaylistNameDialog<bool>(
      title: 'Rename playlist',
      confirmLabel: 'Save',
      initialValue: playlist.name,
      onSubmit: (name) async {
        await ref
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
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Delete playlist?'),
        content: Text(
          'Delete "${playlist.name}"? Your audio files stay untouched in your library.',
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
            child: const Text('Delete'),
          ),
        ],
      );
    },
  );

  if (confirmed == true) {
    await ref.read(playlistCommandsProvider).deletePlaylist(playlist.id);
    return true;
  }
  return false;
}

class _PlaylistNameDialog<T> extends StatefulWidget {
  const _PlaylistNameDialog({
    required this.title,
    required this.confirmLabel,
    required this.onSubmit,
    this.initialValue = '',
  });

  final String title;
  final String confirmLabel;
  final String initialValue;
  final Future<T> Function(String trimmedName) onSubmit;

  @override
  State<_PlaylistNameDialog<T>> createState() => _PlaylistNameDialogState<T>();
}

class _PlaylistNameDialogState<T> extends State<_PlaylistNameDialog<T>> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _errorText = 'Enter a playlist name.');
      return;
    }

    setState(() {
      _errorText = null;
      _submitting = true;
    });

    try {
      final result = await widget.onSubmit(trimmed);
      if (mounted) {
        Navigator.pop(context, result);
      }
    } on ValidationFailure catch (e) {
      if (mounted) {
        setState(() {
          _errorText = e.message;
          _submitting = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorText = 'Could not save playlist. Try again.';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textDirection: resolveTextDirection(
          _controller.text,
          fallback: Directionality.of(context),
        ),
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: 'Playlist name',
          hintText: 'Late night drive',
          errorText: _errorText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
