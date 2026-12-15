package dev.nyro.musicplayer

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference
import java.util.WeakHashMap
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MediaStoreBridge(
    private val appContext: Context,
    activity: Activity,
    private val messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL_NAME = "dev.nyro.musicplayer/media_store"
        const val EVENT_CHANNEL_NAME = "dev.nyro.musicplayer/media_store_events"
        private val activeBridges = WeakHashMap<BinaryMessenger, MediaStoreBridge>()
    }

    private val activityRef = WeakReference(activity)
    private val mainHandler = Handler(Looper.getMainLooper())
    private val workerExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    private val permissionHandler = AudioPermissionHandler(appContext)
    private val mediaStoreQuery = MediaStoreQuery(appContext)
    private val mediaArtworkLoader = MediaArtworkLoader(appContext)
    private val trackActionsHandler = TrackActionsHandler(
        appContext = appContext,
        activityProvider = { activityRef.get() },
        mainHandler = mainHandler,
        workerExecutor = workerExecutor,
        isDisposed = { disposed },
    )

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME)

    private var eventSink: EventChannel.EventSink? = null
    private var contentObserver: ContentObserver? = null

    @Volatile
    private var disposed = false

    init {
        synchronized(activeBridges) {
            activeBridges[messenger] = this
        }
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (permissionHandler.onRequestPermissionsResult(
                activityRef.get(),
                requestCode,
                permissions,
                grantResults,
            )
        ) {
            return true
        }
        return trackActionsHandler.onRequestPermissionsResult(requestCode, grantResults)
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        return trackActionsHandler.onActivityResult(requestCode, resultCode, data)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            result.error("BRIDGE_DISPOSED", "MediaStore bridge has been disposed.", null)
            return
        }

        when (call.method) {
            "getAudioPermissionStatus" -> {
                result.success(permissionHandler.getStatus(activityRef.get()))
            }

            "requestAudioPermission" -> {
                permissionHandler.requestPermission(activityRef.get(), result)
            }

            "requestNotificationPermission" -> {
                val onlyIfNotAskedBefore = call.argument<Boolean>("onlyIfNotAskedBefore") ?: true
                permissionHandler.requestNotificationPermission(
                    activity = activityRef.get(),
                    onlyIfNotAskedBefore = onlyIfNotAskedBefore,
                    result = result,
                )
            }

            "openAppSettings" -> {
                result.success(permissionHandler.openAppSettings())
            }

            "openExternalUrl" -> {
                result.success(openExternalUrl(call.argument<String>("url")))
            }

            "getExternalAudioVolumes" -> {
                runQueryAsync(result) { mediaStoreQuery.getExternalAudioVolumes() }
            }

            "getAudioTracksPage" -> {
                val volumeName = call.argument<String>("volumeName")
                    ?: MediaStore.VOLUME_EXTERNAL
                val afterId = call.argument<Number>("afterId")?.toLong() ?: 0L
                val limit = call.argument<Number>("limit")?.toInt() ?: 300

                runQueryAsync(result) {
                    mediaStoreQuery.getAudioTracksPage(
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

                runNullableAsync(result) {
                    mediaArtworkLoader.loadAlbumArtBytes(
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

                runNullableAsync(result) {
                    mediaArtworkLoader.resolveMediaArtworkFile(
                        contentUriString = contentUri,
                        albumId = albumId,
                        sizePx = size,
                    )
                }
            }

            "shareAudioTrack" -> {
                val contentUri = call.requireContentUri(result) ?: return
                trackActionsHandler.shareAudioTrack(
                    contentUriString = contentUri,
                    title = call.argument<String>("title"),
                    mimeType = call.argument<String>("mimeType"),
                    result = result,
                )
            }

            "setAsRingtone" -> {
                val contentUri = call.requireContentUri(result) ?: return
                trackActionsHandler.setAsRingtone(
                    contentUriString = contentUri,
                    title = call.argument<String>("title"),
                    mimeType = call.argument<String>("mimeType"),
                    result = result,
                )
            }

            "deleteTrackFromDevice" -> {
                val contentUri = call.requireContentUri(result) ?: return
                trackActionsHandler.deleteTrackFromDevice(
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

    fun dispose() {
        if (disposed) return
        disposed = true
        permissionHandler.dispose()
        trackActionsHandler.dispose()
        unregisterObserver()
        eventSink = null
        val isStillActive = synchronized(activeBridges) {
            if (activeBridges[messenger] === this) {
                activeBridges.remove(messenger)
                true
            } else {
                false
            }
        }
        if (isStillActive) {
            methodChannel.setMethodCallHandler(null)
            eventChannel.setStreamHandler(null)
        }
        workerExecutor.shutdown()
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
            val activity = activityRef.get()?.takeIf { !it.isFinishing && !it.isDestroyed }
            if (activity != null) {
                activity.startActivity(intent)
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
        if (disposed || workerExecutor.isShutdown) return
        try {
            workerExecutor.execute {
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
        crossinline block: () -> Any?,
    ) {
        if (disposed || workerExecutor.isShutdown) return
        try {
            workerExecutor.execute {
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
