package com.endurain.endurain.wear

import androidx.annotation.StringRes
import com.endurain.endurain.watchlink.WatchActivityType
import com.endurain.endurain.watchlink.WatchRecording
import com.endurain.endurain.watchlink.WatchSport
import java.io.IOException

sealed interface WorkoutPhase {
    data object Idle : WorkoutPhase

    data object Starting : WorkoutPhase

    /**
     * Another app is recording a workout, which starting ours ends. Waits for
     * the user to confirm ([WorkoutRecorder.confirmTakeover]) or back out.
     */
    data object ConfirmingTakeover : WorkoutPhase

    /**
     * Counting down to the start. The exercise is prepared (sensors warming
     * up, [ExerciseService] keeping the app alive) but nothing records yet.
     */
    data class CountingDown(val endsAtMillis: Long) : WorkoutPhase

    data class Active(val paused: Boolean) : WorkoutPhase

    data object Ending : WorkoutPhase

    data class Finished(val summary: WorkoutSummary) : WorkoutPhase
}

data class WorkoutSummary(
    val activityType: WatchActivityType,
    val endedAtMillis: Long,
    val elapsedMillis: Long,
    val distanceMeters: Double?,
    val hasRoute: Boolean,
    val sport: WatchSport = WatchSport.fromActivityType(activityType),
    val uploadedViaWifi: Boolean = false,
)

data class WorkoutUiState(
    val phase: WorkoutPhase = WorkoutPhase.Idle,
    val activityType: WatchActivityType? = null,
    val recording: WatchRecording? = null,
    val distanceMeters: Double? = null,
    val heartRateBpm: Int? = null,
    val speedMetersPerSecond: Double? = null,
    /** Metrics the workout leaves out because their permission is denied. */
    val missingMetrics: Set<WorkoutMetric> = emptySet(),
    val locationStatus: SensorStatus = SensorStatus.UNKNOWN,
    val heartRateStatus: SensorStatus = SensorStatus.UNKNOWN,
    @StringRes val errorMessage: Int? = null,
    val sport: WatchSport? = activityType?.let(WatchSport::fromActivityType),
    val hrZone: HrZone? = null,
    val lapCount: Int = 0,
    val lastLapDurationMillis: Long? = null,
    val cadenceRpm: Int? = null,
    val powerWatts: Int? = null,
    val externalHrConnected: Boolean = false,
    val breadcrumbStatus: BreadcrumbStatus? = null,
    val activeRouteName: String? = null,
)

/** Receives the finished workout's legacy JSON handoff envelope. */
fun interface HandoffSink {
    @Throws(IOException::class)
    fun enqueue(
        data: ByteArray,
        sessionId: String,
    )
}

/** Receives the finished workout's binary Garmin FIT payload and metadata. */
fun interface FitHandoffSink {
    @Throws(IOException::class)
    fun enqueueFit(
        entry: WorkoutHistoryEntry,
        fitBytes: ByteArray,
    )
}

/** Keeps the summary of the last workout queued for the phone, which the tile and complication show. */
fun interface LastWorkoutSink {
    fun save(summary: WorkoutSummary)
}
