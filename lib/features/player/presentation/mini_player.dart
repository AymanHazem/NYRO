import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/theme/nyro_theme.dart';
import '../../../core/theme/nyro_tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/text_direction_utils.dart';
import '../../../shared/widgets/artwork_thumbnail.dart';
import '../../../shared/widgets/nyro_motion.dart';
import '../../../shared/widgets/nyro_transport_controls.dart';

class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(playbackSnapshotProvider).value;
    final track = snapshot?.currentTrack;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    Widget activeChild;
    if (snapshot == null || track == null) {
      activeChild = const SizedBox.shrink(key: ValueKey('mini_player_empty'));
    } else {
      final tokens = context.nyro;
      final handler = ref.read(playbackHandlerProvider);
      final textTheme = Theme.of(context).textTheme;
      final borderRadius = BorderRadius.circular(tokens.radiusLg);

      final content = DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.deckGlass,
          borderRadius: borderRadius,
          border: Border.all(
            color: snapshot.error != null
                ? tokens.error.withValues(alpha: 0.55)
                : tokens.hairlineStrong,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MiniProgressBar(duration: snapshot.effectiveDuration),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => context.push('/player'),
                splashColor: tokens.accentTint,
                highlightColor: tokens.surfaceHighlight,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    NyroSpacing.sm,
                    NyroSpacing.xs,
                    NyroSpacing.xs,
                    NyroSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      Hero(
                        tag: nyroActiveArtworkHeroTag,
                        createRectTween: nyroArtworkHeroRectTween,
                        child: ArtworkThumbnail(
                          contentUri: track.contentUri,
                          albumId: track.albumId,
                          size: 44,
                          borderRadius: tokens.radiusSm,
                          isActive: snapshot.isPlaying,
                        ),
                      ),
                      const SizedBox(width: NyroSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              track.displayTitle,
                              textDirection: resolveTextDirection(
                                track.displayTitle,
                                fallback: Directionality.of(context),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleSmall?.copyWith(
                                color: tokens.inkPrimary,
                              ),
                            ),
                            if (snapshot.error != null ||
                                snapshot.effectiveDuration > Duration.zero) ...[
                              const SizedBox(height: 2),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  snapshot.error != null
                                      ? 'Playback issue, tap for details'
                                      : formatDuration(
                                          snapshot.effectiveDuration,
                                        ),
                                  textDirection: snapshot.error != null
                                      ? Directionality.of(context)
                                      : TextDirection.ltr,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: snapshot.error != null
                                      ? textTheme.bodySmall?.copyWith(
                                          color: tokens.error,
                                        )
                                      : textTheme.labelSmall
                                            ?.merge(NyroTheme.tabularStyle)
                                            .copyWith(color: tokens.inkMuted),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: NyroSpacing.xxs),
                      NyroMiniTransportButton(
                        glyph: snapshot.isPlaying
                            ? NyroTransportGlyph.pause
                            : NyroTransportGlyph.play,
                        tooltip: snapshot.isPlaying ? 'Pause' : 'Play',
                        filled: true,
                        isBuffering: snapshot.isBuffering,
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          handler.togglePlayPause();
                        },
                      ),
                      NyroMiniTransportButton(
                        glyph: NyroTransportGlyph.next,
                        tooltip: 'Next track',
                        onPressed: snapshot.queue.hasNext
                            ? () {
                                HapticFeedback.selectionClick();
                                handler.skipToNext();
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );

      activeChild = Padding(
        key: const ValueKey('mini_player_active'),
        padding: const EdgeInsetsDirectional.fromSTEB(
          NyroSpacing.sm,
          0,
          NyroSpacing.sm,
          NyroSpacing.xs,
        ),
        child: NyroPressScale(
          pressedScale: 0.985,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              boxShadow: tokens.dockShadow,
            ),
            child: ClipRRect(
              borderRadius: borderRadius,
              child: disableAnimations
                  ? content
                  : BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: content,
                    ),
            ),
          ),
        ),
      );
    }

    return AnimatedSize(
      alignment: Alignment.bottomCenter,
      duration: disableAnimations ? Duration.zero : NyroDurations.normal,
      reverseDuration: disableAnimations ? Duration.zero : NyroDurations.fast,
      curve: NyroMotion.smoothOut,
      child: AnimatedSwitcher(
        duration: disableAnimations
            ? NyroDurations.instant
            : NyroDurations.normal,
        reverseDuration: disableAnimations
            ? NyroDurations.instant
            : NyroDurations.fast,
        switchInCurve: NyroMotion.smoothOut,
        switchOutCurve: NyroMotion.exit,
        transitionBuilder: (child, anim) {
          final faded = FadeTransition(opacity: anim, child: child);
          if (disableAnimations) return faded;
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.25),
              end: Offset.zero,
            ).animate(anim),
            child: faded,
          );
        },
        child: activeChild,
      ),
    );
  }
}

/// Isolated progress consumer wrapped in RepaintBoundary so position updates
/// never repaint or rebuild the surrounding MiniPlayer.
class _MiniProgressBar extends ConsumerWidget {
  const _MiniProgressBar({required this.duration});

  final Duration duration;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.nyro;
    final position = ref.watch(playbackPositionProvider).value ?? Duration.zero;
    final totalMs = duration.inMilliseconds;
    final progress = totalMs > 0
        ? (position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;

    return RepaintBoundary(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: LinearProgressIndicator(
          value: progress,
          minHeight: 2,
          backgroundColor: tokens.hairline,
          valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
        ),
      ),
    );
  }
}
