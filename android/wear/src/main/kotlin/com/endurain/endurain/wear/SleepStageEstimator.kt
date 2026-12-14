package com.endurain.endurain.wear

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** Normalized Wear OS passive activity states persisted in [PassiveHealthStore]. */
enum class PassiveActivityKind(val wireValue: String) {
    ASLEEP("asleep"),
    PASSIVE("passive"),
    EXERCISE("exercise"),
    UNKNOWN("unknown"),
    ;

    companion object {
        fun fromWire(value: String?): PassiveActivityKind =
            entries.firstOrNull { it.wireValue == value } ?: UNKNOWN
    }
}

/** One heart-rate reading bucketed to a 1-minute slot. */
data class HrSample(
    val epochMillis: Long,
    val bpm: Int,
)

/** Sync state of one daily passive health record on the watch. */
enum class HealthDaySyncStatus(val wireValue: String) {
    PENDING("pending"),
    SYNCED_PHONE("synced_phone"),
    UPLOADED_WIFI("uploaded_wifi"),
    ;

    companion object {
        fun fromWire(value: String?): HealthDaySyncStatus =
            entries.firstOrNull { it.wireValue == value } ?: PENDING
    }
}

/** One calendar day's raw passive sensor data stored locally on the watch. */
data class DailyHealthRecord(
    val dayKey: String,
    val steps: Int = 0,
    val caloriesKcal: Double = 0.0,
    val distanceMeters: Double = 0.0,
    val floors: Double = 0.0,
    val hrSamples: List<HrSample> = emptyList(),
    val activitySegments: List<ActivitySegment> = emptyList(),
    val lastUpdatedMillis: Long = 0L,
    val syncedSteps: Int = 0,
    val syncedSleepFingerprint: String? = null,
    val syncStatus: HealthDaySyncStatus = HealthDaySyncStatus.PENDING,
)

/** Live UI snapshot for [WatchHealthScreen]. */
data class PassiveHealthSnapshot(
    val todayKey: String = "",
    val todaySteps: Int = 0,
    val todayCaloriesKcal: Int = 0,
    val todayDistanceMeters: Double = 0.0,
    val todayFloors: Double = 0.0,
    val latestHrBpm: Int? = null,
    val lastSleepSeconds: Int? = null,
    val lastRestingHr: Int? = null,
    val pendingDaysCount: Int = 0,
    val lastSyncedMillis: Long? = null,
    val lastSyncError: String? = null,
)

/** Contiguous passive user-activity segment recorded by Wear OS Health Services. */
data class ActivitySegment(
    val kind: PassiveActivityKind,
    val startMillis: Long,
    val endMillis: Long,
)

/** Estimated sleep stage formatted for `POST /api/v1/health/sync/batch`. */
data class EstimatedSleepStage(
    val stageType: String,
    val startMillis: Long,
    val endMillis: Long,
    val durationSeconds: Int,
)

/** Estimated nightly sleep summary + 15-minute hypnogram stages for one wake-up calendar day. */
data class EstimatedSleepSession(
    val date: String,
    val startMillis: Long,
    val endMillis: Long,
    val totalSleepSeconds: Int,
    val deepSleepSeconds: Int,
    val lightSleepSeconds: Int,
    val remSleepSeconds: Int,
    val awakeSleepSeconds: Int,
    val napTimeSeconds: Int?,
    val awakeCount: Int,
    val avgHeartRate: Int?,
    val minHeartRate: Int?,
    val maxHeartRate: Int?,
    val restingHeartRate: Int?,
    val stages: List<EstimatedSleepStage>,
) {
    fun fingerprint(): String =
        "$date:$startMillis:$endMillis:$totalSleepSeconds:${napTimeSeconds ?: 0}:${restingHeartRate ?: 0}"

    fun toBatchJson(zoneId: ZoneId): JSONObject {
        val startInstant = Instant.ofEpochMilli(startMillis)
        val endInstant = Instant.ofEpochMilli(endMillis)
        val obj =
            JSONObject()
                .put("date", date)
                .put("sleep_start_time_gmt", UTC_ISO.format(startInstant))
                .put("sleep_end_time_gmt", UTC_ISO.format(endInstant))
                .put("sleep_start_time_local", LOCAL_ISO.format(startInstant.atZone(zoneId)))
                .put("sleep_end_time_local", LOCAL_ISO.format(endInstant.atZone(zoneId)))
                .put("total_sleep_seconds", totalSleepSeconds)
                .put("deep_sleep_seconds", deepSleepSeconds)
                .put("light_sleep_seconds", lightSleepSeconds)
                .put("rem_sleep_seconds", remSleepSeconds)
                .put("awake_sleep_seconds", awakeSleepSeconds)
                .put("awake_count", awakeCount)
        napTimeSeconds?.let { obj.put("nap_time_seconds", it) }
        avgHeartRate?.let { obj.put("avg_heart_rate", it) }
        minHeartRate?.let { obj.put("min_heart_rate", it) }
        maxHeartRate?.let { obj.put("max_heart_rate", it) }
        restingHeartRate?.let { obj.put("resting_heart_rate", it) }
        if (stages.isNotEmpty()) {
            val arr = JSONArray()
            for (stage in stages) {
                arr.put(
                    JSONObject()
                        .put("stage_type", stage.stageType)
                        .put("start_time_gmt", UTC_ISO.format(Instant.ofEpochMilli(stage.startMillis)))
                        .put("end_time_gmt", UTC_ISO.format(Instant.ofEpochMilli(stage.endMillis)))
                        .put("duration_seconds", stage.durationSeconds),
                )
            }
            obj.put("sleep_stages", arr)
        }
        return obj
    }

    companion object {
        private val UTC_ISO: DateTimeFormatter =
            DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss'Z'").withZone(ZoneOffset.UTC)
        private val LOCAL_ISO: DateTimeFormatter =
            DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss")
    }
}

