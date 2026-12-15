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
import '../../../shared/widgets/nyro_skeleton.dart';
import '../../../shared/widgets/playlist_dialogs.dart';
import '../domain/playlist.dart';
import 'widgets/playlist_menu_button.dart';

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
        error: (_, _) => EmptyStateView(
          icon: Icons.error_outline_rounded,
          title: 'Could not load playlists',
          message: 'Local playlist storage could not be read. Retry to reload your playlists.',
          primaryActionLabel: 'Retry',
          onPrimaryAction: () => ref.invalidate(playlistsProvider),
          isError: true,
        ),
        data: (playlists) {
          if (playlists.isEmpty) {
            return EmptyStateView(
              icon: Icons.queue_music_rounded,
              title: 'No playlists yet',
              message: 'Create personal playlists with their own independent track order. Reordering a playlist never changes your library.',
              primaryActionLabel: 'Create playlist',
              onPrimaryAction: () => _createPlaylist(context, ref),
            );
          }

          final lead = playlists.first;
          final remainingCount = playlists.length - 1;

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
                  child: _FeaturedPlaylistCard(
                    key: ValueKey(lead.playlist.id),
                    summary: lead,
                  ),
                ),
              ),
              if (remainingCount > 0)
                SliverPadding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    NyroSpacing.md,
                    0,
                    NyroSpacing.md,
                    NyroLayout.listBottomClearance,
                  ),
                  sliver: SliverList.separated(
                    itemCount: remainingCount,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: 68,
                      color: tokens.hairlineFaint,
                    ),
                    itemBuilder: (context, index) {
                      final summary = playlists[index + 1];
                      return _PlaylistListRow(
                        key: ValueKey(summary.playlist.id),
                        summary: summary,
                      );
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

class _FeaturedPlaylistCard extends StatelessWidget {
  const _FeaturedPlaylistCard({super.key, required this.summary});

  final PlaylistSummary summary;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: tokens.deck,
      borderRadius: BorderRadius.circular(tokens.radiusLg),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/playlists/${summary.playlist.id}'),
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
            child: _PlaylistRowContent(
              summary: summary,
              artworkSize: 76,
              artworkRadius: tokens.radiusSm,
              gap: NyroSpacing.md,
              titleStyle: textTheme.titleLarge,
              titleMaxLines: 2,
              subtitleGap: 6,
              subtitleColor: tokens.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaylistListRow extends StatelessWidget {
  const _PlaylistListRow({super.key, required this.summary});

  final PlaylistSummary summary;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => context.push('/playlists/${summary.playlist.id}'),
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        splashColor: tokens.accentTint,
        highlightColor: tokens.surfaceHighlight,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            vertical: NyroSpacing.sm,
          ),
          child: _PlaylistRowContent(
            summary: summary,
            artworkSize: 56,
            artworkRadius: tokens.radiusSm,
            gap: NyroSpacing.sm,
            titleStyle: textTheme.titleMedium,
            titleMaxLines: 1,
            subtitleGap: 4,
            subtitleColor: tokens.inkMuted,
          ),
        ),
      ),
    );
  }
}

class _PlaylistRowContent extends StatelessWidget {
  const _PlaylistRowContent({
    required this.summary,
    required this.artworkSize,
    required this.artworkRadius,
    required this.gap,
    required this.titleStyle,
    required this.titleMaxLines,
    required this.subtitleGap,
    required this.subtitleColor,
  });

  final PlaylistSummary summary;
  final double artworkSize;
  final double artworkRadius;
  final double gap;
  final TextStyle? titleStyle;
  final int titleMaxLines;
  final double subtitleGap;
  final Color subtitleColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    final playlist = summary.playlist;

    return Row(
      children: [
        ArtworkThumbnail(
          contentUri: summary.coverContentUri,
          albumId: summary.coverAlbumId,
          size: artworkSize,
          borderRadius: artworkRadius,
        ),
        SizedBox(width: gap),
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
                maxLines: titleMaxLines,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
              SizedBox(height: subtitleGap),
              Text(
                formatPlaylistSubtitle(
                  summary.trackCount,
                  summary.totalDurationMs,
                ),
                style: textTheme.bodySmall
                    ?.merge(NyroTheme.tabularStyle)
                    .copyWith(color: subtitleColor),
              ),
            ],
          ),
        ),
        PlaylistMenuButton(playlist: playlist, iconColor: tokens.inkSecondary),
      ],
    );
  }
}
