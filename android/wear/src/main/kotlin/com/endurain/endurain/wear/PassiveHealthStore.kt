package com.endurain.endurain.wear

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * 30-day rolling local JSON store (`noBackupFilesDir/passive_health`) for
 * 24/7 on-watch steps, heart rate, sleep/activity transitions, and daily
 * calories/distance/floors. Never touches cloud backups or third-party apps.
 */
class PassiveHealthStore(
    private val directory: File,
    private val nowMillis: () -> Long = System::currentTimeMillis,
    private val zoneProvider: () -> ZoneId = ZoneId::systemDefault,
) {
    private val lock = Any()
    private val _snapshot = MutableStateFlow(PassiveHealthSnapshot())
    val snapshot: StateFlow<PassiveHealthSnapshot> = _snapshot.asStateFlow()

    @Volatile
    private var lastSyncedMillis: Long? = null

    @Volatile
    private var lastSyncError: String? = null

    init {
        refreshSnapshot()
    }

    fun todayKey(): String = dayKeyFor(nowMillis())

    fun dayKeyFor(epochMillis: Long): String =
        Instant.ofEpochMilli(epochMillis).atZone(zoneProvider()).toLocalDate().toString()

    /** Records a cumulative daily step total (monotonic max within a day). Returns delta over syncedSteps. */
    fun recordDailySteps(dayKey: String, totalSteps: Int): Int {
        if (totalSteps <= 0) return 0
        var unsyncedDelta = 0
        updateDay(dayKey) { current ->
            val nextSteps = max(current.steps, totalSteps)
            unsyncedDelta = nextSteps - current.syncedSteps
            if (nextSteps == current.steps) {
                current
            } else {
                current.copy(
                    steps = nextSteps,
                    lastUpdatedMillis = nowMillis(),
                    syncStatus = HealthDaySyncStatus.PENDING,
                )
            }
        }
        return unsyncedDelta
    }

    /** Adds an incremental step count when a device emits `STEPS` instead of `STEPS_DAILY`. */
    fun recordStepsDelta(dayKey: String, deltaSteps: Int): Int {
        if (deltaSteps <= 0) return 0
        var unsyncedDelta = 0
        updateDay(dayKey) { current ->
            val nextSteps = current.steps + deltaSteps
            unsyncedDelta = nextSteps - current.syncedSteps
            current.copy(
                steps = nextSteps,
                lastUpdatedMillis = nowMillis(),
                syncStatus = HealthDaySyncStatus.PENDING,
            )
        }
        return unsyncedDelta
    }

    fun recordDailyCalories(dayKey: String, caloriesKcal: Double) {
        if (caloriesKcal <= 0.0) return
        updateDay(dayKey) { current ->
            current.copy(caloriesKcal = max(current.caloriesKcal, caloriesKcal), lastUpdatedMillis = nowMillis())
        }
    }

    fun recordDailyDistance(dayKey: String, distanceMeters: Double) {
        if (distanceMeters <= 0.0) return
        updateDay(dayKey) { current ->
            current.copy(distanceMeters = max(current.distanceMeters, distanceMeters), lastUpdatedMillis = nowMillis())
        }
    }

    fun recordDailyFloors(dayKey: String, floors: Double) {
        if (floors <= 0.0) return
        updateDay(dayKey) { current ->
            current.copy(floors = max(current.floors, floors), lastUpdatedMillis = nowMillis())
        }
    }

    /** Records one HR reading, deduplicated to 1-minute buckets (max 1440/day). */
    fun recordHeartRate(epochMillis: Long, bpm: Int) {
        if (bpm !in 30..230) return
        val dayKey = dayKeyFor(epochMillis)
        val minuteSlot = epochMillis / 60_000L
        updateDay(dayKey) { current ->
            val existing = current.hrSamples.toMutableList()
            val existingIdx = existing.indexOfLast { it.epochMillis / 60_000L == minuteSlot }
            if (existingIdx >= 0) {
                existing[existingIdx] = HrSample(epochMillis, bpm)
            } else {
                existing += HrSample(epochMillis, bpm)
                existing.sortBy { it.epochMillis }
                if (existing.size > MAX_HR_SAMPLES_PER_DAY) {
                    existing.subList(0, existing.size - MAX_HR_SAMPLES_PER_DAY).clear()
                }
            }
            current.copy(hrSamples = existing, lastUpdatedMillis = nowMillis())
        }
    }

    /**
     * Records a passive [PassiveActivityKind] state transition at [stateChangeMillis].
     * Closes any open previous segment and returns `true` when transitioning OUT of `ASLEEP`.
     */
    fun recordActivityTransition(kind: PassiveActivityKind, stateChangeMillis: Long): Boolean {
        val dayKey = dayKeyFor(stateChangeMillis)
        var wokeUp = false
        synchronized(lock) {
            val prevDayKey = LocalDate.parse(dayKey).minusDays(1).toString()
            val prevDay = readDayLocked(prevDayKey)
            val current = readDayLocked(dayKey) ?: DailyHealthRecord(dayKey = dayKey)

            // Check if the previous day's last segment was an open ASLEEP span.
            val lastSeg = current.activitySegments.lastOrNull() ?: prevDay?.activitySegments?.lastOrNull()
            if (lastSeg != null && lastSeg.kind == PassiveActivityKind.ASLEEP && kind != PassiveActivityKind.ASLEEP) {
                wokeUp = true
            }

            val segments = current.activitySegments.toMutableList()
            if (segments.isNotEmpty()) {
                val tail = segments.last()
                if (stateChangeMillis > tail.startMillis) {
                    segments[segments.lastIndex] = tail.copy(endMillis = max(tail.endMillis, stateChangeMillis))
                }
            } else if (prevDay != null && prevDay.activitySegments.isNotEmpty()) {
                val prevTail = prevDay.activitySegments.last()
                if (prevTail.kind == PassiveActivityKind.ASLEEP && stateChangeMillis > prevTail.endMillis) {
                    // Continue overnight asleep segment into today until stateChangeMillis.
                    val midnight = LocalDate.parse(dayKey).atStartOfDay(zoneProvider()).toInstant().toEpochMilli()
                    val updatedPrevSegs = prevDay.activitySegments.toMutableList()
                    updatedPrevSegs[updatedPrevSegs.lastIndex] = prevTail.copy(endMillis = max(prevTail.endMillis, midnight))
                    writeDayLocked(prevDay.copy(activitySegments = updatedPrevSegs))
                    segments += ActivitySegment(PassiveActivityKind.ASLEEP, midnight, stateChangeMillis)
                }
            }

            // Append new segment (or merge if same kind).
            val lastAfterClose = segments.lastOrNull()
            if (lastAfterClose != null && lastAfterClose.kind == kind && stateChangeMillis >= lastAfterClose.startMillis) {
                segments[segments.lastIndex] = lastAfterClose.copy(endMillis = max(lastAfterClose.endMillis, stateChangeMillis))
            } else {
                segments += ActivitySegment(kind, stateChangeMillis, stateChangeMillis)
                if (segments.size > MAX_SEGMENTS_PER_DAY) {
                    segments.subList(0, segments.size - MAX_SEGMENTS_PER_DAY).clear()
                }
            }
            writeDayLocked(
                current.copy(
                    activitySegments = segments,
                    lastUpdatedMillis = nowMillis(),
                    syncStatus = HealthDaySyncStatus.PENDING,
                ),
            )
        }
        refreshSnapshot()
        return wokeUp
    }

    /** Records an explicit start..end activity segment (primarily for tests or batched recovery). */
    fun recordActivitySegment(dayKey: String, segment: ActivitySegment) {
        updateDay(dayKey) { current ->
            val segments = (current.activitySegments + segment).sortedBy { it.startMillis }
            current.copy(
                activitySegments = segments.takeLast(MAX_SEGMENTS_PER_DAY),
                lastUpdatedMillis = nowMillis(),
                syncStatus = HealthDaySyncStatus.PENDING,
            )
        }
    }

    fun getDay(dayKey: String): DailyHealthRecord? = synchronized(lock) { readDayLocked(dayKey) }

    fun allDayKeys(): List<String> =
        synchronized(lock) {
            directory.listFiles()
                ?.filter { it.isFile && it.name.endsWith(".json") && !it.name.endsWith(".tmp") }
                ?.map { it.name.removeSuffix(".json") }
                ?.sorted()
                .orEmpty()
        }

    /** Estimates the sleep session whose wake-up date is [dayKey] using prevDay + dayKey data. */
    fun estimateSleepForDay(dayKey: String): EstimatedSleepSession? =
        synchronized(lock) { estimateSleepLocked(dayKey) }

    /**
     * Builds the `POST /api/v1/health/sync/batch` JSON payload for one [dayKey],
     * or returns `null` if that day has no steps or sleep to report.
     */
    fun buildDaySyncPayload(dayKey: String): DaySyncPayload? =
        synchronized(lock) {
            val record = readDayLocked(dayKey) ?: return null
            val sleep = estimateSleepLocked(dayKey)
            val hasSteps = record.steps > 0
            if (!hasSteps && sleep == null) return null

            val zone = zoneProvider()
            val batch = JSONObject().put("overwrite_other_sources", false)
            val stepsArr = JSONArray()
            if (hasSteps) {
                stepsArr.put(JSONObject().put("date", dayKey).put("steps", record.steps))
            }
            batch.put("steps", stepsArr)
            val sleepArr = JSONArray()
            if (sleep != null) {
                sleepArr.put(sleep.toBatchJson(zone))
            }
            batch.put("sleep", sleepArr)

            DaySyncPayload(
                dayKey = dayKey,
                steps = record.steps,
                sleepFingerprint = sleep?.fingerprint(),
                jsonBytes = batch.toString().toByteArray(Charsets.UTF_8),
            )
        }

    /** Returns every day whose current steps or sleep differs from what was last synced. */
    fun pendingPayloads(): List<DaySyncPayload> =
        synchronized(lock) {
            allDayKeys().mapNotNull { dayKey ->
                val record = readDayLocked(dayKey) ?: return@mapNotNull null
                val payload = buildDaySyncPayload(dayKey) ?: return@mapNotNull null
                val stepsChanged = payload.steps > 0 && payload.steps > record.syncedSteps
                val sleepChanged =
                    payload.sleepFingerprint != null && payload.sleepFingerprint != record.syncedSleepFingerprint
                if (stepsChanged || sleepChanged || record.syncStatus == HealthDaySyncStatus.PENDING) {
                    payload
                } else {
                    null
                }
            }
        }

    fun markDaySynced(
        dayKey: String,
        syncedSteps: Int,
        sleepFingerprint: String?,
        status: HealthDaySyncStatus,
    ) {
        updateDay(dayKey) { current ->
            current.copy(
                syncedSteps = max(current.syncedSteps, syncedSteps),
                syncedSleepFingerprint = sleepFingerprint ?: current.syncedSleepFingerprint,
                syncStatus = status,
            )
        }
        lastSyncedMillis = nowMillis()
        lastSyncError = null
        refreshSnapshot()
    }

    /** Marks a day acknowledged by the phone (even when triggered from Data Layer ack without payload metadata). */
    fun markDayAcknowledged(dayKey: String) {
        synchronized(lock) {
            val record = readDayLocked(dayKey) ?: return
            val sleepFp = estimateSleepLocked(dayKey)?.fingerprint()
            writeDayLocked(
                record.copy(
                    syncedSteps = max(record.syncedSteps, record.steps),
                    syncedSleepFingerprint = sleepFp ?: record.syncedSleepFingerprint,
                    syncStatus = HealthDaySyncStatus.SYNCED_PHONE,
                ),
            )
        }
        lastSyncedMillis = nowMillis()
        lastSyncError = null
        refreshSnapshot()
    }

    fun recordSyncError(message: String?) {
        lastSyncError = message
        refreshSnapshot()
    }

    fun pruneOlderThan(retentionDays: Long = RETENTION_DAYS): List<String> {
        val cutoff = Instant.ofEpochMilli(nowMillis()).atZone(zoneProvider()).toLocalDate().minusDays(retentionDays)
        val removed = mutableListOf<String>()
        synchronized(lock) {
            for (dayKey in allDayKeys()) {
                val parsed = runCatching { LocalDate.parse(dayKey) }.getOrNull() ?: continue
                if (parsed.isBefore(cutoff)) {
                    File(directory, "$dayKey.json").delete()
                    removed += dayKey
                }
            }
        }
        if (removed.isNotEmpty()) refreshSnapshot()
        return removed
    }

    fun refreshSnapshot() {
        val snap =
            synchronized(lock) {
                val today = todayKey()
                val todayRecord = readDayLocked(today)
                val yesterday = LocalDate.parse(today).minusDays(1).toString()
                val sleep = estimateSleepLocked(today) ?: estimateSleepLocked(yesterday)
                val latestHr =
                    todayRecord?.hrSamples?.lastOrNull()?.bpm
                        ?: readDayLocked(yesterday)?.hrSamples?.lastOrNull()?.bpm
                val pending = pendingPayloads().size
                PassiveHealthSnapshot(
                    todayKey = today,
                    todaySteps = todayRecord?.steps ?: 0,
                    todayCaloriesKcal = todayRecord?.caloriesKcal?.roundToInt() ?: 0,
                    todayDistanceMeters = todayRecord?.distanceMeters ?: 0.0,
                    todayFloors = todayRecord?.floors ?: 0.0,
                    latestHrBpm = latestHr,
                    lastSleepSeconds = sleep?.totalSleepSeconds,
                    lastRestingHr = sleep?.restingHeartRate ?: todayRecord?.let { SleepStageEstimator.estimateRestingHeartRate(it.hrSamples) },
                    pendingDaysCount = pending,
                    lastSyncedMillis = lastSyncedMillis,
                    lastSyncError = lastSyncError,
                )
            }
        _snapshot.value = snap
    }

    private fun estimateSleepLocked(dayKey: String): EstimatedSleepSession? {
        val wakeDate = runCatching { LocalDate.parse(dayKey) }.getOrNull() ?: return null
        val prevDay = readDayLocked(wakeDate.minusDays(1).toString())
        val curDay = readDayLocked(dayKey)
        if (prevDay == null && curDay == null) return null
        val allSegments = prevDay?.activitySegments.orEmpty() + curDay?.activitySegments.orEmpty()
        val allHr = prevDay?.hrSamples.orEmpty() + curDay?.hrSamples.orEmpty()
        return SleepStageEstimator.estimateForWakeDate(wakeDate, allSegments, allHr, zoneProvider())
    }

    private fun updateDay(dayKey: String, transform: (DailyHealthRecord) -> DailyHealthRecord) {
        synchronized(lock) {
            val current = readDayLocked(dayKey) ?: DailyHealthRecord(dayKey = dayKey)
            val updated = transform(current)
            if (updated != current) {
                writeDayLocked(updated)
            }
        }
        refreshSnapshot()
    }

    private fun readDayLocked(dayKey: String): DailyHealthRecord? {
        val file = File(directory, "$dayKey.json")
        if (!file.isFile) return null
        return try {
            val json = JSONObject(file.readText(Charsets.UTF_8))
            val hrArr = json.optJSONArray("hrSamples")
            val hrSamples =
                buildList {
                    if (hrArr != null) {
                        for (i in 0 until hrArr.length()) {
                            val item = hrArr.optJSONObject(i) ?: continue
                            add(HrSample(item.optLong("t"), item.optInt("bpm")))
                        }
                    }
                }
            val segArr = json.optJSONArray("activitySegments")
            val segments =
                buildList {
                    if (segArr != null) {
                        for (i in 0 until segArr.length()) {
                            val item = segArr.optJSONObject(i) ?: continue
                            add(
                                ActivitySegment(
                                    kind = PassiveActivityKind.fromWire(item.optString("k")),
                                    startMillis = item.optLong("s"),
                                    endMillis = item.optLong("e"),
                                ),
                            )
                        }
                    }
                }
            DailyHealthRecord(
                dayKey = json.optString("dayKey", dayKey),
                steps = json.optInt("steps", 0),
                caloriesKcal = json.optDouble("caloriesKcal", 0.0),
                distanceMeters = json.optDouble("distanceMeters", 0.0),
                floors = json.optDouble("floors", 0.0),
                hrSamples = hrSamples,
                activitySegments = segments,
                lastUpdatedMillis = json.optLong("lastUpdatedMillis", 0L),
                syncedSteps = json.optInt("syncedSteps", 0),
                syncedSleepFingerprint = json.optString("syncedSleepFingerprint").takeIf { it.isNotBlank() },
                syncStatus = HealthDaySyncStatus.fromWire(json.optString("syncStatus")),
            )
        } catch (_: JSONException) {
            null
        } catch (_: IOException) {
            null
        }
    }

    private fun writeDayLocked(record: DailyHealthRecord) {
        if (!directory.isDirectory && !directory.mkdirs()) return
        val hrArr = JSONArray()
        for (sample in record.hrSamples) {
            hrArr.put(JSONObject().put("t", sample.epochMillis).put("bpm", sample.bpm))
        }
        val segArr = JSONArray()
        for (seg in record.activitySegments) {
            segArr.put(JSONObject().put("k", seg.kind.wireValue).put("s", seg.startMillis).put("e", seg.endMillis))
        }
        val json =
            JSONObject()
                .put("dayKey", record.dayKey)
                .put("steps", record.steps)
                .put("caloriesKcal", record.caloriesKcal)
                .put("distanceMeters", record.distanceMeters)
                .put("floors", record.floors)
                .put("hrSamples", hrArr)
                .put("activitySegments", segArr)
                .put("lastUpdatedMillis", record.lastUpdatedMillis)
                .put("syncedSteps", record.syncedSteps)
                .put("syncedSleepFingerprint", record.syncedSleepFingerprint ?: "")
                .put("syncStatus", record.syncStatus.wireValue)

        val target = File(directory, "${record.dayKey}.json")
        val tmp = File(directory, "${record.dayKey}.json.tmp")
        try {
            tmp.writeText(json.toString(), Charsets.UTF_8)
            if (!tmp.renameTo(target)) {
                tmp.delete()
            }
        } catch (_: IOException) {
            tmp.delete()
        }
    }

    data class DaySyncPayload(
        val dayKey: String,
        val steps: Int,
        val sleepFingerprint: String?,
        val jsonBytes: ByteArray,
    )

    companion object {
        const val DIRECTORY_NAME = "passive_health"
        const val RETENTION_DAYS = 30L
        private const val MAX_HR_SAMPLES_PER_DAY = 1440
        private const val MAX_SEGMENTS_PER_DAY = 256
    }
}
