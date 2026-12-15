import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_bootstrap.dart';
import 'app/nyro_launch_intro.dart';
import 'core/theme/nyro_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(NyroTheme.systemOverlayStyle);

  final bootstrapFuture = bootstrapNyro();
  runApp(NyroStartupHost(bootstrapFuture: bootstrapFuture));
}
