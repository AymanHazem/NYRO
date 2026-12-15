import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/platform/media_store_channel.dart';

class PermissionController extends AsyncNotifier<AudioPermissionStatus> {
  bool _hasAutoScannedOnGrant = false;

  @override
  Future<AudioPermissionStatus> build() async {
    final client = ref.read(mediaStoreClientProvider);
    final status = await client.getAudioPermissionStatus();
    if (!ref.mounted) return status;

    if (status.isGranted && !_hasAutoScannedOnGrant) {
      _hasAutoScannedOnGrant = true;
      unawaited(_scanIfNeededOnStartup());
      unawaited(
        client.requestNotificationPermission(onlyIfNotAskedBefore: true),
      );
    }
    return status;
  }

  Future<void> _scanIfNeededOnStartup() async {
    // Avoid expensive full scan on every launch if a recent scan already exists;
    // still scan immediately on first launch or empty library.
    final repo = ref.read(libraryRepositoryProvider);
    final hasCompletedScan = await repo.hasCompletedInitialScan();
    if (!ref.mounted) return;
    if (!hasCompletedScan) {
      await ref.read(scanCoordinatorProvider).scanLibrary();
      return;
    }

    final hasTracks = await repo.hasAnyVisibleTrack();
    if (!ref.mounted) return;
    if (!hasTracks) {
      await ref.read(scanCoordinatorProvider).scanLibrary();
    }
  }

  Future<AudioPermissionStatus> refreshStatus({
    bool scanIfGranted = true,
  }) async {
    final previous = state.value;
    final next = await ref
        .read(mediaStoreClientProvider)
        .getAudioPermissionStatus();
    if (!ref.mounted) return next;
    state = AsyncData(next);

    if (next.isGranted && scanIfGranted) {
      final becameGranted = previous != AudioPermissionStatus.granted;
      if (becameGranted || !_hasAutoScannedOnGrant) {
        _hasAutoScannedOnGrant = true;
        unawaited(ref.read(scanCoordinatorProvider).scanLibrary());
      }
    }
    return next;
  }

  Future<AudioPermissionStatus> requestPermission() async {
    final next = await ref
        .read(mediaStoreClientProvider)
        .requestAudioPermission();
    if (!ref.mounted) return next;
    state = AsyncData(next);
    if (next.isGranted) {
      _hasAutoScannedOnGrant = true;
      unawaited(ref.read(scanCoordinatorProvider).scanLibrary());
    }
    return next;
  }

  Future<bool> openSettings() {
    return ref.read(mediaStoreClientProvider).openAppSettings();
  }
}

final permissionControllerProvider =
    AsyncNotifierProvider<PermissionController, AudioPermissionStatus>(
      PermissionController.new,
    );
