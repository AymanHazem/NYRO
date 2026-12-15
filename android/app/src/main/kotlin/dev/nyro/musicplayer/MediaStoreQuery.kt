package dev.nyro.musicplayer

import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.database.Cursor
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Shader
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.util.Log
import android.util.Size
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream

class MediaStoreQuery(private val context: Context) {
    companion object {
        private const val TAG = "NyroMediaStoreQuery"
        private const val DEFAULT_LIMIT = 300
        private const val MAX_LIMIT = 500
    }

    fun getExternalAudioVolumes(): List<String> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val volumes = MediaStore.getExternalVolumeNames(context)
            if (volumes.isNotEmpty()) {
                return volumes.sorted()
            }
        }
        return listOf(MediaStore.VOLUME_EXTERNAL)
    }

    fun getAudioTracksPage(
        volumeName: String,
        afterId: Long,
        requestedLimit: Int,
    ): Map<String, Any?> {
        val limit = requestedLimit.coerceIn(1, MAX_LIMIT)
        val collectionUri = collectionUriForVolume(volumeName)

        val projection = buildList {
            add(MediaStore.Audio.Media._ID)
            add(MediaStore.Audio.Media.DISPLAY_NAME)
            add(MediaStore.Audio.Media.TITLE)
            add(MediaStore.Audio.Media.ARTIST)
            add(MediaStore.Audio.Media.ALBUM)
            add(MediaStore.Audio.Media.DURATION)
            add(MediaStore.Audio.Media.MIME_TYPE)
            add(MediaStore.Audio.Media.SIZE)
            add(MediaStore.Audio.Media.DATE_ADDED)
            add(MediaStore.Audio.Media.DATE_MODIFIED)
            add(MediaStore.Audio.Media.ALBUM_ID)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                add(MediaStore.Audio.Media.RELATIVE_PATH)
            }
        }.toTypedArray()

        val selection = "${MediaStore.Audio.Media._ID} > ?"
        val selectionArgs = arrayOf(afterId.toString())

        val items = ArrayList<Map<String, Any?>>(limit)
        var hasMore = false
        var lastId = afterId

        val cursor: Cursor? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val queryArgs = Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
                putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, selectionArgs)
                putStringArray(
                    ContentResolver.QUERY_ARG_SORT_COLUMNS,
                    arrayOf(MediaStore.Audio.Media._ID),
                )
                putInt(
                    ContentResolver.QUERY_ARG_SORT_DIRECTION,
                    ContentResolver.QUERY_SORT_DIRECTION_ASCENDING,
                )
                putInt(ContentResolver.QUERY_ARG_LIMIT, limit + 1)
            }
            context.contentResolver.query(collectionUri, projection, queryArgs, null)
        } else {
            context.contentResolver.query(
                collectionUri,
                projection,
                selection,
                selectionArgs,
                "${MediaStore.Audio.Media._ID} ASC",
            )
        }

        cursor?.use { c ->
            val idIdx = c.getColumnIndex(MediaStore.Audio.Media._ID)
            val displayNameIdx = c.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME)
            val titleIdx = c.getColumnIndex(MediaStore.Audio.Media.TITLE)
            val artistIdx = c.getColumnIndex(MediaStore.Audio.Media.ARTIST)
            val albumIdx = c.getColumnIndex(MediaStore.Audio.Media.ALBUM)
            val durationIdx = c.getColumnIndex(MediaStore.Audio.Media.DURATION)
            val mimeIdx = c.getColumnIndex(MediaStore.Audio.Media.MIME_TYPE)
            val sizeIdx = c.getColumnIndex(MediaStore.Audio.Media.SIZE)
            val dateAddedIdx = c.getColumnIndex(MediaStore.Audio.Media.DATE_ADDED)
            val dateModifiedIdx = c.getColumnIndex(MediaStore.Audio.Media.DATE_MODIFIED)
            val albumIdIdx = c.getColumnIndex(MediaStore.Audio.Media.ALBUM_ID)
            val relativePathIdx = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                c.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)
            } else {
                -1
            }

            while (c.moveToNext()) {
                if (items.size >= limit) {
                    hasMore = true
                    break
                }

                if (idIdx < 0 || c.isNull(idIdx)) {
                    Log.d(TAG, "Skipping MediaStore row with missing _ID")
                    continue
                }

                val rowId = c.getLong(idIdx)
                if (rowId <= 0L) {
                    Log.d(TAG, "Skipping MediaStore row with non-positive _ID=$rowId")
                    continue
                }

                val contentUri = ContentUris.withAppendedId(collectionUri, rowId).toString()
                val displayName = readNullableString(c, displayNameIdx)
                val rawTitle = readNullableString(c, titleIdx)
                val resolvedTitle = normalizeTitle(rawTitle, displayName)

                val item = hashMapOf<String, Any?>(
                    "volumeName" to volumeName,
                    "mediaStoreId" to rowId,
                    "contentUri" to contentUri,
                    "displayName" to displayName,
                    "title" to resolvedTitle,
                    "artist" to cleanUnknownTag(readNullableString(c, artistIdx)),
                    "album" to cleanUnknownTag(readNullableString(c, albumIdx)),
                    "durationMs" to readPositiveNullableLong(c, durationIdx),
                    "mimeType" to readNullableString(c, mimeIdx),
                    "sizeBytes" to readNonNegativeNullableLong(c, sizeIdx),
                    "dateAddedSeconds" to readNonNegativeNullableLong(c, dateAddedIdx),
                    "dateModifiedSeconds" to readNonNegativeNullableLong(c, dateModifiedIdx),
                    "albumId" to readPositiveNullableLong(c, albumIdIdx),
                    "relativePath" to readNullableString(c, relativePathIdx),
                )
                items.add(item)
                lastId = rowId
            }
        }

        return hashMapOf(
            "items" to items,
            "nextAfterId" to lastId,
            "hasMore" to hasMore,
        )
    }

    fun loadAlbumArtBytes(
        contentUriString: String,
        albumId: Long?,
        sizePx: Int,
    ): ByteArray? {
        val targetSize = sizePx.coerceIn(64, 512)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val bitmap = context.contentResolver.loadThumbnail(
                    Uri.parse(contentUriString),
                    Size(targetSize, targetSize),
                    null,
                )
                return encodeBitmap(bitmap)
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
                    val bitmap = context.contentResolver.openInputStream(albumArtUri)?.use { stream ->
                        BitmapFactory.decodeStream(stream, null, decodeOptions)
                    }
                    if (bitmap != null) {
                        return encodeBitmap(bitmap)
                    }
                }
            } catch (_: Exception) {
                return null
            }
        }

        return null
    }

    fun resolveMediaArtworkFile(
        contentUriString: String,
        albumId: Long?,
        sizePx: Int = 512,
    ): String? {
        return try {
            val cacheDir = File(context.cacheDir, "nyro_media_art").apply {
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

            val bytes = loadAlbumArtBytes(
                contentUriString = contentUriString,
                albumId = albumId,
                sizePx = sizePx,
            )
            if (bytes != null && bytes.isNotEmpty()) {
                val squareBytes = centerCropSquareJpeg(bytes, sizePx) ?: bytes
                FileOutputStream(trackArtFile).use { it.write(squareBytes) }
                pruneArtworkCache(cacheDir)
                return trackArtFile.absolutePath
            }

            ensureDefaultArtworkFile(cacheDir).absolutePath
        } catch (e: Exception) {
            Log.d(TAG, "Failed to resolve media artwork file: ${e.message}")
            null
        }
    }

    private fun ensureDefaultArtworkFile(cacheDir: File): File {
        val fallback = File(cacheDir, "nyro_default_cover_v2.png")
        if (fallback.exists() && fallback.length() > 0L) {
            return fallback
        }

        val decoded = BitmapFactory.decodeResource(
            context.resources,
            R.drawable.default_track_artwork,
        )
        if (decoded != null) {
            try {
                FileOutputStream(fallback).use { out ->
                    decoded.compress(Bitmap.CompressFormat.PNG, 100, out)
                }
                return fallback
            } finally {
                decoded.recycle()
            }
        }

        val size = 512
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        try {
            val canvas = Canvas(bitmap)
            val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(
                    0f,
                    0f,
                    size.toFloat(),
                    size.toFloat(),
                    intArrayOf(
                        Color.parseColor("#141320"),
                        Color.parseColor("#2A1D4D"),
                        Color.parseColor("#8B5CF6"),
                    ),
                    floatArrayOf(0f, 0.58f, 1f),
                    Shader.TileMode.CLAMP,
                )
            }
            canvas.drawRect(0f, 0f, size.toFloat(), size.toFloat(), bgPaint)

            // Draw subtle dark radial veil for NYRO's restrained dark aesthetic.
            val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = 6f
                color = Color.argb(42, 196, 181, 253)
            }
            canvas.drawCircle(size * 0.5f, size * 0.5f, size * 0.34f, ringPaint)

            // Draw crisp centered music note mark.
            val notePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                color = Color.parseColor("#F5F3FA")
            }
            canvas.drawCircle(size * 0.43f, size * 0.62f, size * 0.088f, notePaint)
            val stemPath = Path().apply {
                moveTo(size * 0.485f, size * 0.62f)
                lineTo(size * 0.485f, size * 0.28f)
                lineTo(size * 0.67f, size * 0.28f)
                lineTo(size * 0.67f, size * 0.365f)
                lineTo(size * 0.545f, size * 0.365f)
                lineTo(size * 0.545f, size * 0.62f)
                close()
            }
            canvas.drawPath(stemPath, notePaint)

            FileOutputStream(fallback).use { out ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            }
        } finally {
            bitmap.recycle()
        }
        return fallback
    }

    private fun centerCropSquareJpeg(rawBytes: ByteArray, targetSize: Int): ByteArray? {
        val decoded = BitmapFactory.decodeByteArray(rawBytes, 0, rawBytes.size) ?: return null
        return try {
            val side = minOf(decoded.width, decoded.height)
            if (side <= 0) return null
            val x = (decoded.width - side) / 2
            val y = (decoded.height - side) / 2
            val cropped = if (decoded.width == decoded.height) {
                decoded
            } else {
                Bitmap.createBitmap(decoded, x, y, side, side)
            }
            val scaled = if (side > targetSize) {
                Bitmap.createScaledBitmap(cropped, targetSize, targetSize, true)
            } else {
                cropped
            }
            try {
                val out = ByteArrayOutputStream()
                scaled.compress(Bitmap.CompressFormat.JPEG, 88, out)
                out.toByteArray()
            } finally {
                if (scaled !== cropped) scaled.recycle()
                if (cropped !== decoded) cropped.recycle()
            }
        } finally {
            decoded.recycle()
        }
    }

    private fun pruneArtworkCache(cacheDir: File) {
        val files = cacheDir.listFiles { file ->
            file.isFile && !file.name.startsWith("nyro_default_cover")
        } ?: return
        if (files.size <= 60) return
        files.sortBy { it.lastModified() }
        for (i in 0 until (files.size - 45)) {
            files[i].delete()
        }
    }

    private fun collectionUriForVolume(volumeName: String): Uri {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && volumeName.isNotBlank()) {
            MediaStore.Audio.Media.getContentUri(volumeName)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }
    }

    private fun readNullableString(cursor: Cursor, index: Int): String? {
        if (index < 0 || cursor.isNull(index)) return null
        val value = cursor.getString(index)?.trim()
        return if (value.isNullOrEmpty()) null else value
    }

    private fun readPositiveNullableLong(cursor: Cursor, index: Int): Long? {
        if (index < 0 || cursor.isNull(index)) return null
        val value = cursor.getLong(index)
        return if (value > 0L) value else null
    }

    private fun readNonNegativeNullableLong(cursor: Cursor, index: Int): Long? {
        if (index < 0 || cursor.isNull(index)) return null
        val value = cursor.getLong(index)
        return if (value >= 0L) value else null
    }

    private fun cleanUnknownTag(raw: String?): String? {
        if (raw.isNullOrBlank()) return null
        if (raw.equals("<unknown>", ignoreCase = true)) return null
        return raw
    }

    private fun normalizeTitle(rawTitle: String?, displayName: String?): String? {
        val cleaned = cleanUnknownTag(rawTitle)
        if (!cleaned.isNullOrBlank()) return cleaned
        if (displayName.isNullOrBlank()) return null
        val dotIndex = displayName.lastIndexOf('.')
        return if (dotIndex > 0) displayName.substring(0, dotIndex).trim() else displayName
    }

    private fun computeSampleSize(width: Int, height: Int, reqSize: Int): Int {
        var sample = 1
        while (width / (sample * 2) >= reqSize && height / (sample * 2) >= reqSize) {
            sample *= 2
        }
        return sample
    }

    private fun encodeBitmap(bitmap: Bitmap): ByteArray {
        val stream = ByteArrayOutputStream()
        try {
            bitmap.compress(Bitmap.CompressFormat.JPEG, 82, stream)
            return stream.toByteArray()
        } finally {
            bitmap.recycle()
        }
    }
}
