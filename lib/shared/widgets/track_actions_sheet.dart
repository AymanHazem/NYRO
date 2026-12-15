import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/errors/app_failure.dart';
import '../../core/platform/media_store_channel.dart';
import '../../core/theme/nyro_theme.dart';
import '../../core/theme/nyro_tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../features/library/domain/track.dart';
import '../../features/library/presentation/library_controller.dart';
import '../../features/playlists/presentation/playlist_controller.dart';
import 'artwork_thumbnail.dart';
import 'playlist_dialogs.dart';

Future<void> showTrackActionsSheet({
  required BuildContext context,
  required WidgetRef ref,
  required Track track,
  VoidCallback? onExcludeFromLibrary,
  VoidCallback? onRemoveFromPlaylist,
}) {
  ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: NyroSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NyroSpacing.md,
                    NyroSpacing.xs,
                    NyroSpacing.md,
                    NyroSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      ArtworkThumbnail(
                        contentUri: track.contentUri,
                        albumId: track.albumId,
                        size: 48,
                        borderRadius: NyroRadius.sm,
                      ),
                      const SizedBox(width: NyroSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              track.displayTitle,
                              textDirection: resolveTextDirection(
                                track.displayTitle,
                                fallback: Directionality.of(sheetContext),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (track.durationMs != null &&
                                track.durationMs! > 0) ...[
                              const SizedBox(height: 2),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  formatDurationMs(track.durationMs),
                                  textDirection: TextDirection.ltr,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.merge(NyroTheme.tabularStyle)
                                      .copyWith(
                                        color: sheetContext.nyro.inkMuted,
                                      ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                if (track.isAvailable)
                  ListTile(
                    leading: const Icon(Icons.queue_music_rounded),
                    title: const Text('Add to queue'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await ref.read(playbackHandlerProvider).addToQueue(track);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Added "${track.displayTitle}" to queue',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.playlist_add_rounded),
                  title: const Text('Add to playlist'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    showAddToPlaylistSheet(
                      context: context,
                      ref: ref,
                      trackIds: [track.id],
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Rename song'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    showRenameTrackDialog(
                      context: context,
                      ref: ref,
                      track: track,
                    );
                  },
                ),
                if (track.isAvailable) ...[
                  ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: const Text('Set as ringtone'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      final result = await ref
                          .read(libraryControllerProvider.notifier)
                          .setTrackAsRingtone(track);
                      if (!context.mounted) return;
                      final message = switch (result) {
                        RingtoneResult.success =>
                          'Set "${track.displayTitle}" as ringtone',
                        RingtoneResult.permissionRequired => 'Allow "Modify system settings" for NYRO to set a ringtone.',
                        RingtoneResult.failed =>
                          'Could not set "${track.displayTitle}" as ringtone.',
                      };
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text(message)));
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.share_outlined),
                    title: const Text('Share file'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      final shared = await ref
                          .read(libraryControllerProvider.notifier)
                          .shareTrack(track);
                      if (!shared && context.mounted) {
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(
                            SnackBar(
                              content: Text(
                                'Could not share "${track.displayTitle}".',
                              ),
                            ),
                          );
                      }
                    },
                  ),
                ],
                if (onExcludeFromLibrary != null)
                  ListTile(
                    leading: const Icon(Icons.visibility_off_outlined),
                    title: const Text('Return to duration filter'),
                    subtitle: Text(
                      'Hides this track from Library again without deleting the file',
                      style: TextStyle(
                        color: sheetContext.nyro.inkMuted,
                        fontSize: 12,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      onExcludeFromLibrary();
                    },
                  ),
                if (onRemoveFromPlaylist != null)
                  ListTile(
                    leading: Icon(
                      Icons.remove_circle_outline_rounded,
                      color: sheetContext.nyro.error,
                    ),
                    title: Text(
                      'Remove from playlist',
                      style: TextStyle(color: sheetContext.nyro.error),
                    ),
                    subtitle: Text(
                      'Keeps the audio file in your library',
                      style: TextStyle(
                        color: sheetContext.nyro.inkMuted,
                        fontSize: 12,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      onRemoveFromPlaylist();
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('Track details'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    showTrackDetailsSheet(context: context, track: track);
                  },
                ),
                const Divider(),
                ListTile(
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    color: sheetContext.nyro.error,
                  ),
                  title: Text(
                    'Delete',
                    style: TextStyle(color: sheetContext.nyro.error),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    showDeleteTrackDialog(
                      context: context,
                      ref: ref,
                      track: track,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<void> showRenameTrackDialog({
  required BuildContext context,
  required WidgetRef ref,
  required Track track,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) =>
        _RenameTrackDialog(parentContext: context, track: track),
  );
}

class _RenameTrackDialog extends ConsumerStatefulWidget {
  const _RenameTrackDialog({required this.parentContext, required this.track});

  final BuildContext parentContext;
  final Track track;

  @override
  ConsumerState<_RenameTrackDialog> createState() => _RenameTrackDialogState();
}

class _RenameTrackDialogState extends ConsumerState<_RenameTrackDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.track.displayTitle);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Song name cannot be empty.');
      return;
    }
    try {
      final updated = await ref
          .read(libraryControllerProvider.notifier)
          .renameTrack(widget.track, name);
      if (mounted) {
        Navigator.pop(context);
      }
      if (updated != null && widget.parentContext.mounted) {
        ScaffoldMessenger.of(widget.parentContext)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Renamed to "${updated.displayTitle}"')),
          );
      }
    } on ValidationFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not rename song. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final textDirection = resolveTextDirection(
      _controller.text,
      fallback: Directionality.of(context),
    );
    return AlertDialog(
      title: const Text('Rename song'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textDirection: textDirection,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(labelText: 'Song name', errorText: _error),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

Future<void> showDeleteTrackDialog({
  required BuildContext context,
  required WidgetRef ref,
  required Track track,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final textTheme = Theme.of(dialogContext).textTheme;
      return AlertDialog(
        title: const Text('Delete song'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              track.displayTitle,
              textDirection: resolveTextDirection(
                track.displayTitle,
                fallback: Directionality.of(dialogContext),
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                color: dialogContext.nyro.inkPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: NyroSpacing.md),
            _DeleteOptionCard(
              icon: Icons.library_music_outlined,
              iconColor: dialogContext.nyro.inkPrimary,
              title: 'Delete from library',
              subtitle: 'Hides from main Library. Keeps the song in playlists and on your device.',
              onTap: () async {
                Navigator.pop(dialogContext);
                await ref
                    .read(libraryControllerProvider.notifier)
                    .deleteTrackFromLibrary(track);
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      SnackBar(
                        content: Text(
                          'Removed "${track.displayTitle}" from library',
                        ),
                      ),
                    );
                }
              },
            ),
            const SizedBox(height: NyroSpacing.sm),
            _DeleteOptionCard(
              icon: Icons.delete_forever_outlined,
              iconColor: dialogContext.nyro.error,
              title: 'Delete from device',
              titleColor: dialogContext.nyro.error,
              borderColor: dialogContext.nyro.error.withValues(alpha: 0.35),
              backgroundColor: dialogContext.nyro.errorTint.withValues(
                alpha: 0.45,
              ),
              subtitle: 'Permanently deletes the audio file from your phone.',
              onTap: () async {
                Navigator.pop(dialogContext);
                final result = await ref
                    .read(libraryControllerProvider.notifier)
                    .deleteTrackFromDevice(track);
                if (!context.mounted) return;
                final message = switch (result) {
                  DeviceDeleteResult.deleted =>
                    'Deleted "${track.displayTitle}" from device',
                  DeviceDeleteResult.cancelled => 'Deletion cancelled',
                  DeviceDeleteResult.failed =>
                    'Could not delete "${track.displayTitle}" from device.',
                };
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(message)));
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
        ],
      );
    },
  );
}

class _DeleteOptionCard extends StatelessWidget {
  const _DeleteOptionCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.titleColor,
    this.borderColor,
    this.backgroundColor,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color? titleColor;
  final Color? borderColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: backgroundColor ?? tokens.deck,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        side: BorderSide(color: borderColor ?? tokens.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(NyroSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(icon, size: 22, color: iconColor),
              ),
              const SizedBox(width: NyroSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleSmall?.copyWith(
                        color: titleColor ?? tokens.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showAddToPlaylistSheet({
  required BuildContext context,
  required WidgetRef ref,
  required List<int> trackIds,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      return _AddToPlaylistSheetBody(
        parentContext: context,
        trackIds: trackIds,
      );
    },
  );
}

class _AddToPlaylistSheetBody extends ConsumerWidget {
  const _AddToPlaylistSheetBody({
    required this.parentContext,
    required this.trackIds,
  });

  final BuildContext parentContext;
  final List<int> trackIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistsAsync = ref.watch(playlistsProvider);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.65,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NyroSpacing.md,
                NyroSpacing.xs,
                NyroSpacing.md,
                NyroSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Add ${formatTrackCount(trackIds.length)} to playlist',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final created = await showCreatePlaylistDialog(
                        context: context,
                        ref: ref,
                      );
                      if (created != null) {
                        final added = await ref
                            .read(playlistCommandsProvider)
                            .addTracks(created.id, trackIds);
                        if (context.mounted) Navigator.pop(context);
                        if (parentContext.mounted) {
                          ScaffoldMessenger.of(parentContext).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Added ${formatTrackCount(added)} to "${created.name}"',
                              ),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New'),
                  ),
                ],
              ),
            ),
            const Divider(),
            Flexible(
              child: playlistsAsync.when(
                data: (playlists) {
                  if (playlists.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(NyroSpacing.lg),
                      child: Center(
                        child: Text(
                          'No playlists yet. Create one to add tracks.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: playlists.length,
                    itemBuilder: (context, index) {
                      final item = playlists[index];
                      return ListTile(
                        leading: ArtworkThumbnail(
                          contentUri: item.coverContentUri,
                          albumId: item.coverAlbumId,
                          size: 44,
                          borderRadius: NyroRadius.sm,
                        ),
                        title: Text(
                          item.playlist.name,
                          textDirection: resolveTextDirection(
                            item.playlist.name,
                            fallback: Directionality.of(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          formatTrackCount(item.trackCount),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        onTap: () async {
                          final added = await ref
                              .read(playlistCommandsProvider)
                              .addTracks(item.playlist.id, trackIds);
                          if (context.mounted) Navigator.pop(context);
                          if (parentContext.mounted) {
                            final msg = added == 0
                                ? 'Already in "${item.playlist.name}"'
                                : 'Added ${formatTrackCount(added)} to "${item.playlist.name}"';
                            ScaffoldMessenger.of(parentContext)
                                .showSnackBar(SnackBar(content: Text(msg)));
                          }
                        },
                      );
                    },
                  );
                },
                loading: () => const Padding(
                  padding: EdgeInsets.all(NyroSpacing.lg),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => Padding(
                  padding: const EdgeInsets.all(NyroSpacing.lg),
                  child: Text(
                    'Could not load playlists.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showTrackDetailsSheet({
  required BuildContext context,
  required Track track,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetContext).size.height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              NyroSpacing.md,
              NyroSpacing.xs,
              NyroSpacing.md,
              NyroSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Track details',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: NyroSpacing.md),
                _DetailRow(label: 'Title', value: track.displayTitle),
                _DetailRow(label: 'Album', value: track.displayAlbum),
                _DetailRow(
                  label: 'Duration',
                  value: formatDurationMs(track.durationMs),
                  tabular: true,
                ),
                _DetailRow(label: 'Format', value: track.mimeType ?? 'Unknown'),
                _DetailRow(
                  label: 'Size',
                  value: formatFileSize(track.sizeBytes),
                  tabular: true,
                ),
                _DetailRow(label: 'Volume', value: track.volumeName),
                if (track.relativePath != null)
                  _DetailRow(label: 'Folder', value: track.relativePath!),
                _DetailRow(
                  label: 'Status',
                  value: track.isAvailable
                      ? 'Available'
                      : 'Unavailable on device',
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.tabular = false,
  });

  final String label;
  final String value;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: textTheme.bodySmall?.copyWith(
                color: context.nyro.inkMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textDirection: tabular
                  ? TextDirection.ltr
                  : resolveTextDirection(
                      value,
                      fallback: Directionality.of(context),
                    ),
              style: tabular
                  ? textTheme.bodyMedium
                        ?.merge(NyroTheme.tabularStyle)
                        .copyWith(color: context.nyro.inkPrimary)
                  : textTheme.bodyMedium?.copyWith(
                      color: context.nyro.inkPrimary,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
