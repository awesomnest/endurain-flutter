package com.endurain.endurain.watch

import android.content.Context
import com.endurain.endurain.watchlink.HandoffFileStore
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException

/**
 * Local Wear Data Layer wire constants for the binary `.fit` handoff,
 * breadcrumb route push, and extended watch settings contract.
 *
 * Defined in `android/app` to mirror the Wear OS wire contract 1-to-1 without
 * modifying `android/watch_shared`.
 */
object WatchFitProtocol {
    const val FIT_HANDOFF_PATH_PREFIX = "/endurain/fit_handoff/"
    const val FIT_ACK_PATH_PREFIX = "/endurain/fit_ack/"
    const val ROUTE_PATH_PREFIX = "/endurain/route/"

    // DataItem asset and DataMap keys for `.fit` handoffs.
    const val KEY_FIT_BYTES = "fit_bytes"
    const val KEY_SESSION_ID = "session_id"
    const val KEY_ACTIVITY_TYPE = "activity_type"
    const val KEY_STARTED_AT = "started_at"
    const val KEY_ENDED_AT = "ended_at"
    const val KEY_ELAPSED_SECONDS = "elapsed_seconds"
    const val KEY_DISTANCE_METERS = "distance_meters"
    const val KEY_POINT_COUNT = "point_count"

    // DataItem asset key for breadcrumb routes.
    const val KEY_ROUTE_JSON = "route_json"
    const val KEY_ROUTE_ID = "id"

    // Extended DataMap keys on `/endurain/settings`.
    const val KEY_MAX_HR = "maxHr"
    const val KEY_RESTING_HR = "restingHr"
    const val KEY_DIRECT_UPLOAD_URL = "directUploadUrl"
    const val KEY_DIRECT_UPLOAD_API_KEY = "directUploadApiKey"

    fun fitHandoffPath(sessionId: String): String =
        FIT_HANDOFF_PATH_PREFIX + HandoffFileStore.encode(sessionId)

    fun fitAckPath(sessionId: String): String =
        FIT_ACK_PATH_PREFIX + HandoffFileStore.encode(sessionId)

    fun routePath(routeId: String): String =
        ROUTE_PATH_PREFIX + HandoffFileStore.encode(routeId)
}

/**
 * Summary metadata paired with a raw `.fit` binary handoff from the watch.
 */
data class WatchFitMetadata(
    val sessionId: String,
    val activityType: String,
    val startedAt: String,
    val endedAt: String,
    val elapsedSeconds: Int,
    val distanceMeters: Double,
    val pointCount: Int,
) {
    fun toJson(): JSONObject =
        JSONObject()
            .put(WatchFitProtocol.KEY_SESSION_ID, sessionId)
            .put(WatchFitProtocol.KEY_ACTIVITY_TYPE, activityType)
            .put(WatchFitProtocol.KEY_STARTED_AT, startedAt)
            .put(WatchFitProtocol.KEY_ENDED_AT, endedAt)
            .put(WatchFitProtocol.KEY_ELAPSED_SECONDS, elapsedSeconds)
            .put(WatchFitProtocol.KEY_DISTANCE_METERS, distanceMeters)
            .put(WatchFitProtocol.KEY_POINT_COUNT, pointCount)

    companion object {
        fun fromJson(json: JSONObject): WatchFitMetadata? {
            val sessionId = json.optString(WatchFitProtocol.KEY_SESSION_ID, "")
            val startedAt = json.optString(WatchFitProtocol.KEY_STARTED_AT, "")
            val endedAt = json.optString(WatchFitProtocol.KEY_ENDED_AT, "")
            if (sessionId.isEmpty() || startedAt.isEmpty()) {
                return null
            }
            return WatchFitMetadata(
                sessionId = sessionId,
                activityType = json.optString(WatchFitProtocol.KEY_ACTIVITY_TYPE, "other"),
                startedAt = startedAt,
                endedAt = if (endedAt.isEmpty()) startedAt else endedAt,
                elapsedSeconds = json.optInt(WatchFitProtocol.KEY_ELAPSED_SECONDS, 0),
                distanceMeters = json.optDouble(WatchFitProtocol.KEY_DISTANCE_METERS, 0.0),
                pointCount = json.optInt(WatchFitProtocol.KEY_POINT_COUNT, 0),
            )
        }
    }
}

/**
 * Durable inbox for raw binary `.fit` workout handoffs received from Wear OS.
 *
 * Stored under `noBackupFilesDir/watch_fit_inbox/` so workout tracks stay out
 * of cloud backups. Each session is written atomically as `<hex>.fit` followed
 * by `<hex>.meta.json`; [entries] only exposes sessions whose binary payload
 * and metadata file are both present.
 */
