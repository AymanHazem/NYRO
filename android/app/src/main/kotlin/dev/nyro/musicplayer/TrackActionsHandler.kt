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
import android.os.Handler
import android.provider.MediaStore
import android.provider.Settings
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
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
    private enum class DeleteStage {
        CHECKING,
        AWAITING_DELETE_INTENT,
        AWAITING_Q_CONSENT,
        AWAITING_WRITE_PERMISSION,
    }

    private enum class RingtoneStage {
        AWAITING_WRITE_SETTINGS,
        APPLYING,
        AWAITING_WRITE_CONSENT,
        AWAITING_WRITE_PERMISSION,
    }

    private sealed interface PendingAction {
        val uri: Uri
        val result: MethodChannel.Result

        data class Delete(
            override val uri: Uri,
            override val result: MethodChannel.Result,
            var stage: DeleteStage = DeleteStage.CHECKING,
        ) : PendingAction

        data class Ringtone(
            override val uri: Uri,
            override val result: MethodChannel.Result,
            var stage: RingtoneStage,
        ) : PendingAction
    }

    private var writeStorageLauncher: ActivityResultLauncher<Array<String>>? = null
    private var intentSenderLauncher: ActivityResultLauncher<IntentSenderRequest>? = null
    private var writeSettingsLauncher: ActivityResultLauncher<Intent>? = null
    private var pendingAction: PendingAction? = null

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
        val active = pendingAction ?: return
        pendingAction = null
        when (active) {
            is PendingAction.Delete -> active.result.success("cancelled")
            is PendingAction.Ringtone -> {
                val reply = if (active.stage == RingtoneStage.AWAITING_WRITE_SETTINGS) {
                    "permissionRequired"
                } else {
                    "cancelled"
                }
                active.result.success(reply)
            }
        }
    }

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
        result: MethodChannel.Result,
    ) {
        if (pendingAction != null) {
            result.error("RINGTONE_IN_PROGRESS", "A track action is already in progress.", null)
            return
        }

        val uri = Uri.parse(contentUriString)
        if (!Settings.System.canWrite(appContext)) {
            val launcher = writeSettingsLauncher
            if (activeActivity() == null || launcher == null) {
                result.success("permissionRequired")
                return
            }
            val action = PendingAction.Ringtone(
                uri = uri,
                result = result,
                stage = RingtoneStage.AWAITING_WRITE_SETTINGS,
            )
            pendingAction = action
            try {
                val settingsIntent = Intent(
                    Settings.ACTION_MANAGE_WRITE_SETTINGS,
                    Uri.parse("package:${appContext.packageName}"),
                )
                launcher.launch(settingsIntent)
            } catch (e: Exception) {
                finishActionImmediate(action) {
                    result.error(
                        "WRITE_SETTINGS_ERROR",
                        e.message ?: "Could not open system settings.",
                        null,
                    )
                }
            }
            return
        }

        val action = PendingAction.Ringtone(
            uri = uri,
            result = result,
            stage = RingtoneStage.APPLYING,
        )
        pendingAction = action
        applyRingtoneAsync(action)
    }

    fun deleteTrackFromDevice(
        contentUriString: String,
        result: MethodChannel.Result,
    ) {
        if (pendingAction != null) {
            result.error("DELETE_IN_PROGRESS", "A track action is already in progress.", null)
            return
        }

        val uri = Uri.parse(contentUriString)
        val action = PendingAction.Delete(uri = uri, result = result)
        pendingAction = action

        runBackground {
            if (!uriExists(uri)) {
                finishAction(action) { result.success("deleted") }
                return@runBackground
            }

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                postMain {
                    if (pendingAction !== action) return@postMain
                    val launcher = intentSenderLauncher
                    if (activeActivity() == null || launcher == null) {
                        finishActionImmediate(action) {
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
                        action.stage = DeleteStage.AWAITING_DELETE_INTENT
                        launchIntentSender(
                            launcher = launcher,
                            intentSender = pendingIntent.intentSender,
                            action = action,
                            errorCode = "DELETE_ERROR",
                            fallbackMessage = "Unable to delete file.",
                        )
                    } catch (e: Exception) {
                        finishActionImmediate(action) {
                            result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
                        }
                    }
                }
                return@runBackground
            }

            if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q) {
                try {
                    val gone = deleteUriNow(uri)
                    finishAction(action) { result.success(if (gone) "deleted" else "failed") }
                } catch (e: SecurityException) {
                    val recoverable = e as? RecoverableSecurityException
                    postMain {
                        if (pendingAction !== action) return@postMain
                        val launcher = intentSenderLauncher
                        if (recoverable == null || activeActivity() == null || launcher == null) {
                            finishActionImmediate(action) {
                                result.error(
                                    "DELETE_ERROR",
                                    e.message ?: "Permission required to delete file.",
                                    null,
                                )
                            }
                            return@postMain
                        }
                        action.stage = DeleteStage.AWAITING_Q_CONSENT
                        launchIntentSender(
                            launcher = launcher,
                            intentSender = recoverable.userAction.actionIntent.intentSender,
                            action = action,
                            errorCode = "DELETE_ERROR",
                            fallbackMessage = "Unable to confirm deletion.",
                        )
                    }
                } catch (e: Exception) {
                    finishAction(action) {
                        result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
                    }
                }
                return@runBackground
            }

            // Android 8 - 9 (API 26 - 28)
            if (!hasLegacyWritePermission()) {
                requestLegacyWritePermission(
                    action = action,
                    onBeforeLaunch = { action.stage = DeleteStage.AWAITING_WRITE_PERMISSION },
                    onNoActivity = {
                        result.error("PERMISSION_DENIED", "Storage write permission is required.", null)
                    },
                )
                return@runBackground
            }

            deleteLegacyUri(action)
        }
    }

    fun onWriteSettingsResult() {
        val action = pendingAction as? PendingAction.Ringtone ?: return
        if (action.stage != RingtoneStage.AWAITING_WRITE_SETTINGS) return
        if (Settings.System.canWrite(appContext)) {
            action.stage = RingtoneStage.APPLYING
            applyRingtoneAsync(action)
        } else {
            finishActionImmediate(action) { action.result.success("permissionRequired") }
        }
    }

    fun onIntentSenderResult(resultCode: Int) {
        val action = pendingAction ?: return
        when (action) {
            is PendingAction.Delete -> when (action.stage) {
                DeleteStage.AWAITING_DELETE_INTENT -> {
                    finishActionImmediate(action) {
                        action.result.success(if (resultCode == Activity.RESULT_OK) "deleted" else "cancelled")
                    }
                }
                DeleteStage.AWAITING_Q_CONSENT -> {
                    if (resultCode != Activity.RESULT_OK) {
                        finishActionImmediate(action) { action.result.success("cancelled") }
                    } else {
                        runBackground { deleteLegacyUri(action) }
                    }
                }
                else -> Unit
            }

            is PendingAction.Ringtone -> {
                if (action.stage != RingtoneStage.AWAITING_WRITE_CONSENT) return
                if (resultCode != Activity.RESULT_OK) {
                    finishActionImmediate(action) { action.result.success("cancelled") }
                } else {
                    action.stage = RingtoneStage.APPLYING
                    runBackground { updateRingtoneFlagAndApply(action) }
                }
            }
        }
    }

    fun onWriteStoragePermissionResult(grants: Map<String, Boolean>) {
        val action = pendingAction ?: return
        val granted = grants[Manifest.permission.WRITE_EXTERNAL_STORAGE] == true || hasLegacyWritePermission()
        when (action) {
            is PendingAction.Delete -> {
                if (action.stage != DeleteStage.AWAITING_WRITE_PERMISSION) return
                if (!granted) {
                    finishActionImmediate(action) { action.result.success("cancelled") }
                } else {
                    runBackground { deleteLegacyUri(action) }
                }
            }

            is PendingAction.Ringtone -> {
                if (action.stage != RingtoneStage.AWAITING_WRITE_PERMISSION) return
                if (!granted) {
                    finishActionImmediate(action) { action.result.success("cancelled") }
                } else {
                    action.stage = RingtoneStage.APPLYING
                    runBackground { updateRingtoneFlagAndApply(action) }
                }
            }
        }
    }

    fun dispose() {
        detachActivity()
    }

    private fun applyRingtoneAsync(action: PendingAction.Ringtone) {
        runBackground {
            try {
                try {
                    RingtoneManager.setActualDefaultRingtoneUri(
                        appContext,
                        RingtoneManager.TYPE_RINGTONE,
                        action.uri,
                    )
                    finishAction(action) { action.result.success("success") }
                    return@runBackground
                } catch (_: Exception) {
                    // Some devices require IS_RINGTONE=1 on the MediaStore row before accepting the URI.
                }

                if (isMarkedAsRingtone(action.uri)) {
                    finishAction(action) { action.result.success("failed") }
                    return@runBackground
                }

                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    if (!hasLegacyWritePermission()) {
                        requestLegacyWritePermission(
                            action = action,
                            onBeforeLaunch = { action.stage = RingtoneStage.AWAITING_WRITE_PERMISSION },
                            onNoActivity = { action.result.success("failed") },
                        )
                        return@runBackground
                    }
                    updateRingtoneFlagAndApply(action)
                    return@runBackground
                }

                try {
                    markAsRingtone(action.uri)
                    RingtoneManager.setActualDefaultRingtoneUri(
                        appContext,
                        RingtoneManager.TYPE_RINGTONE,
                        action.uri,
                    )
                    finishAction(action) { action.result.success("success") }
                } catch (e: SecurityException) {
                    requestRingtoneWriteConsent(action, e)
                }
            } catch (e: Exception) {
                finishAction(action) {
                    action.result.error("RINGTONE_ERROR", e.message ?: "Unable to set ringtone.", null)
                }
            }
        }
    }

    private fun requestRingtoneWriteConsent(
        action: PendingAction.Ringtone,
        securityError: SecurityException,
    ) {
        postMain {
            if (pendingAction !== action) return@postMain
            val launcher = intentSenderLauncher
            if (activeActivity() == null || launcher == null) {
                finishActionImmediate(action) { action.result.success("failed") }
                return@postMain
            }
            try {
                val intentSender = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    MediaStore.createWriteRequest(
                        appContext.contentResolver,
                        listOf(action.uri),
                    ).intentSender
                } else if (Build.VERSION.SDK_INT == Build.VERSION_CODES.Q) {
                    (securityError as? RecoverableSecurityException)
                        ?.userAction
                        ?.actionIntent
                        ?.intentSender
                } else {
                    null
                }
                if (intentSender == null) {
                    finishActionImmediate(action) { action.result.success("failed") }
                    return@postMain
                }
                action.stage = RingtoneStage.AWAITING_WRITE_CONSENT
                launchIntentSender(
                    launcher = launcher,
                    intentSender = intentSender,
                    action = action,
                    errorCode = "RINGTONE_ERROR",
                    fallbackMessage = "Unable to request permission to update ringtone metadata.",
                )
            } catch (e: Exception) {
                finishActionImmediate(action) {
                    action.result.error("RINGTONE_ERROR", e.message ?: "Unable to set ringtone.", null)
                }
            }
        }
    }

    private fun updateRingtoneFlagAndApply(action: PendingAction.Ringtone) {
        try {
            markAsRingtone(action.uri)
            RingtoneManager.setActualDefaultRingtoneUri(
                appContext,
                RingtoneManager.TYPE_RINGTONE,
                action.uri,
            )
            finishAction(action) { action.result.success("success") }
        } catch (e: Exception) {
            finishAction(action) {
                action.result.error("RINGTONE_ERROR", e.message ?: "Unable to set ringtone.", null)
            }
        }
    }

    private fun markAsRingtone(uri: Uri) {
        val values = ContentValues().apply {
            put(MediaStore.Audio.Media.IS_RINGTONE, 1)
        }
        appContext.contentResolver.update(uri, values, null, null)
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

    private fun requestLegacyWritePermission(
        action: PendingAction,
        onBeforeLaunch: () -> Unit,
        onNoActivity: () -> Unit,
    ) {
        postMain {
            if (pendingAction !== action) return@postMain
            val launcher = writeStorageLauncher
            if (activeActivity() == null || launcher == null) {
                finishActionImmediate(action, onNoActivity)
                return@postMain
            }
            onBeforeLaunch()
            try {
                launcher.launch(arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE))
            } catch (_: Exception) {
                finishActionImmediate(action) { action.result.success("cancelled") }
            }
        }
    }

    private fun hasLegacyWritePermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.WRITE_EXTERNAL_STORAGE,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun activeActivity(): Activity? {
        val activity = activityProvider() ?: return null
        return if (activity.isFinishing || activity.isDestroyed) null else activity
    }

    private fun launchIntentSender(
        launcher: ActivityResultLauncher<IntentSenderRequest>,
        intentSender: IntentSender,
        action: PendingAction,
        errorCode: String,
        fallbackMessage: String,
    ) {
        try {
            launcher.launch(IntentSenderRequest.Builder(intentSender).build())
        } catch (e: Exception) {
            finishActionImmediate(action) {
                action.result.error(errorCode, e.message ?: fallbackMessage, null)
            }
        }
    }

    private fun finishAction(action: PendingAction, reply: () -> Unit) {
        postMain { finishActionImmediate(action, reply) }
    }

    private fun finishActionImmediate(action: PendingAction, reply: () -> Unit) {
        if (pendingAction !== action) return
        pendingAction = null
        reply()
    }

    private fun deleteLegacyUri(action: PendingAction.Delete) {
        try {
            val gone = deleteUriNow(action.uri)
            finishAction(action) { action.result.success(if (gone) "deleted" else "failed") }
        } catch (e: Exception) {
            finishAction(action) {
                action.result.error("DELETE_ERROR", e.message ?: "Unable to delete file.", null)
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
