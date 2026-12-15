package dev.nyro.musicplayer

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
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

    private var pendingResult: MethodChannel.Result? = null
    private var pendingNotificationResult: MethodChannel.Result? = null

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

        if (activity == null) {
            result.error("NO_ACTIVITY", "Cannot request permission without an active Activity.", null)
            return
        }

        if (pendingResult != null) {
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

        pendingResult = result
        ActivityCompat.requestPermissions(
            activity,
            permissionsToRequest.toTypedArray(),
            RequestCodes.AUDIO_PERMISSION,
        )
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

        if (activity == null || pendingNotificationResult != null) {
            result.success(false)
            return
        }

        prefs.edit().putBoolean(KEY_HAS_REQUESTED_NOTIFICATIONS, true).apply()
        pendingNotificationResult = result
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            RequestCodes.NOTIFICATION_PERMISSION,
        )
    }

    fun onRequestPermissionsResult(
        activity: Activity?,
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        when (requestCode) {
            RequestCodes.NOTIFICATION_PERMISSION -> {
                val callback = pendingNotificationResult ?: return true
                pendingNotificationResult = null
                val granted = isPermissionGrantedInResult(
                    Manifest.permission.POST_NOTIFICATIONS,
                    permissions,
                    grantResults,
                )
                callback.success(granted)
                return true
            }

            RequestCodes.AUDIO_PERMISSION -> {
                val callback = pendingResult ?: return true
                pendingResult = null
                val granted = isPermissionGrantedInResult(
                    requiredPermission(),
                    permissions,
                    grantResults,
                )
                callback.success(if (granted) "granted" else getStatus(activity))
                return true
            }

            else -> return false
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
        pendingResult = null
        pendingNotificationResult = null
    }

    private fun isGranted(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            permission,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun isPermissionGrantedInResult(
        target: String,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        val idx = permissions.indexOf(target)
        if (idx in grantResults.indices) {
            return grantResults[idx] == PackageManager.PERMISSION_GRANTED
        }
        return grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
    }
}
