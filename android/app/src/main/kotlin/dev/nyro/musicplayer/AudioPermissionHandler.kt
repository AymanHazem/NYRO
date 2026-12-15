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
        const val REQUEST_CODE_AUDIO_PERMISSION = 4109
        const val REQUEST_CODE_NOTIFICATION_PERMISSION = 4110
        private const val PREFS_NAME = "nyro_permissions"
        private const val KEY_HAS_REQUESTED = "has_requested_audio_permission"
        private const val KEY_HAS_REQUESTED_NOTIFICATIONS = "has_requested_notification_permission"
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
        val granted = ContextCompat.checkSelfPermission(
            appContext,
            permission,
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            return "granted"
        }

        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val hasRequestedBefore = prefs.getBoolean(KEY_HAS_REQUESTED, false)
        if (!hasRequestedBefore) {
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
        if (ContextCompat.checkSelfPermission(appContext, permission) ==
            PackageManager.PERMISSION_GRANTED
        ) {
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

        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val permissionsToRequest = mutableListOf(permission)
        val shouldRequestNotifications =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                ContextCompat.checkSelfPermission(
                    appContext,
                    Manifest.permission.POST_NOTIFICATIONS,
                ) != PackageManager.PERMISSION_GRANTED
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
            REQUEST_CODE_AUDIO_PERMISSION,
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

        if (ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }

        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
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
            REQUEST_CODE_NOTIFICATION_PERMISSION,
        )
    }

    fun onRequestPermissionsResult(
        activity: Activity?,
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode == REQUEST_CODE_NOTIFICATION_PERMISSION) {
            val callback = pendingNotificationResult ?: return true
            pendingNotificationResult = null
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            callback.success(granted)
            return true
        }

        if (requestCode != REQUEST_CODE_AUDIO_PERMISSION) {
            return false
        }

        val callback = pendingResult ?: return true
        pendingResult = null

        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        if (granted) {
            callback.success("granted")
            return true
        }

        callback.success(getStatus(activity))
        return true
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
}
