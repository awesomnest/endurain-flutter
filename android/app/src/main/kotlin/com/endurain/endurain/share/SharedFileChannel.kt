package com.endurain.endurain.share

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream
import java.time.Instant
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Receives `ACTION_SEND` workout files (`.fit`, `.gpx`, `.tcx`) from the
 * Android share sheet, copies each `content://` stream safely (up to 32 MiB)
 * into `noBackupFilesDir/shared_inbox/`, and exposes `drainSharedFiles`,
 * `deleteSharedFile`, and `sharedFileAvailable` events to Dart.
 */
class SharedFileChannel(
    private val context: Context,
    private val inboxDir: File = File(context.noBackupFilesDir, INBOX_DIRECTORY_NAME),
    private val executor: ExecutorService = Executors.newSingleThreadExecutor(),
    private val nowIsoUtc: () -> String = { Instant.now().toString() },
    private val idGenerator: () -> String = { UUID.randomUUID().toString() },
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val inboxLock = Any()

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null

    fun register(messenger: BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also { it.setMethodCallHandler(this) }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also { it.setStreamHandler(this) }
    }

    fun unregister() {
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        eventSink = null
        executor.shutdown()
    }

    /**
     * Stages a shared workout file from a cold-start or warm-start
     * `ACTION_SEND` [intent]. Safe to call repeatedly with the same [Intent]
     * instance: each intent is marked once processed.
     */
    fun handleIntent(intent: Intent?) {
        if (intent == null || intent.action != Intent.ACTION_SEND) {
            return
        }
        if (intent.getBooleanExtra(EXTRA_HANDLED, false)) {
            return
        }
        val uri = extractSharedUri(intent) ?: return
        if (!ContentResolver.SCHEME_CONTENT.equals(uri.scheme, ignoreCase = true)) {
            Log.w(TAG, "Ignoring shared URI with non-content scheme: ${uri.scheme}")
            return
        }
        intent.putExtra(EXTRA_HANDLED, true)
        val intentMimeType = intent.type
        executor.execute {
            val staged = stageContentUri(uri, intentMimeType)
            if (staged) {
                mainHandler.post { emitSharedFileAvailable() }
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            METHOD_DRAIN_SHARED_FILES -> handleDrainSharedFiles(result)
            METHOD_DELETE_SHARED_FILE -> handleDeleteSharedFile(call, result)
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        eventSink = events
        executor.execute {
            val hasPending = readEntries().isNotEmpty()
            if (hasPending) {
                mainHandler.post { emitSharedFileAvailable() }
            }
        }
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    private fun handleDrainSharedFiles(result: MethodChannel.Result) {
        executor.execute {
            try {
                val entries = readEntries()
                mainHandler.post { result.success(entries) }
            } catch (error: Exception) {
                Log.w(TAG, "Failed to drain shared files inbox", error)
                mainHandler.post {
                    result.error(ERROR_INBOX_IO, "Could not read shared files inbox", null)
                }
            }
        }
    }

    private fun handleDeleteSharedFile(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")?.trim()
        if (id.isNullOrEmpty() || !SAFE_ID_PATTERN.matches(id)) {
            result.error(ERROR_INVALID_ARGUMENTS, "Missing or invalid shared file id", null)
            return
        }
        executor.execute {
            try {
                deleteEntry(id)
                mainHandler.post { result.success(null) }
            } catch (error: Exception) {
                Log.w(TAG, "Failed to delete shared file $id", error)
                mainHandler.post {
                    result.error(ERROR_INBOX_IO, "Could not delete shared file", null)
                }
            }
        }
    }

    private fun emitSharedFileAvailable() {
        eventSink?.success(mapOf("type" to EVENT_SHARED_FILE_AVAILABLE))
    }

    internal fun stageContentUri(uri: Uri, intentMimeType: String?): Boolean {
        val resolver = context.contentResolver
        val displayName = queryDisplayName(resolver, uri)
        val resolvedMime = intentMimeType ?: resolver.getType(uri)
        val id = sanitizeId(idGenerator())

        synchronized(inboxLock) {
            if (!inboxDir.isDirectory && !inboxDir.mkdirs()) {
                Log.w(TAG, "Could not create shared inbox directory")
                return false
            }
        }

        val tempFile = File(inboxDir, "$id$TEMP_SUFFIX")
        val header = ByteArray(SNIFF_HEADER_BYTES)
        var headerLength = 0
        var totalBytes = 0L

        try {
            val input: InputStream = resolver.openInputStream(uri) ?: return false
            input.use { stream ->
                FileOutputStream(tempFile).use { output ->
                    val buffer = ByteArray(COPY_BUFFER_BYTES)
                    while (true) {
                        val read = stream.read(buffer)
                        if (read < 0) break
                        if (read == 0) continue
                        totalBytes += read
                        if (totalBytes > MAX_FILE_BYTES) {
                            Log.w(TAG, "Shared file exceeded $MAX_FILE_BYTES byte limit; rejecting")
                            tempFile.delete()
                            return false
                        }
                        if (headerLength < header.size) {
                            val toCopy = minOf(read, header.size - headerLength)
                            System.arraycopy(buffer, 0, header, headerLength, toCopy)
                            headerLength += toCopy
                        }
                        output.write(buffer, 0, read)
                    }
                    output.fd.sync()
                }
            }
        } catch (error: Exception) {
            Log.w(TAG, "Failed reading shared content URI", error)
            tempFile.delete()
            return false
        }

        if (totalBytes <= 0L) {
            tempFile.delete()
            return false
        }

        val extension = resolveSupportedExtension(
            displayName = displayName,
            mimeType = resolvedMime,
            headerBytes = header,
            headerLength = headerLength,
        )
        if (extension == null) {
            Log.w(TAG, "Ignoring unsupported shared file (name=$displayName, mime=$resolvedMime)")
            tempFile.delete()
            return false
        }

        val safeDisplayName = sanitizeDisplayName(displayName, id, extension)
        val payloadFile = File(inboxDir, "$id$extension")
        val metaTempFile = File(inboxDir, "$id$META_SUFFIX$TEMP_SUFFIX")
        val metaFile = File(inboxDir, "$id$META_SUFFIX")

        return synchronized(inboxLock) {
            try {
                if (!tempFile.renameTo(payloadFile)) {
                    tempFile.delete()
                    return@synchronized false
                }
                val metaJson = JSONObject()
                    .put("id", id)
                    .put("fileName", safeDisplayName)
                    .put("extension", extension)
                    .put("receivedAt", nowIsoUtc())
                    .toString()
                metaTempFile.writeText(metaJson, Charsets.UTF_8)
                if (!metaTempFile.renameTo(metaFile)) {
                    metaTempFile.delete()
                    payloadFile.delete()
                    return@synchronized false
                }
                true
            } catch (error: IOException) {
                Log.w(TAG, "Failed staging shared file", error)
                tempFile.delete()
                metaTempFile.delete()
                payloadFile.delete()
                false
            }
        }
    }

    internal fun readEntries(): List<Map<String, Any?>> = synchronized(inboxLock) {
        if (!inboxDir.isDirectory) {
            return emptyList()
        }
        val metaFiles = inboxDir
            .listFiles { file -> file.isFile && file.name.endsWith(META_SUFFIX) }
            ?.sortedBy { it.lastModified() }
            ?: return emptyList()

        val result = mutableListOf<Map<String, Any?>>()
        for (metaFile in metaFiles) {
            val parsed = try {
                JSONObject(metaFile.readText(Charsets.UTF_8))
            } catch (_: JSONException) {
                continue
            } catch (_: IOException) {
                continue
            }
            val id = parsed.optString("id", "")
            val extension = parsed.optString("extension", "").lowercase(Locale.ROOT)
            val fileName = parsed.optString("fileName", "")
            val receivedAt = parsed.optString("receivedAt", "")
            if (!SAFE_ID_PATTERN.matches(id) || extension !in SUPPORTED_EXTENSIONS) {
                continue
            }
            val payloadFile = File(inboxDir, "$id$extension")
            if (!payloadFile.isFile) {
                continue
            }
            result.add(
                mapOf(
                    "id" to id,
                    "fileName" to fileName.ifEmpty { "$id$extension" },
                    "extension" to extension,
                    "filePath" to payloadFile.absolutePath,
                    "receivedAt" to receivedAt.ifEmpty { nowIsoUtc() },
                ),
            )
        }
        result
    }

    internal fun deleteEntry(id: String) = synchronized(inboxLock) {
        if (!inboxDir.isDirectory) return
        File(inboxDir, "$id$META_SUFFIX").delete()
        File(inboxDir, "$id$META_SUFFIX$TEMP_SUFFIX").delete()
        File(inboxDir, "$id$TEMP_SUFFIX").delete()
        for (ext in SUPPORTED_EXTENSIONS) {
            File(inboxDir, "$id$ext").delete()
        }
    }

    private fun extractSharedUri(intent: Intent): Uri? {
        val streamUri: Uri? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
        if (streamUri != null) return streamUri
        val clip = intent.clipData ?: return null
        return if (clip.itemCount > 0) clip.getItemAt(0).uri else null
    }

    private fun queryDisplayName(resolver: ContentResolver, uri: Uri): String? {
        try {
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        val name = cursor.getString(idx)
                        if (!name.isNullOrBlank()) return name
                    }
                }
            }
        } catch (_: Exception) {
            // Fall back to URI path segment below.
        }
        return uri.lastPathSegment?.substringAfterLast('/')
    }

    companion object {
        private const val TAG = "EndurainSharedFiles"
        const val METHOD_CHANNEL = "endurain/shared_files/methods"
        const val EVENT_CHANNEL = "endurain/shared_files/events"
        const val METHOD_DRAIN_SHARED_FILES = "drainSharedFiles"
        const val METHOD_DELETE_SHARED_FILE = "deleteSharedFile"
        const val EVENT_SHARED_FILE_AVAILABLE = "sharedFileAvailable"
        const val INBOX_DIRECTORY_NAME = "shared_inbox"
        const val MAX_FILE_BYTES = 32L * 1024L * 1024L

        private const val EXTRA_HANDLED = "com.endurain.endurain.share.HANDLED"
        private const val ERROR_INVALID_ARGUMENTS = "invalid_arguments"
        private const val ERROR_INBOX_IO = "inbox_io_error"
        private const val META_SUFFIX = ".meta.json"
        private const val TEMP_SUFFIX = ".tmp"
        private const val COPY_BUFFER_BYTES = 16 * 1024
        private const val SNIFF_HEADER_BYTES = 1024
        private val SUPPORTED_EXTENSIONS = setOf(".fit", ".gpx", ".tcx")
        private val SAFE_ID_PATTERN = Regex("^[A-Za-z0-9_-]{1,128}$")

        internal fun resolveSupportedExtension(
            displayName: String?,
            mimeType: String?,
            headerBytes: ByteArray,
            headerLength: Int,
        ): String? {
            val lowerName = displayName?.trim()?.lowercase(Locale.ROOT)
            if (lowerName != null) {
                for (ext in SUPPORTED_EXTENSIONS) {
                    if (lowerName.endsWith(ext)) return ext
                }
            }
            val lowerMime = mimeType?.trim()?.lowercase(Locale.ROOT)
            when (lowerMime) {
                "application/gpx+xml" -> return ".gpx"
                "application/vnd.garmin.tcx+xml" -> return ".tcx"
            }
            // FIT binary header places ASCII ".FIT" at byte offsets 8..11.
            if (headerLength >= 12 &&
                headerBytes[8] == '.'.code.toByte() &&
                headerBytes[9] == 'F'.code.toByte() &&
                headerBytes[10] == 'I'.code.toByte() &&
                headerBytes[11] == 'T'.code.toByte()
            ) {
                return ".fit"
            }
            if (headerLength > 0) {
                val snippet = String(headerBytes, 0, headerLength, Charsets.UTF_8)
                    .lowercase(Locale.ROOT)
                if (snippet.contains("<gpx")) return ".gpx"
                if (snippet.contains("<trainingcenterdatabase")) return ".tcx"
            }
            return null
        }

        private fun sanitizeId(raw: String): String {
            val cleaned = raw.replace(Regex("[^A-Za-z0-9_-]"), "_")
            return if (cleaned.isEmpty()) "shared" else cleaned.take(64)
        }

        private fun sanitizeDisplayName(
            displayName: String?,
            id: String,
            extension: String,
        ): String {
            val base = displayName?.substringAfterLast('/')?.substringAfterLast('\\')?.trim()
            return if (base.isNullOrEmpty()) "$id$extension" else base.take(128)
        }
    }
}
