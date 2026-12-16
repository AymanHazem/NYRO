import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants/app_constants.dart';
import '../core/platform/media_store_channel.dart';
import '../core/theme/nyro_theme.dart';
import '../features/library/presentation/permission_controller.dart';
import '../shared/widgets/nyro_feedback.dart';
import 'app_router.dart';
import 'providers.dart';

const Set<String> nyroRtlLanguageCodes = {'ar', 'he', 'fa', 'ur'};

final List<Locale> nyroSupportedLocales = List<Locale>.unmodifiable([
  const Locale('en'),
  for (final code in nyroRtlLanguageCodes) Locale(code),
]);

class NyroApp extends ConsumerStatefulWidget {
  const NyroApp({super.key, this.openPlayerOnStart = false});

  final bool openPlayerOnStart;

  @override
  ConsumerState<NyroApp> createState() => _NyroAppState();
}

class _NyroAppState extends ConsumerState<NyroApp> with WidgetsBindingObserver {
  late final GoRouter _router;
  StreamSubscription<ExternalAudioRequest>? _externalAudioSub;
  bool _hasPersistedSinceResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _router = createNyroRouter();
    _externalAudioSub = ref
        .read(mediaStoreClientProvider)
        .watchExternalAudioIntents()
        .listen(_handleExternalAudioIntent);
    if (widget.openPlayerOnStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openPlayerIfNeeded();
      });
    }
  }

  void _handleExternalAudioIntent(ExternalAudioRequest request) {
    unawaited(_playExternalAudioRequest(request));
  }

  Future<void> _playExternalAudioRequest(ExternalAudioRequest request) async {
    final played = await ref
        .read(playbackHandlerProvider)
        .playExternalAudio(request);
    if (!mounted) return;
    if (played) {
      _openPlayerIfNeeded();
    } else {
      final navContext = _router.routerDelegate.navigatorKey.currentContext;
      if (navContext != null && navContext.mounted) {
        showNyroSnackBar(
          navContext,
          request.error ?? 'Unable to open this audio file.',
        );
      }
    }
  }

  void _openPlayerIfNeeded() {
    final config = _router.routerDelegate.currentConfiguration;
    final topLocation = config.isNotEmpty
        ? config.last.matchedLocation
        : config.uri.path;
    if (topLocation != '/player') {
      _router.push('/player');
    }
  }

  @override
  void dispose() {
    _externalAudioSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _hasPersistedSinceResume = false;
        unawaited(
          ref.read(permissionControllerProvider.notifier).refreshStatus(),
        );
      case AppLifecycleState.paused ||
          AppLifecycleState.inactive ||
          AppLifecycleState.hidden ||
          AppLifecycleState.detached:
        if (!_hasPersistedSinceResume) {
          _hasPersistedSinceResume = true;
          unawaited(ref.read(playbackHandlerProvider).persistNow());
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final darkTheme = NyroTheme.darkTheme;
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: darkTheme,
      darkTheme: darkTheme,
      themeMode: ThemeMode.dark,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: nyroSupportedLocales,
      routerConfig: _router,
    );
  }
}
