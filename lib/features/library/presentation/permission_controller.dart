import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/media_store_channel.dart';

class PermissionController extends AsyncNotifier<AudioPermissionStatus> {
  bool _hasAutoScannedOnGrant = false;

  @override
  Future<AudioPermissionStatus> build() async {
    final client = ref.read(mediaStoreClientProvider);
    final status = await client.getAudioPermissionStatus();
    if (!ref.mounted) return status;

    if (status.isGranted && !_hasAutoScannedOnGrant) {
      _onPermissionGranted(startupCheck: true);
    }
    return status;
  }

  void _onPermissionGranted({required bool startupCheck}) {
    _hasAutoScannedOnGrant = true;
    unawaited(
      startupCheck
          ? _scanIfNeededOnStartup()
          : ref.read(scanCoordinatorProvider).scanLibrary(),
    );
    unawaited(
      ref
          .read(mediaStoreClientProvider)
          .requestNotificationPermission(onlyIfNotAskedBefore: true),
    );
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
    final AudioPermissionStatus next;
    try {
      next = await ref
          .read(mediaStoreClientProvider)
          .getAudioPermissionStatus();
    } catch (e, st) {
      AppLogger.error(
        'PermissionController',
        'Failed to refresh permission status',
        e,
        st,
      );
      return previous ?? AudioPermissionStatus.denied;
    }
    if (!ref.mounted) return next;
    state = AsyncData(next);

    if (next.isGranted && scanIfGranted) {
      final becameGranted = previous != AudioPermissionStatus.granted;
      if (becameGranted || !_hasAutoScannedOnGrant) {
        _onPermissionGranted(startupCheck: false);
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
      _onPermissionGranted(startupCheck: false);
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
