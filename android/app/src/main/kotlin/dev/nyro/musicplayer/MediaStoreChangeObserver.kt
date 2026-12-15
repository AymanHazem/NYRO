package dev.nyro.musicplayer

import android.content.Context
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.provider.MediaStore
import io.flutter.plugin.common.EventChannel

class MediaStoreChangeObserver(
    private val appContext: Context,
    private val mainHandler: Handler,
) : EventChannel.StreamHandler {
    private var eventSink: EventChannel.EventSink? = null
    private var contentObserver: ContentObserver? = null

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
        try {
            appContext.contentResolver.registerContentObserver(
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                true,
                observer,
            )
            contentObserver = observer
        } catch (_: Exception) {
            // Observer registration may fail if MediaStore is unavailable on a custom ROM.
        }
    }

    override fun onCancel(arguments: Any?) {
        unregisterObserver()
        eventSink = null
    }

    fun dispose() {
        unregisterObserver()
        eventSink = null
    }

    private fun unregisterObserver() {
        val observer = contentObserver ?: return
        contentObserver = null
        runCatching {
            appContext.contentResolver.unregisterContentObserver(observer)
        }
    }
}
