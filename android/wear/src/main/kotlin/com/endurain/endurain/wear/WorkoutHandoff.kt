package com.endurain.endurain.wear

import android.util.Log
import com.endurain.endurain.watchlink.FitFileEncoder
import com.endurain.endurain.watchlink.FitLap
import com.endurain.endurain.watchlink.FitSample
import com.endurain.endurain.watchlink.FitWorkoutData
import com.endurain.endurain.watchlink.WatchHandoffBuilder
import com.endurain.endurain.watchlink.WatchRecordedPoint
import com.endurain.endurain.watchlink.WatchRecording
import com.endurain.endurain.watchlink.WatchRecordingStore
import java.io.IOException

/**
 * Turns a recorded workout into a binary Garmin FIT payload (or legacy JSON
 * handoff envelope when [fitHandoffs] is null), queues it for upload/phone
 * handoff, and keeps its summary as the last workout.
 */
internal class WorkoutHandoff(
    private val store: WatchRecordingStore,
    private val handoffs: HandoffSink,
    private val lastWorkout: LastWorkoutSink,
    private val fitHandoffs: FitHandoffSink? = null,
) {
    /**
     * Queues the workout [summary] describes and clears its saved recording;
     * false when it could not be queued.
     */
    fun enqueue(
        recording: WatchRecording,
        points: List<WatchRecordedPoint>,
        summary: WorkoutSummary,
        samples: List<FitSample> = emptyList(),
        laps: List<FitLap> = emptyList(),
    ): Boolean =
        try {
            if (fitHandoffs != null) {
                val effectiveSamples =
                    samples.ifEmpty {
                        points.map { p ->
                            FitSample(
                                timestampMillis = p.timestampMillis,
                                latitude = p.latitude,
                                longitude = p.longitude,
                                altitudeMeters = p.elevationMeters,
                                heartRateBpm = p.heartRateBpm,
                            )
                        }
                    }
                val fitBytes =
                    FitFileEncoder.encode(
                        FitWorkoutData(
                            sportApiValue = recording.sport.apiValue,
                            startedAtMillis = recording.startedAtMillis,
                            endedAtMillis = summary.endedAtMillis,
                            elapsedMillis = summary.elapsedMillis,
                            totalDistanceMeters = summary.distanceMeters,
                            samples = effectiveSamples,
                            laps = laps,
                        ),
                    )
                val entry =
                    WorkoutHistoryEntry(
                        sessionId = recording.sessionId,
                        sport = recording.sport,
                        startedAtMillis = recording.startedAtMillis,
                        endedAtMillis = summary.endedAtMillis,
                        elapsedMillis = summary.elapsedMillis,
                        distanceMeters = summary.distanceMeters,
                        pointCount = maxOf(points.size, effectiveSamples.size),
                        status = WorkoutSyncStatus.PENDING,
                    )
                fitHandoffs.enqueueFit(entry, fitBytes)
            } else {
                val data = WatchHandoffBuilder.bytes(recording, points, summary.endedAtMillis, summary.elapsedMillis)
                handoffs.enqueue(data, recording.sessionId)
            }
            store.clear()
            lastWorkout.save(summary)
            true
        } catch (error: IOException) {
            // The recording stays on disk; the next launch finishes it again.
            Log.w(TAG, "Could not queue the workout", error)
            false
        }

    /** Queues a recording whose exercise is gone; false when it could not be queued. */
    fun enqueueInterrupted(
        saved: WatchRecording,
        savedPoints: List<WatchRecordedPoint>,
    ): Boolean {
        val end = WatchHandoffBuilder.endOfInterruptedRecording(saved, savedPoints)
        val elapsed = saved.elapsedMillis(end)
        if (savedPoints.isEmpty() && elapsed < 1000) {
            store.clear()
            return true
        }
        val summary =
            WorkoutSummary(
                activityType = saved.activityType,
                endedAtMillis = end,
                elapsedMillis = elapsed,
                distanceMeters = saved.lastDistanceMeters,
                hasRoute = savedPoints.isNotEmpty(),
                sport = saved.sport,
            )
        return enqueue(saved, savedPoints, summary)
    }
}
