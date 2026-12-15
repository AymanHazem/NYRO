import 'dart:async';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/daos/library_dao.dart';
import '../../../core/errors/app_failure.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/platform/media_store_channel.dart';
import 'library_repository.dart';

enum ScanPhase { idle, scanning, completed, error, permissionRequired }

class ScanProgressState {
  const ScanProgressState({
    this.phase = ScanPhase.idle,
    this.scannedCount = 0,
    this.errorMessage,
    this.lastCompletedAtMs,
  });

  final ScanPhase phase;
  final int scannedCount;
  final String? errorMessage;
  final int? lastCompletedAtMs;

  bool get isScanning => phase == ScanPhase.scanning;

  ScanProgressState copyWith({
    ScanPhase? phase,
    int? scannedCount,
    String? errorMessage,
    bool clearError = false,
    int? lastCompletedAtMs,
  }) {
    return ScanProgressState(
      phase: phase ?? this.phase,
      scannedCount: scannedCount ?? this.scannedCount,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      lastCompletedAtMs: lastCompletedAtMs ?? this.lastCompletedAtMs,
    );
  }
}

/// Serializes MediaStore scanning, pagination, batch upserts, and reconciliation.
///
/// Never marks existing tracks unavailable unless the full enumeration across
/// all volumes completes cleanly without error, disposal, or permission revocation.
class ScanCoordinator {
  ScanCoordinator({
    required this._mediaStoreClient,
    required this._libraryRepository,
  });

  final MediaStoreClient _mediaStoreClient;
  final LibraryRepository _libraryRepository;

  final StreamController<ScanProgressState> _stateController =
      StreamController<ScanProgressState>.broadcast();
  ScanProgressState _currentState = const ScanProgressState();

  Future<ScanProgressState>? _activeScan;
  bool _pendingFollowUp = false;
  bool _pendingFollowUpRequiresPrompt = false;
  StreamSubscription<void>? _observerSub;
  Timer? _debounceTimer;
  String? _lastCompletedToken;
  bool _disposed = false;

  ScanProgressState get currentState => _currentState;
  Stream<ScanProgressState> get stateStream => _stateController.stream;

  void startObservingChanges() {
    if (_observerSub != null || _disposed) return;
    _observerSub = _mediaStoreClient.watchMediaStoreChanges().listen((_) {
      _debounceTimer?.cancel();
      _debounceTimer = Timer(AppConstants.mediaObserverDebounce, () {
        if (!_disposed) {
          unawaited(scanLibrary(silentIfNoPermission: true));
        }
      });
    });
  }

  /// Runs a full MediaStore scan and reconciliation.
  ///
  /// Concurrent calls coalesce safely so two scans never overlap.
  Future<ScanProgressState> scanLibrary({
    bool silentIfNoPermission = false,
  }) async {
    if (_disposed) return _currentState;
    if (_activeScan != null) {
      _pendingFollowUp = true;
      if (!silentIfNoPermission) {
        _pendingFollowUpRequiresPrompt = true;
      }
      return _activeScan!;
    }

    final future = _runScanInternal(silentIfNoPermission: silentIfNoPermission);
    _activeScan = future;
    try {
      return await future;
    } finally {
      _activeScan = null;
      if (_pendingFollowUp && !_disposed) {
        final followUpSilent = !_pendingFollowUpRequiresPrompt;
        _pendingFollowUp = false;
        _pendingFollowUpRequiresPrompt = false;
        unawaited(scanLibrary(silentIfNoPermission: followUpSilent));
      }
    }
  }

