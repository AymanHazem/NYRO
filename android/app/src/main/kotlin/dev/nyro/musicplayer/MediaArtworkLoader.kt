package dev.nyro.musicplayer

import android.content.ContentUris
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.util.Log
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream

class MediaArtworkLoader(private val context: Context) {
    companion object {
        private const val TAG = "NyroMediaArtworkLoader"
        private const val ART_CACHE_DIR = "nyro_media_art"
        private const val DEFAULT_COVER_FILENAME = "nyro_default_cover_v2.png"
        private const val MAX_CACHE_FILES = 60
        private const val PRUNE_TO_FILES = 45
    }

    fun loadAlbumArtBytes(
        contentUriString: String,
        albumId: Long?,
        sizePx: Int,
    ): ByteArray? {
        val targetSize = sizePx.coerceIn(64, 512)
        val bitmap = loadAlbumArtBitmap(contentUriString, albumId, targetSize) ?: return null
        return try {
            compressJpeg(bitmap, quality = 82)
        } finally {
            bitmap.recycle()
        }
    }

    fun resolveMediaArtworkFile(
        contentUriString: String,
        albumId: Long?,
        sizePx: Int = 512,
    ): String? {
        return try {
            val targetSize = sizePx.coerceIn(64, 512)
            val cacheDir = File(context.cacheDir, ART_CACHE_DIR).apply {
                if (!exists()) mkdirs()
            }
            val key = if (albumId != null && albumId > 0L) {
                "album_sq_$albumId"
            } else {
                "uri_sq_${contentUriString.hashCode().toUInt()}"
            }
            val trackArtFile = File(cacheDir, "$key.jpg")
            if (trackArtFile.exists() && trackArtFile.length() > 0L) {
                return trackArtFile.absolutePath
            }

            val bitmap = loadAlbumArtBitmap(contentUriString, albumId, targetSize)
            if (bitmap != null) {
                val squareBytes = try {
                    cropScaleSquareJpeg(bitmap, targetSize)
                } finally {
                    bitmap.recycle()
                }
                if (squareBytes != null && squareBytes.isNotEmpty()) {
                    writeFileAtomically(trackArtFile) { it.write(squareBytes) }
                    pruneArtworkCache(cacheDir)
                    return trackArtFile.absolutePath
                }
            }

            ensureDefaultArtworkFile(cacheDir).absolutePath
        } catch (e: Exception) {
            Log.d(TAG, "Failed to resolve media artwork file: ${e.message}")
            null
        }
    }

    private fun loadAlbumArtBitmap(
        contentUriString: String,
        albumId: Long?,
        targetSize: Int,
    ): Bitmap? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                return context.contentResolver.loadThumbnail(
                    Uri.parse(contentUriString),
                    Size(targetSize, targetSize),
                    null,
                )
            } catch (_: Exception) {
                // Fall through to album art URI lookup if track thumbnail is unavailable.
            }
        }

        if (albumId != null && albumId > 0L) {
            try {
                val albumArtBase = Uri.parse("content://media/external/audio/albumart")
                val albumArtUri = ContentUris.withAppendedId(albumArtBase, albumId)

                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                context.contentResolver.openInputStream(albumArtUri)?.use { stream ->
                    BitmapFactory.decodeStream(stream, null, bounds)
                }
                if (bounds.outWidth > 0 && bounds.outHeight > 0) {
                    val decodeOptions = BitmapFactory.Options().apply {
                        inSampleSize = computeSampleSize(
                            bounds.outWidth,
                            bounds.outHeight,
                            targetSize,
                        )
                    }
                    return context.contentResolver.openInputStream(albumArtUri)?.use { stream ->
                        BitmapFactory.decodeStream(stream, null, decodeOptions)
                    }
                }
            } catch (_: Exception) {
                return null
            }
        }

        return null
    }

    private fun ensureDefaultArtworkFile(cacheDir: File): File {
        val fallback = File(cacheDir, DEFAULT_COVER_FILENAME)
        if (fallback.exists() && fallback.length() > 0L) {
            return fallback
        }

        writeFileAtomically(fallback) { out ->
            context.resources.openRawResource(R.drawable.default_track_artwork).use { input ->
                input.copyTo(out)
            }
        }
        return fallback
    }

    private fun cropScaleSquareJpeg(source: Bitmap, targetSize: Int): ByteArray? {
        val side = minOf(source.width, source.height)
        if (side <= 0) return null
        val x = (source.width - side) / 2
        val y = (source.height - side) / 2
        val cropped = if (source.width == source.height) {
            source
        } else {
            Bitmap.createBitmap(source, x, y, side, side)
        }
        val scaled = if (side > targetSize) {
            Bitmap.createScaledBitmap(cropped, targetSize, targetSize, true)
        } else {
            cropped
        }
        return try {
            compressJpeg(scaled, quality = 88)
        } finally {
            if (scaled !== cropped) scaled.recycle()
            if (cropped !== source) cropped.recycle()
        }
    }

    private fun compressJpeg(bitmap: Bitmap, quality: Int): ByteArray {
        val stream = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, quality, stream)
        return stream.toByteArray()
    }

    private inline fun writeFileAtomically(target: File, write: (FileOutputStream) -> Unit) {
        val temp = File(target.parentFile, "${target.name}.tmp")
        try {
            FileOutputStream(temp).use { out ->
                write(out)
                out.fd.sync()
            }
            if (!temp.renameTo(target)) {
                temp.copyTo(target, overwrite = true)
                temp.delete()
            }
        } catch (e: Exception) {
            temp.delete()
            throw e
        }
    }

    private fun pruneArtworkCache(cacheDir: File) {
        val files = cacheDir.listFiles { file ->
            file.isFile &&
                !file.name.startsWith("nyro_default_cover") &&
                !file.name.endsWith(".tmp")
        } ?: return
        if (files.size <= MAX_CACHE_FILES) return
        files.sortBy { it.lastModified() }
        for (i in 0 until (files.size - PRUNE_TO_FILES)) {
            files[i].delete()
        }
    }

    private fun computeSampleSize(width: Int, height: Int, reqSize: Int): Int {
        var sample = 1
        while (width / (sample * 2) >= reqSize && height / (sample * 2) >= reqSize) {
            sample *= 2
        }
        return sample
    }
}
