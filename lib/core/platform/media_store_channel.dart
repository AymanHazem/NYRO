import 'dart:async';
import 'dart:collection';

import 'package:flutter/services.dart';

import '../constants/app_constants.dart';
import '../errors/app_failure.dart';
import '../logging/app_logger.dart';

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

  static String? _asNonEmptyString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return null;
  }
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

enum RingtoneResult {
  success,
  permissionRequired,
  failed;

  static RingtoneResult parse(String? raw) {
    return switch (raw) {
      'success' => RingtoneResult.success,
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
  Future<List<String>> getExternalAudioVolumes();
  Future<MediaStorePageResult> getAudioTracksPage({
    required String volumeName,
    required int afterId,
    int limit = AppConstants.mediaStorePageSize,
  });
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
  Future<RingtoneResult> setAsRingtone({
    required String contentUri,
    String? title,
    String? mimeType,
  });
  Future<DeviceDeleteResult> deleteTrackFromDevice({
    required String contentUri,
  });
  Stream<void> watchMediaStoreChanges();
}

class MethodChannelMediaStoreClient implements MediaStoreClient {
  MethodChannelMediaStoreClient({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  }) : _methodChannel =
           methodChannel ??
           const MethodChannel(AppConstants.mediaStoreMethodChannel),
       _eventChannel =
           eventChannel ??
           const EventChannel(AppConstants.mediaStoreEventChannel);

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  // Bounded LRU cache for decoded local artwork thumbnails.
  static const int _maxArtCacheEntries = 140;
  final LinkedHashMap<String, Uint8List?> _artCache =
      LinkedHashMap<String, Uint8List?>();
  final Map<String, Future<Uint8List?>> _inFlightArt = {};

  @override
  Future<AudioPermissionStatus> getAudioPermissionStatus() async {
    try {
      final raw = await _methodChannel.invokeMethod<String>(
        'getAudioPermissionStatus',
      );
      return AudioPermissionStatus.parse(raw);
    } on MissingPluginException {
      return AudioPermissionStatus.denied;
    } on PlatformException catch (e) {
      AppLogger.error('MediaStoreChannel', 'Permission status check failed', e);
      return AudioPermissionStatus.denied;
    }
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
  }) async {
    try {
      final granted = await _methodChannel.invokeMethod<bool>(
        'requestNotificationPermission',
        <String, Object>{'onlyIfNotAskedBefore': onlyIfNotAskedBefore},
      );
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } catch (e) {
      AppLogger.error(
        'MediaStoreChannel',
        'Notification permission request failed',
        e,
      );
      return false;
    }
  }

  @override
  Future<bool> openAppSettings() async {
    try {
      final opened = await _methodChannel.invokeMethod<bool>('openAppSettings');
      return opened ?? false;
    } catch (e) {
      AppLogger.error('MediaStoreChannel', 'Failed to open app settings', e);
      return false;
    }
  }

  @override
  Future<List<String>> getExternalAudioVolumes() async {
    try {
      final result = await _methodChannel.invokeMethod<List<Object?>>(
        'getExternalAudioVolumes',
      );
      if (result == null) return const [];
      return result.whereType<String>().where((v) => v.isNotEmpty).toList();
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_DENIED') {
        throw const PermissionFailure(
          'Audio access permission is required to read your library.',
        );
      }
      throw MediaStoreFailure('Unable to read device audio volumes.', e);
    }
  }

  @override
  Future<MediaStorePageResult> getAudioTracksPage({
    required String volumeName,
    required int afterId,
    int limit = AppConstants.mediaStorePageSize,
  }) async {
    try {
      final raw = await _methodChannel.invokeMethod<Map<Object?, Object?>>(
        'getAudioTracksPage',
        <String, Object>{
          'volumeName': volumeName,
          'afterId': afterId,
          'limit': limit,
        },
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

      final nextAfterId = switch (raw['nextAfterId']) {
        final int id => id,
        final num id => id.toInt(),
        _ => afterId,
      };
      final hasMore = raw['hasMore'] == true;

      return MediaStorePageResult(
        items: parsed,
        nextAfterId: nextAfterId,
        hasMore: hasMore,
      );
    } on PlatformException catch (e) {
      if (e.code == 'PERMISSION_DENIED') {
        throw const PermissionFailure(
          'Audio access permission was revoked during scanning.',
        );
      }
      throw MediaStoreFailure(
        'Failed to read audio tracks from Android MediaStore.',
        e,
      );
    }
  }

  @override
  Uint8List? peekCachedAlbumArt({
    required String contentUri,
    int? albumId,
    int size = 256,
  }) {
    final cacheKey = '${albumId ?? contentUri}::$size';
    return _artCache[cacheKey];
  }

  @override
  Future<Uint8List?> loadAlbumArt({
    required String contentUri,
    int? albumId,
    int size = 256,
  }) {
    final cacheKey = '${albumId ?? contentUri}::$size';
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
      } catch (_) {
        _putArtCache(cacheKey, null);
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
  }) async {
    try {
      return await _methodChannel.invokeMethod<String>(
        'resolveMediaArtworkFile',
        <String, Object?>{
          'contentUri': contentUri,
          'albumId': albumId,
          'size': size,
        },
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> shareAudioTrack({
    required String contentUri,
    String? title,
    String? mimeType,
  }) async {
    try {
      final ok = await _methodChannel.invokeMethod<bool>(
        'shareAudioTrack',
        <String, Object?>{
          'contentUri': contentUri,
          'title': title,
          'mimeType': mimeType,
        },
      );
      return ok ?? false;
    } catch (e) {
      AppLogger.error('MediaStoreChannel', 'Failed to share audio track', e);
      return false;
    }
  }

  @override
  Future<RingtoneResult> setAsRingtone({
    required String contentUri,
    String? title,
    String? mimeType,
  }) async {
    try {
      final raw = await _methodChannel.invokeMethod<String>(
        'setAsRingtone',
        <String, Object?>{
          'contentUri': contentUri,
          'title': title,
          'mimeType': mimeType,
        },
      );
      return RingtoneResult.parse(raw);
    } catch (e) {
      AppLogger.error('MediaStoreChannel', 'Failed to set ringtone', e);
      return RingtoneResult.failed;
    }
  }

  @override
  Future<DeviceDeleteResult> deleteTrackFromDevice({
    required String contentUri,
  }) async {
    try {
      final raw = await _methodChannel.invokeMethod<String>(
        'deleteTrackFromDevice',
        <String, Object?>{'contentUri': contentUri},
      );
      return DeviceDeleteResult.parse(raw);
    } catch (e) {
      AppLogger.error(
        'MediaStoreChannel',
        'Failed to delete track from device',
        e,
      );
      return DeviceDeleteResult.failed;
    }
  }

  @override
  Stream<void> watchMediaStoreChanges() {
    return _eventChannel.receiveBroadcastStream().map((_) {}).handleError((
      Object error,
    ) {
      AppLogger.debug(
        'MediaStoreChannel',
        'MediaStore event stream error ignored: $error',
      );
    });
  }
}
