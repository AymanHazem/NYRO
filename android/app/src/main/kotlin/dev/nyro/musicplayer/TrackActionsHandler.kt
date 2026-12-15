package dev.nyro.musicplayer

import android.Manifest
import android.app.Activity
import android.app.RecoverableSecurityException
import android.content.ClipData
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentSender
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
    private val activityProvider: () -> Activity?,
    private val mainHandler: Handler,
    private val workerExecutor: ExecutorService,
    private val isDisposed: () -> Boolean,
) {
    companion object {
        private val FILENAME_SANITIZE_REGEX = Regex("[^\\p{L}\\p{N}._ -]")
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
        contentUriString: String,
        title: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        try {
            val uri = Uri.parse(contentUriString)
            val resolvedMime = resolveMimeType(uri, mimeType, fallback = "audio/*")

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

            val activity = activeActivity()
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
        contentUriString: String,
        title: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        if (!Settings.System.canWrite(appContext)) {
            val activity = activeActivity()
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
                activity.startActivityForResult(settingsIntent, RequestCodes.WRITE_SETTINGS)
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
        contentUriString: String,
        result: MethodChannel.Result,
    ) {
        if (pendingDelete != null) {
            result.error("DELETE_IN_PROGRESS", "A delete request is already in progress.", null)
            return
        }

        val uri = Uri.parse(contentUriString)
        // Reserve the slot synchronously on the main thread so concurrent
        // delete calls cannot race past the guard while uriExists() runs.
        val request = PendingDeleteRequest(uri = uri, result = result)
        pendingDelete = request

        runBackground {
            if (!uriExists(uri)) {
                finishDelete(request) { result.success("deleted") }
                return@runBackground
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                postMain {
                    val activity = activeActivity()
                    if (activity == null) {
                        finishDeleteImmediate(request) {
                            result.error(
                                "NO_ACTIVITY",
                                "Cannot confirm deletion without an active Activity.",
                                null,
                            )
                        }
                        return@postMain
                    }
                    try {
                        val pendingIntent = MediaStore.createDeleteRequest(
                            appContext.contentResolver,
                            listOf(uri),
                        )
                        launchIntentSender(
                            activity = activity,
                            intentSender = pendingIntent.intentSender,
                            requestCode = RequestCodes.DELETE_TRACK,
                            request = request,
                            fallbackMessage = "Unable to delete file.",
                        )
                    } catch (e: Exception) {
                        finishDeleteImmediate(request) {
                            result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
                        }
                    }
                }
                return@runBackground
            }

            if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q) {
                try {
                    val gone = deleteUriNow(uri)
                    finishDelete(request) { result.success(if (gone) "deleted" else "failed") }
                } catch (e: SecurityException) {
                    val recoverable = e as? RecoverableSecurityException
                    postMain {
                        val activity = activeActivity()
                        if (recoverable == null || activity == null) {
                            finishDeleteImmediate(request) {
                                result.error(
                                    "DELETE_ERROR",
                                    e.message ?: "Permission required to delete file.",
                                    null,
                                )
                            }
                            return@postMain
                        }
                        launchIntentSender(
                            activity = activity,
                            intentSender = recoverable.userAction.actionIntent.intentSender,
                            requestCode = RequestCodes.DELETE_TRACK_Q,
                            request = request,
                            fallbackMessage = "Unable to confirm deletion.",
                        )
                    }
                } catch (e: Exception) {
                    finishDelete(request) {
                        result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
                    }
                }
                return@runBackground
            }

            // Android 8 - 9 (API 26 - 28)
            val hasWrite = ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.WRITE_EXTERNAL_STORAGE,
            ) == PackageManager.PERMISSION_GRANTED
            if (!hasWrite) {
                postMain {
                    val activity = activeActivity()
                    if (activity == null) {
                        finishDeleteImmediate(request) {
                            result.error(
                                "PERMISSION_DENIED",
                                "Storage write permission is required.",
                                null,
                            )
                        }
                        return@postMain
                    }
                    ActivityCompat.requestPermissions(
                        activity,
                        arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                        RequestCodes.WRITE_STORAGE_DELETE,
                    )
                }
                return@runBackground
            }

            deleteLegacyUri(request)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        when (requestCode) {
            RequestCodes.WRITE_SETTINGS -> {
                val req = pendingRingtone ?: return true
                pendingRingtone = null
                if (Settings.System.canWrite(appContext)) {
                    applyRingtoneAsync(req.contentUri, req.title, req.mimeType, req.result)
                } else {
                    req.result.success("permissionRequired")
                }
                return true
            }

            RequestCodes.DELETE_TRACK -> {
                val req = pendingDelete ?: return true
                pendingDelete = null
                req.result.success(if (resultCode == Activity.RESULT_OK) "deleted" else "cancelled")
                return true
            }

            RequestCodes.DELETE_TRACK_Q -> {
                val req = pendingDelete ?: return true
                pendingDelete = null
                if (resultCode != Activity.RESULT_OK) {
                    req.result.success("cancelled")
                    return true
                }
                runBackground { deleteLegacyUri(req) }
                return true
            }

            else -> return false
        }
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != RequestCodes.WRITE_STORAGE_DELETE) {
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
        runBackground { deleteLegacyUri(req) }
        return true
    }

    fun dispose() {
        pendingRingtone = null
        pendingDelete = null
    }

    private fun activeActivity(): Activity? {
        val activity = activityProvider() ?: return null
        return if (activity.isFinishing || activity.isDestroyed) null else activity
    }

    private fun launchIntentSender(
        activity: Activity,
        intentSender: IntentSender,
        requestCode: Int,
        request: PendingDeleteRequest,
        fallbackMessage: String,
    ) {
        try {
            @Suppress("DEPRECATION")
            activity.startIntentSenderForResult(intentSender, requestCode, null, 0, 0, 0)
        } catch (e: Exception) {
            finishDeleteImmediate(request) {
                request.result.error("DELETE_ERROR", e.message ?: fallbackMessage, null)
            }
        }
    }

    private fun finishDelete(request: PendingDeleteRequest, reply: () -> Unit) {
        postMain { finishDeleteImmediate(request, reply) }
    }

    private fun finishDeleteImmediate(request: PendingDeleteRequest, reply: () -> Unit) {
        if (pendingDelete === request) {
            pendingDelete = null
        }
        reply()
    }

    private fun applyRingtoneAsync(
        contentUriString: String,
        title: String?,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        runBackground {
            try {
                val sourceUri = Uri.parse(contentUriString)
                try {
                    RingtoneManager.setActualDefaultRingtoneUri(
                        appContext,
                        RingtoneManager.TYPE_RINGTONE,
                        sourceUri,
                    )
                    postMain { result.success("success") }
                    return@runBackground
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
                    postMain { result.success("success") }
                } else {
                    postMain { result.success("failed") }
                }
            } catch (e: Exception) {
                postMain {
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
        val resolvedMime = resolveMimeType(sourceUri, mimeType, fallback = "audio/mpeg")
        val trimmedTitle = title?.trim()?.takeIf { it.isNotEmpty() }
        val cleanTitle = (trimmedTitle ?: "NYRO_Ringtone")
            .replace(FILENAME_SANITIZE_REGEX, "_")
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
            put(MediaStore.Audio.Media.TITLE, trimmedTitle ?: cleanTitle)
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
        } catch (_: Exception) {
            try {
                resolver.delete(targetUri, null, null)
            } catch (_: Exception) {
            }
            return null
        }
    }

    private fun deleteLegacyUri(request: PendingDeleteRequest) {
        try {
            val gone = deleteUriNow(request.uri)
            finishDelete(request) { request.result.success(if (gone) "deleted" else "failed") }
        } catch (e: Exception) {
            finishDelete(request) {
                request.result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
            }
        }
    }

    private fun deleteUriNow(uri: Uri): Boolean {
        val deletedRows = appContext.contentResolver.delete(uri, null, null)
        return deletedRows > 0 || !uriExists(uri)
    }

    private fun resolveMimeType(uri: Uri, mimeType: String?, fallback: String): String {
        return mimeType?.takeIf { it.isNotBlank() }
            ?: appContext.contentResolver.getType(uri)
            ?: fallback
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

    private fun runBackground(task: () -> Unit) {
        if (isDisposed() || workerExecutor.isShutdown) return
        try {
            workerExecutor.execute {
                if (!isDisposed()) task()
            }
        } catch (_: Exception) {
        }
    }

    private fun postMain(task: () -> Unit) {
        if (isDisposed()) return
        mainHandler.post {
            if (!isDisposed()) task()
        }
    }
}
