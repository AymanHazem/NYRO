import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';

import '../constants/app_constants.dart';
import '../errors/app_failure.dart';
import '../logging/app_logger.dart';

String? _asNonEmptyString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

enum AudioPermissionStatus {
  granted,
  notDetermined,
  denied,
  permanentlyDenied;

  bool get isGranted => this == AudioPermissionStatus.granted;

  static AudioPermissionStatus parse(String? raw) {
    return switch (raw) {
      'granted' => AudioPermissionStatus.granted,
      'permanentlyDenied' => AudioPermissionStatus.permanentlyDenied,
      'denied' => AudioPermissionStatus.denied,
      _ => AudioPermissionStatus.notDetermined,
    };
  }
}

class MediaStoreTrackDto {
  const MediaStoreTrackDto({
    required this.volumeName,
    required this.mediaStoreId,
    required this.contentUri,
    this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.mimeType,
    this.sizeBytes,
    this.dateAddedSeconds,
    this.dateModifiedSeconds,
    this.albumId,
    this.relativePath,
  });

  static MediaStoreTrackDto? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final volumeName = _asNonEmptyString(raw['volumeName']);
    final mediaStoreId = _asInt(raw['mediaStoreId']);
    final contentUri = _asNonEmptyString(raw['contentUri']);

    if (volumeName == null ||
        mediaStoreId == null ||
        mediaStoreId <= 0 ||
        contentUri == null) {
      return null;
    }

    return MediaStoreTrackDto(
      volumeName: volumeName,
      mediaStoreId: mediaStoreId,
      contentUri: contentUri,
      title: _asNonEmptyString(raw['title']),
      artist: _asNonEmptyString(raw['artist']),
      album: _asNonEmptyString(raw['album']),
      durationMs: _asInt(raw['durationMs']),
      mimeType: _asNonEmptyString(raw['mimeType']),
      sizeBytes: _asInt(raw['sizeBytes']),
      dateAddedSeconds: _asInt(raw['dateAddedSeconds']),
      dateModifiedSeconds: _asInt(raw['dateModifiedSeconds']),
      albumId: _asInt(raw['albumId']),
      relativePath: _asNonEmptyString(raw['relativePath']),
    );
  }

  final String volumeName;
  final int mediaStoreId;
  final String contentUri;
  final String? title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final String? mimeType;
  final int? sizeBytes;
  final int? dateAddedSeconds;
  final int? dateModifiedSeconds;
  final int? albumId;
  final String? relativePath;
}

class MediaStorePageResult {
  const MediaStorePageResult({
    required this.items,
    required this.nextAfterId,
    required this.hasMore,
  });

  final List<MediaStoreTrackDto> items;
  final int nextAfterId;
  final bool hasMore;
}

class ExternalAudioRequest {
  const ExternalAudioRequest({
    required this.contentUri,
    this.mediaStoreId,
    this.displayName,
    this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.mimeType,
    this.sizeBytes,
    this.error,
  });

  static ExternalAudioRequest? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final contentUri = _asNonEmptyString(raw['contentUri']);
    if (contentUri == null) return null;

    return ExternalAudioRequest(
      contentUri: contentUri,
      mediaStoreId: _asInt(raw['mediaStoreId']),
      displayName: _asNonEmptyString(raw['displayName']),
      title: _asNonEmptyString(raw['title']),
      artist: _asNonEmptyString(raw['artist']),
      album: _asNonEmptyString(raw['album']),
      durationMs: _asInt(raw['durationMs']),
      mimeType: _asNonEmptyString(raw['mimeType']),
      sizeBytes: _asInt(raw['sizeBytes']),
      error: _asNonEmptyString(raw['error']),
    );
  }

  final String contentUri;
  final int? mediaStoreId;
  final String? displayName;
  final String? title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final String? mimeType;
  final int? sizeBytes;
  final String? error;
}

enum RingtoneResult {
  success,
  cancelled,
  permissionRequired,
  failed;

