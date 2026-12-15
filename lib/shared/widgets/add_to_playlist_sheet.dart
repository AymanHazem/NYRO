import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/nyro_tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/text_direction_utils.dart';
import '../../features/playlists/presentation/playlist_controller.dart';
import 'artwork_thumbnail.dart';
import 'nyro_feedback.dart';
import 'playlist_dialogs.dart';

Future<void> showAddToPlaylistSheet({
  required BuildContext context,
  required List<int> trackIds,
}) async {
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddToPlaylistSheetBody(trackIds: trackIds),
  );
  if (message != null && context.mounted) {
    showNyroSnackBar(context, message);
  }
}

class _AddToPlaylistSheetBody extends ConsumerWidget {
  const _AddToPlaylistSheetBody({required this.trackIds});

  final List<int> trackIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlistsAsync = ref.watch(playlistsProvider);
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.65,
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
                      style: textTheme.titleMedium,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final created = await showCreatePlaylistDialog(
                        context: context,
                        ref: ref,
                      );
                      if (created == null || !context.mounted) return;
                      final added = await ref
                          .read(playlistCommandsProvider)
                          .addTracks(created.id, trackIds);
                      if (context.mounted) {
                        Navigator.pop(
                          context,
                          'Added ${formatTrackCount(added)} to “${created.name}”',
                        );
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
                          style: textTheme.bodyMedium,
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
                        key: ValueKey(item.playlist.id),
                        leading: ArtworkThumbnail(
                          contentUri: item.coverContentUri,
                          albumId: item.coverAlbumId,
                          size: 44,
                          borderRadius: context.nyro.radiusSm,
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
                          style: textTheme.bodySmall,
                        ),
                        onTap: () async {
                          final added = await ref
                              .read(playlistCommandsProvider)
                              .addTracks(item.playlist.id, trackIds);
                          if (!context.mounted) return;
                          final msg = added == 0
                              ? 'Already in “${item.playlist.name}”'
                              : 'Added ${formatTrackCount(added)} to “${item.playlist.name}”';
                          Navigator.pop(context, msg);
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
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Could not load playlists. Retry to reload your playlists.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium,
                      ),
                      const SizedBox(height: NyroSpacing.sm),
                      FilledButton(
                        onPressed: () => ref.invalidate(playlistsProvider),
                        child: const Text('Retry'),
                      ),
                    ],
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
