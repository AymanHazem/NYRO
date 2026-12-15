package dev.nyro.musicplayer

import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.MediaStore
import android.util.Log

class MediaStoreQuery(private val context: Context) {
    companion object {
        private const val TAG = "NyroMediaStoreQuery"
        private const val MAX_LIMIT = 500
        const val LEGACY_EXTERNAL_VOLUME = "external"
    }

    fun getExternalAudioVolumes(): List<String> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val volumes = MediaStore.getExternalVolumeNames(context)
            if (volumes.isNotEmpty()) {
                return volumes.sorted()
            }
        }
        val fallbackVolume = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.VOLUME_EXTERNAL
        } else {
            LEGACY_EXTERNAL_VOLUME
        }
        return listOf(fallbackVolume)
    }

    fun getMediaStoreChangeToken(): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        return try {
            val volumes = MediaStore.getExternalVolumeNames(context).sorted()
            if (volumes.isEmpty()) return null
            volumes.joinToString(separator = "|") { volume ->
                val version = MediaStore.getVersion(context, volume)
                val generation = MediaStore.getGeneration(context, volume)
                "$volume:$version:$generation"
            }
        } catch (_: Exception) {
            null
        }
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
            val baseSort = "${MediaStore.Audio.Media._ID} ASC"
            try {
                context.contentResolver.query(
                    collectionUri,
                    projection,
                    selection,
                    selectionArgs,
                    "$baseSort LIMIT ${limit + 1}",
                )
            } catch (_: IllegalArgumentException) {
                // Some patched Android 10 MediaProviders reject inline LIMIT in sortOrder.
                context.contentResolver.query(
                    collectionUri,
                    projection,
                    selection,
                    selectionArgs,
                    baseSort,
                )
            }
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
                val resolvedTitle = normalizeTitle(readNullableString(c, titleIdx), displayName)

                items.add(
                    hashMapOf(
                        "volumeName" to volumeName,
                        "mediaStoreId" to rowId,
                        "contentUri" to contentUri,
                        "displayName" to displayName,
                        "title" to resolvedTitle,
                        "artist" to cleanUnknownTag(readNullableString(c, artistIdx)),
                        "album" to cleanUnknownTag(readNullableString(c, albumIdx)),
                        "durationMs" to readLongIf(c, durationIdx, minValue = 1L),
                        "mimeType" to readNullableString(c, mimeIdx),
                        "sizeBytes" to readLongIf(c, sizeIdx, minValue = 0L),
                        "dateAddedSeconds" to readLongIf(c, dateAddedIdx, minValue = 0L),
                        "dateModifiedSeconds" to readLongIf(c, dateModifiedIdx, minValue = 0L),
                        "albumId" to readLongIf(c, albumIdIdx, minValue = 1L),
                        "relativePath" to readNullableString(c, relativePathIdx),
                    ),
                )
                lastId = rowId
            }
        }

        return hashMapOf(
            "items" to items,
            "nextAfterId" to lastId,
            "hasMore" to hasMore,
        )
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

    private fun readLongIf(cursor: Cursor, index: Int, minValue: Long): Long? {
        if (index < 0 || cursor.isNull(index)) return null
        val value = cursor.getLong(index)
        return if (value >= minValue) value else null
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
}
