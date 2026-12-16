import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_router.dart';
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
import 'widgets/speed_fader_popover.dart';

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
          title: const Text('Now playing'),
        ),
        body: EmptyStateView(
          icon: Icons.headphones_rounded,
          title: 'Nothing playing yet',
          message: 'Pick a track from your library or a playlist to start listening.',
          primaryActionLabel: 'Back to library',
          onPrimaryAction: () => context.pop(),
        ),
      );
    }

    final textTheme = Theme.of(context).textTheme;
    final contextLabel = snapshot.queue.context.displayLabel;
    final hasCustomSpeed = !AppConstants.isDefaultPlaybackSpeed(snapshot.speed);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final usableHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.paddingOf(context).vertical;
    final hasError = snapshot.error != null;
    final needsScroll = _isCompactPlayerLayout(
      height: usableHeight,
      textScale: textScale,
      hasError: hasError,
    );

    return _SwipeToDismissPlayer(
      enabled: !needsScroll,
      child: Scaffold(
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
                  final isCompact = _isCompactPlayerLayout(
                    height: constraints.maxHeight,
                    textScale: textScale,
                    hasError: hasError,
                  );
                  final maxArtByWidth = (constraints.maxWidth - 64).clamp(
                    172.0,
                    348.0,
                  );
                  final maxArtByHeight = math
                      .min(
                        constraints.maxHeight * 0.42,
                        constraints.maxHeight - 384.0,
                      )
                      .clamp(156.0, 348.0);
                  final artDimension = math.min(maxArtByWidth, maxArtByHeight);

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
                    child: AnimatedScale(
                      scale: (snapshot.isPlaying || disableAnimations)
                          ? 1.0
                          : 0.94,
                      duration: NyroDurations.normal,
                      curve: NyroMotion.smoothOut,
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
                      if (!track.isExternal)
                        _FavoriteToggleButton(track: track),
                    ],
                  );

                  final seekSection = SeekProgressSection(
                    trackId: track.id,
                    duration: snapshot.effectiveDuration,
                    isPlaying: snapshot.isPlaying,
                    onSeek: handler.seek,
                  );

                  final transportRow = Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        NyroModeToggleButton(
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
                        NyroModeToggleButton(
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

                  final speedLabel = formatSpeed(snapshot.speed);
                  final queueIndexLabel =
                      '${snapshot.queue.currentIndex + 1}/${snapshot.queue.length}';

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
                          Flexible(
                            child: Tooltip(
                              message: 'Playback speed',
                              child: Semantics(
                                label: 'Playback speed, $speedLabel',
                                child: Builder(
                                  builder: (buttonContext) => TextButton.icon(
                                    onPressed: () => showSpeedFaderPopover(
                                      anchorContext: buttonContext,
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
                                    label: ExcludeSemantics(
                                      child: Text(
                                        speedLabel,
                                        textDirection: TextDirection.ltr,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: NyroTheme.tabularStyle.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: hasCustomSpeed
                                              ? tokens.accentSoft
                                              : tokens.inkPrimary,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (!track.isExternal) ...[
                            NyroModeToggleButton(
                              icon: snapshot.resumePositionEnabled
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              active: snapshot.resumePositionEnabled,
                              tooltip: snapshot.resumePositionEnabled
                                  ? 'Resume position on'
                                  : 'Resume where you stopped',
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                handler.toggleResumePosition();
                              },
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
                          ],
                          Flexible(
                            child: Tooltip(
                              message: 'Open queue',
                              child: Semantics(
                                label:
                                    'Open queue, track ${snapshot.queue.currentIndex + 1} of ${snapshot.queue.length}',
                                child: TextButton.icon(
                                  onPressed: () => showQueueSheet(context),
                                  icon: Icon(
                                    Icons.queue_music_rounded,
                                    size: 18,
                                    color: tokens.inkSecondary,
                                  ),
                                  label: ExcludeSemantics(
                                    child: Text(
                                      queueIndexLabel,
                                      textDirection: TextDirection.ltr,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: NyroTheme.tabularStyle.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: tokens.inkPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );

                  final errorSection = NyroCollapsibleBanner(
                    child: snapshot.error != null
                        ? Padding(
                            key: const ValueKey('player_error_banner'),
                            padding: const EdgeInsets.only(
                              bottom: NyroSpacing.md,
                            ),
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
                        : null,
                  );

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
                    SizedBox(
                      height: isCompact ? NyroSpacing.md : NyroSpacing.lg,
                    ),
                    seekSection,
                    const SizedBox(height: NyroSpacing.xs),
                    transportRow,
                    SizedBox(
                      height: isCompact ? NyroSpacing.md : NyroSpacing.lg,
                    ),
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
      ),
    );
  }
}

bool _isCompactPlayerLayout({
  required double height,
  required double textScale,
  required bool hasError,
}) {
  return height < 600 || textScale > 1.15 || (hasError && height < 760);
}

class _SwipeToDismissPlayer extends StatelessWidget {
  const _SwipeToDismissPlayer({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  NyroPlayerRoute? _playerRoute(BuildContext context) {
    final route = ModalRoute.of(context);
    return route is NyroPlayerRoute ? route : null;
  }

  void _popPlayer(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  void _endDismiss(BuildContext context, double velocityPxPerSec) {
    _playerRoute(context)?.endInteractiveDismiss(
      velocityPxPerSec: velocityPxPerSec,
      screenHeight: MediaQuery.sizeOf(context).height,
      disableAnimations: MediaQuery.disableAnimationsOf(context),
      onDismiss: () => _popPlayer(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: enabled
          ? (_) => _playerRoute(context)?.startInteractiveDismiss()
          : null,
      onVerticalDragUpdate: enabled
          ? (details) => _playerRoute(context)?.updateInteractiveDismiss(
              details.delta.dy,
              MediaQuery.sizeOf(context).height,
            )
          : null,
      onVerticalDragEnd: enabled
          ? (details) => _endDismiss(context, details.primaryVelocity ?? 0.0)
          : null,
      onVerticalDragCancel: enabled ? () => _endDismiss(context, 0.0) : null,
      child: child,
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
                  ? 'Added “${track.displayTitle}” to Favorites'
                  : 'Removed “${track.displayTitle}” from Favorites',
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
