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
    private val trackActionsHandler = TrackActionsHandler(
        appContext = appContext,
        mainHandler = mainHandler,
        workerExecutor = workerExecutor,
    )

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME)

    private var eventSink: EventChannel.EventSink? = null
    private var contentObserver: ContentObserver? = null
    private var disposed = false

    init {
        synchronized(activeBridges) {
            activeBridges[messenger] = this
        }
        methodChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (permissionHandler.onRequestPermissionsResult(
                activityRef.get(),
                requestCode,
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

            "getExternalAudioVolumes" -> {
                workerExecutor.execute {
                    try {
                        val volumes = mediaStoreQuery.getExternalAudioVolumes()
                        mainHandler.post { result.success(volumes) }
                    } catch (e: SecurityException) {
                        mainHandler.post {
                            result.error("PERMISSION_DENIED", e.message, null)
                        }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("MEDIA_STORE_ERROR", e.message, null)
                        }
                    }
                }
            }

            "getAudioTracksPage" -> {
                val volumeName = call.argument<String>("volumeName")
                    ?: MediaStore.VOLUME_EXTERNAL
                val afterId = (call.argument<Number>("afterId"))?.toLong() ?: 0L
                val limit = (call.argument<Number>("limit"))?.toInt() ?: 300

                workerExecutor.execute {
                    try {
                        val page = mediaStoreQuery.getAudioTracksPage(
                            volumeName = volumeName,
                            afterId = afterId,
                            requestedLimit = limit,
                        )
                        mainHandler.post { result.success(page) }
                    } catch (e: SecurityException) {
                        mainHandler.post {
                            result.error("PERMISSION_DENIED", e.message, null)
                        }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("MEDIA_STORE_ERROR", e.message, null)
                        }
                    }
                }
            }

            "loadAlbumArt" -> {
                val contentUri = call.argument<String>("contentUri")
                if (contentUri.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                val albumId = (call.argument<Number>("albumId"))?.toLong()
                val size = (call.argument<Number>("size"))?.toInt() ?: 256

                workerExecutor.execute {
                    try {
                        val bytes = mediaStoreQuery.loadAlbumArtBytes(
                            contentUriString = contentUri,
                            albumId = albumId,
                            sizePx = size,
                        )
                        mainHandler.post { result.success(bytes) }
                    } catch (_: Exception) {
                        mainHandler.post { result.success(null) }
                    }
                }
            }

            "resolveMediaArtworkFile" -> {
                val contentUri = call.argument<String>("contentUri")
                if (contentUri.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                val albumId = (call.argument<Number>("albumId"))?.toLong()
                val size = (call.argument<Number>("size"))?.toInt() ?: 512

                workerExecutor.execute {
                    try {
                        val path = mediaStoreQuery.resolveMediaArtworkFile(
                            contentUriString = contentUri,
                            albumId = albumId,
                            sizePx = size,
                        )
                        mainHandler.post { result.success(path) }
                    } catch (_: Exception) {
                        mainHandler.post { result.success(null) }
                    }
                }
            }

            "shareAudioTrack" -> {
                val contentUri = call.argument<String>("contentUri")
                if (contentUri.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing contentUri.", null)
                    return
                }
                val title = call.argument<String>("title")
                val mimeType = call.argument<String>("mimeType")
                trackActionsHandler.shareAudioTrack(
                    activity = activityRef.get(),
                    contentUriString = contentUri,
                    title = title,
                    mimeType = mimeType,
                    result = result,
                )
            }

            "setAsRingtone" -> {
                val contentUri = call.argument<String>("contentUri")
                if (contentUri.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing contentUri.", null)
                    return
                }
                val title = call.argument<String>("title")
                val mimeType = call.argument<String>("mimeType")
                trackActionsHandler.setAsRingtone(
                    activity = activityRef.get(),
                    contentUriString = contentUri,
                    title = title,
                    mimeType = mimeType,
                    result = result,
                )
            }

            "deleteTrackFromDevice" -> {
                val contentUri = call.argument<String>("contentUri")
                if (contentUri.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "Missing contentUri.", null)
                    return
                }
                trackActionsHandler.deleteTrackFromDevice(
                    activity = activityRef.get(),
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
