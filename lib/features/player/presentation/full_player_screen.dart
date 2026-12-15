import 'package:flutter/physics.dart' show SpringDescription, SpringSimulation;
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
    final needsScroll =
        usableHeight < 600 ||
        textScale > 1.15 ||
        (snapshot.error != null && usableHeight < 760);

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
                  final isCompact =
                      constraints.maxHeight < 600 ||
                      textScale > 1.15 ||
                      (snapshot.error != null && constraints.maxHeight < 760);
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
                                child: TextButton.icon(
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
                    SizedBox(
                      height: isCompact ? NyroSpacing.sm : NyroSpacing.md,
                    ),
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

class _SwipeToDismissPlayer extends StatefulWidget {
  const _SwipeToDismissPlayer({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  State<_SwipeToDismissPlayer> createState() => _SwipeToDismissPlayerState();
}

class _SwipeToDismissPlayerState extends State<_SwipeToDismissPlayer>
    with SingleTickerProviderStateMixin {
  static const SpringDescription _snapSpring = SpringDescription(
    mass: 1.0,
    stiffness: 320.0,
    damping: 28.0,
  );

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController.unbounded(vsync: this, value: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  NyroPlayerRoute? get _playerRoute {
    final route = ModalRoute.of(context);
    return route is NyroPlayerRoute ? route : null;
  }

  void _popPlayer() {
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

  void _onDragStart(DragStartDetails details) {
    final route = _playerRoute;
    if (route != null) {
      route.startInteractiveDismiss();
      return;
    }
    _controller.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final route = _playerRoute;
    if (route != null) {
      route.updateInteractiveDismiss(details.delta.dy, screenHeight);
      return;
    }
    final next = (_controller.value + details.delta.dy).clamp(
      0.0,
      screenHeight,
    );
    _controller.value = next;
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final route = _playerRoute;
    if (route != null) {
      route.endInteractiveDismiss(
        velocityPxPerSec: velocity,
        screenHeight: screenHeight,
        disableAnimations: MediaQuery.disableAnimationsOf(context),
        onDismiss: _popPlayer,
      );
      return;
    }

    final shouldDismiss =
        velocity > 450.0 || _controller.value > screenHeight * 0.22;

    if (shouldDismiss) {
      HapticFeedback.selectionClick();
      if (Navigator.maybeOf(context)?.canPop() ?? false) {
        _popPlayer();
        return;
      }
    }

    _snapBack(velocity);
  }

  void _onDragCancel() {
    final route = _playerRoute;
    if (route != null) {
      route.endInteractiveDismiss(
        velocityPxPerSec: 0.0,
        screenHeight: MediaQuery.sizeOf(context).height,
        disableAnimations: MediaQuery.disableAnimationsOf(context),
        onDismiss: _popPlayer,
      );
      return;
    }
    _snapBack(0.0);
  }

  void _snapBack(double velocity) {
    if (_controller.value <= 0.0) {
      _controller.value = 0.0;
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.animateTo(
        0.0,
        duration: NyroDurations.instant,
        curve: NyroMotion.smoothOut,
      );
      return;
    }
    _controller.animateWith(
      SpringSimulation(_snapSpring, _controller.value, 0.0, velocity),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: widget.enabled ? _onDragStart : null,
      onVerticalDragUpdate: widget.enabled ? _onDragUpdate : null,
      onVerticalDragEnd: widget.enabled ? _onDragEnd : null,
      onVerticalDragCancel: widget.enabled ? _onDragCancel : null,
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final screenHeight = MediaQuery.sizeOf(context).height;
          final dy = _controller.value.clamp(0.0, screenHeight);
          final progress = screenHeight > 0
              ? (dy / screenHeight).clamp(0.0, 1.0)
              : 0.0;
          final scrimAlpha = (1.0 - progress * 0.85).clamp(0.0, 1.0);

          return Stack(
            children: [
              if (dy > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: context.nyro.canvas.withValues(alpha: scrimAlpha),
                    ),
                  ),
                ),
              Transform.translate(offset: Offset(0, dy), child: child),
            ],
          );
        },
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
