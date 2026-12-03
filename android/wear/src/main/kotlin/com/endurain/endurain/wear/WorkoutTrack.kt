package com.endurain.endurain.wear

import com.endurain.endurain.watchlink.FitSample
import com.endurain.endurain.watchlink.WatchRecordedPoint
import com.endurain.endurain.watchlink.WatchRecording

/**
 * The GPS track and FIT time-series samples of the workout being recorded:
 * the GPS points received so far, those not yet handed to [RecordingWriter],
 * and the [FitSample] records (including indoor GPS-free samples with HR,
 * cadence, power, speed, and distance).
 * Only used from the main thread.
 */
internal class WorkoutTrack {
    private val points = mutableListOf<WatchRecordedPoint>()
    private val unsavedPoints = mutableListOf<WatchRecordedPoint>()
    private val samples = mutableListOf<FitSample>()
    private var lastHeartRate: Pair<Int, Long>? = null
    private var lastSampleTimestampMillis: Long = Long.MIN_VALUE

    /** Starts over with the [saved] points, or an empty track. */
    fun reset(saved: List<WatchRecordedPoint> = emptyList()) {
        points.clear()
        points += saved
        unsavedPoints.clear()
        samples.clear()
        for (point in saved) {
            samples +=
                FitSample(
                    timestampMillis = point.timestampMillis,
                    latitude = point.latitude,
                    longitude = point.longitude,
                    altitudeMeters = point.elevationMeters,
                    heartRateBpm = point.heartRateBpm,
                )
        }
        lastHeartRate = null
        lastSampleTimestampMillis = saved.lastOrNull()?.timestampMillis ?: Long.MIN_VALUE
    }

    fun points(): List<WatchRecordedPoint> = points.toList()

    fun fitSamples(): List<FitSample> = samples.toList()

    /** The heart rate attached to the points that follow. */
    fun noteHeartRate(
        bpm: Int,
        atMillis: Long,
    ) {
        lastHeartRate = bpm to atMillis
    }

    /**
     * Adds the usable [fixes] of [recording] and records matching [FitSample]s;
     * returns true when enough GPS points are unsaved to [drainUnsaved].
     */
    fun add(
        fixes: List<GatewayLocation>,
        recording: WatchRecording,
        cadenceRpm: Int? = null,
        powerWatts: Int? = null,
        speedMetersPerSecond: Double? = null,
        distanceMeters: Double? = null,
        onFitSample: (FitSample) -> Unit = {},
    ): Boolean {
        val newPoints =
            fixes.mapNotNull { fix ->
                LocationSampleMapper.point(
                    timestampMillis = fix.timestampMillis,
                    latitude = fix.latitude,
                    longitude = fix.longitude,
                    altitude = fix.altitude,
                    bearing = fix.bearing,
                    horizontalErrorMeters = fix.horizontalErrorMeters,
                    verticalErrorMeters = fix.verticalErrorMeters,
                    segmentIndex = recording.segmentIndex,
                    lastHeartRate = lastHeartRate,
                )
            }.filter { it.timestampMillis >= recording.startedAtMillis }
        points += newPoints
        unsavedPoints += newPoints
        for (point in newPoints) {
            val sample =
                FitSample(
                    timestampMillis = point.timestampMillis,
                    latitude = point.latitude,
                    longitude = point.longitude,
                    altitudeMeters = point.elevationMeters,
                    heartRateBpm = point.heartRateBpm,
                    cadenceRpm = cadenceRpm,
                    powerWatts = powerWatts,
                    speedMetersPerSecond = speedMetersPerSecond,
                    distanceMeters = distanceMeters,
                )
            samples += sample
            lastSampleTimestampMillis = maxOf(lastSampleTimestampMillis, point.timestampMillis)
            onFitSample(sample)
        }
        return unsavedPoints.size >= POINT_FLUSH_THRESHOLD
    }

    /**
     * Records a GPS-free periodic [FitSample] (for indoor sports or when GPS
     * is absent) at most once per [MIN_INDOOR_SAMPLE_INTERVAL_MILLIS].
     */
    fun recordPeriodicSample(
        timestampMillis: Long,
        heartRateBpm: Int?,
        cadenceRpm: Int?,
        powerWatts: Int?,
        speedMetersPerSecond: Double?,
        distanceMeters: Double?,
        onFitSample: (FitSample) -> Unit = {},
    ): FitSample? {
        if (timestampMillis - lastSampleTimestampMillis < MIN_INDOOR_SAMPLE_INTERVAL_MILLIS) return null
        if (heartRateBpm == null && cadenceRpm == null && powerWatts == null &&
            speedMetersPerSecond == null && distanceMeters == null
        ) {
            return null
        }
        val sample =
            FitSample(
                timestampMillis = timestampMillis,
                heartRateBpm = heartRateBpm,
                cadenceRpm = cadenceRpm,
                powerWatts = powerWatts,
                speedMetersPerSecond = speedMetersPerSecond,
                distanceMeters = distanceMeters,
            )
        samples += sample
        lastSampleTimestampMillis = timestampMillis
        onFitSample(sample)
        return sample
    }

    /** Takes the points not yet handed to the writer, leaving none unsaved. */
    fun drainUnsaved(): List<WatchRecordedPoint> {
        val batch = unsavedPoints.toList()
        unsavedPoints.clear()
        return batch
    }

    internal companion object {
        const val POINT_FLUSH_THRESHOLD = 10
        const val MIN_INDOOR_SAMPLE_INTERVAL_MILLIS = 1_000L
    }
}