  static RingtoneResult parse(String? raw) {
    return switch (raw) {
      'success' => RingtoneResult.success,
      'cancelled' => RingtoneResult.cancelled,
      'permissionRequired' => RingtoneResult.permissionRequired,
      _ => RingtoneResult.failed,
    };
  }
}

enum DeviceDeleteResult {
  deleted,
  cancelled,
  failed;

  static DeviceDeleteResult parse(String? raw) {
    return switch (raw) {
      'deleted' => DeviceDeleteResult.deleted,
      'cancelled' => DeviceDeleteResult.cancelled,
      _ => DeviceDeleteResult.failed,
    };
  }
}

abstract class MediaStoreClient {
  Future<AudioPermissionStatus> getAudioPermissionStatus();
  Future<AudioPermissionStatus> requestAudioPermission();
  Future<bool> requestNotificationPermission({
    bool onlyIfNotAskedBefore = true,
  });
  Future<bool> openAppSettings();
  Future<bool> openExternalUrl(String url);
  Future<List<String>> getExternalAudioVolumes();
  Future<String?> getMediaStoreChangeToken();
  Future<MediaStorePageResult> getAudioTracksPage({
    required String volumeName,
    required int afterId,
    int limit = AppConstants.mediaStorePageSize,
  });
  bool isAlbumArtCached({required String contentUri, int size = 256}) => false;
  Uint8List? peekCachedAlbumArt({
    required String contentUri,
    int? albumId,
    int size = 256,
  }) => null;

  Future<Uint8List?> loadAlbumArt({
    required String contentUri,
    int? albumId,
    int size = 256,
  });
  Future<String?> resolveMediaArtworkFile({
    required String contentUri,
    int? albumId,
    int size = 512,
  });
  Future<bool> shareAudioTrack({
    required String contentUri,
    String? title,
    String? mimeType,
  });
  Future<RingtoneResult> setAsRingtone({required String contentUri});
  Future<DeviceDeleteResult> deleteTrackFromDevice({
    required String contentUri,
  });
  Future<ExternalAudioRequest?> consumeInitialExternalAudio() async => null;
  Stream<ExternalAudioRequest> watchExternalAudioIntents() =>
      const Stream<ExternalAudioRequest>.empty();
  Stream<void> watchMediaStoreChanges();
}

class MethodChannelMediaStoreClient implements MediaStoreClient {
  MethodChannelMediaStoreClient({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
    EventChannel? externalAudioEventChannel,
  }) : _methodChannel =
           methodChannel ??
           const MethodChannel(AppConstants.mediaStoreMethodChannel),
       _eventChannel =
           eventChannel ??
           const EventChannel(AppConstants.mediaStoreEventChannel),
       _externalAudioEventChannel =
           externalAudioEventChannel ??
           const EventChannel(AppConstants.externalAudioEventChannel);

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final EventChannel _externalAudioEventChannel;

  // Bounded LRU cache for decoded local artwork thumbnails.
  static const int _maxArtCacheEntries = 140;
  final LinkedHashMap<String, Uint8List?> _artCache =
      LinkedHashMap<String, Uint8List?>();
  final Map<String, Future<Uint8List?>> _inFlightArt = {};
  Stream<void>? _mediaStoreChangesStream;
  Stream<ExternalAudioRequest>? _externalAudioIntentsStream;

  // Key by contentUri so untagged tracks sharing a folder-level albumId never collide.
  static String _artCacheKey(String contentUri, int size) =>
      '$contentUri::$size';

