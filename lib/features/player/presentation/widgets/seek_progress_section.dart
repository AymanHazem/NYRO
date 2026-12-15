import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/providers.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';
import '../../../../core/utils/formatters.dart';
import 'harmonic_slider_shapes.dart';
import 'seek_jog_rocker.dart';

/// Precision-milled harmonic seek bar for NYRO's full player.
///
/// Renders a flowing acoustic wave on the played rail while audio is playing,
/// collapsing smoothly to a taut rail when paused, scrubbing, or under reduced
/// motion, paired with a sculpted vertical capsule playhead and floating scrub
/// readout.
class SeekProgressSection extends ConsumerStatefulWidget {
  const SeekProgressSection({
    super.key,
    required this.trackId,
    required this.duration,
    required this.isPlaying,
    required this.onSeek,
  });

  final int trackId;
  final Duration duration;
  final bool isPlaying;
  final Future<void> Function(Duration position) onSeek;

  @override
  ConsumerState<SeekProgressSection> createState() =>
      _SeekProgressSectionState();
}

class _SeekProgressSectionState extends ConsumerState<SeekProgressSection>
    with TickerProviderStateMixin {
  static const double _waveRadiansPerSecond = (2 * math.pi) / 1.35;
  static const double _trackHorizontalInset = 2.5;

  late final AnimationController _waveAmpController;
  late final AnimationController _dragController;
  late final AnimationController _phaseController;
  late final Listenable _visualRepaintListenable;
  late final FocusNode _focusNode;

  double? _dragMs;
  double? _pendingStepTargetMs;
  bool _isFocused = false;
  bool _disableAnimations = false;
  Duration? _lastObservedPosition;

  bool get _isDragging => _dragMs != null;
  bool get _hasDuration => widget.duration.inMilliseconds > 0;
  bool get _shouldWave =>
      widget.isPlaying && !_isDragging && _hasDuration && !_disableAnimations;

  @override
  void initState() {
    super.initState();
    _waveAmpController = AnimationController(
      vsync: this,
      value: widget.isPlaying && _hasDuration ? 1.0 : 0.0,
    );
    _dragController = AnimationController(vsync: this, value: 0.0);
    _phaseController = AnimationController.unbounded(vsync: this, value: 0.0);
    _visualRepaintListenable = Listenable.merge([
      _waveAmpController,
      _dragController,
      _phaseController,
    ]);
    _focusNode = FocusNode()..addListener(_handleFocusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextDisable = MediaQuery.disableAnimationsOf(context);
    if (nextDisable != _disableAnimations) {
      _disableAnimations = nextDisable;
      if (_disableAnimations) {
        _phaseController.stop();
        _waveAmpController.value = 0.0;
      } else {
        _syncWaveAmplitude(animate: false);
      }
    }
  }

  @override
  void didUpdateWidget(covariant SeekProgressSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackId != widget.trackId) {
      _dragMs = null;
      _pendingStepTargetMs = null;
      _lastObservedPosition = null;
      _phaseController.stop();
      _phaseController.value = 0.0;
      _dragController.value = 0.0;
    }

    final resumedPlaying = !oldWidget.isPlaying && widget.isPlaying;
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.duration != widget.duration ||
        oldWidget.trackId != widget.trackId) {
      _syncWaveAmplitude(animate: true);
      if (resumedPlaying && _shouldWave) {
        _advancePhaseForDeltaMs(220);
      } else if (!_shouldWave) {
        _phaseController.stop();
      }
    }
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_handleFocusChanged)
      ..dispose();
    _waveAmpController.dispose();
    _dragController.dispose();
    _phaseController.dispose();
    super.dispose();
  }

  void _handleFocusChanged() {
    final focused = _focusNode.hasFocus;
    if (_isFocused == focused) return;
    setState(() => _isFocused = focused);
  }

  void _syncWaveAmplitude({required bool animate, Duration? duration}) {
    final target = _shouldWave ? 1.0 : 0.0;
    if (!animate || _disableAnimations) {
      _waveAmpController.value = target;
      return;
    }
    _waveAmpController.animateTo(
      target,
      duration: duration ?? NyroDurations.normal,
      curve: NyroMotion.smoothOut,
    );
  }

  void _advancePhaseForDeltaMs(int deltaMs) {
    final deltaRad = (deltaMs / 1000.0) * _waveRadiansPerSecond;
    // Slight overlap beyond the ~200ms audio tick keeps wave flow seamless
    // while still settling cleanly if playback pauses or stalls.
    final durationMs = (deltaMs + 40).clamp(120, 400);
    _phaseController.animateTo(
      _phaseController.value + deltaRad,
      duration: Duration(milliseconds: durationMs),
      curve: Curves.linear,
    );
  }

  void _animateDragTo(double target) {
    if (_disableAnimations) {
      _dragController.value = target;
      return;
    }
    _dragController.animateTo(
      target,
      duration: NyroDurations.fast,
      curve: NyroMotion.snappy,
    );
  }

  void _beginScrubVisuals() {
    _phaseController.stop();
    _syncWaveAmplitude(animate: true, duration: NyroDurations.fast);
    _animateDragTo(1.0);
  }

  void _handleDragStart(double value) {
    HapticFeedback.selectionClick();
    _pendingStepTargetMs = null;
    setState(() => _dragMs = value);
    _beginScrubVisuals();
  }

  void _handleStepSeek(Duration delta, double currentMs, double maxMs) {
    if (!_hasDuration) return;
    final baseMs = _pendingStepTargetMs ?? currentMs;
    final targetMs = (baseMs + delta.inMilliseconds).clamp(0.0, maxMs);
    setState(() => _pendingStepTargetMs = targetMs);
    widget.onSeek(Duration(milliseconds: targetMs.round()));
  }

  void _handleDragUpdate(double value) {
    final wasDragging = _isDragging;
    setState(() => _dragMs = value);
    if (!wasDragging) {
      _beginScrubVisuals();
    }
  }

  void _handleDragEnd(double value) {
    HapticFeedback.selectionClick();
    setState(() => _dragMs = null);
    _animateDragTo(0.0);
    _syncWaveAmplitude(animate: true, duration: NyroDurations.fast);
    widget.onSeek(Duration(milliseconds: value.round()));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<Duration>>(playbackPositionProvider, (_, next) {
      final nextPos = next.value;
      if (nextPos == null) return;
      _pendingStepTargetMs = null;
      final prevPos = _lastObservedPosition;
      _lastObservedPosition = nextPos;
      if (prevPos == null || !_shouldWave) return;

      final deltaMs = nextPos.inMilliseconds - prevPos.inMilliseconds;
      if (deltaMs > 0 && deltaMs <= 1500) {
        _advancePhaseForDeltaMs(deltaMs);
      }
    });

    final tokens = context.nyro;
    final livePosition =
        ref.watch(playbackPositionProvider).value ?? Duration.zero;
    _lastObservedPosition ??= livePosition;

    final totalMs = widget.duration.inMilliseconds.toDouble();
    final safeMax = totalMs > 0 ? totalMs : 1.0;
    final currentMs =
        (_dragMs ??
                _pendingStepTargetMs ??
                livePosition.inMilliseconds.toDouble())
            .clamp(0.0, safeMax);
    final progress = totalMs > 0 ? (currentMs / safeMax).clamp(0.0, 1.0) : 0.0;
    final displayedPosition = Duration(milliseconds: currentMs.round());
    final isDragging = _isDragging;
    final disableAnimations = _disableAnimations;

    final labelMedium = Theme.of(context).textTheme.labelMedium
        ?.merge(NyroTheme.tabularStyle);

    return RepaintBoundary(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _visualRepaintListenable,
              builder: (context, _) {
                final dragT = _dragController.value;
                final animDragT = disableAnimations ? 0.0 : dragT;
                final waveAmp = disableAnimations
                    ? 0.0
                    : _waveAmpController.value;
                final wavePhase = disableAnimations
                    ? 0.0
                    : _phaseController.value;
                final activeStroke = 3.2 + (4.6 - 3.2) * animDragT;
                final inactiveStroke = 2.6 + (3.6 - 2.6) * animDragT;

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: activeStroke,
                        trackShape: HarmonicSliderTrackShape(
                          horizontalInset: _trackHorizontalInset,
                          waveAmplitude: waveAmp,
                          wavePhase: wavePhase,
                          dragT: animDragT,
                          inactiveStrokeWidth: inactiveStroke,
                          activeStartColor: tokens.accentStrong,
                          activeMidColor: Color.lerp(
                            tokens.accent,
                            tokens.accentSoft,
                            dragT * 0.65,
                          )!,
                          activeTipColor: tokens.accentSoft,
                          inactiveColor: tokens.controlBorder,
                        ),
                        thumbShape: CapsulePlayheadThumbShape(
                          dragT: animDragT,
                          isFocused: _isFocused,
                          thumbColor: tokens.inkPrimary,
                          disabledThumbColor: tokens.inkMuted,
                          haloColor: tokens.accentTint,
                          focusColor: tokens.accentSoft,
                        ),
                        overlayShape: SliderComponentShape.noOverlay,
                        activeTrackColor: tokens.accent,
                        inactiveTrackColor: tokens.controlBorder,
                      ),
                      child: Semantics(
                        label: 'Playback position',
                        child: Slider(
                          focusNode: _focusNode,
                          padding: const EdgeInsets.only(top: 10, bottom: 4),
                          value: currentMs,
                          min: 0,
                          max: safeMax,
                          semanticFormatterCallback: (ms) {
                            final current = formatDuration(
                              Duration(milliseconds: ms.round()),
                            );
                            if (totalMs <= 0) return current;
                            return '$current of ${formatDuration(widget.duration)}';
                          },
                          onChangeStart: totalMs > 0 ? _handleDragStart : null,
                          onChanged: totalMs > 0 ? _handleDragUpdate : null,
                          onChangeEnd: totalMs > 0 ? _handleDragEnd : null,
                        ),
                      ),
                    ),
                    if (dragT > 0.001)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: -22,
                        child: IgnorePointer(
                          child: Align(
                            alignment: Alignment(progress * 2.0 - 1.0, 0.0),
                            child: _ScrubReadoutPill(
                              label: formatDuration(displayedPosition),
                              dragT: dragT,
                              disableAnimations: disableAnimations,
                              textStyle: labelMedium,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatDuration(displayedPosition),
                        maxLines: 1,
                        style: labelMedium?.copyWith(
                          color: isDragging
                              ? tokens.inkPrimary
                              : tokens.inkSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: NyroSpacing.xs),
                SeekJogRocker(
                  enabled: totalMs > 0,
                  stepSeconds: AppConstants.seekStepDuration.inSeconds,
                  disableAnimations: disableAnimations,
                  onBackward: () => _handleStepSeek(
                    -AppConstants.seekStepDuration,
                    currentMs,
                    safeMax,
                  ),
                  onForward: () => _handleStepSeek(
                    AppConstants.seekStepDuration,
                    currentMs,
                    safeMax,
                  ),
                ),
                const SizedBox(width: NyroSpacing.xs),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        totalMs > 0 ? formatDuration(widget.duration) : '--:--',
                        maxLines: 1,
                        style: labelMedium?.copyWith(color: tokens.inkMuted),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ScrubReadoutPill extends StatelessWidget {
  const _ScrubReadoutPill({
    required this.label,
    required this.dragT,
    required this.disableAnimations,
    required this.textStyle,
  });

  final String label;
  final double dragT;
  final bool disableAnimations;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final scale = disableAnimations ? 1.0 : 0.92 + 0.08 * dragT;
    final dy = disableAnimations ? 0.0 : 5.0 * (1.0 - dragT);

    return ExcludeSemantics(
      child: Opacity(
        opacity: dragT.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, dy),
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.bottomCenter,
            child: DecoratedBox(
              key: const ValueKey('seek_scrub_pill'),
              decoration: BoxDecoration(
                color: tokens.deckElevated,
                borderRadius: BorderRadius.circular(tokens.radiusSm),
                border: Border.all(color: tokens.hairlineStrong),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  label,
                  style: textStyle?.copyWith(
                    color: tokens.inkPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