  Future<ScanProgressState> _runScanInternal({
    required bool silentIfNoPermission,
  }) async {
    try {
      final permission = await _mediaStoreClient.getAudioPermissionStatus();
      if (_disposed) return _currentState;
      if (!permission.isGranted) {
        if (!silentIfNoPermission) {
          _emit(
            _currentState.copyWith(
              phase: ScanPhase.permissionRequired,
              errorMessage:
                  'Audio permission is required before scanning your library.',
            ),
          );
        }
        return _currentState;
      }

      final tokenBeforeScan = await _mediaStoreClient
          .getMediaStoreChangeToken();
      if (_disposed) return _currentState;
      if (silentIfNoPermission &&
          tokenBeforeScan != null &&
          tokenBeforeScan == _lastCompletedToken) {
        return _currentState;
      }

      _emit(
        _currentState.copyWith(
          phase: ScanPhase.scanning,
          scannedCount: 0,
          clearError: true,
        ),
      );

      final volumes = await _mediaStoreClient.getExternalAudioVolumes();
      final observedTrackIds = <int>{};
      var scannedSoFar = 0;

      for (final volumeName in volumes) {
        var afterId = 0;
        var hasMore = true;

        while (hasMore) {
          if (_disposed) return _currentState;

          final page = await _mediaStoreClient.getAudioTracksPage(
            volumeName: volumeName,
            afterId: afterId,
            limit: AppConstants.mediaStorePageSize,
          );
          if (_disposed) return _currentState;

          if (page.items.isNotEmpty) {
            final inputs = [
              for (final dto in page.items) _dtoToUpsertInput(dto),
            ];

            final upsertedIds = await _libraryRepository.upsertScannedBatch(
              inputs,
            );
            observedTrackIds.addAll(upsertedIds);
            scannedSoFar += upsertedIds.length;
            _emit(
              _currentState.copyWith(
                phase: ScanPhase.scanning,
                scannedCount: scannedSoFar,
                clearError: true,
              ),
            );
          }

          // Guard against a broken native cursor returning a non-advancing ID.
          if (page.hasMore && page.nextAfterId <= afterId) {
            throw const ScanInterruptedFailure(
              'MediaStore scan cursor stopped advancing.',
            );
          }
          afterId = page.nextAfterId;
          hasMore = page.hasMore;
        }
      }

      if (_disposed) return _currentState;

      // Only reconcile unavailable tracks after EVERY volume and page succeeded.
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      await _libraryRepository.reconcileUnavailableTracks(
        observedTrackIds,
        nowMs: nowMs,
      );
      _lastCompletedToken = tokenBeforeScan;

      _emit(
        ScanProgressState(
          phase: ScanPhase.completed,
          scannedCount: scannedSoFar,
          lastCompletedAtMs: nowMs,
        ),
      );
      return _currentState;
    } on PermissionFailure catch (e) {
      AppLogger.error('ScanCoordinator', 'Permission failure during scan', e);
      _emit(
        _currentState.copyWith(
          phase: ScanPhase.permissionRequired,
          errorMessage: e.message,
        ),
      );
      return _currentState;
    } on AppFailure catch (e) {
      AppLogger.error('ScanCoordinator', 'Scan failed cleanly', e);
      _emit(
        _currentState.copyWith(phase: ScanPhase.error, errorMessage: e.message),
      );
      return _currentState;
    } catch (e, st) {
      AppLogger.error('ScanCoordinator', 'Unexpected scan error', e, st);
      _emit(
        _currentState.copyWith(
          phase: ScanPhase.error,
          errorMessage: 'Could not finish scanning audio files. Try again.',
        ),
      );
      return _currentState;
    }
  }

  static UpsertTrackInput _dtoToUpsertInput(MediaStoreTrackDto dto) {
    return UpsertTrackInput(
      volumeName: dto.volumeName,
      mediaStoreId: dto.mediaStoreId,
      contentUri: dto.contentUri,
      title: dto.title,
      artist: dto.artist,
      album: dto.album,
      durationMs: dto.durationMs,
      mimeType: dto.mimeType,
      sizeBytes: dto.sizeBytes,
      dateAddedSeconds: dto.dateAddedSeconds,
      dateModifiedSeconds: dto.dateModifiedSeconds,
      albumId: dto.albumId,
      relativePath: dto.relativePath,
    );
  }

  void _emit(ScanProgressState next) {
    if (_disposed) return;
    _currentState = next;
    _stateController.add(next);
  }

  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    _observerSub?.cancel();
    _stateController.close();
  }
}
