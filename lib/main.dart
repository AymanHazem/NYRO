import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_bootstrap.dart';
import 'app/nyro_startup_host.dart';
import 'core/theme/nyro_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Edge-to-edge and system bar appearance are configured natively in
  // MainActivity.onCreate(). Never await SystemChrome.setEnabledSystemUIMode()
  // here: if AudioService starts the FlutterEngine headless before an Activity
  // attaches, Android's PlatformChannel drops the call without replying and
  // deadlocks main() before runApp().
  SystemChrome.setSystemUIOverlayStyle(NyroTheme.systemOverlayStyle);

  final bootstrapFuture = bootstrapNyro();
  runApp(NyroStartupHost(bootstrapFuture: bootstrapFuture));
}
