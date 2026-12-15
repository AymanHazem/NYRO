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
import '../../../shared/widgets/nyro_motion.dart';
import '../../../shared/widgets/nyro_transport_controls.dart';
import '../../../shared/widgets/track_actions_sheet.dart';
import '../../playlists/presentation/playlist_controller.dart';
import '../domain/playback_context.dart';
import 'queue_sheet.dart';

/// Emotional centerpiece of NYRO: sculpted nocturnal listening stage with
/// Hero artwork flight, zero-IntrinsicHeight layout, and hardware-precision
/// scrubber and transport deck.
class FullPlayerScreen extends ConsumerWidget {
  const FullPlayerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final snapshot = ref.watch(playbackSnapshotProvider).value;
    final track = snapshot?.currentTrack;
    final handler = ref.read(playbackHandlerProvider);
    final favoriteIds =
        ref.watch(favoriteTrackIdsProvider).value ?? const <int>{};
    final isFavorite = track != null && favoriteIds.contains(track.id);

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
    final contextLabel = switch (snapshot.queue.context.type) {
      PlaybackContextType.library => 'Library',
      PlaybackContextType.playlist =>
        snapshot.queue.context.label ?? 'Playlist',
      PlaybackContextType.search => 'Search Results',
    };

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Stack(
        children: [
          // Restrained ambient violet aura behind the artwork stage.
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
                final isCompactHeight = constraints.maxHeight < 600;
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
                    NyroPressScale(
                      pressedScale: 0.88,
                      child: IconButton(
                        tooltip: isFavorite
                            ? 'Remove from Favorites'
                            : 'Add to Favorites',
                        onPressed: () async {
                          HapticFeedback.selectionClick();
                          final added = await ref
                              .read(playlistCommandsProvider)
                              .toggleFavorite(track.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text(
                                    added
                                        ? 'Added "${track.displayTitle}" to Favorites'
                                        : 'Removed "${track.displayTitle}" from Favorites',
                                  ),
                                ),
                              );
                          }
                        },
                        icon: Icon(
                          isFavorite
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 24,
                          color: isFavorite
                              ? tokens.accent
                              : tokens.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                );

                final seekSection = _SeekProgressSection(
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
                          onPressed: () => _showSpeedSheet(
                            context,
                            snapshot.speed,
                            handler.setPlaybackSpeed,
                          ),
                          icon: Icon(
                            Icons.speed_rounded,
                            size: 18,
                            color: snapshot.speed != 1.0
                                ? tokens.accentSoft
                                : tokens.inkSecondary,
                          ),
                          label: Text(
                            formatSpeed(snapshot.speed),
                            textDirection: TextDirection.ltr,
                            style: NyroTheme.tabularStyle.copyWith(
                              fontWeight: FontWeight.w600,
                              color: snapshot.speed != 1.0
                                  ? tokens.accentSoft
                                  : tokens.inkPrimary,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Add to playlist',
                          onPressed: () => showAddToPlaylistSheet(
                            context: context,
                            ref: ref,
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
                        child: _PlaybackErrorBanner(
                          message: snapshot.error!.message,
                          canSkipNext: snapshot.queue.hasNext,
                          onRetry: handler.retryCurrentTrack,
                          onNext: handler.skipToNext,
                          onDismiss: handler.dismissError,
                        ),
                      )
                    : const SizedBox.shrink();

                if (isCompactHeight) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: NyroSpacing.lg,
                      vertical: NyroSpacing.xs,
                    ),
                    child: Column(
                      children: [
                        header,
                        const SizedBox(height: NyroSpacing.md),
                        artworkStage,
                        const SizedBox(height: NyroSpacing.lg),
                        errorSection,
                        titleRow,
                        const SizedBox(height: NyroSpacing.md),
                        seekSection,
                        const SizedBox(height: NyroSpacing.sm),
                        transportRow,
                        const SizedBox(height: NyroSpacing.md),
                        utilityConsole,
                        const SizedBox(height: NyroSpacing.md),
                      ],
                    ),
                  );
                }

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NyroSpacing.lg,
                    vertical: NyroSpacing.xs,
                  ),
                  child: Column(
                    children: [
                      header,
                      const Spacer(flex: 2),
                      artworkStage,
                      const Spacer(flex: 2),
                      errorSection,
                      titleRow,
                      const SizedBox(height: NyroSpacing.lg),
                      seekSection,
                      const SizedBox(height: NyroSpacing.md),
                      transportRow,
                      const SizedBox(height: NyroSpacing.lg),
                      utilityConsole,
                      const Spacer(),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showSpeedSheet(
    BuildContext context,
    double currentSpeed,
    Future<void> Function(double speed) onChanged,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return _SpeedPickerSheet(
          initialSpeed: currentSpeed,
          onChanged: onChanged,
        );
      },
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
      button: true,
      label: tooltip,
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

class _SeekProgressSection extends ConsumerStatefulWidget {
  const _SeekProgressSection({required this.duration, required this.onSeek});

  final Duration duration;
  final Future<void> Function(Duration position) onSeek;

  @override
  ConsumerState<_SeekProgressSection> createState() =>
      _SeekProgressSectionState();
}

class _SeekProgressSectionState extends ConsumerState<_SeekProgressSection> {
  double? _dragMs;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final livePosition =
        ref.watch(playbackPositionProvider).value ?? Duration.zero;
    final totalMs = widget.duration.inMilliseconds.toDouble();
    final safeMax = totalMs > 0 ? totalMs : 1.0;
    final currentMs = (_dragMs ?? livePosition.inMilliseconds.toDouble()).clamp(
      0.0,
      safeMax,
    );
    final displayedPosition = Duration(milliseconds: currentMs.round());
    final isDragging = _dragMs != null;

    final timeStyle = Theme.of(context).textTheme.labelMedium
        ?.merge(NyroTheme.tabularStyle)
        .copyWith(color: isDragging ? tokens.inkPrimary : tokens.inkSecondary);

    return RepaintBoundary(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: isDragging ? 5.0 : 3.5,
                trackShape: const _FlushSliderTrackShape(),
                thumbShape: RoundSliderThumbShape(
                  enabledThumbRadius: isDragging ? 8.0 : 6.0,
                ),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                activeTrackColor: isDragging
                    ? tokens.accentSoft
                    : tokens.accent,
                inactiveTrackColor: tokens.hairlineStrong,
              ),
              child: Slider(
                padding: const EdgeInsets.symmetric(vertical: 10),
                value: currentMs,
                min: 0,
                max: safeMax,
                onChanged: totalMs > 0
                    ? (val) => setState(() => _dragMs = val)
                    : null,
                onChangeEnd: totalMs > 0
                    ? (val) {
                        setState(() => _dragMs = null);
                        widget.onSeek(Duration(milliseconds: val.round()));
                      }
                    : null,
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(formatDuration(displayedPosition), style: timeStyle),
                Text(
                  totalMs > 0 ? formatDuration(widget.duration) : '--:--',
                  style: Theme.of(context).textTheme.labelMedium
                      ?.merge(NyroTheme.tabularStyle)
                      .copyWith(color: tokens.inkMuted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FlushSliderTrackShape extends RoundedRectSliderTrackShape {
  const _FlushSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 3.5;
    final trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2;
    return Rect.fromLTWH(
      offset.dx,
      trackTop,
      parentBox.size.width,
      trackHeight,
    );
  }
}

class _SpeedPickerSheet extends StatefulWidget {
  const _SpeedPickerSheet({
    required this.initialSpeed,
    required this.onChanged,
  });

  final double initialSpeed;
  final Future<void> Function(double speed) onChanged;

  @override
  State<_SpeedPickerSheet> createState() => _SpeedPickerSheetState();
}

class _SpeedPickerSheetState extends State<_SpeedPickerSheet> {
  late double _speed;

  @override
  void initState() {
    super.initState();
    _speed = AppConstants.normalizePlaybackSpeed(widget.initialSpeed);
  }

  void _updateSpeed(double value) {
    final snapped = AppConstants.normalizePlaybackSpeed(value);
    setState(() => _speed = snapped);
    widget.onChanged(snapped);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          NyroSpacing.lg,
          NyroSpacing.xxs,
          NyroSpacing.lg,
          NyroSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Playback speed', style: textTheme.titleLarge),
                ),
                TextButton(
                  onPressed: () =>
                      _updateSpeed(AppConstants.defaultPlaybackSpeed),
                  child: const Text('Reset 1.0x'),
                ),
              ],
            ),
            const SizedBox(height: NyroSpacing.xs),
            Center(
              child: Text(
                formatSpeed(_speed),
                style: textTheme.headlineLarge
                    ?.merge(NyroTheme.displayTabularStyle)
                    .copyWith(color: tokens.accentSoft),
              ),
            ),
            Slider(
              value: _speed.clamp(
                AppConstants.minPlaybackSpeed,
                AppConstants.maxPlaybackSpeed,
              ),
              min: AppConstants.minPlaybackSpeed,
              max: AppConstants.maxPlaybackSpeed,
              divisions: AppConstants.speedPresets.length - 1,
              onChanged: _updateSpeed,
            ),
            const SizedBox(height: NyroSpacing.xs),
            Wrap(
              spacing: NyroSpacing.xs,
              runSpacing: NyroSpacing.xs,
              children: [
                for (final preset in AppConstants.speedPresets)
                  ChoiceChip(
                    label: Text(
                      formatSpeed(preset),
                      style: NyroTheme.tabularStyle,
                    ),
                    selected: (_speed - preset).abs() < 0.01,
                    onSelected: (_) => _updateSpeed(preset),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaybackErrorBanner extends StatelessWidget {
  const _PlaybackErrorBanner({
    required this.message,
    required this.canSkipNext,
    required this.onRetry,
    required this.onNext,
    required this.onDismiss,
  });

  final String message;
  final bool canSkipNext;
  final VoidCallback onRetry;
  final VoidCallback onNext;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
        NyroSpacing.sm,
        NyroSpacing.xs,
        NyroSpacing.xxs,
        NyroSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: tokens.errorTint,
        borderRadius: BorderRadius.circular(tokens.radiusMd),
        border: Border.all(color: tokens.error.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 18, color: tokens.error),
              const SizedBox(width: NyroSpacing.xs),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: tokens.inkPrimary),
                ),
              ),
              IconButton(
                tooltip: 'Dismiss error',
                constraints: const BoxConstraints(
                  minWidth: NyroLayout.compactTouchTarget,
                  minHeight: NyroLayout.compactTouchTarget,
                ),
                padding: EdgeInsets.zero,
                onPressed: onDismiss,
                icon: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: tokens.inkSecondary,
                ),
              ),
            ],
          ),
          Row(
            children: [
              TextButton(onPressed: onRetry, child: const Text('Retry')),
              if (canSkipNext)
                TextButton(onPressed: onNext, child: const Text('Skip next')),
            ],
          ),
        ],
      ),
    );
  }
}
