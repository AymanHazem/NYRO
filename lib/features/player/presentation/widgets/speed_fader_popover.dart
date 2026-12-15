import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/nyro_theme.dart';
import '../../../../core/theme/nyro_tokens.dart';
import '../../../../core/utils/formatters.dart';
import 'speed_fader_painter.dart';

/// Shows a compact vertical vernier speed fader anchored above the speed button.
Future<void> showSpeedFaderPopover({
  required BuildContext anchorContext,
  required double currentSpeed,
  required Future<void> Function(double speed) onChanged,
}) {
  final navigator = Navigator.of(anchorContext);
  final overlayBox =
      navigator.overlay?.context.findRenderObject() as RenderBox?;
  final anchorBox = anchorContext.findRenderObject() as RenderBox?;

  Rect? anchorRect;
  if (overlayBox != null && anchorBox != null && anchorBox.hasSize) {
    final topLeft = anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    anchorRect = topLeft & anchorBox.size;
  }

  return navigator.push<void>(
    _SpeedFaderRoute(
      anchorRect: anchorRect,
      initialSpeed: currentSpeed,
      onChanged: onChanged,
    ),
  );
}

class _SpeedFaderRoute extends PopupRoute<void> {
  _SpeedFaderRoute({
    required this.anchorRect,
    required this.initialSpeed,
    required this.onChanged,
  });

  final Rect? anchorRect;
  final double initialSpeed;
  final Future<void> Function(double speed) onChanged;

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Dismiss playback speed';

  @override
  Duration get transitionDuration => NyroDurations.normal;

  @override
  Duration get reverseTransitionDuration => NyroDurations.fast;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _SpeedFaderPositioner(
      anchorRect: anchorRect,
      animation: animation,
      child: _SpeedFaderPopover(
        initialSpeed: initialSpeed,
        onChanged: onChanged,
      ),
    );
  }
}

class _SpeedFaderPositioner extends StatelessWidget {
  const _SpeedFaderPositioner({
    required this.anchorRect,
    required this.animation,
    required this.child,
  });

  static const double _baseWidth = 76.0;
  static const double _preferredHeight = 224.0;
  static const double _minHeight = 152.0;
  static const double _anchorGap = 10.0;
  static const double _edgeMargin = 16.0;

  final Rect? anchorRect;
  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final padding = media.padding;
    final disableAnimations = media.disableAnimations;
    final textScale = media.textScaler.scale(1.0);

    final double width = (textScale > 1.15 ? 86.0 : _baseWidth)
        .clamp(_baseWidth, math.max(_baseWidth, screen.width - _edgeMargin * 2))
        .toDouble();
    final safeTop = padding.top + 12.0;
    final safeBottom = screen.height - padding.bottom - 12.0;
    final maxViewportHeight = math.max(120.0, safeBottom - safeTop);
    final minHeight = math.min(_minHeight, maxViewportHeight);
    final maxHeight = math.min(_preferredHeight, maxViewportHeight);

    final fallbackAnchor = Rect.fromLTWH(
      padding.left + _edgeMargin,
      safeBottom - 48.0,
      72.0,
      48.0,
    );
    final anchor = anchorRect ?? fallbackAnchor;

    final availAbove = anchor.top - _anchorGap - safeTop;
    final double height;
    final double top;
    if (availAbove >= minHeight) {
      height = availAbove.clamp(minHeight, maxHeight);
      top = anchor.top - _anchorGap - height;
    } else {
      height = maxHeight;
      top = (safeBottom - height).clamp(safeTop, safeBottom - height);
    }

    final minLeft = padding.left + _edgeMargin;
    final maxLeft = math.max(
      minLeft,
      screen.width - padding.right - width - _edgeMargin,
    );
    final left = (anchor.center.dx - width / 2).clamp(minLeft, maxLeft);
    final anchorAlignmentX = (((anchor.center.dx - left) / width) * 2.0 - 1.0)
        .clamp(-1.0, 1.0);

    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          width: width,
          height: height,
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, child) {
              if (disableAnimations) {
                return Opacity(
                  opacity: animation.value > 0 ? 1.0 : 0.0,
                  child: child,
                );
              }
              final curve = animation.status == AnimationStatus.reverse
                  ? NyroMotion.exit
                  : NyroMotion.decelerate;
              final t = curve.transform(animation.value);
              return Opacity(
                opacity: t.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, lerpDouble(10.0, 0.0, t)!),
                  child: Transform.scale(
                    scale: lerpDouble(0.90, 1.0, t)!,
                    alignment: Alignment(anchorAlignmentX, 1.0),
                    child: child,
                  ),
                ),
              );
            },
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: child,
            ),
          ),
        ),
      ],
    );
  }
}

class _SpeedFaderPopover extends StatefulWidget {
  const _SpeedFaderPopover({
    required this.initialSpeed,
    required this.onChanged,
  });

  final double initialSpeed;
  final Future<void> Function(double speed) onChanged;

  @override
  State<_SpeedFaderPopover> createState() => _SpeedFaderPopoverState();
}

