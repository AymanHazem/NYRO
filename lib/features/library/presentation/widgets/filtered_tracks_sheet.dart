import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/text_direction_utils.dart';
import '../../../../shared/widgets/artwork_thumbnail.dart';
import '../../../../shared/widgets/empty_state_view.dart';
import '../library_controller.dart';

Future<void> showFilteredTracksSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _FilteredTracksSheetBody(),
  );
}

class _FilteredTracksSheetBody extends ConsumerWidget {
  const _FilteredTracksSheetBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filteredAsync = ref.watch(durationFilteredTracksProvider);
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NyroSpacing.md,
                NyroSpacing.xs,
                NyroSpacing.md,
                NyroSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Filtered tracks', style: textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Tracks below 2 minutes or removed from library appear here unless you add them.',
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: filteredAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => const EmptyStateView(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load filtered tracks',
                  message: 'Try opening this list again.',
                  isError: true,
                ),
                data: (tracks) {
                  if (tracks.isEmpty) {
                    return const EmptyStateView(
                      icon: Icons.check_circle_outline_rounded,
                      title: 'No filtered tracks',
                      message:
                          'No tracks below 2 minutes or removed from library.',
                    );
                  }

                  return ListView.builder(
                    itemCount: tracks.length,
                    itemBuilder: (context, index) {
                      final track = tracks[index];
                      return ListTile(
                        leading: ArtworkThumbnail(
                          contentUri: track.contentUri,
                          albumId: track.albumId,
                          size: 44,
                          borderRadius: NyroRadius.sm,
                        ),
                        title: Text(
                          track.displayTitle,
                          textDirection: resolveTextDirection(
                            track.displayTitle,
                            fallback: Directionality.of(context),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            formatDurationMs(track.durationMs),
                            textDirection: TextDirection.ltr,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall
                                ?.merge(NyroTheme.tabularStyle)
                                .copyWith(color: context.nyro.inkMuted),
                          ),
                        ),
                        trailing: FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            backgroundColor: context.nyro.accentTint,
                            foregroundColor: context.nyro.accentSoft,
                            minimumSize: const Size(
                              68,
                              NyroLayout.compactTouchTarget,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          onPressed: () async {
                            await ref
                                .read(libraryControllerProvider.notifier)
                                .setTrackUserIncluded(track.id, true);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Added "${track.displayTitle}" to Library',
                                  ),
                                ),
                              );
                            }
                          },
                          child: const Text('Add'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