/**
 * Pure JVM estimator that derives nightly sleep windows, naps, Resting HR,
 * and 15-minute HR-informed sleep stages (`deep`, `light`, `rem`, `awake`)
 * directly from on-watch Wear OS Health Services passive data.
 */
object SleepStageEstimator {
    private const val MIN_PRIMARY_SLEEP_MILLIS = 90L * 60L * 1000L
    private const val MAX_MERGE_GAP_MILLIS = 25L * 60L * 1000L
    private const val MIN_NAP_MILLIS = 20L * 60L * 1000L
    private const val MAX_NAP_MILLIS = 180L * 60L * 1000L
    private const val STAGE_BUCKET_MILLIS = 15L * 60L * 1000L
    private const val MIN_FALLBACK_SLEEP_MILLIS = 3L * 60L * 60L * 1000L
    private const val MAX_FALLBACK_GAP_MILLIS = 35L * 60L * 1000L

    /** Computes 5th-percentile resting heart rate (clamped 30..120 bpm), or null with < 3 samples. */
    fun estimateRestingHeartRate(samples: List<HrSample>): Int? {
        val valid = samples.map { it.bpm }.filter { it in 30..220 }.sorted()
        if (valid.size < 3) return null
        val index = ((valid.size - 1) * 0.05).roundToInt().coerceIn(0, valid.lastIndex)
        return valid[index].coerceIn(30, 120)
    }

