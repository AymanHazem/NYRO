import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/nyro_tokens.dart';
import 'nyro_metallic_emblem.dart';

export 'nyro_startup_host.dart';

enum _IntroPhase { idle, warmingUp, drawing, exiting }

/// Cold-start emblem overlay that waits for initial app warmup frames before
/// running the intro animation.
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
  final NyroMetallicShaderCache _shaderCache = NyroMetallicShaderCache();

  _IntroPhase _phase = _IntroPhase.idle;
  bool _depsInitialized = false;
  bool _reducedMotion = false;
  bool _skipRequested = false;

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
    if (_phase != _IntroPhase.idle) return;
    _phase = _IntroPhase.warmingUp;

    final binding = SchedulerBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!mounted || _phase != _IntroPhase.warmingUp) return;
      binding.addPostFrameCallback((_) {
        if (!mounted || _phase != _IntroPhase.warmingUp) return;
        _beginIntroMotion();
      });
      binding.scheduleFrame();
    });
    binding.scheduleFrame();
  }

  void _beginIntroMotion() {
    if (_phase != _IntroPhase.warmingUp) return;
    if (_skipRequested || _reducedMotion) {
      _startExit(fast: true);
      return;
    }

    _phase = _IntroPhase.drawing;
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
    if (_phase == _IntroPhase.exiting) return;
    _phase = _IntroPhase.exiting;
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
          painter: NyroMetallicEmblemPainter(
            progressListenable: _drawController,
            reducedMotion: _reducedMotion,
            cache: _shaderCache,
          ),
        ),
      ),
    );

    return IgnorePointer(
      // Release touch immediately once exit fade starts so Library is tappable.
      ignoring: _phase == _IntroPhase.exiting,
      child: FocusableActionDetector(
        enabled: _phase != _IntroPhase.exiting,
        autofocus: true,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.escape): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _handleTapToSkip();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTapToSkip,
          child: Semantics(
            button: true,
            label: 'Skip NYRO intro',
            onTap: _handleTapToSkip,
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
      ),
    );
  }
}