class WatchFitInbox(val directory: File) {
    data class Entry(
        val metadata: WatchFitMetadata,
        val fitFile: File,
        val savedAtMillis: Long,
    )

    private val lock = Any()

    @Throws(IOException::class)
    fun save(metadata: WatchFitMetadata, fitBytes: ByteArray) {
        require(fitBytes.isNotEmpty()) { "FIT payload cannot be empty" }
        val stem = HandoffFileStore.encode(metadata.sessionId)
        synchronized(lock) {
            if (!directory.isDirectory && !directory.mkdirs()) {
                throw IOException("Could not create ${directory.name}")
            }
            writeAtomically(File(directory, "$stem.$FIT_EXTENSION"), fitBytes)
            writeAtomically(
                File(directory, "$stem.$META_EXTENSION"),
                metadata.toJson().toString().toByteArray(Charsets.UTF_8),
            )
        }
    }

    fun has(sessionId: String): Boolean {
        val stem = runCatching { HandoffFileStore.encode(sessionId) }.getOrNull() ?: return false
        synchronized(lock) {
            return File(directory, "$stem.$META_EXTENSION").isFile &&
                File(directory, "$stem.$FIT_EXTENSION").isFile
        }
    }

    /** Every complete `.fit` handoff in the inbox, oldest first. */
    fun entries(): List<Entry> =
        synchronized(lock) {
            val files = directory.listFiles() ?: return emptyList()
            files
                .filter { it.isFile && it.name.endsWith(".$META_EXTENSION") }
                .mapNotNull { metaFile ->
                    val stem = metaFile.name.removeSuffix(".$META_EXTENSION")
                    val decodedId = HandoffFileStore.decode(stem) ?: return@mapNotNull null
                    val fitFile = File(directory, "$stem.$FIT_EXTENSION")
                    if (!fitFile.isFile) return@mapNotNull null
                    val metadata =
                        try {
                            WatchFitMetadata.fromJson(JSONObject(metaFile.readText(Charsets.UTF_8)))
                        } catch (_: JSONException) {
                            null
                        } catch (_: IOException) {
                            null
                        } ?: return@mapNotNull null
                    if (metadata.sessionId != decodedId) return@mapNotNull null
                    Entry(metadata, fitFile, metaFile.lastModified())
                }
                .sortedBy { it.savedAtMillis }
        }

    /**
     * Reads every complete `.fit` handoff into maps ready for Flutter's
     * StandardMessageCodec (raw binary bytes travel as `ByteArray` -> `Uint8List`).
     */
    fun readChannelPayloads(): List<Map<String, Any?>> =
        entries().mapNotNull { entry ->
            val fitBytes =
                try {
                    entry.fitFile.readBytes()
                } catch (_: IOException) {
                    return@mapNotNull null
                }
            if (fitBytes.isEmpty()) return@mapNotNull null
            mapOf(
                WatchFitProtocol.KEY_SESSION_ID to entry.metadata.sessionId,
                WatchFitProtocol.KEY_ACTIVITY_TYPE to entry.metadata.activityType,
                WatchFitProtocol.KEY_STARTED_AT to entry.metadata.startedAt,
                WatchFitProtocol.KEY_ENDED_AT to entry.metadata.endedAt,
                WatchFitProtocol.KEY_ELAPSED_SECONDS to entry.metadata.elapsedSeconds,
                WatchFitProtocol.KEY_DISTANCE_METERS to entry.metadata.distanceMeters,
                WatchFitProtocol.KEY_POINT_COUNT to entry.metadata.pointCount,
                WatchFitProtocol.KEY_FIT_BYTES to fitBytes,
            )
        }

    fun remove(sessionId: String) {
        val stem = runCatching { HandoffFileStore.encode(sessionId) }.getOrNull() ?: return
        synchronized(lock) {
            File(directory, "$stem.$META_EXTENSION").delete()
            File(directory, "$stem.$FIT_EXTENSION").delete()
            File(directory, "$stem.$META_EXTENSION.tmp").delete()
            File(directory, "$stem.$FIT_EXTENSION.tmp").delete()
        }
    }

    @Throws(IOException::class)
    private fun writeAtomically(target: File, bytes: ByteArray) {
        val temporary = File(target.parentFile, "${target.name}.tmp")
        temporary.writeBytes(bytes)
        if (!temporary.renameTo(target)) {
            temporary.delete()
            throw IOException("Could not store ${target.name}")
        }
    }

    companion object {
        const val DIRECTORY_NAME = "watch_fit_inbox"
        private const val FIT_EXTENSION = "fit"
        private const val META_EXTENSION = "meta.json"

        fun create(context: Context): WatchFitInbox =
            WatchFitInbox(File(context.noBackupFilesDir, DIRECTORY_NAME))
    }
}
