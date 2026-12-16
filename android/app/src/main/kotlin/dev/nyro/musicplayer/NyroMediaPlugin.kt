package dev.nyro.musicplayer

import android.app.Activity
import android.content.Context
import android.content.Intent
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

class NyroMediaPlugin :
    FlutterPlugin,
    ActivityAware,
    MethodChannel.MethodCallHandler,
    PluginRegistry.NewIntentListener {

    companion object {
        const val METHOD_CHANNEL_NAME = "dev.nyro.musicplayer/media_store"
        const val EVENT_CHANNEL_NAME = "dev.nyro.musicplayer/media_store_events"
        const val EXTERNAL_AUDIO_EVENT_CHANNEL_NAME =
            "dev.nyro.musicplayer/external_audio_events"
    }

    private class EngineScope(
        val appContext: Context,
        val dispatcher: PluginDispatcher,
        val permissions: AudioPermissionHandler,
        val query: MediaStoreQuery,
        val artwork: MediaArtworkLoader,
        val actions: TrackActionsHandler,
        val changeObserver: MediaStoreChangeObserver,
        val incomingAudio: IncomingAudioIntentHandler,
        val methodChannel: MethodChannel,
        val eventChannel: EventChannel,
        val externalAudioEventChannel: EventChannel,
    ) {
        fun dispose() {
            changeObserver.dispose()
            incomingAudio.dispose()
            methodChannel.setMethodCallHandler(null)
            eventChannel.setStreamHandler(null)
            externalAudioEventChannel.setStreamHandler(null)
            dispatcher.shutdown()
        }
    }

    private class ActivityBindings(
        val binding: ActivityPluginBinding,
        val activity: Activity,
        val audioPermissionsLauncher: ActivityResultLauncher<Array<String>>?,
        val writeStorageLauncher: ActivityResultLauncher<Array<String>>?,
        val intentSenderLauncher: ActivityResultLauncher<IntentSenderRequest>?,
        val writeSettingsLauncher: ActivityResultLauncher<Intent>?,
    ) {
        fun unregister(newIntentListener: PluginRegistry.NewIntentListener) {
            binding.removeOnNewIntentListener(newIntentListener)
            audioPermissionsLauncher?.unregister()
            writeStorageLauncher?.unregister()
            intentSenderLauncher?.unregister()
            writeSettingsLauncher?.unregister()
        }
    }

    private var engineScope: EngineScope? = null
    private var activityBindings: ActivityBindings? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val appContext = binding.applicationContext
        val dispatcher = PluginDispatcher()
        val permissions = AudioPermissionHandler(appContext)
        val query = MediaStoreQuery(appContext)
        val artwork = MediaArtworkLoader(appContext)
        val actions = TrackActionsHandler(
            appContext = appContext,
            activityProvider = ::activeActivity,
            dispatcher = dispatcher,
        )
        val changeObserver = MediaStoreChangeObserver(appContext, dispatcher.mainHandler())
        val incomingAudio = IncomingAudioIntentHandler(appContext, dispatcher)

        val methodChannel = MethodChannel(binding.binaryMessenger, METHOD_CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
        }
        val eventChannel = EventChannel(binding.binaryMessenger, EVENT_CHANNEL_NAME).also {
            it.setStreamHandler(changeObserver)
        }
        val externalAudioEventChannel =
            EventChannel(binding.binaryMessenger, EXTERNAL_AUDIO_EVENT_CHANNEL_NAME).also {
                it.setStreamHandler(incomingAudio)
            }

        engineScope = EngineScope(
            appContext = appContext,
            dispatcher = dispatcher,
            permissions = permissions,
            query = query,
            artwork = artwork,
            actions = actions,
            changeObserver = changeObserver,
            incomingAudio = incomingAudio,
            methodChannel = methodChannel,
            eventChannel = eventChannel,
            externalAudioEventChannel = externalAudioEventChannel,
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        detachActivity()
        engineScope?.dispose()
        engineScope = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        attachActivity(binding)
        engineScope?.incomingAudio?.handleIntent(binding.activity.intent)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        attachActivity(binding)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        detachActivity()
    }

    override fun onDetachedFromActivity() {
        detachActivity()
    }

    override fun onNewIntent(intent: Intent): Boolean {
        return engineScope?.incomingAudio?.handleIntent(intent) ?: false
    }

    private fun attachActivity(binding: ActivityPluginBinding) {
        detachActivity()
        val hostActivity = binding.activity
        binding.addOnNewIntentListener(this)
        val componentActivity = hostActivity as? ComponentActivity
        if (componentActivity == null) {
            activityBindings = ActivityBindings(binding, hostActivity, null, null, null, null)
            return
        }

        val registry = componentActivity.activityResultRegistry
        // Keyed ActivityResultRegistry registration works after Activity STARTED (e.g. FlutterFragment attach).
        val audioLauncher = registry.register(
            "nyro.audio_permissions",
            ActivityResultContracts.RequestMultiplePermissions(),
        ) { grants ->
            engineScope?.permissions?.onPermissionsResult(activeActivity(), grants)
        }
        val writeStorageLauncher = registry.register(
            "nyro.write_storage",
            ActivityResultContracts.RequestMultiplePermissions(),
        ) { grants ->
            engineScope?.actions?.onWriteStoragePermissionResult(grants)
        }
        val intentSenderLauncher = registry.register(
            "nyro.intent_sender",
            ActivityResultContracts.StartIntentSenderForResult(),
        ) { result ->
            engineScope?.actions?.onIntentSenderResult(result.resultCode)
        }
        val writeSettingsLauncher = registry.register(
            "nyro.write_settings",
            ActivityResultContracts.StartActivityForResult(),
        ) {
            engineScope?.actions?.onWriteSettingsResult()
        }

        activityBindings = ActivityBindings(
            binding = binding,
            activity = hostActivity,
            audioPermissionsLauncher = audioLauncher,
            writeStorageLauncher = writeStorageLauncher,
            intentSenderLauncher = intentSenderLauncher,
            writeSettingsLauncher = writeSettingsLauncher,
        )

        engineScope?.permissions?.attachLauncher(audioLauncher)
        engineScope?.actions?.attachLaunchers(
            writeStorageLauncher = writeStorageLauncher,
            intentSenderLauncher = intentSenderLauncher,
            writeSettingsLauncher = writeSettingsLauncher,
        )
    }

    private fun detachActivity() {
        activityBindings?.unregister(this)
        activityBindings = null
        engineScope?.permissions?.detachActivity()
        engineScope?.actions?.detachActivity()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val scope = engineScope
        if (scope == null) {
            result.error("BRIDGE_DISPOSED", "MediaStore bridge is not initialized.", null)
            return
        }

        when (call.method) {
            "getAudioPermissionStatus" -> {
                result.success(scope.permissions.getStatus(activeActivity()))
            }

            "requestAudioPermission" -> {
                scope.permissions.requestPermission(activeActivity(), result)
            }

            "requestNotificationPermission" -> {
                val onlyIfNotAskedBefore = call.argument<Boolean>("onlyIfNotAskedBefore") ?: true
                scope.permissions.requestNotificationPermission(
                    activity = activeActivity(),
                    onlyIfNotAskedBefore = onlyIfNotAskedBefore,
                    result = result,
                )
            }

            "openAppSettings" -> {
                result.success(scope.permissions.openAppSettings())
            }

            "openExternalUrl" -> {
                result.success(
                    ExternalIntentHelper.openExternalUrl(
                        appContext = scope.appContext,
                        activity = activeActivity(),
                        urlString = call.argument<String>("url"),
                    ),
                )
            }

            "getExternalAudioVolumes" -> {
                scope.dispatcher.runQueryAsync(result) { scope.query.getExternalAudioVolumes() }
            }

            "getMediaStoreChangeToken" -> {
                scope.dispatcher.runNullableAsync(result) { scope.query.getMediaStoreChangeToken() }
            }

            "getAudioTracksPage" -> {
                val volumeName = call.argument<String>("volumeName")
                    ?: MediaStoreQuery.LEGACY_EXTERNAL_VOLUME
                val afterId = call.argument<Number>("afterId")?.toLong() ?: 0L
                val limit = call.argument<Number>("limit")?.toInt() ?: 300

                scope.dispatcher.runQueryAsync(result) {
                    scope.query.getAudioTracksPage(
                        volumeName = volumeName,
                        afterId = afterId,
                        requestedLimit = limit,
                    )
                }
            }

            "loadAlbumArt" -> {
                dispatchArtworkCall(scope, call, result, defaultSize = 256) { uri, size ->
                    scope.artwork.loadAlbumArtBytes(contentUriString = uri, sizePx = size)
                }
            }

            "resolveMediaArtworkFile" -> {
                dispatchArtworkCall(scope, call, result, defaultSize = 512) { uri, size ->
                    scope.artwork.resolveMediaArtworkFile(contentUriString = uri, sizePx = size)
                }
            }

            "shareAudioTrack" -> {
                val contentUri = call.requireContentUri(result) ?: return
                ExternalIntentHelper.shareAudioTrack(
                    appContext = scope.appContext,
                    activity = activeActivity(),
                    contentUriString = contentUri,
                    title = call.argument<String>("title"),
                    mimeType = call.argument<String>("mimeType"),
                    result = result,
                )
            }

            "setAsRingtone" -> {
                val contentUri = call.requireContentUri(result) ?: return
                scope.actions.setAsRingtone(contentUriString = contentUri, result = result)
            }

            "deleteTrackFromDevice" -> {
                val contentUri = call.requireContentUri(result) ?: return
                scope.actions.deleteTrackFromDevice(contentUriString = contentUri, result = result)
            }

            "consumeInitialExternalAudio" -> {
                scope.incomingAudio.consumeInitialExternalAudio(result)
            }

            else -> result.notImplemented()
        }
    }

    private fun dispatchArtworkCall(
        scope: EngineScope,
        call: MethodCall,
        result: MethodChannel.Result,
        defaultSize: Int,
        loader: (contentUri: String, sizePx: Int) -> Any?,
    ) {
        val contentUri = call.argument<String>("contentUri")
        if (contentUri.isNullOrBlank()) {
            result.success(null)
            return
        }
        val size = call.argument<Number>("size")?.toInt() ?: defaultSize
        scope.dispatcher.runNullableAsync(result, useArtworkExecutor = true) {
            loader(contentUri, size)
        }
    }

    private fun activeActivity(): Activity? {
        return activityBindings?.activity?.takeIf { !it.isFinishing && !it.isDestroyed }
    }

    private fun MethodCall.requireContentUri(result: MethodChannel.Result): String? {
        val contentUri = argument<String>("contentUri")
        if (contentUri.isNullOrBlank()) {
            result.error("INVALID_ARGS", "Missing contentUri.", null)
            return null
        }
        return contentUri
    }
}
