import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/nyro_theme.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_direction_utils.dart';
import '../../../shared/widgets/artwork_thumbnail.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/nyro_feedback.dart';
import '../../../shared/widgets/nyro_motion.dart';
import '../../../shared/widgets/nyro_transport_controls.dart';
import '../../../shared/widgets/track_actions_sheet.dart';
import '../../library/domain/track.dart';
import '../../playlists/presentation/playlist_controller.dart';
import '../domain/playback_context.dart';
import 'queue_sheet.dart';
import 'widgets/seek_progress_section.dart';
import 'widgets/speed_picker_sheet.dart';

class FullPlayerScreen extends ConsumerWidget {
  const FullPlayerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final snapshot = ref.watch(playbackSnapshotProvider).value;
    final track = snapshot?.currentTrack;
    final handler = ref.read(playbackHandlerProvider);

    if (snapshot == null || track == null) {
      return Scaffold(
        backgroundColor: tokens.canvas,
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close player',
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
            onPressed: () => context.pop(),
          ),
          title: const Text('Now Playing'),
        ),
        body: EmptyStateView(
          icon: Icons.headphones_rounded,
          title: 'Nothing playing yet',
          message: 'Pick a track from your Library or a Playlist to start listening.',
          primaryActionLabel: 'Back to Library',
          onPrimaryAction: () => context.pop(),
        ),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final contextLabel = snapshot.queue.context.displayLabel;
    final hasCustomSpeed = !AppConstants.isDefaultPlaybackSpeed(snapshot.speed);

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Stack(
        children: [
          Positioned(
            top: -70,
            left: -50,
            right: -50,
            height: 440,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0, -0.05),
                    radius: 0.85,
                    colors: [
                      tokens.accentStrong.withValues(alpha: 0.17),
                      tokens.accentStrong.withValues(alpha: 0.04),
                      tokens.canvas.withValues(alpha: 0.0),
                    ],
                    stops: const [0.0, 0.52, 1.0],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxHeight < 600;
                final maxArtByWidth = (constraints.maxWidth - 64).clamp(
                  172.0,
                  348.0,
                );
                final maxArtByHeight = (constraints.maxHeight * 0.42).clamp(
                  168.0,
                  348.0,
                );
                final artDimension = maxArtByWidth < maxArtByHeight
                    ? maxArtByWidth
                    : maxArtByHeight;

                final header = Row(
                  children: [
                    IconButton(
                      tooltip: 'Minimize player',
                      icon: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 30,
                      ),
                      onPressed: () => context.pop(),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Playing from',
                            style: textTheme.labelSmall?.copyWith(
                              color: tokens.inkMuted,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            contextLabel,
                            textDirection: resolveTextDirection(
                              contextLabel,
                              fallback: Directionality.of(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelLarge?.copyWith(
                              color: tokens.inkPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Track options',
                      icon: const Icon(Icons.more_vert_rounded),
                      onPressed: () => showTrackActionsSheet(
                        context: context,
                        ref: ref,
                        track: track,
                      ),
                    ),
                  ],
                );

                final artworkStage = Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(tokens.radiusXl),
                      boxShadow: tokens.artworkShadow,
                    ),
                    child: Hero(
                      tag: nyroActiveArtworkHeroTag,
                      createRectTween: nyroArtworkHeroRectTween,
                      child: ArtworkThumbnail(
                        contentUri: track.contentUri,
                        albumId: track.albumId,
                        size: artDimension,
                        borderRadius: tokens.radiusXl,
                        decodeSize: 512,
                        isActive: snapshot.isPlaying,
                      ),
                    ),
                  ),
                );

                final titleRow = Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        track.displayTitle,
                        textDirection: resolveTextDirection(
                          track.displayTitle,
                          fallback: Directionality.of(context),
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.headlineMedium?.copyWith(
                          color: tokens.inkPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: NyroSpacing.xs),
                    _FavoriteToggleButton(track: track),
                  ],
                );

                final seekSection = SeekProgressSection(
                  trackId: track.id,
                  duration: snapshot.effectiveDuration,
                  onSeek: handler.seek,
                );

                final transportRow = Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _ModeToggleButton(
                        icon: Icons.shuffle_rounded,
                        active: snapshot.isShuffled,
                        tooltip: snapshot.isShuffled
                            ? 'Shuffle on'
                            : 'Shuffle off',
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          handler.toggleShuffle();
                        },
                      ),
                      NyroSkipButton(
                        glyph: NyroTransportGlyph.previous,
                        tooltip: 'Previous track',
                        onPressed: snapshot.queue.hasPrevious
                            ? () {
                                HapticFeedback.selectionClick();
                                handler.skipToPrevious();
                              }
                            : null,
                      ),
                      NyroPlayPauseButton(
                        isPlaying: snapshot.isPlaying,
                        isBuffering: snapshot.isBuffering,
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          handler.togglePlayPause();
                        },
                      ),
                      NyroSkipButton(
                        glyph: NyroTransportGlyph.next,
                        tooltip: 'Next track',
                        onPressed: snapshot.queue.hasNext
                            ? () {
                                HapticFeedback.selectionClick();
                                handler.skipToNext();
                              }
                            : null,
                      ),
                      _ModeToggleButton(
                        icon: snapshot.repeatMode == PlaybackRepeatMode.one
                            ? Icons.repeat_one_rounded
                            : Icons.repeat_rounded,
                        active: snapshot.repeatMode != PlaybackRepeatMode.off,
                        tooltip: snapshot.repeatMode.label,
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          handler.cycleRepeatMode();
                        },
                      ),
                    ],
                  ),
                );

                final utilityConsole = DecoratedBox(
                  decoration: BoxDecoration(
                    color: tokens.deck,
                    borderRadius: BorderRadius.circular(tokens.radiusLg),
                    border: Border.all(color: tokens.hairline),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: NyroSpacing.xs,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () => showSpeedPickerSheet(
                            context: context,
                            currentSpeed: snapshot.speed,
                            onChanged: handler.setPlaybackSpeed,
                          ),
                          icon: Icon(
                            Icons.speed_rounded,
                            size: 18,
                            color: hasCustomSpeed
                                ? tokens.accentSoft
                                : tokens.inkSecondary,
                          ),
                          label: Text(
                            formatSpeed(snapshot.speed),
                            textDirection: TextDirection.ltr,
                            style: NyroTheme.tabularStyle.copyWith(
                              fontWeight: FontWeight.w600,
                              color: hasCustomSpeed
                                  ? tokens.accentSoft
                                  : tokens.inkPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Add to playlist',
                          onPressed: () => showAddToPlaylistSheet(
                            context: context,
                            trackIds: [track.id],
                          ),
                          icon: Icon(
                            Icons.playlist_add_rounded,
                            color: tokens.inkSecondary,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => showQueueSheet(context),
                          icon: Icon(
                            Icons.queue_music_rounded,
                            size: 18,
                            color: tokens.inkSecondary,
                          ),
                          label: Text(
                            '${snapshot.queue.currentIndex + 1}/${snapshot.queue.length}',
                            textDirection: TextDirection.ltr,
                            style: NyroTheme.tabularStyle.copyWith(
                              fontWeight: FontWeight.w600,
                              color: tokens.inkPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );

                final errorSection = snapshot.error != null
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: NyroSpacing.md),
                        child: NyroErrorBanner(
                          message: snapshot.error!.message,
                          onDismiss: handler.dismissError,
                          actions: [
                            TextButton(
                              onPressed: handler.retryCurrentTrack,
                              child: const Text('Retry'),
                            ),
                            if (snapshot.queue.hasNext)
                              TextButton(
                                onPressed: handler.skipToNext,
                                child: const Text('Skip next'),
                              ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink();

                final bodyChildren = <Widget>[
                  header,
                  isCompact
                      ? const SizedBox(height: NyroSpacing.md)
                      : const Spacer(flex: 2),
                  artworkStage,
                  isCompact
                      ? const SizedBox(height: NyroSpacing.lg)
                      : const Spacer(flex: 2),
                  errorSection,
                  titleRow,
                  SizedBox(height: isCompact ? NyroSpacing.md : NyroSpacing.lg),
                  seekSection,
                  SizedBox(height: isCompact ? NyroSpacing.sm : NyroSpacing.md),
                  transportRow,
                  SizedBox(height: isCompact ? NyroSpacing.md : NyroSpacing.lg),
                  utilityConsole,
                  isCompact
                      ? const SizedBox(height: NyroSpacing.md)
                      : const Spacer(),
                ];

                const padding = EdgeInsets.symmetric(
                  horizontal: NyroSpacing.lg,
                  vertical: NyroSpacing.xs,
                );
                final column = Column(children: bodyChildren);
                return isCompact
                    ? SingleChildScrollView(padding: padding, child: column)
                    : Padding(padding: padding, child: column);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _FavoriteToggleButton extends ConsumerWidget {
  const _FavoriteToggleButton({required this.track});

  final Track track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final isFavorite = ref.watch(
      favoriteTrackIdsProvider.select(
        (ids) => ids.value?.contains(track.id) ?? false,
      ),
    );

    return NyroPressScale(
      pressedScale: 0.88,
      child: IconButton(
        tooltip: isFavorite ? 'Remove from Favorites' : 'Add to Favorites',
        onPressed: () async {
          HapticFeedback.selectionClick();
          final added = await ref
              .read(playlistCommandsProvider)
              .toggleFavorite(track.id);
          if (context.mounted) {
            showNyroSnackBar(
              context,
              added
                  ? 'Added "${track.displayTitle}" to Favorites'
                  : 'Removed "${track.displayTitle}" from Favorites',
            );
          }
        },
        icon: Icon(
          isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          size: 24,
          color: isFavorite ? tokens.accent : tokens.inkSecondary,
        ),
      ),
    );
  }
}

class _ModeToggleButton extends StatelessWidget {
  const _ModeToggleButton({
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      toggled: active,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 21,
              color: active ? tokens.accentSoft : tokens.inkSecondary,
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: disableAnimations ? Duration.zero : NyroDurations.fast,
              curve: NyroMotion.snappy,
              width: active ? 14 : 0,
              height: 2.5,
              decoration: BoxDecoration(
                color: tokens.accent,
                borderRadius: BorderRadius.circular(NyroRadius.pill),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
