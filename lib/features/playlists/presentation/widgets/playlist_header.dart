import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/text_direction_utils.dart';
import '../../../../shared/widgets/artwork_thumbnail.dart';
import '../../../library/domain/track.dart';

class PlaylistHeader extends StatelessWidget {
  const PlaylistHeader({
    super.key,
    required this.playlistName,
    required this.trackCount,
    required this.totalDurationMs,
    required this.coverTrack,
    required this.onPlay,
    required this.onShuffle,
  });

  final String playlistName;
  final int trackCount;
  final int totalDurationMs;
  final Track? coverTrack;
  final VoidCallback? onPlay;
  final VoidCallback? onShuffle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tokens.accentStrong.withValues(alpha: 0.08), tokens.canvas],
        ),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          NyroSpacing.md,
          NyroSpacing.xs,
          NyroSpacing.md,
          NyroSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ArtworkThumbnail(
              contentUri: coverTrack?.contentUri,
              albumId: coverTrack?.albumId,
              size: 80,
              borderRadius: tokens.radiusMd,
            ),
            const SizedBox(width: NyroSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    playlistName,
                    textDirection: resolveTextDirection(
                      playlistName,
                      fallback: Directionality.of(context),
                    ),
                    style: textTheme.titleLarge,
                  ),
                  const SizedBox(height: NyroSpacing.xxs),
                  Text(
                    formatPlaylistSubtitle(trackCount, totalDurationMs),
                    style: textTheme.bodyMedium
                        ?.merge(NyroTheme.tabularStyle)
                        .copyWith(color: tokens.inkSecondary),
                  ),
                  const SizedBox(height: NyroSpacing.sm),
                  Wrap(
                    spacing: NyroSpacing.xs,
                    runSpacing: NyroSpacing.xs,
                    children: [
                      FilledButton.icon(
                        onPressed: onPlay,
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        label: const Text('Play'),
                      ),
                      OutlinedButton.icon(
                        onPressed: onShuffle,
                        icon: const Icon(Icons.shuffle_rounded, size: 18),
                        label: const Text('Shuffle'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PlaylistReorderBanner extends StatelessWidget {
  const PlaylistReorderBanner({
    super.key,
    required this.playlistName,
    required this.onDone,
  });

  final String playlistName;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.accentTint,
        border: Border(bottom: BorderSide(color: tokens.accentBorder)),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(
        NyroSpacing.md,
        NyroSpacing.xxs,
        NyroSpacing.xs,
        NyroSpacing.xxs,
      ),
      child: Row(
        children: [
          Icon(
            Icons.drag_indicator_rounded,
            size: 18,
            color: tokens.accentSoft,
          ),
          const SizedBox(width: NyroSpacing.xs),
          Expanded(
            child: Text(
              'Reordering “$playlistName” only. Library and other playlists stay unchanged.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tokens.inkPrimary),
            ),
          ),
          TextButton(onPressed: onDone, child: const Text('Done')),
        ],
      ),
    );
  }
}
