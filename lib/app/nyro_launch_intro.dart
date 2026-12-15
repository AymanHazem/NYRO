import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/nyro_tokens.dart';
import '../features/library/presentation/library_controller.dart';
import 'app.dart';
import 'app_bootstrap.dart';
import 'providers.dart';

/// Root cold-start host that keeps the obsidian canvas seamless with Android's
/// launch window while [bootstrapFuture] initializes SQLite/AudioService and
/// mounts [NyroApp] underneath, then plays the full hardware-smooth NYRO intro
/// on an idle main thread before revealing the live app.
class NyroStartupHost extends StatefulWidget {
  const NyroStartupHost({
    super.key,
    required this.bootstrapFuture,
    this.appBuilder,
  });

  final Future<BootstrapResult> bootstrapFuture;

  /// Optional override used in widget tests to substitute [NyroApp].
  final Widget Function(BootstrapResult result)? appBuilder;

  @override
  State<NyroStartupHost> createState() => _NyroStartupHostState();
}

class _NyroStartupHostState extends State<NyroStartupHost> {
  BootstrapResult? _bootstrap;
  Object? _bootstrapError;
  bool _introDismissed = false;

  @override
  void initState() {
    super.initState();
    widget.bootstrapFuture.then(
      (result) {
        if (!mounted) return;
        setState(() => _bootstrap = result);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!mounted) return;
        setState(() => _bootstrapError = error);
      },
    );
  }

  Widget _buildApp(BootstrapResult bootstrap) {
    final customBuilder = widget.appBuilder;
    if (customBuilder != null) {
      return customBuilder(bootstrap);
    }
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(bootstrap.database),
        mediaStoreClientProvider.overrideWithValue(bootstrap.mediaStoreClient),
        playbackHandlerProvider.overrideWithValue(bootstrap.playbackHandler),
        scanCoordinatorProvider.overrideWithValue(bootstrap.scanCoordinator),
        initialLibrarySortModeProvider.overrideWithValue(
          bootstrap.initialLibrarySortMode,
        ),
      ],
      child: const NyroApp(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bootstrap = _bootstrap;

    if (_bootstrapError != null) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(
          color: NyroColors.background,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(NyroSpacing.lg),
              child: Text(
                'Unable to start NYRO. Restart the app to retry.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: NyroColors.textSecondary,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Keep the Stack tree structure stable when removing NyroLaunchIntro so
    // ProviderScope and NyroApp never unmount or rebuild state on dismissal.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: NyroColors.background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (bootstrap != null)
              KeyedSubtree(
                key: const ValueKey('nyro_root_app'),
                child: _buildApp(bootstrap),
              ),
            if (!_introDismissed)
              NyroLaunchIntro(
                isAppMounted: bootstrap != null,
                onDismissed: () {
                  if (!mounted) return;
                  setState(() => _introDismissed = true);
                },
              ),
          ],
        ),
      ),
    );
  }
}

/// Silky cold-start logo animation for NYRO.
///
/// Waits until the app underneath is mounted and has settled its initial layout
/// frame so the animation runs on a completely calm UI thread at locked 60/120Hz
/// with zero widget rebuilds and zero per-frame shader allocations.
class NyroLaunchIntro extends StatefulWidget {
  const NyroLaunchIntro({
    super.key,
    required this.isAppMounted,
    required this.onDismissed,
    this.emblemSize = 124,
  });

  /// True once bootstrap finished and the live app tree is mounted underneath.
  final bool isAppMounted;

  /// Called once the exit crossfade finishes and the overlay can be unmounted.
  final VoidCallback onDismissed;

  final double emblemSize;

  @override
  State<NyroLaunchIntro> createState() => _NyroLaunchIntroState();
}

