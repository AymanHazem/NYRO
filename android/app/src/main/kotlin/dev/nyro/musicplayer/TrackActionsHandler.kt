package dev.nyro.musicplayer

import android.Manifest
import android.app.Activity
import android.app.RecoverableSecurityException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel

class TrackActionsHandler(
    private val appContext: Context,
    private val activityProvider: () -> Activity?,
    private val dispatcher: PluginDispatcher,
) {
    private class ActiveAction(
        val result: MethodChannel.Result,
        var detachReply: String = "cancelled",
        var onIntentSenderResult: ((Int) -> Unit)? = null,
        var onWritePermissionResult: ((Boolean) -> Unit)? = null,
        var onWriteSettingsResult: (() -> Unit)? = null,
    ) {
        fun clearCallbacks() {
            onIntentSenderResult = null
            onWritePermissionResult = null
            onWriteSettingsResult = null
        }
    }

    private var writeStorageLauncher: ActivityResultLauncher<Array<String>>? = null
    private var intentSenderLauncher: ActivityResultLauncher<IntentSenderRequest>? = null
    private var writeSettingsLauncher: ActivityResultLauncher<Intent>? = null
    private var activeAction: ActiveAction? = null

    fun attachLaunchers(
        writeStorageLauncher: ActivityResultLauncher<Array<String>>?,
        intentSenderLauncher: ActivityResultLauncher<IntentSenderRequest>?,
        writeSettingsLauncher: ActivityResultLauncher<Intent>?,
    ) {
        this.writeStorageLauncher = writeStorageLauncher
        this.intentSenderLauncher = intentSenderLauncher
        this.writeSettingsLauncher = writeSettingsLauncher
    }

    fun detachActivity() {
        writeStorageLauncher = null
        intentSenderLauncher = null
        writeSettingsLauncher = null
        val current = activeAction ?: return
        activeAction = null
        current.clearCallbacks()
        current.result.success(current.detachReply)
    }

    fun setAsRingtone(contentUriString: String, result: MethodChannel.Result) {
        if (activeAction != null) {
            result.error("RINGTONE_IN_PROGRESS", "A track action is already in progress.", null)
            return
        }

        val uri = Uri.parse(contentUriString)
        if (!Settings.System.canWrite(appContext)) {
            val launcher = writeSettingsLauncher
            if (activityProvider() == null || launcher == null) {
                result.success("permissionRequired")
                return
            }
            val action = ActiveAction(result = result, detachReply = "permissionRequired")
            action.onWriteSettingsResult = {
                action.clearCallbacks()
                action.detachReply = "cancelled"
                if (Settings.System.canWrite(appContext)) {
                    applyRingtoneAsync(action, uri)
                } else {
                    finishImmediate(action) { result.success("permissionRequired") }
                }
            }
            activeAction = action
            try {
                launcher.launch(
                    Intent(
                        Settings.ACTION_MANAGE_WRITE_SETTINGS,
                        Uri.parse("package:${appContext.packageName}"),
                    ),
                )
            } catch (e: Exception) {
                finishImmediate(action) {
                    result.error("WRITE_SETTINGS_ERROR", e.message ?: "Could not open system settings.", null)
                }
            }
            return
        }

        val action = ActiveAction(result = result)
        activeAction = action
        applyRingtoneAsync(action, uri)
    }

    fun deleteTrackFromDevice(contentUriString: String, result: MethodChannel.Result) {
        if (activeAction != null) {
            result.error("DELETE_IN_PROGRESS", "A track action is already in progress.", null)
            return
        }

        val uri = Uri.parse(contentUriString)
        val action = ActiveAction(result = result)
        activeAction = action

        runActionWorker(action) {
            if (!uriExists(uri)) {
                finish(action) { result.success("deleted") }
                return@runActionWorker
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val intentSender = try {
                    MediaStore.createDeleteRequest(appContext.contentResolver, listOf(uri)).intentSender
                } catch (e: Exception) {
                    finish(action) {
                        result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
                    }
                    return@runActionWorker
                }
                launchIntentSenderOnMain(
                    action = action,
                    intentSender = intentSender,
                    errorCode = "DELETE_ERROR",
                    fallbackMessage = "Unable to delete file.",
                    onNoActivity = {
                        result.error("NO_ACTIVITY", "Cannot confirm deletion without an active Activity.", null)
                    },
                    onResult = { resultCode ->
                        finishImmediate(action) {
                            result.success(if (resultCode == Activity.RESULT_OK) "deleted" else "cancelled")
                        }
                    },
                )
                return@runActionWorker
            }

            if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q) {
                try {
                    val gone = deleteUriNow(uri)
                    finish(action) { result.success(if (gone) "deleted" else "failed") }
                } catch (e: SecurityException) {
                    val intentSender = (e as? RecoverableSecurityException)
                        ?.userAction
                        ?.actionIntent
                        ?.intentSender
                    if (intentSender == null) {
                        finish(action) {
                            result.error("DELETE_ERROR", e.message ?: "Permission required to delete file.", null)
                        }
                        return@runActionWorker
                    }
                    launchIntentSenderOnMain(
                        action = action,
                        intentSender = intentSender,
                        errorCode = "DELETE_ERROR",
                        fallbackMessage = "Unable to confirm deletion.",
                        onNoActivity = {
                            result.error("DELETE_ERROR", e.message ?: "Permission required to delete file.", null)
                        },
                        onResult = { resultCode ->
                            if (resultCode != Activity.RESULT_OK) {
                                finishImmediate(action) { result.success("cancelled") }
                            } else {
                                runActionWorker(action) { deleteLegacyUri(action, uri) }
                            }
                        },
                    )
                } catch (e: Exception) {
                    finish(action) {
                        result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
                    }
                }
                return@runActionWorker
            }

            // Android 8 - 9 (API 26 - 28)
            if (!hasLegacyWritePermission()) {
                requestLegacyWritePermission(
                    action = action,
                    errorCode = "DELETE_ERROR",
                    onNoActivity = {
                        result.error("PERMISSION_DENIED", "Storage write permission is required.", null)
                    },
                    onGranted = { runActionWorker(action) { deleteLegacyUri(action, uri) } },
                )
                return@runActionWorker
            }

            deleteLegacyUri(action, uri)
        }
    }

    fun onWriteSettingsResult() {
        activeAction?.onWriteSettingsResult?.invoke()
    }

    fun onIntentSenderResult(resultCode: Int) {
        val callback = activeAction?.onIntentSenderResult ?: return
        activeAction?.clearCallbacks()
        callback(resultCode)
    }

    fun onWriteStoragePermissionResult(grants: Map<String, Boolean>) {
        val callback = activeAction?.onWritePermissionResult ?: return
        activeAction?.clearCallbacks()
        val granted = grants[Manifest.permission.WRITE_EXTERNAL_STORAGE] == true || hasLegacyWritePermission()
        callback(granted)
    }

    private fun applyRingtoneAsync(action: ActiveAction, uri: Uri) {
        runActionWorker(action) {
            try {
                if (trySetDefaultRingtone(uri)) {
                    finish(action) { action.result.success("success") }
                    return@runActionWorker
                }

                if (isMarkedAsRingtone(uri)) {
                    finish(action) { action.result.success("failed") }
                    return@runActionWorker
                }

                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    if (!hasLegacyWritePermission()) {
                        requestLegacyWritePermission(
                            action = action,
                            errorCode = "RINGTONE_ERROR",
                            onNoActivity = { action.result.success("failed") },
                            onGranted = { runActionWorker(action) { updateRingtoneFlagAndApply(action, uri) } },
                        )
                        return@runActionWorker
                    }
                    updateRingtoneFlagAndApply(action, uri)
                    return@runActionWorker
                }

                try {
                    markAsRingtoneAndApply(uri)
                    finish(action) { action.result.success("success") }
                } catch (e: SecurityException) {
                    requestRingtoneWriteConsent(action, uri, e)
                }
            } catch (e: Exception) {
                finish(action) {
                    action.result.error("RINGTONE_ERROR", e.message ?: "Unable to set ringtone.", null)
                }
            }
        }
    }

    private fun requestRingtoneWriteConsent(
        action: ActiveAction,
        uri: Uri,
        securityError: SecurityException,
    ) {
        val intentSender = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                MediaStore.createWriteRequest(appContext.contentResolver, listOf(uri)).intentSender
            } else {
                (securityError as? RecoverableSecurityException)
                    ?.userAction
                    ?.actionIntent
                    ?.intentSender
            }
        } catch (e: Exception) {
            finish(action) {
                action.result.error("RINGTONE_ERROR", e.message ?: "Unable to set ringtone.", null)
            }
            return
        }

        if (intentSender == null) {
            finish(action) { action.result.success("failed") }
            return
        }

        launchIntentSenderOnMain(
            action = action,
            intentSender = intentSender,
            errorCode = "RINGTONE_ERROR",
            fallbackMessage = "Unable to request permission to update ringtone metadata.",
            onNoActivity = { action.result.success("failed") },
            onResult = { resultCode ->
                if (resultCode != Activity.RESULT_OK) {
                    finishImmediate(action) { action.result.success("cancelled") }
                } else {
                    runActionWorker(action) { updateRingtoneFlagAndApply(action, uri) }
                }
            },
        )
    }

    private fun updateRingtoneFlagAndApply(action: ActiveAction, uri: Uri) {
        try {
            markAsRingtoneAndApply(uri)
            finish(action) { action.result.success("success") }
        } catch (e: Exception) {
            finish(action) {
                action.result.error("RINGTONE_ERROR", e.message ?: "Unable to set ringtone.", null)
            }
        }
    }

    private fun trySetDefaultRingtone(uri: Uri): Boolean {
        return try {
            RingtoneManager.setActualDefaultRingtoneUri(appContext, RingtoneManager.TYPE_RINGTONE, uri)
            true
        } catch (_: Exception) {
            // Some devices require IS_RINGTONE=1 on the MediaStore row before accepting the URI.
            false
        }
    }

    private fun markAsRingtoneAndApply(uri: Uri) {
        val values = ContentValues().apply { put(MediaStore.Audio.Media.IS_RINGTONE, 1) }
        appContext.contentResolver.update(uri, values, null, null)
        RingtoneManager.setActualDefaultRingtoneUri(appContext, RingtoneManager.TYPE_RINGTONE, uri)
    }

    private fun isMarkedAsRingtone(uri: Uri): Boolean {
        return try {
            appContext.contentResolver.query(
                uri,
                arrayOf(MediaStore.Audio.Media.IS_RINGTONE),
                null,
                null,
                null,
            )?.use { cursor ->
                val idx = cursor.getColumnIndex(MediaStore.Audio.Media.IS_RINGTONE)
                idx >= 0 && cursor.moveToFirst() && cursor.getInt(idx) == 1
            } == true
        } catch (_: Exception) {
            false
        }
    }

    private fun launchIntentSenderOnMain(
        action: ActiveAction,
        intentSender: IntentSender,
        errorCode: String,
        fallbackMessage: String,
        onNoActivity: () -> Unit,
        onResult: (Int) -> Unit,
    ) {
        dispatcher.postMain {
            if (activeAction !== action) return@postMain
            val launcher = intentSenderLauncher
            if (activityProvider() == null || launcher == null) {
                finishImmediate(action, onNoActivity)
                return@postMain
            }
            action.onIntentSenderResult = onResult
            try {
                launcher.launch(IntentSenderRequest.Builder(intentSender).build())
            } catch (e: Exception) {
                finishImmediate(action) {
                    action.result.error(errorCode, e.message ?: fallbackMessage, null)
                }
            }
        }
    }

    private fun requestLegacyWritePermission(
        action: ActiveAction,
        errorCode: String,
        onNoActivity: () -> Unit,
        onGranted: () -> Unit,
    ) {
        dispatcher.postMain {
            if (activeAction !== action) return@postMain
            val launcher = writeStorageLauncher
            if (activityProvider() == null || launcher == null) {
                finishImmediate(action, onNoActivity)
                return@postMain
            }
            action.onWritePermissionResult = { granted ->
                if (granted) {
                    onGranted()
                } else {
                    finishImmediate(action) { action.result.success("cancelled") }
                }
            }
            try {
                launcher.launch(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE))
            } catch (e: Exception) {
                finishImmediate(action) {
                    action.result.error(errorCode, e.message ?: "Unable to request storage write permission.", null)
                }
            }
        }
    }

    private fun hasLegacyWritePermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.WRITE_EXTERNAL_STORAGE,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun deleteLegacyUri(action: ActiveAction, uri: Uri) {
        try {
            val gone = deleteUriNow(uri)
            finish(action) { action.result.success(if (gone) "deleted" else "failed") }
        } catch (e: Exception) {
            finish(action) {
                action.result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
            }
        }
    }

    private fun deleteUriNow(uri: Uri): Boolean {
        val deletedRows = appContext.contentResolver.delete(uri, null, null)
        return deletedRows > 0 || !uriExists(uri)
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

    private fun runActionWorker(action: ActiveAction, task: () -> Unit) {
        dispatcher.runWorker(
            onRejected = {
                dispatcher.mainHandler().post {
                    finishImmediate(action) {
                        action.result.error("BRIDGE_DISPOSED", "MediaStore bridge has been disposed.", null)
                    }
                }
            },
            task = task,
        )
    }

    private fun finish(action: ActiveAction, reply: () -> Unit) {
        dispatcher.postMain { finishImmediate(action, reply) }
    }

    private fun finishImmediate(action: ActiveAction, reply: () -> Unit) {
        if (activeAction !== action) return
        activeAction = null
        action.clearCallbacks()
        reply()
    }
}
