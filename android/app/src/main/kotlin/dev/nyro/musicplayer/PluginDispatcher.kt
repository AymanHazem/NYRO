package dev.nyro.musicplayer

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class PluginDispatcher {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val workerExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val artworkExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    @Volatile
    private var disposed = false

    fun runWorker(onRejected: () -> Unit = {}, task: () -> Unit) {
        if (disposed || workerExecutor.isShutdown) {
            onRejected()
            return
        }
        try {
            workerExecutor.execute {
                if (disposed) {
                    onRejected()
                } else {
                    task()
                }
            }
        } catch (_: Exception) {
            onRejected()
        }
    }

    fun postMain(task: () -> Unit) {
        if (disposed) return
        mainHandler.post {
            if (!disposed) task()
        }
    }

    fun mainHandler(): Handler = mainHandler

    fun runQueryAsync(result: MethodChannel.Result, block: () -> Any?) {
        runAsync(
            result = result,
            executor = workerExecutor,
            onError = { e ->
                val code = if (e is SecurityException) "PERMISSION_DENIED" else "MEDIA_STORE_ERROR"
                result.error(code, e.message, null)
            },
            block = block,
        )
    }

    fun runNullableAsync(
        result: MethodChannel.Result,
        useArtworkExecutor: Boolean = false,
        block: () -> Any?,
    ) {
        runAsync(
            result = result,
            executor = if (useArtworkExecutor) artworkExecutor else workerExecutor,
            onError = { result.success(null) },
            block = block,
        )
    }

    private fun runAsync(
        result: MethodChannel.Result,
        executor: ExecutorService,
        onError: (Exception) -> Unit,
        block: () -> Any?,
    ) {
        if (disposed || executor.isShutdown) {
            result.error("BRIDGE_DISPOSED", "MediaStore bridge has been disposed.", null)
            return
        }
        try {
            executor.execute {
                if (disposed) {
                    mainHandler.post {
                        result.error("BRIDGE_DISPOSED", "MediaStore bridge has been disposed.", null)
                    }
                    return@execute
                }
                try {
                    val value = block()
                    postMain { result.success(value) }
                } catch (e: Exception) {
                    postMain { onError(e) }
                }
            }
        } catch (_: Exception) {
            result.error("BRIDGE_DISPOSED", "MediaStore bridge has been disposed.", null)
        }
    }

    fun shutdown() {
        disposed = true
        workerExecutor.shutdown()
        artworkExecutor.shutdown()
    }
}
