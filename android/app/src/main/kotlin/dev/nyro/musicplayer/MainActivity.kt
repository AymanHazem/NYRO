package dev.nyro.musicplayer

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.core.app.NotificationManagerCompat
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : AudioServiceFragmentActivity() {
    companion object {
        private const val KEY_MIGRATED_PLAYBACK_CHANNEL_V2 = "migrated_playback_channel_v2"
        private const val LEGACY_PLAYBACK_CHANNEL_ID = "dev.nyro.musicplayer.channel.playback"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Call after super.onCreate so it overrides FlutterFragmentActivity's legacy status bar scrim.
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
        )
        migrateLegacyPlaybackChannelOnce()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!flutterEngine.plugins.has(NyroMediaPlugin::class.java)) {
            flutterEngine.plugins.add(NyroMediaPlugin())
        }
    }

    override fun onNewIntent(intent: Intent) {
        setIntent(intent)
        super.onNewIntent(intent)
    }

    private fun migrateLegacyPlaybackChannelOnce() {
        val prefs = applicationContext.getSharedPreferences(
            AudioPermissionHandler.PREFS_NAME,
            Context.MODE_PRIVATE,
        )
        if (prefs.getBoolean(KEY_MIGRATED_PLAYBACK_CHANNEL_V2, false)) return
        runCatching {
            NotificationManagerCompat.from(applicationContext)
                .deleteNotificationChannel(LEGACY_PLAYBACK_CHANNEL_ID)
        }
        prefs.edit().putBoolean(KEY_MIGRATED_PLAYBACK_CHANNEL_V2, true).apply()
    }
}