    /**
     * Estimates the main overnight sleep session and naps whose wake-up date is [wakeDate].
     * Uses the overnight window `[wakeDate - 1 day @ 18:00, wakeDate @ 16:00]` plus daytime naps
     * on `wakeDate`.
     */
    fun estimateForWakeDate(
        wakeDate: LocalDate,
        segments: List<ActivitySegment>,
        hrSamples: List<HrSample>,
        zoneId: ZoneId,
    ): EstimatedSleepSession? {
        val windowStart = wakeDate.minusDays(1).atTime(18, 0).atZone(zoneId).toInstant().toEpochMilli()
        val overnightCutoff = wakeDate.atTime(15, 0).atZone(zoneId).toInstant().toEpochMilli()
        val dayStart = wakeDate.atStartOfDay(zoneId).toInstant().toEpochMilli()
        val dayEnd = wakeDate.plusDays(1).atStartOfDay(zoneId).toInstant().toEpochMilli()

        val asleepSegments =
            segments
                .filter { it.kind == PassiveActivityKind.ASLEEP && it.endMillis > it.startMillis }
                .sortedBy { it.startMillis }

        val overnightAsleep =
            asleepSegments.filter { seg ->
                seg.endMillis in (windowStart + 1)..overnightCutoff &&
                    seg.startMillis >= windowStart - 4L * 60L * 60L * 1000L
            }

        val mergedClusters = mergeSleepClusters(overnightAsleep)
        var primary =
            mergedClusters
                .filter { (it.endMillis - it.startMillis) >= MIN_PRIMARY_SLEEP_MILLIS }
                .maxByOrNull { it.endMillis - it.startMillis }

        if (primary == null) {
            primary = fallbackOvernightFromHr(wakeDate, hrSamples, zoneId)
        }
        if (primary == null) return null

        val wakeDateOfPrimary = Instant.ofEpochMilli(primary.endMillis).atZone(zoneId).toLocalDate()
        if (wakeDateOfPrimary != wakeDate) return null

        val napsSeconds =
            asleepSegments
                .filter { seg ->
                    seg.startMillis >= dayStart &&
                        seg.endMillis <= dayEnd &&
                        (seg.endMillis <= primary.startMillis || seg.startMillis >= primary.endMillis)
                }
                .map { it.endMillis - it.startMillis }
                .filter { it in MIN_NAP_MILLIS..MAX_NAP_MILLIS }
                .sum()
                .div(1000L)
                .toInt()
                .takeIf { it > 0 }

        val sessionHr = hrSamples.filter { it.epochMillis in primary.startMillis..primary.endMillis }.sortedBy { it.epochMillis }
        val rhr = estimateRestingHeartRate(sessionHr) ?: estimateRestingHeartRate(hrSamples)
        val avgHr = sessionHr.takeIf { it.isNotEmpty() }?.map { it.bpm }?.average()?.roundToInt()
        val minHr = sessionHr.minOfOrNull { it.bpm }
        val maxHr = sessionHr.maxOfOrNull { it.bpm }

        val stages = buildStages(primary, sessionHr, avgHr, rhr)
        val deepSec = stages.filter { it.stageType == "deep" }.sumOf { it.durationSeconds }
        val lightSec = stages.filter { it.stageType == "light" }.sumOf { it.durationSeconds }
        val remSec = stages.filter { it.stageType == "rem" }.sumOf { it.durationSeconds }
        val awakeSec = stages.filter { it.stageType == "awake" }.sumOf { it.durationSeconds }
        val totalSleepSec = deepSec + lightSec + remSec
        if (totalSleepSec <= 0) return null

        val awakeCount = max(primary.awakeIntervals.size, countAwakeTransitions(stages))
        return EstimatedSleepSession(
            date = wakeDate.toString(),
            startMillis = primary.startMillis,
            endMillis = primary.endMillis,
            totalSleepSeconds = totalSleepSec,
            deepSleepSeconds = deepSec,
            lightSleepSeconds = lightSec,
            remSleepSeconds = remSec,
            awakeSleepSeconds = awakeSec,
            napTimeSeconds = napsSeconds,
            awakeCount = awakeCount,
            avgHeartRate = avgHr,
            minHeartRate = minHr,
            maxHeartRate = maxHr,
            restingHeartRate = rhr,
            stages = stages,
        )
    }

    private data class SleepCluster(
        val startMillis: Long,
        val endMillis: Long,
        val awakeIntervals: List<Pair<Long, Long>>,
    )

    private fun mergeSleepClusters(asleep: List<ActivitySegment>): List<SleepCluster> {
        if (asleep.isEmpty()) return emptyList()
        val result = mutableListOf<SleepCluster>()
        var curStart = asleep.first().startMillis
        var curEnd = asleep.first().endMillis
        val awakes = mutableListOf<Pair<Long, Long>>()
        for (i in 1 until asleep.size) {
            val next = asleep[i]
            val gap = next.startMillis - curEnd
            if (gap <= MAX_MERGE_GAP_MILLIS) {
                if (gap >= 60_000L) awakes += curEnd to next.startMillis
                curEnd = max(curEnd, next.endMillis)
            } else {
                result += SleepCluster(curStart, curEnd, awakes.toList())
                curStart = next.startMillis
                curEnd = next.endMillis
                awakes.clear()
            }
        }
        result += SleepCluster(curStart, curEnd, awakes.toList())
        return result
    }