class _NyroLaunchIntroState extends State<NyroLaunchIntro>
    with TickerProviderStateMixin {
  late final AnimationController _drawController;
  late final AnimationController _exitController;
  late final CurvedAnimation _exitCurve;
  late final Animation<double> _exitOpacity;
  late final Animation<double> _exitScale;
  final _NyroMetallicShaderCache _shaderCache = _NyroMetallicShaderCache();

  bool _depsInitialized = false;
  bool _reducedMotion = false;
  bool _warmupScheduled = false;
  bool _drawStarted = false;
  bool _skipRequested = false;
  bool _exitStarted = false;

  @override
  void initState() {
    super.initState();
    _drawController = AnimationController(
      vsync: this,
      duration: NyroDurations.launchIntro,
    )..addStatusListener(_onDrawStatusChanged);

    _exitController = AnimationController(
      vsync: this,
      duration: NyroDurations.normal,
    )..addStatusListener(_onExitStatusChanged);

    _exitCurve = CurvedAnimation(
      parent: _exitController,
      curve: NyroMotion.smoothOut,
    );
    _exitOpacity = Tween<double>(begin: 1.0, end: 0.0).animate(_exitCurve);
    _exitScale = Tween<double>(begin: 1.0, end: 1.03).animate(_exitCurve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_depsInitialized) return;
    _depsInitialized = true;

    _reducedMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ??
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .disableAnimations;

    if (widget.isAppMounted) {
      _scheduleStartAfterWarmup();
    }
  }

  @override
  void didUpdateWidget(covariant NyroLaunchIntro oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isAppMounted && widget.isAppMounted) {
      _scheduleStartAfterWarmup();
    }
  }

  /// Waits two post-frame boundaries after the app mounts so first-frame layout,
  /// shader compilation, and initial stream hookups finish before motion starts.
  void _scheduleStartAfterWarmup() {
    if (_warmupScheduled || _drawStarted || _exitStarted) return;
    _warmupScheduled = true;

    final binding = SchedulerBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!mounted || _exitStarted) return;
      binding.addPostFrameCallback((_) {
        if (!mounted || _exitStarted) return;
        _beginIntroMotion();
      });
      binding.scheduleFrame();
    });
    binding.scheduleFrame();
  }

  void _beginIntroMotion() {
    if (_drawStarted || _exitStarted) return;
    _drawStarted = true;

    if (_skipRequested) {
      _startExit(fast: true);
      return;
    }

    if (_reducedMotion) {
      _startExit(fast: true);
      _drawController.value = 1.0;
      return;
    }

    _drawController.forward();
  }

  void _onDrawStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _startExit(fast: false);
    }
  }

  void _onExitStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      widget.onDismissed();
    }
  }

  void _handleTapToSkip() {
    _skipRequested = true;
    if (!widget.isAppMounted) return;
    _startExit(fast: true);
  }

  void _startExit({required bool fast}) {
    if (_exitStarted) return;
    _exitStarted = true;
    _exitController.duration = fast ? NyroDurations.fast : NyroDurations.normal;
    setState(() {});
    _exitController.forward();
  }

  @override
  void dispose() {
    _exitCurve.dispose();
    _drawController.dispose();
    _exitController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final emblem = RepaintBoundary(
      child: SizedBox(
        width: widget.emblemSize,
        height: widget.emblemSize,
        child: CustomPaint(
          painter: _NyroMetallicEmblemPainter(
            progressListenable: _drawController,
            reducedMotion: _reducedMotion,
            cache: _shaderCache,
          ),
        ),
      ),
    );

    return IgnorePointer(
      // Release touch immediately once exit fade starts so Library is tappable.
      ignoring: _exitStarted,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTapToSkip,
        child: Semantics(
          label: 'NYRO',
          child: FadeTransition(
            opacity: _exitOpacity,
            child: ColoredBox(
              color: NyroColors.background,
              child: Center(
                child: _reducedMotion
                    ? emblem
                    : ScaleTransition(scale: _exitScale, child: emblem),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pre-allocates all metallic shaders and Paint instances once per emblem size
/// so every 60/120Hz frame performs zero shader creation and minimal GC churn.
class _NyroMetallicShaderCache {
  Size? _size;
  late double side;
  late Offset center;
  late double strokeW;
  late double dotRadius;
  late double radius;
  late Rect ringRect;
  late double barW;
  late double pitch;
  late double startX;
  late double glowRadius;

  late Paint ringPaint;
  late Paint bevelPaint;
  late Paint glowPaint;
  late Paint dotFillPaint;
  late Paint dotRimPaint;
  late Paint barFillPaint;
  late Paint barEdgePaint;

  void ensureForSize(Size size) {
    if (_size == size) return;
    _size = size;

    side = math.min(size.width, size.height);
    center = Offset(size.width / 2, size.height / 2);
    strokeW = side * 0.054;
    dotRadius = strokeW * 1.05;
    radius = (side - dotRadius * 2.6) / 2;
    ringRect = Rect.fromCircle(center: center, radius: radius);
    barW = side * 0.056;
    pitch = side * 0.122;
    startX = center.dx - pitch * 2;
    glowRadius = dotRadius * 2.8;

    ringPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.85, -0.85),
        end: Alignment(0.85, 0.85),
        colors: [
          Color(0xFFF2F4FA),
          Color(0xFFA7ACB9),
          Color(0xFF565B69),
          Color(0xFFA2A8B8),
        ],
        stops: [0.0, 0.38, 0.72, 1.0],
      ).createShader(ringRect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    bevelPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.9, -0.9),
        end: Alignment(0.7, 0.7),
        colors: [Color(0x52FFFFFF), Color(0x00FFFFFF), Color(0x22C4B5FD)],
        stops: [0.0, 0.55, 1.0],
      ).createShader(ringRect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW * 0.34
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          NyroColors.accentSoft.withValues(alpha: 0.26),
          NyroColors.accent.withValues(alpha: 0.09),
          const Color(0x00A78BFA),
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: glowRadius))
      ..isAntiAlias = true;

    dotFillPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.34, -0.34),
        radius: 0.92,
        colors: [
          Color(0xFFFAFBFD),
          Color(0xFFC5CAD6),
          Color(0xFF6B7080),
          Color(0xFF282B36),
        ],
        stops: [0.0, 0.32, 0.72, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: dotRadius))
      ..isAntiAlias = true;

    dotRimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..isAntiAlias = true;

    final barsBounds = Rect.fromCenter(
      center: center,
      width: pitch * 5,
      height: side * 0.62,
    );
    barFillPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment(-0.35, -1.0),
        end: Alignment(0.45, 1.0),
        colors: [Color(0xFFEEEFF6), Color(0xFFA2A7B6), Color(0xFF626776)],
        stops: [0.0, 0.48, 1.0],
      ).createShader(barsBounds)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    barEdgePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..isAntiAlias = true;
  }
}

