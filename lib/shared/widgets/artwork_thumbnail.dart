import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../../core/theme/nyro_tokens.dart';

typedef _ArtRequestKey = (String uri, int? albumId, int decodeSize);

/// Lazily loads a bounded local album thumbnail from Android MediaStore,
/// hydrating synchronously from the LRU cache on frame 0 to prevent list
/// flicker and unnecessary rebuilds during fast scrolling.
class ArtworkThumbnail extends ConsumerStatefulWidget {
  static const String defaultArtworkAsset =
      'assets/images/default_track_artwork.png';

  const ArtworkThumbnail({
    super.key,
    required this.contentUri,
    this.albumId,
    this.size = NyroLayout.trackArtworkSize,
    this.borderRadius = NyroRadius.sm,
    this.decodeSize = 192,
    this.isActive = false,
  });

  final String? contentUri;
  final int? albumId;
  final double size;
  final double borderRadius;
  final int decodeSize;
  final bool isActive;

  @override
  ConsumerState<ArtworkThumbnail> createState() => _ArtworkThumbnailState();
}

class _ArtworkThumbnailState extends ConsumerState<ArtworkThumbnail> {
  Uint8List? _bytes;
  _ArtRequestKey? _loadedKey;

  @override
  void initState() {
    super.initState();
    _loadIfNeeded(isInit: true);
  }

  @override
  void didUpdateWidget(covariant ArtworkThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contentUri != widget.contentUri ||
        oldWidget.albumId != widget.albumId ||
        oldWidget.decodeSize != widget.decodeSize) {
      _loadIfNeeded(isInit: false);
    }
  }

  void _setBytes(Uint8List? next, {required bool isInit}) {
    if (next == _bytes) return;
    if (isInit) {
      _bytes = next;
    } else {
      setState(() => _bytes = next);
    }
  }

  void _loadIfNeeded({required bool isInit}) {
    final uri = widget.contentUri;
    if (uri == null || uri.isEmpty) {
      _loadedKey = null;
      _setBytes(null, isInit: isInit);
      return;
    }

    final albumId = widget.albumId;
    final effectiveAlbumId = albumId != null && albumId > 0 ? albumId : null;
    final key = (uri, effectiveAlbumId, widget.decodeSize);
    if (_loadedKey == key) return;
    _loadedKey = key;

    final client = ref.read(mediaStoreClientProvider);
    final cached = client.peekCachedAlbumArt(
      contentUri: uri,
      albumId: effectiveAlbumId,
      size: widget.decodeSize,
    );
    if (cached != null ||
        client.isAlbumArtCached(contentUri: uri, size: widget.decodeSize)) {
      _setBytes(cached, isInit: isInit);
      return;
    }

    // Clear stale artwork from any previous URI while the new thumbnail loads.
    _setBytes(null, isInit: isInit);

    client
        .loadAlbumArt(
          contentUri: uri,
          albumId: effectiveAlbumId,
          size: widget.decodeSize,
        )
        .then((bytes) {
          if (!mounted || _loadedKey != key) return;
          _setBytes(bytes, isInit: false);
        })
        .catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final radius = BorderRadius.circular(widget.borderRadius);
    final innerRadius = BorderRadius.circular(
      (widget.borderRadius - 1).clamp(0.0, widget.borderRadius),
    );
    final bytes = _bytes;

    final fallback = _FallbackArtwork(
      size: widget.size,
      decodeSize: widget.decodeSize,
      isActive: widget.isActive,
    );

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: tokens.deckElevated,
        borderRadius: radius,
        border: Border.all(
          color: widget.isActive
              ? tokens.accent.withValues(alpha: 0.72)
              : tokens.hairline,
          width: widget.isActive ? 1.4 : 1.0,
        ),
      ),
      child: ClipRRect(
        borderRadius: innerRadius,
        child: bytes != null && bytes.isNotEmpty
            ? Image.memory(
                bytes,
                width: widget.size,
                height: widget.size,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: widget.decodeSize,
                cacheHeight: widget.decodeSize,
                errorBuilder: (_, _, _) => fallback,
              )
            : fallback,
      ),
    );
  }
}

class _FallbackArtwork extends StatelessWidget {
  const _FallbackArtwork({
    required this.size,
    required this.decodeSize,
    required this.isActive,
  });

  final double size;
  final int decodeSize;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    final iconSize = (size * 0.42).clamp(18.0, 72.0);
    return Image.asset(
      ArtworkThumbnail.defaultArtworkAsset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      cacheWidth: decodeSize,
      cacheHeight: decodeSize,
      errorBuilder: (_, _, _) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isActive
                ? const [
                    NyroColors.artworkFallbackActiveStart,
                    NyroColors.artworkFallbackActiveEnd,
                  ]
                : const [
                    NyroColors.artworkFallbackIdleStart,
                    NyroColors.artworkFallbackIdleEnd,
                  ],
          ),
        ),
        child: Center(
          child: Icon(
            Icons.music_note_rounded,
            size: iconSize,
            color: isActive ? tokens.accentSoft : tokens.inkMuted,
          ),
        ),
      ),
    );
  }
}
