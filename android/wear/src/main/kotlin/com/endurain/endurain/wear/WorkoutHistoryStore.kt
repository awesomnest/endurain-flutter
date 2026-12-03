package com.endurain.endurain.wear

import com.endurain.endurain.watchlink.HandoffFileStore
import com.endurain.endurain.watchlink.WatchSport
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException

/** Delivery state of a recorded `.fit` workout in the watch's local history. */
enum class WorkoutSyncStatus(val wireValue: String) {
    PENDING("pending"),
    SYNCED_PHONE("synced_phone"),
    UPLOADED_WIFI("uploaded_wifi"),
    FAILED("failed"),
    ;

    val needsSync: Boolean
        get() = this == PENDING || this == FAILED

    companion object {
        fun fromWireValue(value: String?): WorkoutSyncStatus =
            entries.firstOrNull { it.wireValue == value } ?: PENDING
    }
}

/** Metadata of one completed `.fit` workout stored locally on the watch. */
data class WorkoutHistoryEntry(
    val sessionId: String,
    val sport: WatchSport,
    val startedAtMillis: Long,
    val endedAtMillis: Long,
    val elapsedMillis: Long,
    val distanceMeters: Double?,
    val pointCount: Int,
    val status: WorkoutSyncStatus = WorkoutSyncStatus.PENDING,
    val lastError: String? = null,
) {
    fun toJson(): JSONObject =
        JSONObject().apply {
            put("sessionId", sessionId)
            put("sport", sport.apiValue)
            put("startedAtMillis", startedAtMillis)
            put("endedAtMillis", endedAtMillis)
            put("elapsedMillis", elapsedMillis)
            distanceMeters?.let { put("distanceMeters", it) }
            put("pointCount", pointCount)
            put("status", status.wireValue)
            lastError?.let { put("lastError", it) }
        }

    companion object {
        fun fromJson(json: JSONObject): WorkoutHistoryEntry? {
            val sessionId = json.optString("sessionId", "")
            if (sessionId.isEmpty() || !json.has("startedAtMillis")) return null
            val sport = WatchSport.fromApiValue(json.optString("sport", "")) ?: WatchSport.RUN
            val distance =
                if (json.has("distanceMeters")) {
                    json.optDouble("distanceMeters", Double.NaN).takeIf { it.isFinite() }
                } else {
                    null
                }
            val error = json.optString("lastError", "").takeIf { it.isNotEmpty() }
            return WorkoutHistoryEntry(
                sessionId = sessionId,
                sport = sport,
                startedAtMillis = json.optLong("startedAtMillis"),
                endedAtMillis = json.optLong("endedAtMillis", json.optLong("startedAtMillis")),
                elapsedMillis = json.optLong("elapsedMillis", 0L),
                distanceMeters = distance,
                pointCount = json.optInt("pointCount", 0),
                status = WorkoutSyncStatus.fromWireValue(json.optString("status", "")),
                lastError = error,
            )
        }
    }
}

/**
 * Local durable store (`noBackupFilesDir/fit_history/`) holding each finished
 * workout's binary `.fit` file and metadata JSON with its sync status.
 */
class WorkoutHistoryStore(val directory: File) {
    private val mutableEntries = MutableStateFlow(loadAll())
    val entries: StateFlow<List<WorkoutHistoryEntry>> = mutableEntries.asStateFlow()

    @Synchronized
    @Throws(IOException::class)
    fun save(
        entry: WorkoutHistoryEntry,
        fitBytes: ByteArray,
    ) {
        if (!directory.mkdirs() && !directory.isDirectory) {
            throw IOException("Could not create ${directory.name}")
        }
        val key = HandoffFileStore.encode(entry.sessionId)
        atomicWrite(File(directory, "$key.fit"), fitBytes)
        atomicWrite(File(directory, "$key.meta.json"), entry.toJson().toString().toByteArray(Charsets.UTF_8))
        mutableEntries.value = loadAll()
    }

    @Synchronized
    fun list(): List<WorkoutHistoryEntry> {
        val loaded = loadAll()
        mutableEntries.value = loaded
        return loaded
    }

    @Synchronized
    fun get(sessionId: String): WorkoutHistoryEntry? {
        val key = HandoffFileStore.encode(sessionId)
        val file = File(directory, "$key.meta.json")
        if (!file.isFile) return null
        return readMeta(file)
    }

    @Synchronized
    fun readFitBytes(sessionId: String): ByteArray? {
        val key = HandoffFileStore.encode(sessionId)
        val file = File(directory, "$key.fit")
        if (!file.isFile) return null
        return try {
            file.readBytes()
        } catch (_: IOException) {
            null
        }
    }

    @Synchronized
    fun updateStatus(
        sessionId: String,
        status: WorkoutSyncStatus,
        lastError: String? = null,
    ): WorkoutHistoryEntry? {
        val existing = get(sessionId) ?: return null
        val updated = existing.copy(status = status, lastError = lastError)
        val key = HandoffFileStore.encode(sessionId)
        try {
            atomicWrite(File(directory, "$key.meta.json"), updated.toJson().toString().toByteArray(Charsets.UTF_8))
        } catch (_: IOException) {
            return null
        }
        mutableEntries.value = loadAll()
        return updated
    }

    @Synchronized
    fun pendingEntries(): List<WorkoutHistoryEntry> = list().filter { it.status.needsSync }

    @Synchronized
    fun pendingCount(): Int = loadAll().count { it.status.needsSync }

    @Synchronized
    fun remove(sessionId: String) {
        val key = HandoffFileStore.encode(sessionId)
        File(directory, "$key.fit").delete()
        File(directory, "$key.meta.json").delete()
        mutableEntries.value = loadAll()
    }

    @Synchronized
    fun pruneOlderThan(cutoffMillis: Long): List<String> {
        val dropped = mutableListOf<String>()
        for (entry in loadAll()) {
            if (entry.endedAtMillis < cutoffMillis) {
                val key = HandoffFileStore.encode(entry.sessionId)
                File(directory, "$key.fit").delete()
                File(directory, "$key.meta.json").delete()
                dropped += entry.sessionId
            }
        }
        if (dropped.isNotEmpty()) mutableEntries.value = loadAll()
        return dropped
    }

    private fun loadAll(): List<WorkoutHistoryEntry> {
        val files = directory.listFiles { file -> file.isFile && file.name.endsWith(".meta.json") } ?: return emptyList()
        return files.mapNotNull(::readMeta).sortedByDescending { it.endedAtMillis }
    }

    private fun readMeta(file: File): WorkoutHistoryEntry? =
        try {
            WorkoutHistoryEntry.fromJson(JSONObject(file.readText()))
        } catch (_: IOException) {
            null
        } catch (_: JSONException) {
            null
        }

    @Throws(IOException::class)
    private fun atomicWrite(
        target: File,
        bytes: ByteArray,
    ) {
        val tmp = File(target.parentFile, "${target.name}.tmp")
        tmp.writeBytes(bytes)
        if (!tmp.renameTo(target)) {
            tmp.delete()
            throw IOException("Could not save ${target.name}")
        }
    }
}
