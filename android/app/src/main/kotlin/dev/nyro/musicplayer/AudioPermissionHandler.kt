package dev.nyro.musicplayer

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.result.ActivityResultLauncher
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel

class AudioPermissionHandler(private val appContext: Context) {
    companion object {
        private const val PREFS_NAME = "nyro_permissions"
        private const val KEY_HAS_REQUESTED = "has_requested_audio_permission"
        private const val KEY_HAS_REQUESTED_NOTIFICATIONS = "has_requested_notification_permission"
    }

    private val prefs by lazy {
        appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    private var permissionsLauncher: ActivityResultLauncher<Array<String>>? = null
    private var pendingAudioResult: MethodChannel.Result? = null
    private var pendingNotificationResult: MethodChannel.Result? = null

    fun attachLauncher(launcher: ActivityResultLauncher<Array<String>>?) {
        permissionsLauncher = launcher
    }

    fun detachActivity() {
        permissionsLauncher = null
        pendingAudioResult?.let {
            pendingAudioResult = null
            it.success(getStatus(null))
        }
        pendingNotificationResult?.let {
            pendingNotificationResult = null
            it.success(false)
        }
    }

    fun requiredPermission(): String {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
    }

    fun getStatus(activity: Activity?): String {
        val permission = requiredPermission()
        if (isGranted(permission)) {
            return "granted"
        }

        if (!prefs.getBoolean(KEY_HAS_REQUESTED, false)) {
            return "notDetermined"
        }

        if (activity != null) {
            val shouldShowRationale =
                ActivityCompat.shouldShowRequestPermissionRationale(activity, permission)
            return if (shouldShowRationale) "denied" else "permanentlyDenied"
        }

        return "denied"
    }

    fun requestPermission(activity: Activity?, result: MethodChannel.Result) {
        val permission = requiredPermission()
        if (isGranted(permission)) {
            result.success("granted")
            return
        }

        val launcher = permissionsLauncher
        if (activity == null || launcher == null) {
            result.error("NO_ACTIVITY", "Cannot request permission without an active Activity.", null)
            return
        }

        if (pendingAudioResult != null || pendingNotificationResult != null) {
            result.error(
                "PERMISSION_REQUEST_IN_PROGRESS",
                "An audio permission request is already in progress.",
                null,
            )
            return
        }

        val permissionsToRequest = mutableListOf(permission)
        val shouldRequestNotifications =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                !isGranted(Manifest.permission.POST_NOTIFICATIONS)
        if (shouldRequestNotifications) {
            permissionsToRequest.add(Manifest.permission.POST_NOTIFICATIONS)
        }

        prefs.edit().apply {
            putBoolean(KEY_HAS_REQUESTED, true)
            if (shouldRequestNotifications) {
                putBoolean(KEY_HAS_REQUESTED_NOTIFICATIONS, true)
            }
            apply()
        }

        pendingAudioResult = result
        try {
            launcher.launch(permissionsToRequest.toTypedArray())
        } catch (e: Exception) {
            pendingAudioResult = null
            result.error("PERMISSION_ERROR", e.message ?: "Unable to request permission.", null)
        }
    }

    fun requestNotificationPermission(
        activity: Activity?,
        onlyIfNotAskedBefore: Boolean,
        result: MethodChannel.Result,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }

        if (isGranted(Manifest.permission.POST_NOTIFICATIONS)) {
            result.success(true)
            return
        }

        if (onlyIfNotAskedBefore && prefs.getBoolean(KEY_HAS_REQUESTED_NOTIFICATIONS, false)) {
            result.success(false)
            return
        }

        val launcher = permissionsLauncher
        if (activity == null || launcher == null || pendingAudioResult != null || pendingNotificationResult != null) {
            result.success(false)
            return
        }

        prefs.edit().putBoolean(KEY_HAS_REQUESTED_NOTIFICATIONS, true).apply()
        pendingNotificationResult = result
        try {
            launcher.launch(arrayOf(Manifest.permission.POST_NOTIFICATIONS))
        } catch (_: Exception) {
            pendingNotificationResult = null
            result.success(false)
        }
    }

    fun onPermissionsResult(activity: Activity?, grants: Map<String, Boolean>) {
        pendingNotificationResult?.let { callback ->
            pendingNotificationResult = null
            val granted = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                grants[Manifest.permission.POST_NOTIFICATIONS] == true ||
                isGranted(Manifest.permission.POST_NOTIFICATIONS)
            callback.success(granted)
            return
        }

        pendingAudioResult?.let { callback ->
            pendingAudioResult = null
            val permission = requiredPermission()
            val granted = grants[permission] == true || isGranted(permission)
            callback.success(if (granted) "granted" else getStatus(activity))
        }
    }

    fun openAppSettings(): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.fromParts("package", appContext.packageName, null)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            appContext.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    fun dispose() {
        detachActivity()
    }

    private fun isGranted(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            permission,
        ) == PackageManager.PERMISSION_GRANTED
    }
}