class _NyroMetallicEmblemPainter extends CustomPainter {
  _NyroMetallicEmblemPainter({
    required this.progressListenable,
    required this.reducedMotion,
    required this.cache,
  }) : super(repaint: progressListenable);

  final Animation<double> progressListenable;
  final bool reducedMotion;
  final _NyroMetallicShaderCache cache;

  static const double _gapCenter = -math.pi * 0.24;
  static const double _halfGap = math.pi * 0.125;
  static const double _arcStart = _gapCenter + _halfGap;
  static const double _fullSweep = math.pi * 2 - _halfGap * 2;
  static const List<double> _barHeights = [0.15, 0.33, 0.50, 0.33, 0.15];
  static const List<double> _staggerStarts = [0.16, 0.11, 0.06, 0.11, 0.16];
  static const List<double> _staggerEnds = [0.84, 0.79, 0.74, 0.79, 0.84];

  static double _interval(double t, double start, double end) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return (t - start) / (end - start);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final progress = progressListenable.value;
    if (!reducedMotion && progress <= 0.0001) return;

    cache.ensureForSize(size);
    final side = cache.side;
    final center = cache.center;

    // Gentle opening scale (0.94 -> 1.0) so the mark never pops from zero.
    final introT = reducedMotion
        ? 1.0
        : NyroMotion.smoothOut.transform(_interval(progress, 0.0, 0.22));
    final masterScale = reducedMotion ? 1.0 : lerpDouble(0.94, 1.0, introT)!;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(masterScale);
    canvas.translate(-center.dx, -center.dy);

