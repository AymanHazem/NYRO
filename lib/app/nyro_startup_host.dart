import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/logging/app_logger.dart';
import '../core/theme/nyro_tokens.dart';
import '../features/library/presentation/library_controller.dart';
import 'app.dart';
import 'app_bootstrap.dart';
import 'nyro_launch_intro.dart';
import 'providers.dart';

/// Cold-start host that mounts [NyroApp] underneath [NyroLaunchIntro] once
/// [bootstrapFuture] resolves, then reveals it after the intro exits.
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
        AppLogger.error(
          'StartupHost',
          'App bootstrap failed',
          error,
          stackTrace,
        );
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
        appDatabaseProvider.overrideWith((ref) {
          ref.onDispose(bootstrap.database.close);
          return bootstrap.database;
        }),
        mediaStoreClientProvider.overrideWithValue(bootstrap.mediaStoreClient),
        playbackHandlerProvider.overrideWith((ref) {
          ref.onDispose(bootstrap.playbackHandler.disposeHandler);
          return bootstrap.playbackHandler;
        }),
        scanCoordinatorProvider.overrideWith((ref) {
          ref.onDispose(bootstrap.scanCoordinator.dispose);
          return bootstrap.scanCoordinator;
        }),
        initialLibrarySortModeProvider.overrideWithValue(
          bootstrap.initialLibrarySortMode,
        ),
      ],
      child: NyroApp(openPlayerOnStart: bootstrap.launchedWithExternalAudio),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bootstrap = _bootstrap;

    final Widget content;
    if (_bootstrapError != null) {
      content = const Center(
        child: Padding(
          padding: EdgeInsets.all(NyroSpacing.lg),
          child: Text(
            'Unable to start NYRO. Restart the app to retry.',
            textAlign: TextAlign.center,
            style: TextStyle(color: NyroColors.textSecondary, fontSize: 15),
          ),
        ),
      );
    } else {
      // Keep the Stack tree structure stable when removing NyroLaunchIntro so
      // ProviderScope and NyroApp never unmount or rebuild state on dismissal.
      content = Stack(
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
              onDismissed: () => setState(() => _introDismissed = true),
            ),
        ],
      );
    }

    final lang = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
    final direction = nyroRtlLanguageCodes.contains(lang)
        ? TextDirection.rtl
        : TextDirection.ltr;

    return Directionality(
      textDirection: direction,
      child: ColoredBox(color: NyroColors.background, child: content),
    );
  }
}
