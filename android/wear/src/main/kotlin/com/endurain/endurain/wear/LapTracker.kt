package com.endurain.endurain.wear

import com.endurain.endurain.watchlink.FitLap
import com.endurain.endurain.watchlink.FitSample
import kotlin.math.roundToInt

/**
 * Tracks manual lap splits during a workout and aggregates per-lap metrics
 * for FIT `lap` (msg 19) encoding.
 *
 * Only touched from the main thread alongside [WorkoutSession].
 */
internal class LapTracker {
    private val completedLaps = mutableListOf<FitLap>()

    private var lapStartWallMillis: Long = 0L
    private var lapStartTimerMillis: Long = 0L
    private var lapStartDistanceMeters: Double? = null

    private var hrSum: Long = 0L
    private var hrCount: Int = 0
    private var hrMax: Int? = null
    private var cadenceSum: Long = 0L
    private var cadenceCount: Int = 0
    private var powerSum: Long = 0L
    private var powerCount: Int = 0
    private var speedSum: Double = 0.0
    private var speedCount: Int = 0

    val count: Int
        get() = completedLaps.size

    val lastLapDurationMillis: Long?
        get() = completedLaps.lastOrNull()?.let { (it.timerSeconds * 1000.0).roundToInt().toLong() }

    fun reset(
        startWallMillis: Long = 0L,
        startTimerMillis: Long = 0L,
        startDistanceMeters: Double? = null,
    ) {
        completedLaps.clear()
        beginNewLap(startWallMillis, startTimerMillis, startDistanceMeters)
    }

    fun recordSample(sample: FitSample) {
        sample.heartRateBpm?.takeIf { it in 1..254 }?.let { hr ->
            hrSum += hr
            hrCount++
            hrMax = maxOf(hrMax ?: hr, hr)
        }
        sample.cadenceRpm?.takeIf { it in 1..254 }?.let { cad ->
            cadenceSum += cad
            cadenceCount++
        }
        sample.powerWatts?.takeIf { it in 0..65534 }?.let { watts ->
            powerSum += watts
            powerCount++
        }
        sample.speedMetersPerSecond?.takeIf { it.isFinite() && it >= 0.0 }?.let { spd ->
            speedSum += spd
            speedCount++
        }
    }

    /** Closes the current lap and starts the next one. */
    fun markLap(
        nowMillis: Long,
        activeElapsedMillis: Long,
        totalDistanceMeters: Double?,
    ): FitLap {
        val lap = buildLap(nowMillis, activeElapsedMillis, totalDistanceMeters)
        completedLaps += lap
        beginNewLap(nowMillis, activeElapsedMillis, totalDistanceMeters)
        return lap
    }

    /**
     * Returns all laps for FIT encoding. If the user never pressed Lap,
     * returns an empty list so [FitFileEncoder] emits a single full-workout lap.
     */
    fun finalizeLaps(
        endWallMillis: Long,
        totalActiveElapsedMillis: Long,
        totalDistanceMeters: Double?,
    ): List<FitLap> {
        if (completedLaps.isEmpty()) return emptyList()
        val trailingTimer = maxOf(0L, totalActiveElapsedMillis - lapStartTimerMillis)
        val trailingWall = maxOf(0L, endWallMillis - lapStartWallMillis)
        return if (trailingTimer > 0L || trailingWall > 0L) {
            completedLaps + buildLap(endWallMillis, totalActiveElapsedMillis, totalDistanceMeters)
        } else {
            completedLaps.toList()
        }
    }

    private fun buildLap(
        endWallMillis: Long,
        endTimerMillis: Long,
        totalDistanceMeters: Double?,
    ): FitLap {
        val wallSec = maxOf(0.0, (endWallMillis - lapStartWallMillis) / 1000.0)
        val timerSec = maxOf(0.0, (endTimerMillis - lapStartTimerMillis) / 1000.0)
        val lapDistance =
            if (totalDistanceMeters != null) {
                maxOf(0.0, totalDistanceMeters - (lapStartDistanceMeters ?: 0.0))
            } else {
                null
            }
        val avgSpeed =
            if (lapDistance != null && timerSec > 0.0) {
                lapDistance / timerSec
            } else if (speedCount > 0) {
                speedSum / speedCount
            } else {
                null
            }
        return FitLap(
            startTimeMillis = lapStartWallMillis,
            endTimeMillis = maxOf(endWallMillis, lapStartWallMillis),
            elapsedSeconds = wallSec,
            timerSeconds = timerSec,
            distanceMeters = lapDistance,
            avgHeartRateBpm = if (hrCount > 0) (hrSum.toDouble() / hrCount).roundToInt() else null,
            maxHeartRateBpm = hrMax,
            avgCadenceRpm = if (cadenceCount > 0) (cadenceSum.toDouble() / cadenceCount).roundToInt() else null,
            avgPowerWatts = if (powerCount > 0) (powerSum.toDouble() / powerCount).roundToInt() else null,
            avgSpeedMetersPerSecond = avgSpeed,
        )
    }

    private fun beginNewLap(
        startWallMillis: Long,
        startTimerMillis: Long,
        startDistanceMeters: Double?,
    ) {
        lapStartWallMillis = startWallMillis
        lapStartTimerMillis = startTimerMillis
        lapStartDistanceMeters = startDistanceMeters
        hrSum = 0L
        hrCount = 0
        hrMax = null
        cadenceSum = 0L
        cadenceCount = 0
        powerSum = 0L
        powerCount = 0
        speedSum = 0.0
        speedCount = 0
    }
}