    /** Fallback overnight calm-HR detector when a device does not emit USER_ACTIVITY_ASLEEP. */
    private fun fallbackOvernightFromHr(
        wakeDate: LocalDate,
        hrSamples: List<HrSample>,
        zoneId: ZoneId,
    ): SleepCluster? {
        val nightStart = wakeDate.minusDays(1).atTime(21, 0).atZone(zoneId).toInstant().toEpochMilli()
        val nightEnd = wakeDate.atTime(11, 0).atZone(zoneId).toInstant().toEpochMilli()
        val nightSamples = hrSamples.filter { it.epochMillis in nightStart..nightEnd && it.bpm in 30..200 }.sortedBy { it.epochMillis }
        if (nightSamples.size < 6) return null
        val rhr = estimateRestingHeartRate(nightSamples) ?: return null
        val calmThreshold = rhr + 10

        var bestStart = 0L
        var bestEnd = 0L
        var runStart: Long? = null
        var lastCalm = 0L
        for (sample in nightSamples) {
            if (sample.bpm <= calmThreshold) {
                if (runStart == null) {
                    runStart = sample.epochMillis
                    lastCalm = sample.epochMillis
                } else if (sample.epochMillis - lastCalm <= MAX_FALLBACK_GAP_MILLIS) {
                    lastCalm = sample.epochMillis
                } else {
                    if (lastCalm - runStart > bestEnd - bestStart) {
                        bestStart = runStart
                        bestEnd = lastCalm
                    }
                    runStart = sample.epochMillis
                    lastCalm = sample.epochMillis
                }
            } else if (runStart != null && sample.epochMillis - lastCalm > MAX_FALLBACK_GAP_MILLIS) {
                if (lastCalm - runStart > bestEnd - bestStart) {
                    bestStart = runStart
                    bestEnd = lastCalm
                }
                runStart = null
            }
        }
        if (runStart != null && lastCalm - runStart > bestEnd - bestStart) {
            bestStart = runStart
            bestEnd = lastCalm
        }
        if (bestEnd - bestStart < MIN_FALLBACK_SLEEP_MILLIS) return null
        return SleepCluster(bestStart, bestEnd, emptyList())
    }

    private fun buildStages(
        cluster: SleepCluster,
        sessionHr: List<HrSample>,
        avgHr: Int?,
        rhr: Int?,
    ): List<EstimatedSleepStage> {
        val raw = mutableListOf<EstimatedSleepStage>()
        val totalSpan = max(1L, cluster.endMillis - cluster.startMillis)
        var cursor = cluster.startMillis
        while (cursor < cluster.endMillis) {
            val next = min(cursor + STAGE_BUCKET_MILLIS, cluster.endMillis)
            val durationSec = ((next - cursor) / 1000L).toInt()
            if (durationSec <= 0) break
            val isExplicitAwake = cluster.awakeIntervals.any { (aStart, aEnd) -> aStart < next && aEnd > cursor }
            val bucketHr = sessionHr.filter { it.epochMillis in cursor until next }
            val elapsedFraction = (cursor - cluster.startMillis).toDouble() / totalSpan.toDouble()
            val stageType = classifyBucket(isExplicitAwake, bucketHr, avgHr, rhr, elapsedFraction)
            raw += EstimatedSleepStage(stageType, cursor, next, durationSec)
            cursor = next
        }
        if (raw.isEmpty()) return emptyList()
        // Merge adjacent identical stage buckets for a clean hypnogram.
        val merged = mutableListOf<EstimatedSleepStage>()
        for (stage in raw) {
            val prev = merged.lastOrNull()
            if (prev != null && prev.stageType == stage.stageType && prev.endMillis == stage.startMillis) {
                merged[merged.lastIndex] =
                    prev.copy(
                        endMillis = stage.endMillis,
                        durationSeconds = prev.durationSeconds + stage.durationSeconds,
                    )
            } else {
                merged += stage
            }
        }
        return merged
    }

    private fun classifyBucket(
        isExplicitAwake: Boolean,
        bucketHr: List<HrSample>,
        avgHr: Int?,
        rhr: Int?,
        elapsedFraction: Double,
    ): String {
        if (isExplicitAwake) return "awake"
        if (bucketHr.isEmpty() || avgHr == null || rhr == null) {
            return when {
                elapsedFraction < 0.30 -> "deep"
                elapsedFraction > 0.65 -> "rem"
                else -> "light"
            }
        }
        val mean = bucketHr.map { it.bpm }.average()
        val stdDev =
            if (bucketHr.size >= 2) {
                val variance = bucketHr.map { (it.bpm - mean) * (it.bpm - mean) }.average()
                sqrt(variance)
            } else {
                0.0
            }
        return when {
            mean > avgHr + 8.0 -> "awake"
            mean <= rhr + 3.0 && stdDev <= 3.0 && elapsedFraction < 0.60 -> "deep"
            elapsedFraction > 0.25 && (stdDev >= 3.5 || (mean >= avgHr + 1.0 && abs(mean - avgHr) <= 8.0)) -> "rem"
            else -> "light"
        }
    }

    private fun countAwakeTransitions(stages: List<EstimatedSleepStage>): Int =
        stages.count { it.stageType == "awake" }
}
