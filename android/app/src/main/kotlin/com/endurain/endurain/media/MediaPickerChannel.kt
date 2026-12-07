package com.endurain.endurain.media

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Coordinates the Android Photo Picker ActivityResult launcher so Dart calls
 * never leak or hang across lifecycle changes. Main-thread only for [pick],
 * [onResult], and [cancelPending].
 */
internal class MediaPickerGate(
    private val launch: () -> Unit,
) {
    private var pendingCallback: ((List<Uri>) -> Unit)? = null

    fun pick(onResult: (List<Uri>) -> Unit) {
        if (pendingCallback != null) {
            onResult(emptyList())
            return
        }
        pendingCallback = onResult
        try {
            launch()
        } catch (_: RuntimeException) {
            complete(emptyList())
        }
    }

    fun onResult(uris: List<Uri>) = complete(uris)

    fun cancelPending() = complete(emptyList())

    private fun complete(uris: List<Uri>) {
        val callback = pendingCallback ?: return
        pendingCallback = null
        callback(uris)
    }
}

/**
 * MethodChannel bridge (`com.endurain.endurain/media_picker`) exposing the
 * zero-permission Android Photo Picker (`PickMultipleVisualMedia`) to Flutter.
 *
 * Selected `content://` URIs are copied into `cacheDir/media_pick/` on a
 * background thread and returned as local file paths.
 */
internal class MediaPickerChannel(
    private val context: Context,
    private val gate: MediaPickerGate,
) : MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
        gate.cancelPending()
        executor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != METHOD_PICK_IMAGES) {
            result.notImplemented()
            return
        }
        gate.pick { uris ->
            if (uris.isEmpty()) {
                result.success(emptyList<String>())
                return@pick
            }
            executor.execute {
                val paths = copyUrisToCache(uris)
                mainHandler.post { result.success(paths) }
            }
        }
    }

    private fun copyUrisToCache(uris: List<Uri>): List<String> {
        val dir = File(context.cacheDir, CACHE_SUBDIR).apply { mkdirs() }
        val copied = mutableListOf<String>()
        for (uri in uris) {
            val ext = extensionForMimeType(context.contentResolver.getType(uri))
            val outFile = File(dir, "${UUID.randomUUID()}$ext")
            try {
                context.contentResolver.openInputStream(uri)?.use { input ->
                    outFile.outputStream().use { output ->
                        input.copyTo(output)
                    }
                } ?: continue
                if (outFile.length() > 0L) {
                    copied.add(outFile.absolutePath)
                } else {
                    outFile.delete()
                }
            } catch (_: Exception) {
                outFile.delete()
            }
        }
        return copied
    }

    private fun extensionForMimeType(mimeType: String?): String {
        return when (mimeType?.lowercase()) {
            "image/png" -> ".png"
            "image/webp" -> ".webp"
            "image/gif" -> ".gif"
            "image/heic" -> ".heic"
            "image/heif" -> ".heif"
            else -> ".jpg"
        }
    }

    companion object {
        const val CHANNEL_NAME = "com.endurain.endurain/media_picker"
        const val METHOD_PICK_IMAGES = "pickImages"
        private const val CACHE_SUBDIR = "media_pick"
    }
}
