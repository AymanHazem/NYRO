package dev.nyro.musicplayer

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class NyroMediaPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL_NAME = "dev.nyro.musicplayer/media_store"
        const val EVENT_CHANNEL_NAME = "dev.nyro.musicplayer/media_store_events"
        private const val PREFS_NAME = "nyro_permissions"
        private const val KEY_MIGRATED_PLAYBACK_CHANNEL_V2 = "migrated_playback_channel_v2"
        private const val LEGACY_PLAYBACK_CHANNEL_ID = "dev.nyro.musicplayer.channel.playback"
    }

    private lateinit var appContext: Context
    private val mainHandler = Handler(Looper.getMainLooper())
    private var workerExecutor: ExecutorService? = null
    private var artworkExecutor: ExecutorService? = null

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private var contentObserver: ContentObserver? = null

    private var permissionHandler: AudioPermissionHandler? = null
    private var mediaStoreQuery: MediaStoreQuery? = null
    private var mediaArtworkLoader: MediaArtworkLoader? = null
    private var trackActionsHandler: TrackActionsHandler? = null

    private var activity: Activity? = null
    private var audioPermissionsLauncher: ActivityResultLauncher<Array<String>>? = null
    private var writeStorageLauncher: ActivityResultLauncher<Array<String>>? = null
    private var intentSenderLauncher: ActivityResultLauncher<IntentSenderRequest>? = null
    private var writeSettingsLauncher: ActivityResultLauncher<Intent>? = null

    @Volatile
    private var disposed = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        disposed = false
        appContext = binding.applicationContext
        migrateLegacyPlaybackChannelOnce()

        val executor = Executors.newSingleThreadExecutor()
        workerExecutor = executor
        artworkExecutor = Executors.newSingleThreadExecutor()

        val permissions = AudioPermissionHandler(appContext)
        permissionHandler = permissions
        mediaStoreQuery = MediaStoreQuery(appContext)
        mediaArtworkLoader = MediaArtworkLoader(appContext)
        trackActionsHandler = TrackActionsHandler(
            appContext = appContext,
            activityProvider = { activeActivity() },
            mainHandler = mainHandler,
            workerExecutor = executor,
            isDisposed = { disposed },
        )

        methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL_NAME).also {
            it.setStreamHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        disposed = true
        detachActivity()
        unregisterObserver()
        eventSink = null
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        eventChannel?.setStreamHandler(null)
        eventChannel = null
        permissionHandler?.dispose()
        permissionHandler = null
        trackActionsHandler?.dispose()
        trackActionsHandler = null
        mediaStoreQuery = null
        mediaArtworkLoader = null
        workerExecutor?.shutdown()
        workerExecutor = null
        artworkExecutor?.shutdown()
        artworkExecutor = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        attachActivity(binding.activity)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        attachActivity(binding.activity)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        detachActivity()
    }

    override fun onDetachedFromActivity() {
        detachActivity()
    }

    private fun attachActivity(hostActivity: Activity) {
        detachActivity()
        activity = hostActivity

        val componentActivity = hostActivity as? ComponentActivity ?: return
        val registry = componentActivity.activityResultRegistry

        // Keyed ActivityResultRegistry registration works after Activity STARTED (e.g. FlutterFragment attach).
        audioPermissionsLauncher = registry.register(
            "nyro.audio_permissions",
            ActivityResultContracts.RequestMultiplePermissions(),
        ) { grants ->
            permissionHandler?.onPermissionsResult(activeActivity(), grants)
        }
        writeStorageLauncher = registry.register(
            "nyro.write_storage",
            ActivityResultContracts.RequestMultiplePermissions(),
        ) { grants ->
            trackActionsHandler?.onWriteStoragePermissionResult(grants)
        }
        intentSenderLauncher = registry.register(
            "nyro.intent_sender",
            ActivityResultContracts.StartIntentSenderForResult(),
        ) { result ->
            trackActionsHandler?.onIntentSenderResult(result.resultCode)
        }
        writeSettingsLauncher = registry.register(
            "nyro.write_settings",
            ActivityResultContracts.StartActivityForResult(),
        ) {
            trackActionsHandler?.onWriteSettingsResult()
        }

        permissionHandler?.attachLauncher(audioPermissionsLauncher)
        trackActionsHandler?.attachLaunchers(
            writeStorageLauncher = writeStorageLauncher,
            intentSenderLauncher = intentSenderLauncher,
            writeSettingsLauncher = writeSettingsLauncher,
        )
    }

    private fun detachActivity() {
        audioPermissionsLauncher?.unregister()
        audioPermissionsLauncher = null
        writeStorageLauncher?.unregister()
        writeStorageLauncher = null
        intentSenderLauncher?.unregister()
        intentSenderLauncher = null
        writeSettingsLauncher?.unregister()
        writeSettingsLauncher = null
        activity = null
        permissionHandler?.detachActivity()
        trackActionsHandler?.detachActivity()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            result.error("BRIDGE_DISPOSED", "MediaStore bridge has been disposed.", null)
            return
        }

        val permissions = permissionHandler
        val query = mediaStoreQuery
        val artwork = mediaArtworkLoader
        val actions = trackActionsHandler
        if (permissions == null || query == null || artwork == null || actions == null) {
            result.error("BRIDGE_DISPOSED", "MediaStore bridge is not initialized.", null)
            return
        }

        when (call.method) {
            "getAudioPermissionStatus" -> {
                result.success(permissions.getStatus(activeActivity()))
            }

            "requestAudioPermission" -> {
                permissions.requestPermission(activeActivity(), result)
            }

            "requestNotificationPermission" -> {
                val onlyIfNotAskedBefore = call.argument<Boolean>("onlyIfNotAskedBefore") ?: true
                permissions.requestNotificationPermission(
                    activity = activeActivity(),
                    onlyIfNotAskedBefore = onlyIfNotAskedBefore,
                    result = result,
                )
            }

            "openAppSettings" -> {
                result.success(permissions.openAppSettings())
            }

            "openExternalUrl" -> {
                result.success(openExternalUrl(call.argument<String>("url")))
            }

            "getExternalAudioVolumes" -> {
                runQueryAsync(result) { query.getExternalAudioVolumes() }
            }

            "getMediaStoreChangeToken" -> {
                runNullableAsync(result) { query.getMediaStoreChangeToken() }
            }

            "getAudioTracksPage" -> {
                val volumeName = call.argument<String>("volumeName")
                    ?: MediaStoreQuery.LEGACY_EXTERNAL_VOLUME
                val afterId = call.argument<Number>("afterId")?.toLong() ?: 0L
                val limit = call.argument<Number>("limit")?.toInt() ?: 300

                runQueryAsync(result) {
                    query.getAudioTracksPage(
                        volumeName = volumeName,
                        afterId = afterId,
                        requestedLimit = limit,
                    )
                }
            }

            "loadAlbumArt" -> {
                val contentUri = call.argument<String>("contentUri")
                if (contentUri.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                val albumId = call.argument<Number>("albumId")?.toLong()
                val size = call.argument<Number>("size")?.toInt() ?: 256

                runNullableAsync(result, executor = artworkExecutor) {
                    artwork.loadAlbumArtBytes(
                        contentUriString = contentUri,
                        albumId = albumId,
                        sizePx = size,
                    )
                }
            }

            "resolveMediaArtworkFile" -> {
                val contentUri = call.argument<String>("contentUri")
                if (contentUri.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                val albumId = call.argument<Number>("albumId")?.toLong()
                val size = call.argument<Number>("size")?.toInt() ?: 512

                runNullableAsync(result, executor = artworkExecutor) {
                    artwork.resolveMediaArtworkFile(
                        contentUriString = contentUri,
                        albumId = albumId,
                        sizePx = size,
                    )
                }
            }

            "shareAudioTrack" -> {
                val contentUri = call.requireContentUri(result) ?: return
                actions.shareAudioTrack(
                    contentUriString = contentUri,
                    title = call.argument<String>("title"),
                    mimeType = call.argument<String>("mimeType"),
                    result = result,
                )
            }

            "setAsRingtone" -> {
                val contentUri = call.requireContentUri(result) ?: return
                actions.setAsRingtone(
                    contentUriString = contentUri,
                    result = result,
                )
            }

            "deleteTrackFromDevice" -> {
                val contentUri = call.requireContentUri(result) ?: return
                actions.deleteTrackFromDevice(
                    contentUriString = contentUri,
                    result = result,
                )
            }

            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
        unregisterObserver()

        val observer = object : ContentObserver(mainHandler) {
            override fun onChange(selfChange: Boolean, uri: Uri?) {
                eventSink?.success(
                    hashMapOf(
                        "event" to "mediaStoreChanged",
                        "uri" to uri?.toString(),
                        "timestampMs" to System.currentTimeMillis(),
                    ),
                )
            }
        }
        contentObserver = observer
        try {
            appContext.contentResolver.registerContentObserver(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                true,
                observer,
            )
        } catch (_: Exception) {
            // Observer registration may fail if MediaStore is unavailable on a custom ROM.
        }
    }

    override fun onCancel(arguments: Any?) {
        unregisterObserver()
        eventSink = null
    }

    private fun migrateLegacyPlaybackChannelOnce() {
        val prefs = appContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_MIGRATED_PLAYBACK_CHANNEL_V2, false)) return
        try {
            NotificationManagerCompat.from(appContext)
                .deleteNotificationChannel(LEGACY_PLAYBACK_CHANNEL_ID)
        } catch (_: Exception) {
        }
        prefs.edit().putBoolean(KEY_MIGRATED_PLAYBACK_CHANNEL_V2, true).apply()
    }

    private fun activeActivity(): Activity? {
        return activity?.takeIf { !it.isFinishing && !it.isDestroyed }
    }

    private fun openExternalUrl(urlString: String?): Boolean {
        val trimmed = urlString?.trim()
        if (trimmed.isNullOrEmpty()) return false
        return try {
            val uri = Uri.parse(trimmed)
            val intent = when (uri.scheme?.lowercase()) {
                "https", "http" -> Intent(Intent.ACTION_VIEW, uri).apply {
                    addCategory(Intent.CATEGORY_BROWSABLE)
                }
                "mailto" -> Intent(Intent.ACTION_SENDTO, uri)
                else -> return false
            }
            val currentActivity = activeActivity()
            if (currentActivity != null) {
                currentActivity.startActivity(intent)
            } else {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                appContext.startActivity(intent)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun MethodCall.requireContentUri(result: MethodChannel.Result): String? {
        val contentUri = argument<String>("contentUri")
        if (contentUri.isNullOrBlank()) {
            result.error("INVALID_ARGS", "Missing contentUri.", null)
            return null
        }
        return contentUri
    }

    private inline fun runQueryAsync(
        result: MethodChannel.Result,
        crossinline block: () -> Any?,
    ) {
        val executor = workerExecutor ?: return
        if (disposed || executor.isShutdown) return
        try {
            executor.execute {
                if (disposed) return@execute
                try {
                    val value = block()
                    postResult { result.success(value) }
                } catch (e: SecurityException) {
                    postResult { result.error("PERMISSION_DENIED", e.message, null) }
                } catch (e: Exception) {
                    postResult { result.error("MEDIA_STORE_ERROR", e.message, null) }
                }
            }
        } catch (_: Exception) {
        }
    }

    private inline fun runNullableAsync(
        result: MethodChannel.Result,
        executor: ExecutorService? = workerExecutor,
        crossinline block: () -> Any?,
    ) {
        val target = executor ?: return
        if (disposed || target.isShutdown) return
        try {
            target.execute {
                if (disposed) return@execute
                val value = try {
                    block()
                } catch (_: Exception) {
                    null
                }
                postResult { result.success(value) }
            }
        } catch (_: Exception) {
        }
    }

    private inline fun postResult(crossinline block: () -> Unit) {
        if (disposed) return
        mainHandler.post {
            if (!disposed) block()
        }
    }

    private fun unregisterObserver() {
        contentObserver?.let {
            try {
                appContext.contentResolver.unregisterContentObserver(it)
            } catch (_: Exception) {
            }
        }
        contentObserver = null
    }
}
