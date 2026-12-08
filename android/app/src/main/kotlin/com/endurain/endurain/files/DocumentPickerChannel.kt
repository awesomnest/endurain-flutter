package com.endurain.endurain.files

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Coordinates the Android Storage Access Framework (`ACTION_OPEN_DOCUMENT`)
 * ActivityResult launcher so Dart calls never leak or hang across lifecycle
 * changes. Main-thread only for [pick], [onResult], and [cancelPending].
 */
internal class DocumentPickerGate(
    private val launch: (Intent) -> Unit,
) {
    private var pendingCallback: ((Uri?) -> Unit)? = null

    fun pick(intent: Intent, onResult: (Uri?) -> Unit) {
        if (pendingCallback != null) {
            onResult(null)
            return
        }
        pendingCallback = onResult
        try {
            launch(intent)
        } catch (_: RuntimeException) {
            complete(null)
        }
    }

    fun onResult(uri: Uri?) = complete(uri)

    fun cancelPending() = complete(null)

    private fun complete(uri: Uri?) {
        val callback = pendingCallback ?: return
        pendingCallback = null
        callback(uri)
    }
}

/**
 * MethodChannel bridge (`com.endurain.endurain/document_picker`) exposing the
 * Android Storage Access Framework (`ACTION_OPEN_DOCUMENT`) to Flutter without
 * requesting broad storage permissions.
 *
 * The selected `content://` stream is copied in 64 KiB chunks into
 * `cacheDir/picked_import/<uuid>/<safeName>` on a background thread so large
 * (500 MiB+) bulk-import archives never OOM.
 */
internal class DocumentPickerChannel(
    private val context: Context,
    private val gate: DocumentPickerGate,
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
        if (call.method != METHOD_PICK_FILE) {
            result.notImplemented()
            return
        }
        val rawMimeTypes = call.argument<List<*>>(ARG_MIME_TYPES)
        val mimeTypes = rawMimeTypes
            ?.filterIsInstance<String>()
            ?.map { it.trim() }
            ?.filter { it.isNotEmpty() }
            ?: emptyList()

        val intent = buildOpenDocumentIntent(mimeTypes)
        gate.pick(intent) { uri ->
            if (uri == null) {
                result.success(null)
                return@pick
            }
            executor.execute {
                try {
                    val picked = copyUriToCache(uri)
                    mainHandler.post { result.success(picked) }
                } catch (e: Exception) {
                    mainHandler.post {
                        result.error(
                            "PICK_COPY_FAILED",
                            e.message ?: "Failed to copy selected document",
                            null,
                        )
                    }
                }
            }
        }
    }

    private fun buildOpenDocumentIntent(mimeTypes: List<String>): Intent {
        return Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            when (mimeTypes.size) {
                0 -> type = "*/*"
                1 -> type = mimeTypes.first()
                else -> {
                    type = "*/*"
                    putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
                }
            }
        }
    }

    private fun copyUriToCache(uri: Uri): Map<String, Any>? {
        val displayName = resolveDisplayName(uri)
        val safeName = sanitizeFilename(displayName)
        val rootDir = File(context.cacheDir, CACHE_SUBDIR).apply { mkdirs() }
        val entryDir = File(rootDir, UUID.randomUUID().toString()).apply { mkdirs() }
        val outFile = File(entryDir, safeName)

        var totalBytes = 0L
        try {
            val input = context.contentResolver.openInputStream(uri) ?: run {
                entryDir.deleteRecursively()
                return null
            }
            input.use { src ->
                outFile.outputStream().use { dst ->
                    val buffer = ByteArray(COPY_BUFFER_BYTES)
                    while (true) {
                        val read = src.read(buffer)
                        if (read <= 0) break
                        dst.write(buffer, 0, read)
                        totalBytes += read
                    }
                    dst.flush()
                }
            }
        } catch (e: Exception) {
            entryDir.deleteRecursively()
            throw e
        }

        return mapOf(
            "path" to outFile.absolutePath,
            "name" to displayName,
            "size" to totalBytes,
        )
    }

    private fun resolveDisplayName(uri: Uri): String {
        try {
            context.contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val name = cursor.getString(idx)?.trim()
                        if (!name.isNullOrEmpty()) {
                            return name
                        }
                    }
                }
            }
        } catch (_: Exception) {
            // Fall back to URI last path segment or default name.
        }
        val segment = uri.lastPathSegment?.substringAfterLast('/')?.trim()
        return if (!segment.isNullOrEmpty()) segment else DEFAULT_FILENAME
    }

    private fun sanitizeFilename(raw: String): String {
        val base = raw.substringAfterLast('/').substringAfterLast('\\').trim()
        val cleaned = base.replace(Regex("[^A-Za-z0-9._-]"), "_")
            .trimStart('.')
        return if (cleaned.isEmpty()) DEFAULT_FILENAME else cleaned.take(MAX_FILENAME_LENGTH)
    }

    companion object {
        const val CHANNEL_NAME = "com.endurain.endurain/document_picker"
        const val METHOD_PICK_FILE = "pickFile"
        private const val ARG_MIME_TYPES = "mimeTypes"
        private const val CACHE_SUBDIR = "picked_import"
        private const val DEFAULT_FILENAME = "import_file"
        private const val MAX_FILENAME_LENGTH = 128
        private const val COPY_BUFFER_BYTES = 64 * 1024
    }
}
