import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/media_store_channel.dart';
import '../../core/theme/nyro_theme.dart';
import '../../core/theme/nyro_tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../features/library/domain/track.dart';
import '../../features/library/presentation/library_controller.dart';
import 'nyro_feedback.dart';
import 'nyro_text_input_dialog.dart';

Future<void> showRenameTrackDialog({
  required BuildContext context,
  required WidgetRef ref,
  required Track track,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final updated = await showDialog<Track?>(
    context: context,
    builder: (_) => NyroTextInputDialog<Track?>(
      title: 'Rename track',
      labelText: 'Track name',
      confirmLabel: 'Save',
      initialValue: track.displayTitle,
      emptyErrorText: 'Track name cannot be empty.',
      genericErrorText: 'Could not rename track. Try again.',
      textCapitalization: TextCapitalization.sentences,
      onSubmit: (name) => container
          .read(libraryControllerProvider.notifier)
          .renameTrack(track, name),
    ),
  );
  if (updated != null && context.mounted) {
    showNyroSnackBar(context, 'Renamed to “${updated.displayTitle}”');
  }
}

enum _DeleteChoice { libraryOnly, devicePermanent }

Future<void> showDeleteTrackDialog({
  required BuildContext context,
  required WidgetRef ref,
  required Track track,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final choice = await showDialog<_DeleteChoice>(
    context: context,
    builder: (dialogContext) {
      final tokens = dialogContext.nyro;
      final textTheme = Theme.of(dialogContext).textTheme;
      return AlertDialog(
        title: const Text('Delete track'),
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
                color: tokens.inkPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: NyroSpacing.md),
            _DeleteOptionCard(
              icon: Icons.library_music_outlined,
              iconColor: tokens.inkPrimary,
              title: 'Remove from library',
              subtitle: 'Hides from main library. Keeps the track in playlists and on your device.',
              onTap: () =>
                  Navigator.pop(dialogContext, _DeleteChoice.libraryOnly),
            ),
            const SizedBox(height: NyroSpacing.sm),
            _DeleteOptionCard(
              icon: Icons.delete_forever_outlined,
              iconColor: tokens.error,
              title: 'Delete from device',
              titleColor: tokens.error,
              borderColor: tokens.error.withValues(alpha: 0.35),
              backgroundColor: tokens.errorTint,
              subtitle: 'Permanently deletes the audio file from your phone.',
              onTap: () =>
                  Navigator.pop(dialogContext, _DeleteChoice.devicePermanent),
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

  if (choice == null) return;
  final controller = container.read(libraryControllerProvider.notifier);

  switch (choice) {
    case _DeleteChoice.libraryOnly:
      await controller.deleteTrackFromLibrary(track);
      if (context.mounted) {
        showNyroSnackBar(
          context,
          'Removed “${track.displayTitle}” from library',
        );
      }
    case _DeleteChoice.devicePermanent:
      final result = await controller.deleteTrackFromDevice(track);
      if (!context.mounted) return;
      final message = switch (result) {
        DeviceDeleteResult.deleted =>
          'Deleted “${track.displayTitle}” from device',
        DeviceDeleteResult.cancelled => 'Deletion cancelled',
        DeviceDeleteResult.failed =>
          'Could not delete “${track.displayTitle}” from device.',
      };
      showNyroSnackBar(context, message);
  }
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
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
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
                  style: Theme.of(sheetContext).textTheme.titleLarge,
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
                if (track.relativePath case final path? when path.isNotEmpty)
                  _DetailRow(label: 'Folder', value: path),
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
    final tokens = context.nyro;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: textTheme.bodySmall?.copyWith(color: tokens.inkMuted),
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
                        .copyWith(color: tokens.inkPrimary)
                  : textTheme.bodyMedium?.copyWith(color: tokens.inkPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