    // 1. Open brushed-metal ring sweeping full 315° orbit with silky S-curve.
    final ringT = reducedMotion
        ? 1.0
        : NyroMotion.smoothInOut.transform(_interval(progress, 0.0, 0.84));
    final currentSweep = _fullSweep * ringT;
    final ringAlpha = reducedMotion
        ? 1.0
        : NyroMotion.smoothOut.transform(_interval(progress, 0.0, 0.14));

    if (currentSweep > 0.005) {
      cache.ringPaint.color = Colors.white.withValues(alpha: ringAlpha);
      canvas.drawArc(
        cache.ringRect,
        _arcStart,
        currentSweep,
        false,
        cache.ringPaint,
      );

      cache.bevelPaint.color = Colors.white.withValues(alpha: ringAlpha);
      canvas.drawArc(
        cache.ringRect,
        _arcStart,
        currentSweep,
        false,
        cache.bevelPaint,
      );
    }

    // 2. Metallic orbital sphere gliding smoothly ahead of the arc tip.
    final dotAngle = _arcStart + currentSweep + _halfGap;
    final dotCenter = Offset(
      center.dx + cache.radius * math.cos(dotAngle),
      center.dy + cache.radius * math.sin(dotAngle),
    );
    final dotEnterT = reducedMotion
        ? 1.0
        : NyroMotion.smoothOut.transform(_interval(progress, 0.0, 0.18));
    final dotScale = lerpDouble(0.84, 1.0, dotEnterT)!;

    // Restrained amethyst rim glow as the dot glides into its upper-right slot.
    final settleGlintT = reducedMotion
        ? 0.25
        : math.sin(_interval(progress, 0.68, 1.0) * math.pi * 0.78);

    canvas.save();
    canvas.translate(dotCenter.dx, dotCenter.dy);

    if (settleGlintT > 0.01) {
      cache.glowPaint.color = Colors.white.withValues(alpha: settleGlintT);
      canvas.drawCircle(Offset.zero, cache.glowRadius, cache.glowPaint);
    }

    canvas.scale(dotScale);
    cache.dotFillPaint.color = Colors.white.withValues(alpha: dotEnterT);
    canvas.drawCircle(Offset.zero, cache.dotRadius, cache.dotFillPaint);

    cache.dotRimPaint.color = Colors.white.withValues(alpha: 0.26 * dotEnterT);
    canvas.drawCircle(Offset.zero, cache.dotRadius - 0.4, cache.dotRimPaint);
    canvas.restore();

    // 3. Five symmetric acoustic bars rising center-out with one warm wave.
    final barW = cache.barW;
    final barRadius = Radius.circular(barW / 2);

    for (var i = 0; i < _barHeights.length; i++) {
      final rawU = reducedMotion
          ? 1.0
          : _interval(progress, _staggerStarts[i], _staggerEnds[i]);
      if (rawU <= 0.0) continue;

      final u = reducedMotion ? 1.0 : NyroMotion.smoothOut.transform(rawU);
      final barAlpha = reducedMotion ? 1.0 : (rawU / 0.22).clamp(0.0, 1.0);

      // Draw from small pill seed (0.14) with one smooth acoustic wave crest.
      final harmonicBreath = reducedMotion
          ? 0.0
          : math.sin(u * math.pi) * (1.0 - u) * 0.28;
      final heightScale = lerpDouble(0.14, 1.0, u)! + harmonicBreath;

      final barH = (side * _barHeights[i] * heightScale).clamp(barW, side);
      final x = cache.startX + i * cache.pitch - barW / 2;
      final y = center.dy - barH / 2;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, barW, barH),
        barRadius,
      );

      cache.barFillPaint.color = Colors.white.withValues(alpha: barAlpha);
      canvas.drawRRect(rrect, cache.barFillPaint);

      cache.barEdgePaint.color = Colors.white.withValues(
        alpha: 0.22 * barAlpha,
      );
      canvas.drawRRect(rrect.deflate(0.35), cache.barEdgePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NyroMetallicEmblemPainter oldDelegate) {
    return oldDelegate.reducedMotion != reducedMotion ||
        oldDelegate.progressListenable != progressListenable;
  }
}