class _SpeedFaderPopoverState extends State<_SpeedFaderPopover>
    with TickerProviderStateMixin {
  static const double _trackVerticalInset = 14.0;

  late double _speed;
  late final AnimationController _thumbPosController;
  late final AnimationController _dragController;
  late final Listenable _paintListenable;

  double get _minSpeed => AppConstants.minPlaybackSpeed;
  double get _maxSpeed => AppConstants.maxPlaybackSpeed;
  double get _step => AppConstants.playbackSpeedStep;

  double _speedToT(double speed) {
    return ((speed - _minSpeed) / (_maxSpeed - _minSpeed)).clamp(0.0, 1.0);
  }

  double _tToSpeed(double t) {
    return _minSpeed + t.clamp(0.0, 1.0) * (_maxSpeed - _minSpeed);
  }

  double _dyToT(double dy, double boxHeight) {
    final trackHeight = math.max(1.0, boxHeight - _trackVerticalInset * 2);
    return (1.0 - ((dy - _trackVerticalInset) / trackHeight)).clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    _speed = AppConstants.normalizePlaybackSpeed(widget.initialSpeed);
    _thumbPosController = AnimationController(
      vsync: this,
      value: _speedToT(_speed),
    );
    _dragController = AnimationController(vsync: this, value: 0.0);
    _paintListenable = Listenable.merge([_thumbPosController, _dragController]);
  }

  @override
  void dispose() {
    _thumbPosController.dispose();
    _dragController.dispose();
    super.dispose();
  }

  void _animateThumbTo(double targetT) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _thumbPosController.value = targetT;
      return;
    }
    _thumbPosController.animateTo(
      targetT,
      duration: NyroDurations.fast,
      curve: NyroMotion.snappy,
    );
  }

  void _commitSpeed(double rawSpeed, {bool animateThumb = false}) {
    final snapped = AppConstants.normalizePlaybackSpeed(rawSpeed);
    if ((snapped - _speed).abs() >= 0.001) {
      HapticFeedback.selectionClick();
      setState(() => _speed = snapped);
      widget.onChanged(snapped);
    }
    if (animateThumb) {
      _animateThumbTo(_speedToT(snapped));
    }
  }

  void _stepBy(double delta) {
    _commitSpeed(_speed + delta, animateThumb: true);
  }

  void _handleTapUp(TapUpDetails details, double boxHeight) {
    final t = _dyToT(details.localPosition.dy, boxHeight);
    _commitSpeed(_tToSpeed(t), animateThumb: true);
  }

  void _handleDragStart(DragStartDetails details, double boxHeight) {
    final t = _dyToT(details.localPosition.dy, boxHeight);
    _thumbPosController.stop();
    _thumbPosController.value = t;
    _dragController.animateTo(
      1.0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : NyroDurations.fast,
      curve: NyroMotion.snappy,
    );
    _commitSpeed(_tToSpeed(t));
  }

  void _handleDragUpdate(DragUpdateDetails details, double boxHeight) {
    final t = _dyToT(details.localPosition.dy, boxHeight);
    _thumbPosController.value = t;
    _commitSpeed(_tToSpeed(t));
  }

  void _handleDragEnd() {
    _dragController.animateTo(
      0.0,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : NyroDurations.fast,
      curve: NyroMotion.snappy,
    );
    _animateThumbTo(_speedToT(_speed));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final textTheme = Theme.of(context).textTheme;
    final hasCustomSpeed = !AppConstants.isDefaultPlaybackSpeed(_speed);
    final canIncrease = _speed < _maxSpeed - 0.001;
    final canDecrease = _speed > _minSpeed + 0.001;

    final numeralStyle = (textTheme.labelSmall ?? const TextStyle(fontSize: 12))
        .merge(NyroTheme.tabularStyle)
        .copyWith(fontSize: 11.5, height: 1.0);

    return RepaintBoundary(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(tokens.radiusLg),
            boxShadow: tokens.dockShadow,
          ),
          child: Material(
            key: const ValueKey('speed_fader_popover'),
            color: tokens.deckElevated,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(tokens.radiusLg),
              side: BorderSide(color: tokens.hairlineStrong),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 7),
                  child: ExcludeSemantics(
                    child: Text(
                      formatSpeed(_speed),
                      key: const ValueKey('speed_fader_readout'),
                      maxLines: 1,
                      style: textTheme.labelLarge
                          ?.merge(NyroTheme.tabularStyle)
                          .copyWith(
                            fontWeight: FontWeight.w700,
                            color: hasCustomSpeed
                                ? tokens.accentSoft
                                : tokens.inkPrimary,
                          ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    height: 1,
                    child: ColoredBox(color: tokens.hairlineFaint),
                  ),
                ),
                Expanded(
                  child: Semantics(
                    key: const ValueKey('speed_fader_slider'),
                    slider: true,
                    label: 'Playback speed',
                    value: formatSpeed(_speed),
                    increasedValue: canIncrease
                        ? formatSpeed(_speed + _step)
                        : null,
                    decreasedValue: canDecrease
                        ? formatSpeed(_speed - _step)
                        : null,
                    onIncrease: canIncrease ? () => _stepBy(_step) : null,
                    onDecrease: canDecrease ? () => _stepBy(-_step) : null,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final boxHeight = constraints.maxHeight;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (details) =>
                              _handleTapUp(details, boxHeight),
                          onVerticalDragStart: (details) =>
                              _handleDragStart(details, boxHeight),
                          onVerticalDragUpdate: (details) =>
                              _handleDragUpdate(details, boxHeight),
                          onVerticalDragEnd: (_) => _handleDragEnd(),
                          onVerticalDragCancel: _handleDragEnd,
                          child: AnimatedBuilder(
                            animation: _paintListenable,
                            builder: (context, _) {
                              return CustomPaint(
                                size: Size(constraints.maxWidth, boxHeight),
                                painter: VerticalSpeedFaderPainter(
                                  thumbT: _thumbPosController.value,
                                  dragT: _dragController.value,
                                  snappedSpeed: _speed,
                                  verticalInset: _trackVerticalInset,
                                  numeralStyle: numeralStyle,
                                  tokens: tokens,
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
