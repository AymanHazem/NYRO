import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/nyro_theme.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_direction_utils.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/nyro_skeleton.dart';
import '../../../shared/widgets/nyro_track_list.dart';
import '../../../shared/widgets/track_actions_sheet.dart';
import '../../library/domain/track.dart';
import '../../player/domain/playback_context.dart';

enum _SearchScope {
  all('All'),
  title('Titles'),
  artist('Artists'),
  album('Albums');

  const _SearchScope(this.label);
  final String label;
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _debouncedQuery = '';
  _SearchScope _scope = _SearchScope.all;
  List<Track>? _lastRawResults;
  _SearchScope? _lastScope;
  String? _lastFilterQuery;
  List<Track> _cachedScopedResults = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(AppConstants.searchDebounce, () {
      if (mounted) {
        setState(() => _debouncedQuery = value.trim());
      }
    });
  }

  void _onQuerySubmitted(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (_debouncedQuery != trimmed) {
      setState(() => _debouncedQuery = trimmed);
    }
  }

  void _clearQuery() {
    _debounce?.cancel();
    _controller.clear();
    if (_debouncedQuery.isNotEmpty) {
      setState(() => _debouncedQuery = '');
    }
  }

  List<Track> _filterByScope(List<Track> tracks, String query) {
    if (identical(tracks, _lastRawResults) &&
        _scope == _lastScope &&
        query == _lastFilterQuery) {
      return _cachedScopedResults;
    }
    _lastRawResults = tracks;
    _lastScope = _scope;
    _lastFilterQuery = query;
    if (query.isEmpty || _scope == _SearchScope.all) {
      return _cachedScopedResults = tracks;
    }
    final lower = query.toLowerCase();
    return _cachedScopedResults = tracks.where((t) {
      return switch (_scope) {
        _SearchScope.title => (t.title ?? '').toLowerCase().contains(lower),
        _SearchScope.artist => (t.artist ?? '').toLowerCase().contains(lower),
        _SearchScope.album => (t.album ?? '').toLowerCase().contains(lower),
        _SearchScope.all => true,
      };
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final activePlayback = ref.watch(activePlaybackTrackProvider);
    final searchAsync = _debouncedQuery.isEmpty
        ? null
        : ref.watch(searchTracksProvider(_debouncedQuery));

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsetsDirectional.only(end: NyroSpacing.md),
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (context, value, _) {
              return TextField(
                controller: _controller,
                autofocus: true,
                textDirection: resolveTextDirection(
                  value.text,
                  fallback: Directionality.of(context),
                ),
                onChanged: _onQueryChanged,
                onSubmitted: _onQuerySubmitted,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search tracks, artists, albums',
                  isDense: true,
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: tokens.inkMuted,
                  ),
                  suffixIcon: value.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          onPressed: _clearQuery,
                          icon: const Icon(Icons.close_rounded, size: 20),
                        )
                      : null,
                ),
              );
            },
          ),
        ),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: NyroSpacing.md,
              vertical: NyroSpacing.xs,
            ),
            child: Row(
              children: [
                for (final scope in _SearchScope.values) ...[
                  ChoiceChip(
                    label: Text(scope.label),
                    selected: _scope == scope,
                    onSelected: (_) => setState(() => _scope = scope),
                  ),
                  const SizedBox(width: NyroSpacing.xs),
                ],
              ],
            ),
          ),
          Expanded(
            child: searchAsync == null
                ? const EmptyStateView(
                    icon: Icons.search_rounded,
                    title: 'Search your local library',
                    message: 'Type a track title, artist name, or album. Everything is searched offline on your device.',
                  )
                : searchAsync.when(
                    loading: () => const TrackListSkeleton(itemCount: 5),
                    error: (_, _) => EmptyStateView(
                      icon: Icons.error_outline_rounded,
                      title: 'Search failed',
                      message: 'NYRO could not query your local library.',
                      primaryActionLabel: 'Clear search',
                      onPrimaryAction: _clearQuery,
                      isError: true,
                    ),
                    data: (rawResults) {
                      final results = _filterByScope(
                        rawResults,
                        _debouncedQuery,
                      );
                      if (results.isEmpty) {
                        return EmptyStateView(
                          icon: Icons.search_off_rounded,
                          title: 'No matching tracks',
                          message:
                              'No local audio matched “$_debouncedQuery”. Try another keyword or clear your filter.',
                          primaryActionLabel: 'Clear search',
                          onPrimaryAction: _clearQuery,
                        );
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              NyroSpacing.md,
                              NyroSpacing.xs,
                              NyroSpacing.md,
                              NyroSpacing.xs,
                            ),
                            child: Text(
                              '${formatTrackCount(results.length)} found',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.merge(NyroTheme.tabularStyle)
                                  .copyWith(color: tokens.inkMuted),
                            ),
                          ),
                          Expanded(
                            child: NyroTrackList(
                              tracks: results,
                              keyPrefix: 'search',
                              currentTrackId: activePlayback.trackId,
                              isPlaying: activePlayback.isPlaying,
                              padding: const EdgeInsets.only(
                                bottom: NyroLayout.listBottomClearance,
                              ),
                              onTrackTap: (track) {
                                if (activePlayback.trackId == track.id) {
                                  context.push('/player');
                                  return;
                                }
                                ref
                                    .read(playbackHandlerProvider)
                                    .playFromSource(
                                      sourceTracks: results,
                                      startTrackId: track.id,
                                      context: PlaybackContext.search(
                                        query: _debouncedQuery,
                                      ),
                                    );
                              },
                              onTrackMorePressed: (track) =>
                                  showTrackActionsSheet(
                                    context: context,
                                    ref: ref,
                                    track: track,
                                  ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
