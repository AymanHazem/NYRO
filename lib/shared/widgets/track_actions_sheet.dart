import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/platform/media_store_channel.dart';
import '../../core/theme/nyro_theme.dart';
import '../../core/theme/nyro_tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../features/library/domain/track.dart';
import 'add_to_playlist_sheet.dart';
import 'artwork_thumbnail.dart';
import 'nyro_feedback.dart';
import 'track_dialogs.dart';

export 'add_to_playlist_sheet.dart';
export 'track_dialogs.dart';

Future<void> showTrackActionsSheet({
  required BuildContext context,
  required WidgetRef ref,
  required Track track,
  FutureOr<void> Function()? onExcludeFromLibrary,
  FutureOr<void> Function()? onRemoveFromPlaylist,
}) {
  ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
  final container = ProviderScope.containerOf(context, listen: false);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      final tokens = sheetContext.nyro;
      final textTheme = Theme.of(sheetContext).textTheme;
      final mutedSubtitleStyle = textTheme.bodySmall?.copyWith(
        color: tokens.inkMuted,
      );

      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: NyroSpacing.sm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TrackSheetHeader(track: track),
                const Divider(),
                if (track.isAvailable)
                  ListTile(
                    leading: const Icon(Icons.queue_music_outlined),
                    title: const Text('Add to queue'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await container
                          .read(playbackHandlerProvider)
                          .addToQueue(track);
                      if (context.mounted) {
                        showNyroSnackBar(
                          context,
                          'Added “${track.displayTitle}” to queue',
                        );
                      }
                    },
                  ),
                if (!track.isExternal) ...[
                  ListTile(
                    leading: const Icon(Icons.playlist_add_outlined),
                    title: const Text('Add to playlist'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      showAddToPlaylistSheet(
                        context: context,
                        trackIds: [track.id],
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.edit_outlined),
                    title: const Text('Rename track'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      showRenameTrackDialog(
                        context: context,
                        ref: ref,
                        track: track,
                      );
                    },
                  ),
                ],
                if (track.isAvailable) ...[
                  ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: const Text('Set as ringtone'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      final result = await container
                          .read(mediaStoreClientProvider)
                          .setAsRingtone(contentUri: track.contentUri);
                      if (!context.mounted) return;
                      final message = switch (result) {
                        RingtoneResult.success =>
                          'Set “${track.displayTitle}” as ringtone',
                        RingtoneResult.cancelled => 'Ringtone not changed.',
                        RingtoneResult.permissionRequired => 'Allow “Modify system settings” for NYRO to set a ringtone.',
                        RingtoneResult.failed =>
                          'Could not set “${track.displayTitle}” as ringtone.',
                      };
                      showNyroSnackBar(context, message);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.share_outlined),
                    title: const Text('Share track'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      final shared = await container
                          .read(mediaStoreClientProvider)
                          .shareAudioTrack(
                            contentUri: track.contentUri,
                            title: track.displayTitle,
                            mimeType: track.mimeType,
                          );
                      if (!shared && context.mounted) {
                        showNyroSnackBar(
                          context,
                          'Could not share “${track.displayTitle}”.',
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
                      'Hides this track from library again without deleting the file',
                      style: mutedSubtitleStyle,
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      unawaited(Future.sync(onExcludeFromLibrary));
                    },
                  ),
                if (onRemoveFromPlaylist != null)
                  ListTile(
                    leading: Icon(
                      Icons.remove_circle_outline_rounded,
                      color: tokens.error,
                    ),
                    title: Text(
                      'Remove from playlist',
                      style: TextStyle(color: tokens.error),
                    ),
                    subtitle: Text(
                      'Keeps the audio file in your library',
                      style: mutedSubtitleStyle,
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      unawaited(Future.sync(onRemoveFromPlaylist));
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
                if (!track.isExternal) ...[
                  const Divider(),
                  ListTile(
                    leading: Icon(
                      Icons.delete_outline_rounded,
                      color: tokens.error,
                    ),
                    title: Text(
                      'Delete track',
                      style: TextStyle(color: tokens.error),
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
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _TrackSheetHeader extends StatelessWidget {
  const _TrackSheetHeader({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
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
            size: NyroLayout.trackArtworkSize,
            borderRadius: tokens.radiusSm,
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
                    fallback: Directionality.of(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium,
                ),
                if (track.hasDuration) ...[
                  const SizedBox(height: 2),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      formatDurationMs(track.durationMs),
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall
                          ?.merge(NyroTheme.tabularStyle)
                          .copyWith(color: tokens.inkMuted),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
