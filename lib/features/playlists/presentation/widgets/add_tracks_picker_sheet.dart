import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/text_direction_utils.dart';
import '../../../../shared/widgets/empty_state_view.dart';
import '../../../../shared/widgets/nyro_skeleton.dart';
import '../../../library/domain/library_sort_mode.dart';
import '../../../library/domain/track.dart';

final _recentlyAddedLibraryTracksProvider =
    Provider.autoDispose<AsyncValue<List<Track>>>((ref) {
      return ref
          .watch(libraryTracksProvider)
          .whenData(
            (allTracks) =>
                sortLibraryTracks(allTracks, LibrarySortMode.recentlyAdded),
          );
    });

Future<List<int>?> showAddTracksPickerSheet({
  required BuildContext context,
  required Set<int> existingTrackIds,
}) {
  return showModalBottomSheet<List<int>>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AddTracksPickerSheet(existingTrackIds: existingTrackIds),
  );
}

class _AddTracksPickerSheet extends ConsumerStatefulWidget {
  const _AddTracksPickerSheet({required this.existingTrackIds});

  final Set<int> existingTrackIds;

  @override
  ConsumerState<_AddTracksPickerSheet> createState() =>
      _AddTracksPickerSheetState();
}

class _AddTracksPickerSheetState extends ConsumerState<_AddTracksPickerSheet> {
  final Set<int> _selectedIds = {};
  String _filter = '';
  List<Track>? _lastSource;
  String? _lastFilter;
  List<Track> _cachedFiltered = const [];

  void _toggleTrack(int trackId) {
    setState(() {
      if (!_selectedIds.remove(trackId)) {
        _selectedIds.add(trackId);
      }
    });
  }

  List<Track> _filteredTracks(List<Track> source) {
    if (identical(source, _lastSource) && _filter == _lastFilter) {
      return _cachedFiltered;
    }
    _lastSource = source;
    _lastFilter = _filter;
    _cachedFiltered = _filter.isEmpty
        ? source
        : [
            for (final track in source)
              if (track.displayTitle.toLowerCase().contains(_filter)) track,
          ];
    return _cachedFiltered;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    final ambientDirection = Directionality.of(context);
    final orderedTracksAsync = ref.watch(_recentlyAddedLibraryTracksProvider);
    final durationStyle = textTheme.labelSmall
        ?.merge(NyroTheme.tabularStyle)
        .copyWith(color: tokens.inkMuted);
    final mutedBodyStyle = textTheme.bodySmall?.copyWith(
      color: tokens.inkMuted,
    );

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                NyroSpacing.md,
                NyroSpacing.xs,
                NyroSpacing.md,
                NyroSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Add tracks from library',
                      style: textTheme.titleMedium,
                    ),
                  ),
                  FilledButton(
                    onPressed: _selectedIds.isEmpty
                        ? null
                        : () => Navigator.pop(context, _selectedIds.toList()),
                    child: Text(
                      _selectedIds.isEmpty
                          ? 'Add'
                          : 'Add (${_selectedIds.length})',
                      style: NyroTheme.tabularStyle,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                NyroSpacing.md,
                0,
                NyroSpacing.md,
                NyroSpacing.sm,
              ),
              child: TextField(
                textDirection: resolveTextDirection(
                  _filter,
                  fallback: ambientDirection,
                ),
                onChanged: (value) =>
                    setState(() => _filter = value.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Filter tracks',
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                ),
              ),
            ),
            const Divider(),
            Expanded(
              child: orderedTracksAsync.when(
                loading: () => const TrackListSkeleton(itemCount: 6),
                error: (_, _) => EmptyStateView(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load library tracks',
                  message: 'NYRO could not read your library. Retry to load your tracks.',
                  primaryActionLabel: 'Retry',
                  onPrimaryAction: () => ref.invalidate(libraryTracksProvider),
                  isError: true,
                ),
                data: (orderedTracks) {
                  final filtered = _filteredTracks(orderedTracks);
                  if (filtered.isEmpty) {
                    return const Center(child: Text('No tracks available.'));
                  }

                  return ListView.builder(
                    itemCount: filtered.length,
                    scrollCacheExtent: const ScrollCacheExtent.pixels(500),
                    itemBuilder: (context, index) {
                      final track = filtered[index];
                      final alreadyIn = widget.existingTrackIds.contains(
                        track.id,
                      );
                      final selected = _selectedIds.contains(track.id);
                      final hasDuration = track.hasDuration;

                      final subtitleWidget = (!hasDuration && !alreadyIn)
                          ? null
                          : Row(
                              children: [
                                if (hasDuration)
                                  Flexible(
                                    fit: FlexFit.loose,
                                    child: Text(
                                      formatDurationMs(track.durationMs),
                                      textDirection: TextDirection.ltr,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: durationStyle,
                                    ),
                                  ),
                                if (hasDuration && alreadyIn)
                                  Text(' · ', style: mutedBodyStyle),
                                if (alreadyIn)
                                  Flexible(
                                    child: Text(
                                      'Already added',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: mutedBodyStyle,
                                    ),
                                  ),
                              ],
                            );

                      return ListTile(
                        key: ValueKey(track.id),
                        enabled: !alreadyIn,
                        leading: Checkbox(
                          value: alreadyIn || selected,
                          onChanged: alreadyIn
                              ? null
                              : (_) => _toggleTrack(track.id),
                        ),
                        title: Text(
                          track.displayTitle,
                          textDirection: resolveTextDirection(
                            track.displayTitle,
                            fallback: ambientDirection,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: alreadyIn
                                ? tokens.inkMuted
                                : tokens.inkPrimary,
                          ),
                        ),
                        subtitle: subtitleWidget,
                        onTap: alreadyIn ? null : () => _toggleTrack(track.id),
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