  Future<T?> _invokeMediaStore<T>(
    String method, {
    Map<String, Object?>? arguments,
    required String permissionDeniedMessage,
    required String failureMessage,
  }) async {
    try {
      return await _methodChannel.invokeMethod<T>(method, arguments);
    } on MissingPluginException catch (e) {
      throw MediaStoreFailure(failureMessage, e);
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_DENIED') {
        throw PermissionFailure(permissionDeniedMessage, e);
      }
      throw MediaStoreFailure(failureMessage, e);
    }
  }

  Future<T?> _invokePlatformSafe<T>(
    String method, {
    Map<String, Object?>? arguments,
    String? errorLog,
  }) async {
    try {
      return await _methodChannel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      if (errorLog != null) {
        AppLogger.error('MediaStoreChannel', errorLog, e);
      }
      return null;
    }
  }

  Future<bool> _invokeBool(
    String method, {
    Map<String, Object?>? arguments,
    required String errorLog,
  }) async {
    return await _invokePlatformSafe<bool>(
          method,
          arguments: arguments,
          errorLog: errorLog,
        ) ??
        false;
  }

  @override
  Future<AudioPermissionStatus> getAudioPermissionStatus() async {
    final raw = await _invokePlatformSafe<String>(
      'getAudioPermissionStatus',
      errorLog: 'Permission status check failed',
    );
    return raw == null
        ? AudioPermissionStatus.denied
        : AudioPermissionStatus.parse(raw);
  }

  @override
  Future<AudioPermissionStatus> requestAudioPermission() async {
    try {
      final raw = await _methodChannel.invokeMethod<String>(
        'requestAudioPermission',
      );
      return AudioPermissionStatus.parse(raw);
    } on MissingPluginException {
      return AudioPermissionStatus.denied;
    } on PlatformException catch (e) {
      AppLogger.error('MediaStoreChannel', 'Permission request failed', e);
      throw PermissionFailure('Could not request audio access permission.', e);
    }
  }

  @override
  Future<bool> requestNotificationPermission({
    bool onlyIfNotAskedBefore = true,
  }) {
    return _invokeBool(
      'requestNotificationPermission',
      arguments: {'onlyIfNotAskedBefore': onlyIfNotAskedBefore},
      errorLog: 'Notification permission request failed',
    );
  }

  @override
  Future<bool> openAppSettings() {
    return _invokeBool(
      'openAppSettings',
      errorLog: 'Failed to open app settings',
    );
  }

  @override
  Future<bool> openExternalUrl(String url) {
    return _invokeBool(
      'openExternalUrl',
      arguments: {'url': url},
      errorLog: 'Failed to open external URL',
    );
  }

  @override
  Future<List<String>> getExternalAudioVolumes() async {
    final result = await _invokeMediaStore<List<Object?>>(
      'getExternalAudioVolumes',
      permissionDeniedMessage:
          'Audio access permission is required to read your library.',
      failureMessage: 'Unable to read device audio volumes.',
    );
    if (result == null) return const [];
    return result.whereType<String>().where((v) => v.isNotEmpty).toList();
  }

  @override
  Future<String?> getMediaStoreChangeToken() async {
    return _asNonEmptyString(
      await _invokePlatformSafe<String>('getMediaStoreChangeToken'),
    );
  }

  @override
  Future<MediaStorePageResult> getAudioTracksPage({
    required String volumeName,
    required int afterId,
    int limit = AppConstants.mediaStorePageSize,
  }) async {
    final raw = await _invokeMediaStore<Map<Object?, Object?>>(
      'getAudioTracksPage',
      arguments: <String, Object>{
        'volumeName': volumeName,
        'afterId': afterId,
        'limit': limit,
      },
      permissionDeniedMessage:
          'Audio access permission was revoked during scanning.',
      failureMessage: 'Failed to read audio tracks from Android MediaStore.',
    );

    if (raw == null) {
      return MediaStorePageResult(
        items: const [],
        nextAfterId: afterId,
        hasMore: false,
      );
    }

    final rawItems = raw['items'];
    final parsed = <MediaStoreTrackDto>[];
    if (rawItems is List) {
      for (final entry in rawItems) {
        final dto = MediaStoreTrackDto.tryParse(entry);
        if (dto != null) {
          parsed.add(dto);
        } else {
          AppLogger.debug(
            'MediaStoreChannel',
            'Skipped malformed MediaStore item DTO',
          );
        }
      }
    }

    return MediaStorePageResult(
      items: parsed,
      nextAfterId: _asInt(raw['nextAfterId']) ?? afterId,
      hasMore: raw['hasMore'] == true,
    );
  }

  @override
  bool isAlbumArtCached({required String contentUri, int size = 256}) {
    return _artCache.containsKey(_artCacheKey(contentUri, size));
  }

  @override
  Uint8List? peekCachedAlbumArt({
    required String contentUri,
    int? albumId,
    int size = 256,
  }) {
    final key = _artCacheKey(contentUri, size);
    if (!_artCache.containsKey(key)) return null;
    final hit = _artCache.remove(key);
    _artCache[key] = hit;
    return hit;
  }

  @override
  Future<Uint8List?> loadAlbumArt({
    required String contentUri,
    int? albumId,
    int size = 256,
  }) {
    final cacheKey = _artCacheKey(contentUri, size);
    if (_artCache.containsKey(cacheKey)) {
      final hit = _artCache.remove(cacheKey);
      _artCache[cacheKey] = hit;
      return Future<Uint8List?>.value(hit);
    }

    return _inFlightArt.putIfAbsent(cacheKey, () async {
      try {
        final bytes = await _methodChannel.invokeMethod<Uint8List>(
          'loadAlbumArt',
          <String, Object?>{
            'contentUri': contentUri,
            'albumId': albumId,
            'size': size,
          },
        );
        _putArtCache(cacheKey, bytes);
        return bytes;
      } on MissingPluginException {
        return null;
      } on PlatformException {
        // Do not poison the LRU cache with transient platform/decode errors.
        return null;
      } finally {
        _inFlightArt.remove(cacheKey);
      }
    });
  }

  void _putArtCache(String key, Uint8List? bytes) {
    _artCache.remove(key);
    _artCache[key] = bytes;
    while (_artCache.length > _maxArtCacheEntries) {
      _artCache.remove(_artCache.keys.first);
    }
  }

  @override
  Future<String?> resolveMediaArtworkFile({
    required String contentUri,
    int? albumId,
    int size = 512,
  }) {
    return _invokePlatformSafe<String>(
      'resolveMediaArtworkFile',
      arguments: {'contentUri': contentUri, 'albumId': albumId, 'size': size},
    );
  }

  @override
  Future<bool> shareAudioTrack({
    required String contentUri,
    String? title,
    String? mimeType,
  }) {
    return _invokeBool(
      'shareAudioTrack',
      arguments: {
        'contentUri': contentUri,
        'title': title,
        'mimeType': mimeType,
      },
      errorLog: 'Failed to share audio track',
    );
  }

  @override
  Future<RingtoneResult> setAsRingtone({required String contentUri}) async {
    final raw = await _invokePlatformSafe<String>(
      'setAsRingtone',
      arguments: {'contentUri': contentUri},
      errorLog: 'Failed to set ringtone',
    );
    return RingtoneResult.parse(raw);
  }

  @override
  Future<DeviceDeleteResult> deleteTrackFromDevice({
    required String contentUri,
  }) async {
    final raw = await _invokePlatformSafe<String>(
      'deleteTrackFromDevice',
      arguments: {'contentUri': contentUri},
      errorLog: 'Failed to delete track from device',
    );
    return DeviceDeleteResult.parse(raw);
  }

  @override
  Future<ExternalAudioRequest?> consumeInitialExternalAudio() async {
    final raw = await _invokePlatformSafe<Object?>(
      'consumeInitialExternalAudio',
      errorLog: 'Failed to read initial external audio intent',
    );
    return ExternalAudioRequest.tryParse(raw);
  }

  @override
  Stream<ExternalAudioRequest> watchExternalAudioIntents() {
    return _externalAudioIntentsStream ??= _externalAudioEventChannel
        .receiveBroadcastStream()
        .map(ExternalAudioRequest.tryParse)
        .where((request) => request != null)
        .cast<ExternalAudioRequest>()
        .handleError((Object error) {
          AppLogger.debug(
            'MediaStoreChannel',
            'External audio intent stream error ignored: $error',
          );
        });
  }

  @override
  Stream<void> watchMediaStoreChanges() {
    return _mediaStoreChangesStream ??= _eventChannel
        .receiveBroadcastStream()
        .map((_) {})
        .handleError((Object error) {
          AppLogger.debug(
            'MediaStoreChannel',
            'MediaStore event stream error ignored: $error',
          );
        });
  }
}
