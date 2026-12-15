package dev.nyro.musicplayer

import android.app.ActivityManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import com.ryanheise.audioservice.AudioService
import com.ryanheise.audioservice.AudioServiceActivity
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val PLAYBACK_CHANNEL_ID = "dev.nyro.musicplayer.channel.playback"
        private const val PLAYBACK_CHANNEL_NAME = "NYRO Playback"
        // Matches AudioService.NOTIFICATION_ID in audio_service.
        private const val AUDIO_SERVICE_NOTIFICATION_ID = 1124
    }

    private var mediaStoreBridge: MediaStoreBridge? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ensurePlaybackNotificationChannel()
    }

    private fun ensurePlaybackNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            ?: return
        if (manager.getNotificationChannel(PLAYBACK_CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            PLAYBACK_CHANNEL_ID,
            PLAYBACK_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_DEFAULT,
        ).apply {
            description = "Media playback controls for NYRO"
            setSound(null, null)
            enableVibration(false)
            enableLights(false)
            setShowBadge(false)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(channel)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        mediaStoreBridge?.dispose()
        mediaStoreBridge = MediaStoreBridge(
            appContext = applicationContext,
            activity = this,
            messenger = flutterEngine.dartExecutor.binaryMessenger,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        val handled = mediaStoreBridge?.onRequestPermissionsResult(requestCode, grantResults) == true
        if (!handled) {
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        val handled = mediaStoreBridge?.onActivityResult(requestCode, resultCode, data) == true
        if (!handled) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        mediaStoreBridge?.dispose()
        mediaStoreBridge = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        val shouldCleanupOrphanedEngine = isFinishing && !isChangingConfigurations
        mediaStoreBridge?.dispose()
        mediaStoreBridge = null
        super.onDestroy()
        if (shouldCleanupOrphanedEngine && !isAudioServiceRunning()) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            manager?.cancel(AUDIO_SERVICE_NOTIFICATION_ID)
            AudioServicePlugin.disposeFlutterEngine()
        }
    }

    @Suppress("DEPRECATION")
    private fun isAudioServiceRunning(): Boolean {
        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            ?: return false
        val targetClassName = AudioService::class.java.name
        return try {
            activityManager.getRunningServices(Int.MAX_VALUE)
                .any { it.service.className == targetClassName }
        } catch (_: Exception) {
            false
        }
    }
}
