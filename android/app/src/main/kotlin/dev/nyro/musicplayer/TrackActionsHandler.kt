package dev.nyro.musicplayer

import android.Manifest
import android.app.Activity
import android.app.RecoverableSecurityException
import android.content.ClipData
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService

class TrackActionsHandler(
    private val appContext: Context,
    private val mainHandler: Handler,
    private val workerExecutor: ExecutorService,
) {
    companion object {
        const val REQUEST_CODE_WRITE_SETTINGS = 4110
        const val REQUEST_CODE_DELETE_TRACK = 4111
        const val REQUEST_CODE_DELETE_TRACK_Q = 4112
        const val REQUEST_CODE_WRITE_STORAGE_DELETE = 4113
    }

    private data class PendingRingtoneRequest(
        val contentUri: String,
        val title: String?,
        val mimeType: String?,
        val result: MethodChannel.Result,
    )

    private data class PendingDeleteRequest(
        val uri: Uri,
        val result: MethodChannel.Result,
    )

    private var pendingRingtone: PendingRingtoneRequest? = null
    private var pendingDelete: PendingDeleteRequest? = null

    fun shareAudioTrack(
        activity: Activity?,
        contentUriString: String,
        title: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        try {
            val uri = Uri.parse(contentUriString)
            val resolvedMime = mimeType?.takeIf { it.isNotBlank() }
                ?: appContext.contentResolver.getType(uri)
                ?: "audio/*"

            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                type = resolvedMime
                putExtra(Intent.EXTRA_STREAM, uri)
                if (!title.isNullOrBlank()) {
                    putExtra(Intent.EXTRA_SUBJECT, title)
                    putExtra(Intent.EXTRA_TITLE, title)
                }
                clipData = ClipData.newRawUri(title ?: "Audio", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }

            val chooser = Intent.createChooser(shareIntent, "Share audio").apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }

            if (activity != null) {
                activity.startActivity(chooser)
            } else {
                chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                appContext.startActivity(chooser)
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("SHARE_ERROR", e.message ?: "Unable to share audio file.", null)
        }
    }

    fun setAsRingtone(
        activity: Activity?,
        contentUriString: String,
        title: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        if (!Settings.System.canWrite(appContext)) {
            if (activity == null) {
                result.success("permissionRequired")
                return
            }
            if (pendingRingtone != null) {
                result.error("RINGTONE_IN_PROGRESS", "A ringtone request is already in progress.", null)
                return
            }
            try {
                pendingRingtone = PendingRingtoneRequest(
                    contentUri = contentUriString,
                    title = title,
                    mimeType = mimeType,
                    result = result,
                )
                val settingsIntent = Intent(
                    Settings.ACTION_MANAGE_WRITE_SETTINGS,
                    Uri.parse("package:${appContext.packageName}"),
                )
                @Suppress("DEPRECATION")
                activity.startActivityForResult(settingsIntent, REQUEST_CODE_WRITE_SETTINGS)
            } catch (e: Exception) {
                pendingRingtone = null
                result.error(
                    "WRITE_SETTINGS_ERROR",
                    e.message ?: "Could not open system settings.",
                    null,
                )
            }
            return
        }

        applyRingtoneAsync(contentUriString, title, mimeType, result)
    }

    fun deleteTrackFromDevice(
        activity: Activity?,
        contentUriString: String,
        result: MethodChannel.Result,
    ) {
        if (pendingDelete != null) {
            result.error("DELETE_IN_PROGRESS", "A delete request is already in progress.", null)
            return
        }

        val uri = Uri.parse(contentUriString)

        workerExecutor.execute {
            if (!uriExists(uri)) {
                mainHandler.post { result.success("deleted") }
                return@execute
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                mainHandler.post {
                    if (activity == null) {
                        result.error("NO_ACTIVITY", "Cannot confirm deletion without an active Activity.", null)
                        return@post
                    }
                    try {
                        val pendingIntent = MediaStore.createDeleteRequest(
                            appContext.contentResolver,
                            listOf(uri),
                        )
                        pendingDelete = PendingDeleteRequest(uri = uri, result = result)
                        @Suppress("DEPRECATION")
                        activity.startIntentSenderForResult(
                            pendingIntent.intentSender,
                            REQUEST_CODE_DELETE_TRACK,
                            null,
                            0,
                            0,
                            0,
                        )
                    } catch (e: Exception) {
                        pendingDelete = null
                        result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
                    }
                }
                return@execute
            }

            if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q) {
                try {
                    val deletedRows = appContext.contentResolver.delete(uri, null, null)
                    val gone = deletedRows > 0 || !uriExists(uri)
                    mainHandler.post { result.success(if (gone) "deleted" else "failed") }
                } catch (e: SecurityException) {
                    val recoverable = e as? RecoverableSecurityException
                    if (recoverable == null || activity == null) {
                        mainHandler.post {
                            result.error("DELETE_ERROR", e.message ?: "Permission required to delete file.", null)
                        }
                        return@execute
                    }
                    mainHandler.post {
                        try {
                            pendingDelete = PendingDeleteRequest(uri = uri, result = result)
                            @Suppress("DEPRECATION")
                            activity.startIntentSenderForResult(
                                recoverable.userAction.actionIntent.intentSender,
                                REQUEST_CODE_DELETE_TRACK_Q,
                                null,
                                0,
                                0,
                                0,
                            )
                        } catch (sendEx: Exception) {
                            pendingDelete = null
                            result.error("DELETE_ERROR", sendEx.message ?: "Unable to confirm deletion.", null)
                        }
                    }
                } catch (e: Exception) {
                    mainHandler.post {
                        result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
                    }
                }
                return@execute
            }

            // Android 8 - 9 (API 26 - 28)
            val hasWrite = ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.WRITE_EXTERNAL_STORAGE,
            ) == PackageManager.PERMISSION_GRANTED
            if (!hasWrite) {
                mainHandler.post {
                    if (activity == null) {
                        result.error("PERMISSION_DENIED", "Storage write permission is required.", null)
                        return@post
                    }
                    pendingDelete = PendingDeleteRequest(uri = uri, result = result)
                    ActivityCompat.requestPermissions(
                        activity,
                        arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                        REQUEST_CODE_WRITE_STORAGE_DELETE,
                    )
                }
                return@execute
            }

            deleteLegacyUriAsync(uri, result)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        when (requestCode) {
            REQUEST_CODE_WRITE_SETTINGS -> {
                val req = pendingRingtone ?: return true
                pendingRingtone = null
                if (Settings.System.canWrite(appContext)) {
                    applyRingtoneAsync(req.contentUri, req.title, req.mimeType, req.result)
                } else {
                    req.result.success("permissionRequired")
                }
                return true
            }

            REQUEST_CODE_DELETE_TRACK -> {
                val req = pendingDelete ?: return true
                pendingDelete = null
                if (resultCode == Activity.RESULT_OK) {
                    req.result.success("deleted")
                } else {
                    req.result.success("cancelled")
                }
                return true
            }

            REQUEST_CODE_DELETE_TRACK_Q -> {
                val req = pendingDelete ?: return true
                pendingDelete = null
                if (resultCode != Activity.RESULT_OK) {
                    req.result.success("cancelled")
                    return true
                }
                deleteLegacyUriAsync(req.uri, req.result)
                return true
            }

            else -> return false
        }
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQUEST_CODE_WRITE_STORAGE_DELETE) {
            return false
        }
        val req = pendingDelete ?: return true
        pendingDelete = null
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            req.result.success("cancelled")
            return true
        }
        deleteLegacyUriAsync(req.uri, req.result)
        return true
    }

    fun dispose() {
        pendingRingtone = null
        pendingDelete = null
    }

    private fun applyRingtoneAsync(
        contentUriString: String,
        title: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        workerExecutor.execute {
            try {
                val sourceUri = Uri.parse(contentUriString)
                try {
                    RingtoneManager.setActualDefaultRingtoneUri(
                        appContext,
                        RingtoneManager.TYPE_RINGTONE,
                        sourceUri,
                    )
                    mainHandler.post { result.success("success") }
                    return@execute
                } catch (_: Exception) {
                    // Fall back to copying into MediaStore Ringtones on strict OEM ROMs.
                }

                val fallbackUri = copyToRingtonesCollection(sourceUri, title, mimeType)
                if (fallbackUri != null) {
                    RingtoneManager.setActualDefaultRingtoneUri(
                        appContext,
                        RingtoneManager.TYPE_RINGTONE,
                        fallbackUri,
                    )
                    mainHandler.post { result.success("success") }
                } else {
                    mainHandler.post { result.success("failed") }
                }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("RINGTONE_ERROR", e.message ?: "Unable to set ringtone.", null)
                }
            }
        }
    }

    private fun copyToRingtonesCollection(
        sourceUri: Uri,
        title: String?,
        mimeType: String?,
    ): Uri? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val resolver = appContext.contentResolver
        val resolvedMime = mimeType?.takeIf { it.isNotBlank() }
            ?: resolver.getType(sourceUri)
            ?: "audio/mpeg"
        val cleanTitle = (title?.trim()?.takeIf { it.isNotEmpty() } ?: "NYRO_Ringtone")
            .replace(Regex("[^a-zA-Z0-9._ -]"), "_")
        val ext = when {
            resolvedMime.contains("mpeg") || resolvedMime.contains("mp3") -> "mp3"
            resolvedMime.contains("mp4") || resolvedMime.contains("m4a") || resolvedMime.contains("aac") -> "m4a"
            resolvedMime.contains("ogg") -> "ogg"
            resolvedMime.contains("wav") -> "wav"
            resolvedMime.contains("flac") -> "flac"
            else -> "mp3"
        }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, "$cleanTitle.$ext")
            put(MediaStore.MediaColumns.MIME_TYPE, resolvedMime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_RINGTONES)
            put(MediaStore.Audio.Media.TITLE, title?.trim()?.takeIf { it.isNotEmpty() } ?: cleanTitle)
            put(MediaStore.Audio.Media.IS_RINGTONE, 1)
            put(MediaStore.Audio.Media.IS_PENDING, 1)
        }
        val targetUri = resolver.insert(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, values)
            ?: return null
        try {
            resolver.openInputStream(sourceUri)?.use { input ->
                resolver.openOutputStream(targetUri)?.use { output ->
                    input.copyTo(output)
                } ?: throw IllegalStateException("Could not open ringtone output stream.")
            } ?: throw IllegalStateException("Could not open source audio stream.")

            val publishValues = ContentValues().apply {
                put(MediaStore.Audio.Media.IS_PENDING, 0)
            }
            resolver.update(targetUri, publishValues, null, null)
            return targetUri
        } catch (e: Exception) {
            try {
                resolver.delete(targetUri, null, null)
            } catch (_: Exception) {
            }
            return null
        }
    }

    private fun deleteLegacyUriAsync(uri: Uri, result: MethodChannel.Result) {
        workerExecutor.execute {
            try {
                val deletedRows = appContext.contentResolver.delete(uri, null, null)
                val gone = deletedRows > 0 || !uriExists(uri)
                mainHandler.post { result.success(if (gone) "deleted" else "failed") }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
                }
            }
        }
    }

    private fun uriExists(uri: Uri): Boolean {
        return try {
            appContext.contentResolver.query(
                uri,
                arrayOf(MediaStore.Audio.Media._ID),
                null,
                null,
                null,
            )?.use { cursor ->
                cursor.moveToFirst()
            } == true
        } catch (_: Exception) {
            false
        }
    }
}
