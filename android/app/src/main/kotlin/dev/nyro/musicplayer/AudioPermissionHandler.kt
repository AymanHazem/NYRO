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
        const val PREFS_NAME = "nyro_permissions"
        private const val KEY_HAS_REQUESTED = "has_requested_audio_permission"
        private const val KEY_HAS_REQUESTED_NOTIFICATIONS = "has_requested_notification_permission"
    }

    private enum class RequestKind { AUDIO, NOTIFICATION }

    private class PendingRequest(
        val kind: RequestKind,
        val result: MethodChannel.Result,
    )

    private val prefs by lazy {
        appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    private var permissionsLauncher: ActivityResultLauncher<Array<String>>? = null
    private var pendingRequest: PendingRequest? = null

    fun attachLauncher(launcher: ActivityResultLauncher<Array<String>>?) {
        permissionsLauncher = launcher
    }

    fun detachActivity() {
        permissionsLauncher = null
        val active = pendingRequest ?: return
        pendingRequest = null
        when (active.kind) {
            RequestKind.AUDIO -> active.result.success(getStatus(null))
            RequestKind.NOTIFICATION -> active.result.success(false)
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

        if (pendingRequest != null) {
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

        pendingRequest = PendingRequest(RequestKind.AUDIO, result)
        try {
            launcher.launch(permissionsToRequest.toTypedArray())
            prefs.edit().apply {
                putBoolean(KEY_HAS_REQUESTED, true)
                if (shouldRequestNotifications) {
                    putBoolean(KEY_HAS_REQUESTED_NOTIFICATIONS, true)
                }
                apply()
            }
        } catch (e: Exception) {
            pendingRequest = null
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
        if (activity == null || launcher == null || pendingRequest != null) {
            result.success(false)
            return
        }

        pendingRequest = PendingRequest(RequestKind.NOTIFICATION, result)
        try {
            launcher.launch(arrayOf(Manifest.permission.POST_NOTIFICATIONS))
            prefs.edit().putBoolean(KEY_HAS_REQUESTED_NOTIFICATIONS, true).apply()
        } catch (_: Exception) {
            pendingRequest = null
            result.success(false)
        }
    }

    fun onPermissionsResult(activity: Activity?, grants: Map<String, Boolean>) {
        val active = pendingRequest ?: return
        pendingRequest = null
        when (active.kind) {
            RequestKind.NOTIFICATION -> {
                val granted = grants[Manifest.permission.POST_NOTIFICATIONS] == true ||
                    isGranted(Manifest.permission.POST_NOTIFICATIONS)
                active.result.success(granted)
            }

            RequestKind.AUDIO -> {
                val permission = requiredPermission()
                val granted = grants[permission] == true || isGranted(permission)
                active.result.success(if (granted) "granted" else getStatus(activity))
            }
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

    private fun isGranted(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            permission,
        ) == PackageManager.PERMISSION_GRANTED
    }
}
