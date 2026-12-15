import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/nyro_theme.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_direction_utils.dart';
import '../../../shared/widgets/artwork_thumbnail.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/nyro_motion.dart';
import '../../../shared/widgets/nyro_skeleton.dart';
import '../../../shared/widgets/playlist_dialogs.dart';
import '../domain/playlist.dart';

class PlaylistsScreen extends ConsumerWidget {
  const PlaylistsScreen({super.key});

  Future<void> _createPlaylist(BuildContext context, WidgetRef ref) async {
    final created = await showCreatePlaylistDialog(context: context, ref: ref);
    if (created != null && context.mounted) {
      context.push('/playlists/${created.id}');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final playlistsAsync = ref.watch(playlistsProvider);

    return Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        titleSpacing: NyroSpacing.md,
        title: const Text('Playlists'),
        actions: [
          IconButton(
            tooltip: 'Create playlist',
            onPressed: () => _createPlaylist(context, ref),
            icon: const Icon(Icons.add_rounded, size: 26),
          ),
        ],
      ),
      body: playlistsAsync.when(
        loading: () => const PlaylistListSkeleton(),
        error: (_, _) => const EmptyStateView(
          icon: Icons.error_outline_rounded,
          title: 'Could not load playlists',
          message: 'Local playlist storage could not be read.',
          isError: true,
        ),
        data: (playlists) {
          if (playlists.isEmpty) {
            return EmptyStateView(
              icon: Icons.queue_music_rounded,
              title: 'No playlists yet',
              message: 'Create personal playlists with their own independent track order. Reordering a playlist never changes your Library.',
              primaryActionLabel: 'Create playlist',
              onPrimaryAction: () => _createPlaylist(context, ref),
            );
          }

          final lead = playlists.first;
          final rest = playlists.length > 1
              ? playlists.sublist(1)
              : const <PlaylistSummary>[];

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  NyroSpacing.md,
                  NyroSpacing.xs,
                  NyroSpacing.md,
                  NyroSpacing.md,
                ),
                sliver: SliverToBoxAdapter(
                  child: _FeaturedPlaylistCard(summary: lead),
                ),
              ),
              if (rest.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    NyroSpacing.md,
                    0,
                    NyroSpacing.md,
                    NyroLayout.listBottomClearance,
                  ),
                  sliver: SliverList.separated(
                    itemCount: rest.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: 68,
                      color: tokens.hairlineFaint,
                    ),
                    itemBuilder: (context, index) {
                      return _PlaylistListRow(summary: rest[index]);
                    },
                  ),
                )
              else
                const SliverToBoxAdapter(
                  child: SizedBox(height: NyroLayout.listBottomClearance),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _FeaturedPlaylistCard extends ConsumerWidget {
  const _FeaturedPlaylistCard({required this.summary});

  final PlaylistSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    final playlist = summary.playlist;
    final durationLabel = summary.totalDurationMs > 0
        ? ' · ${formatDurationMs(summary.totalDurationMs)}'
        : '';

    return NyroPressScale(
      pressedScale: 0.985,
      child: Material(
        color: tokens.deck,
        borderRadius: BorderRadius.circular(tokens.radiusLg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/playlists/${playlist.id}'),
          splashColor: tokens.accentTint,
          highlightColor: tokens.surfaceHighlight,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.radiusLg),
              border: Border.all(color: tokens.hairlineStrong),
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: [
                  tokens.accentStrong.withValues(alpha: 0.10),
                  tokens.deck,
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                NyroSpacing.md,
                NyroSpacing.md,
                NyroSpacing.xs,
                NyroSpacing.md,
              ),
              child: Row(
                children: [
                  ArtworkThumbnail(
                    contentUri: summary.coverContentUri,
                    albumId: summary.coverAlbumId,
                    size: 76,
                    borderRadius: tokens.radiusMd,
                  ),
                  const SizedBox(width: NyroSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          playlist.name,
                          textDirection: resolveTextDirection(
                            playlist.name,
                            fallback: Directionality.of(context),
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${formatTrackCount(summary.trackCount)}$durationLabel',
                          style: textTheme.bodySmall
                              ?.merge(NyroTheme.tabularStyle)
                              .copyWith(color: tokens.inkSecondary),
                        ),
                      ],
                    ),
                  ),
                  _PlaylistMenuButton(playlist: playlist),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaylistListRow extends ConsumerWidget {
  const _PlaylistListRow({required this.summary});

  final PlaylistSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    final playlist = summary.playlist;
    final durationLabel = summary.totalDurationMs > 0
        ? ' · ${formatDurationMs(summary.totalDurationMs)}'
        : '';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push('/playlists/${playlist.id}'),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        splashColor: tokens.accentTint,
        highlightColor: tokens.surfaceHighlight,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            0,
            NyroSpacing.sm,
            0,
            NyroSpacing.sm,
          ),
          child: Row(
            children: [
              ArtworkThumbnail(
                contentUri: summary.coverContentUri,
                albumId: summary.coverAlbumId,
                size: 56,
                borderRadius: tokens.radiusSm,
              ),
              const SizedBox(width: NyroSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      playlist.name,
                      textDirection: resolveTextDirection(
                        playlist.name,
                        fallback: Directionality.of(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatTrackCount(summary.trackCount)}$durationLabel',
                      style: textTheme.bodySmall
                          ?.merge(NyroTheme.tabularStyle)
                          .copyWith(color: tokens.inkMuted),
                    ),
                  ],
                ),
              ),
              _PlaylistMenuButton(playlist: playlist),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlaylistMenuButton extends ConsumerWidget {
  const _PlaylistMenuButton({required this.playlist});

  final Playlist playlist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    return PopupMenuButton<String>(
      tooltip: 'Playlist options',
      icon: Icon(Icons.more_vert_rounded, color: tokens.inkSecondary),
      onSelected: (action) async {
        if (action == 'rename') {
          await showRenamePlaylistDialog(
            context: context,
            ref: ref,
            playlist: playlist,
          );
        } else if (action == 'delete') {
          await showDeletePlaylistDialog(
            context: context,
            ref: ref,
            playlist: playlist,
          );
        }
      },
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: 'rename',
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18),
              SizedBox(width: 10),
              Text('Rename'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline_rounded, size: 18, color: tokens.error),
              const SizedBox(width: 10),
              Text('Delete', style: TextStyle(color: tokens.error)),
            ],
          ),
        ),
      ],
    );
  }
}
