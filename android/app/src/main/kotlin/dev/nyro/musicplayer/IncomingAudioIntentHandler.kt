package dev.nyro.musicplayer

import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Log
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import kotlin.math.abs

class IncomingAudioIntentHandler(
    private val appContext: Context,
    private val dispatcher: PluginDispatcher,
) : EventChannel.StreamHandler {

    companion object {
        private const val TAG = "NyroIncomingAudio"
        private const val EXTRA_CONSUMED = "dev.nyro.musicplayer.extra.EXTERNAL_AUDIO_CONSUMED"
        private val AUDIO_EXTENSIONS = setOf(
            "mp3", "m4a", "aac", "flac", "wav", "ogg", "oga",
            "opus", "amr", "wma", "webm", "3gp", "mka", "mp4",
        )
    }

    private data class RawIncomingAudio(
        val uri: Uri,
        val intentMimeType: String?,
    )

    private var eventSink: EventChannel.EventSink? = null
    private var pendingIntent: RawIncomingAudio? = null

    fun handleIntent(intent: Intent?): Boolean {
        val raw = extractAudioIntent(intent) ?: return false
        val sink = eventSink
        if (sink != null) {
            resolveAndEmit(raw, sink)
        } else {
            pendingIntent = raw
        }
        return true
    }

    fun consumeInitialExternalAudio(result: MethodChannel.Result) {
        val raw = pendingIntent
        pendingIntent = null
        if (raw == null) {
            result.success(null)
            return
        }
        dispatcher.runNullableAsync(result) {
            resolveMetadata(raw)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        val raw = pendingIntent
        if (raw != null && events != null) {
            pendingIntent = null
            resolveAndEmit(raw, events)
        }
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    fun dispose() {
        eventSink = null
        pendingIntent = null
    }

    private fun resolveAndEmit(raw: RawIncomingAudio, sink: EventChannel.EventSink) {
        dispatcher.runWorker {
            val payload = resolveMetadata(raw)
            dispatcher.postMain {
                if (eventSink === sink) {
                    sink.success(payload)
                } else {
                    pendingIntent = raw
                }
            }
        }
    }

    private fun extractAudioIntent(intent: Intent?): RawIncomingAudio? {
        if (intent == null) return null
        if (intent.action != Intent.ACTION_VIEW) return null
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return null
        if (intent.getBooleanExtra(EXTRA_CONSUMED, false)) return null

        val uri = intent.data ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
            ?: return null
        val scheme = uri.scheme?.lowercase()
        if (scheme != "content" && scheme != "file") return null

        intent.putExtra(EXTRA_CONSUMED, true)

        if (scheme == "content" &&
            (intent.flags and Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION) != 0
        ) {
            runCatching {
                appContext.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION,
                )
            }
        }

        return RawIncomingAudio(
            uri = uri,
            intentMimeType = intent.type?.trim()?.takeIf { it.isNotEmpty() },
        )
    }

    private fun resolveMetadata(raw: RawIncomingAudio): Map<String, Any?> {
        val uri = raw.uri
        val uriString = uri.toString()
        val scheme = uri.scheme?.lowercase()

        var displayName: String? = null
        var sizeBytes: Long? = null
        var mimeType: String? = raw.intentMimeType
        var errorMessage: String? = null

        if (scheme == "content") {
            val readable = verifyContentUriReadable(uri)
            if (readable != null) {
                errorMessage = readable
            } else {
                val resolver = appContext.contentResolver
                if (mimeType == null) {
                    mimeType = runCatching { resolver.getType(uri) }.getOrNull()
                        ?.trim()
                        ?.takeIf { it.isNotEmpty() }
                }
                runCatching {
                    resolver.query(
                        uri,
                        arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE),
                        null,
                        null,
                        null,
                    )?.use { cursor ->
                        if (cursor.moveToFirst()) {
                            val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                            if (nameIdx >= 0 && !cursor.isNull(nameIdx)) {
                                displayName = cursor.getString(nameIdx)?.trim()?.takeIf { it.isNotEmpty() }
                            }
                            val sizeIdx = cursor.getColumnIndex(OpenableColumns.SIZE)
                            if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) {
                                val parsed = cursor.getLong(sizeIdx)
                                if (parsed > 0L) sizeBytes = parsed
                            }
                        }
                    }
                }
            }
        } else if (scheme == "file") {
            val filePath = uri.path
            val file = filePath?.let { File(it) }
            if (file == null || !file.exists() || !file.isFile || !file.canRead()) {
                errorMessage = "This audio file cannot be accessed on the device."
            } else {
                displayName = file.name.takeIf { it.isNotBlank() }
                val len = file.length()
                if (len > 0L) sizeBytes = len
            }
        }

        var title: String? = null
        var artist: String? = null
        var album: String? = null
        var durationMs: Long? = null

        if (errorMessage == null) {
            val retriever = MediaMetadataRetriever()
            try {
                retriever.setDataSource(appContext, uri)
                title = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
                    ?.trim()
                    ?.takeIf { it.isNotEmpty() }
                artist = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)
                    ?.trim()
                    ?.takeIf { it.isNotEmpty() }
                album = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM)
                    ?.trim()
                    ?.takeIf { it.isNotEmpty() }
                durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                    ?.trim()
                    ?.toLongOrNull()
                    ?.takeIf { it > 0L }
                if (mimeType == null) {
                    mimeType = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_MIMETYPE)
                        ?.trim()
                        ?.takeIf { it.isNotEmpty() }
                }
            } catch (e: Exception) {
                Log.d(TAG, "MediaMetadataRetriever failed for external URI: ${e.message}")
            } finally {
                runCatching { retriever.release() }
            }
        }

        val resolvedTitle = title
            ?: stripAudioExtension(displayName)
            ?: stripAudioExtension(uri.lastPathSegment)

        val mediaStoreId = if (errorMessage == null) {
            resolveMediaStoreId(
                uri = uri,
                displayName = displayName,
                sizeBytes = sizeBytes,
                durationMs = durationMs,
            )
        } else {
            null
        }

        return mapOf(
            "contentUri" to uriString,
            "mediaStoreId" to mediaStoreId,
            "displayName" to stripAudioExtension(displayName),
            "title" to resolvedTitle,
            "artist" to artist,
            "album" to album,
            "durationMs" to durationMs,
            "mimeType" to mimeType,
            "sizeBytes" to sizeBytes,
            "error" to errorMessage,
        )
    }

    private fun resolveMediaStoreId(
        uri: Uri,
        displayName: String?,
        sizeBytes: Long?,
        durationMs: Long?,
    ): Long? {
        extractMediaStoreAudioId(uri)?.let { return it }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q &&
            uri.scheme.equals("content", ignoreCase = true)
        ) {
            runCatching { MediaStore.getMediaUri(appContext, uri) }
                .getOrNull()
                ?.let { mediaUri -> extractMediaStoreAudioId(mediaUri) }
                ?.let { return it }
        }

        if (!displayName.isNullOrBlank() && sizeBytes != null && sizeBytes > 0L) {
            val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Audio.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
            } else {
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            }
            val matches = mutableListOf<Pair<Long, Long?>>()
            runCatching {
                appContext.contentResolver.query(
                    collection,
                    arrayOf(MediaStore.Audio.Media._ID, MediaStore.Audio.Media.DURATION),
                    "${MediaStore.Audio.Media.DISPLAY_NAME} = ? AND ${MediaStore.Audio.Media.SIZE} = ?",
                    arrayOf(displayName, sizeBytes.toString()),
                    null,
                )?.use { cursor ->
                    val idIdx = cursor.getColumnIndex(MediaStore.Audio.Media._ID)
                    val durIdx = cursor.getColumnIndex(MediaStore.Audio.Media.DURATION)
                    while (cursor.moveToNext()) {
                        if (idIdx >= 0 && !cursor.isNull(idIdx)) {
                            val id = cursor.getLong(idIdx)
                            val dur = if (durIdx >= 0 && !cursor.isNull(durIdx)) {
                                cursor.getLong(durIdx)
                            } else {
                                null
                            }
                            if (id > 0L) matches.add(id to dur)
                        }
                    }
                }
            }
            if (matches.size == 1) return matches.first().first
            if (matches.size > 1 && durationMs != null && durationMs > 0L) {
                val durFiltered = matches.filter { (_, dur) ->
                    dur != null && abs(dur - durationMs) <= 2000L
                }
                if (durFiltered.size == 1) return durFiltered.first().first
            }
        }

        return null
    }

    private fun extractMediaStoreAudioId(uri: Uri): Long? {
        if (!uri.scheme.equals("content", ignoreCase = true)) return null
        if (!uri.authority.equals(MediaStore.AUTHORITY, ignoreCase = true)) return null
        val segments = uri.pathSegments
        if (segments.size < 3 || !segments.contains("audio")) return null
        return runCatching { ContentUris.parseId(uri) }.getOrNull()?.takeIf { it > 0L }
    }

    private fun verifyContentUriReadable(uri: Uri): String? {
        return try {
            val afd = appContext.contentResolver.openAssetFileDescriptor(uri, "r")
            if (afd == null) {
                "This audio file could not be opened."
            } else {
                afd.close()
                null
            }
        } catch (_: SecurityException) {
            "Permission to read this audio file was denied."
        } catch (_: FileNotFoundException) {
            "This audio file is no longer available on the device."
        } catch (e: Exception) {
            Log.d(TAG, "Unable to open external content URI: ${e.message}")
            "Unable to open this audio file."
        }
    }

    private fun stripAudioExtension(rawName: String?): String? {
        val cleaned = rawName?.trim()?.substringAfterLast('/')?.trim()
        if (cleaned.isNullOrEmpty()) return null
        val dot = cleaned.lastIndexOf('.')
        if (dot <= 0 || dot >= cleaned.length - 1) return cleaned
        val ext = cleaned.substring(dot + 1).lowercase()
        return if (ext in AUDIO_EXTENSIONS) {
            cleaned.substring(0, dot).trim().takeIf { it.isNotEmpty() } ?: cleaned
        } else {
            cleaned
        }
    }
}
