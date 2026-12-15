import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/app_bootstrap.dart';
import 'app/providers.dart';
import 'features/library/presentation/library_controller.dart';

Future<void> main() async {
  final bootstrap = await bootstrapNyro();

  runApp(
    ProviderScope(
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
    ),
  );
}
