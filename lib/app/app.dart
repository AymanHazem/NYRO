import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/nyro_theme.dart';
import '../features/library/presentation/permission_controller.dart';
import 'app_router.dart';
import 'providers.dart';

const Set<String> nyroRtlLanguageCodes = {'ar', 'he', 'fa', 'ur'};

final List<Locale> nyroSupportedLocales = List<Locale>.unmodifiable([
  const Locale('en'),
  for (final code in nyroRtlLanguageCodes) Locale(code),
]);

class NyroApp extends ConsumerStatefulWidget {
  const NyroApp({super.key});

  @override
  ConsumerState<NyroApp> createState() => _NyroAppState();
}

class _NyroAppState extends ConsumerState<NyroApp> with WidgetsBindingObserver {
  late final GoRouter _router;
  bool _hasPersistedSinceResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _router = createNyroRouter();
  }

  @override
  void dispose() {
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
