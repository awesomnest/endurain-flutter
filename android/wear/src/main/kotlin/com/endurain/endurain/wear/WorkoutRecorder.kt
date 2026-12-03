package com.endurain.endurain.wear

import android.content.Context
import android.util.Log
import com.endurain.endurain.watchlink.WatchActivityType
import com.endurain.endurain.watchlink.WatchRecordingStore
import com.endurain.endurain.watchlink.WatchSport
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.io.File

/**
 * Records one outdoor or indoor workout through an [ExerciseGateway] (Health
 * Services) + optional external BLE sensors, tracks manual laps and breadcrumb
 * routes, and hands the finished `.fit` workout to the phone or Wi-Fi uploader.
 */
class WorkoutRecorder(
    private val gateway: ExerciseGateway,
    private val store: WatchRecordingStore,
    handoffs: HandoffSink,
    lastWorkout: LastWorkoutSink,
    private val platform: WorkoutPlatform,
    private val countdownSetting: CountdownSetting,
    private val phoneSettings: WatchSettingsStore,
    private val scope: CoroutineScope,
    restoreBackoffMillis: List<Long> = RESTORE_BACKOFF_MILLIS,
    ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
    endTimeoutMillis: Long = END_TIMEOUT_MILLIS,
    countdownTickMillis: Long = CountdownController.TICK_MILLIS,
    fitHandoffs: FitHandoffSink? = null,
    private val bleSensors: BleSensorSource? = null,
    routeProvider: () -> WatchRoute? = { null },
) {
    constructor(
        context: Context,
        phoneLink: PhoneLink,
        lastWorkout: LastWorkoutSink,
        phoneSettings: WatchSettingsStore,
        bleSensors: BleSensorSource? = null,
        routeProvider: () -> WatchRoute? = { null },
    ) : this(
        gateway = HealthServicesExerciseGateway(context),
        store = WatchRecordingStore(File(context.applicationContext.noBackupFilesDir, "watch_recording")),
        handoffs = phoneLink,
        lastWorkout = lastWorkout,
        platform = AndroidWorkoutPlatform(context),
        countdownSetting = StartCountdownSettings(context),
        phoneSettings = phoneSettings,
        scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate),
        fitHandoffs = phoneLink,
        bleSensors = bleSensors,
        routeProvider = routeProvider,
    )

    private val session = WorkoutSession(platform, RecordingWriter(store, scope, ioDispatcher))
    private val mutableState get() = session.state
    val state: StateFlow<WorkoutUiState> = session.state.asStateFlow()

    private val mutableCountdownSeconds = MutableStateFlow(countdownSetting.seconds)

    /** Seconds counted down before a workout starts, saved on the watch. */
    val countdownSeconds: StateFlow<Int> = mutableCountdownSeconds.asStateFlow()

    private val subscription =
        ExerciseSubscription(
            gateway,
            scope,
            object : ExerciseListener {
                override fun onUpdate(snapshot: ExerciseSnapshot) {
                    handle(snapshot)
                }

                override fun onAvailabilityChanged(
                    metric: WorkoutMetric,
                    status: SensorStatus,
                ) {
                    when (metric) {
                        WorkoutMetric.LOCATION -> mutableState.update { it.copy(locationStatus = status) }
                        WorkoutMetric.HEART_RATE -> mutableState.update { it.copy(heartRateStatus = status) }
                        WorkoutMetric.DISTANCE, WorkoutMetric.SPEED -> Unit
                    }
                }

                override fun onRegistrationFailed(error: Throwable) {
                    Log.w(TAG, "Could not receive exercise updates", error)
                }
            },
        )

    private val finisher =
        WorkoutFinisher(
            session = session,
            gateway = gateway,
            handoff = WorkoutHandoff(store, handoffs, lastWorkout, fitHandoffs),
            platform = platform,
            subscription = subscription,
            bleSensors = bleSensors,
            scope = scope,
            endTimeoutMillis = endTimeoutMillis,
        )

    private val starter =
        WorkoutStarter(
            session = session,
            store = store,
            gateway = gateway,
            platform = platform,
            subscription = subscription,
            countdownSeconds = countdownSeconds,
            phoneSettings = phoneSettings,
            bleSensors = bleSensors,
            routeProvider = routeProvider,
            scope = scope,
            countdownTickMillis = countdownTickMillis,
        )

    private val restorer =
        WorkoutRestorer(
            session = session,
            store = store,
            gateway = gateway,
            finisher = finisher,
            subscription = subscription,
            scope = scope,
            backoffMillis = restoreBackoffMillis,
        )

    private var bleJob: kotlinx.coroutines.Job? = null

    private fun startBleObservation() {
        val sensors = bleSensors ?: return
        applyBleState(sensors.state.value)
        if (bleJob?.isActive == true) return
        bleJob =
            scope.launch {
                sensors.state.collect { ble ->
                    applyBleState(ble)
                }
            }
    }

    private fun stopBleObservation() {
        bleJob?.cancel()
        bleJob = null
    }

    fun start(type: WatchActivityType) = start(WatchSport.fromActivityType(type))

    fun start(sport: WatchSport) {
        if (mutableState.value.phase != WorkoutPhase.Idle) return
        // A saved recording whose restore failed is still on disk; a new
        // workout would overwrite it. Dismissing the error retries the restore.
        if (restorer.failed) return
        startBleObservation()
        starter.start(sport)
    }

    /** Starts the workout that [start] held back until the user agreed to end the other app's. */
    fun confirmTakeover() = starter.confirmTakeover()

    /** Backs out of starting while another app's workout runs. */
    fun cancelTakeover() {
        stopBleObservation()
        starter.cancelTakeover()
    }

    /** Whether a workout is saved on disk (recording, or waiting to be finished). */
    fun hasSavedRecording(): Boolean = store.hasRecording()

    /** Cycles the countdown through [StartCountdown.OPTIONS]. */
    fun cycleCountdown() {
        val next = StartCountdown.next(countdownSeconds.value)
        countdownSetting.seconds = next
        mutableCountdownSeconds.value = next
    }

    /** Starts the workout now instead of waiting for the countdown. */
    fun skipCountdown() = starter.skipCountdown()

    /** Stops the countdown without recording anything. */
    fun cancelCountdown() {
        stopBleObservation()
        starter.cancelCountdown()
    }

    /** Set from the user's resume until the exercise runs again, so that resume does not vibrate as an automatic one. */
    private var resumeRequested = false

    fun pause() {
        scope.launchLogged("pause the exercise") { gateway.pause() }
    }

    fun resume() {
        resumeRequested = true
        scope.launchLogged("resume the exercise") { gateway.resume() }
    }

    /** Records a manual lap split and signals Health Services. */
    fun markLap() {
        val current = session.recording ?: return
        if (mutableState.value.phase !is WorkoutPhase.Active) return
        val now = platform.nowMillis()
        val elapsed = session.activeDurationMillis ?: current.elapsedMillis(now)
        session.laps.markLap(
            nowMillis = now,
            activeElapsedMillis = elapsed,
            totalDistanceMeters = mutableState.value.distanceMeters,
        )
        mutableState.update {
            it.copy(
                lapCount = session.laps.count,
                lastLapDurationMillis = session.laps.lastLapDurationMillis,
            )
        }
        platform.vibrateTick()
        scope.launchLogged("mark a lap") { gateway.markLap() }
    }

    fun end() {
        stopBleObservation()
        finisher.end()
    }

    fun dismissSummary() {
        if (mutableState.value.phase is WorkoutPhase.Finished) {
            stopBleObservation()
            mutableState.update { WorkoutUiState() }
        }
    }

    fun dismissError() {
        mutableState.update { it.copy(errorMessage = null) }
        restorer.retry()
    }

    /**
     * Called at launch: re-attaches to an exercise Health Services kept
     * running while the process was dead, or finishes and sends a recording
     * whose exercise is gone. See [WorkoutRestorer].
     */
    fun restoreUnfinishedRecording() = restorer.restore()

    // MARK: - BLE & Exercise updates

    private fun applyBleState(ble: BleSensorUiState) {
        val externalHr = if (ble.isHeartRateConnected) ble.reading.heartRateBpm else null
        val cadence = ble.reading.cadenceRpm
        val power = ble.reading.powerWatts
        if (externalHr != null) {
            val at = ble.reading.heartRateAtMillis ?: platform.nowMillis()
            session.track.noteHeartRate(externalHr, at)
        }
        mutableState.update { current ->
            val effectiveHr = externalHr ?: current.heartRateBpm
            current.copy(
                heartRateBpm = effectiveHr,
                hrZone = computeHrZone(effectiveHr),
                cadenceRpm = cadence,
                powerWatts = power,
                externalHrConnected = ble.isHeartRateConnected,
            )
        }
    }

    /** Applies a Health Services update; runs on the main thread, writes go through the session's writer. */
    private fun handle(snapshot: ExerciseSnapshot) {
        val current = session.recording ?: return
        val ble = bleSensors?.state?.value
        if (ble != null) applyBleState(ble)
        val externalHrActive = ble?.isHeartRateConnected == true && ble.reading.heartRateBpm != null

        if (!externalHrActive) {
            snapshot.heartRateBpm?.let { bpm ->
                snapshot.heartRateAtMillis?.let { session.track.noteHeartRate(bpm, it) }
                mutableState.update { it.copy(heartRateBpm = bpm, hrZone = computeHrZone(bpm)) }
            }
        }
        snapshot.distanceTotalMeters?.let { total ->
            mutableState.update { it.copy(distanceMeters = total) }
        }
        snapshot.speedMetersPerSecond?.let { speed ->
            mutableState.update { it.copy(speedMetersPerSecond = speed) }
        }
        snapshot.activeDurationMillis?.let { session.activeDurationMillis = it }

        val now = platform.nowMillis()
        if (!current.isPaused && snapshot.state == GatewayExerciseState.ACTIVE) {
            val ui = mutableState.value
            val addedGps =
                if (snapshot.locations.isNotEmpty() && current.sport.requiresGps) {
                    val flushNeeded =
                        session.track.add(
                            fixes = snapshot.locations,
                            recording = current,
                            cadenceRpm = ui.cadenceRpm,
                            powerWatts = ui.powerWatts,
                            speedMetersPerSecond = ui.speedMetersPerSecond,
                            distanceMeters = ui.distanceMeters,
                            onFitSample = session.laps::recordSample,
                        )
                    if (flushNeeded) session.flushPoints()
                    true
                } else {
                    false
                }
            if (!addedGps) {
                session.track.recordPeriodicSample(
                    timestampMillis = now,
                    heartRateBpm = ui.heartRateBpm,
                    cadenceRpm = ui.cadenceRpm,
                    powerWatts = ui.powerWatts,
                    speedMetersPerSecond = ui.speedMetersPerSecond,
                    distanceMeters = ui.distanceMeters,
                    onFitSample = session.laps::recordSample,
                )
            }
            updateBreadcrumb(snapshot.locations.lastOrNull())
        }

        val pausing = snapshot.state == GatewayExerciseState.PAUSED || snapshot.state == GatewayExerciseState.AUTO_PAUSED
        when {
            snapshot.state == GatewayExerciseState.ENDED -> scope.launch { finisher.finish() }
            pausing && !current.isPaused -> {
                val automatically = snapshot.state == GatewayExerciseState.AUTO_PAUSED
                resumeRequested = false
                session.flushPoints()
                session.setRecording(current.paused(now, automatically))
                mutableState.update { it.copy(phase = WorkoutPhase.Active(paused = true)) }
                session.updateServiceStatus()
                if (automatically) platform.vibrateAutoPause()
            }
            snapshot.state == GatewayExerciseState.ACTIVE && current.isPaused -> {
                val automatically = current.pausedAutomatically && !resumeRequested
                resumeRequested = false
                session.setRecording(current.resumed(now))
                mutableState.update { it.copy(phase = WorkoutPhase.Active(paused = false)) }
                session.updateServiceStatus()
                if (automatically) platform.vibrateStart()
            }
            // A pause or resume above already showed the new metrics.
            else -> session.updateServiceMetrics()
        }
    }

    private fun updateBreadcrumb(fix: GatewayLocation?) {
        val route = session.activeRoute ?: return
        if (fix == null) return
        val status = BreadcrumbMath.evaluate(route, fix.latitude, fix.longitude) ?: return
        if (status.isOffRoute && !session.wasOffRoute) {
            platform.vibrateAutoPause()
        }
        session.wasOffRoute = status.isOffRoute
        mutableState.update { it.copy(breadcrumbStatus = status) }
    }

    private fun computeHrZone(bpm: Int?): HrZone? =
        HrZoneCalculator.zoneFor(bpm, maxHr = phoneSettings.maxHr(), restingHr = phoneSettings.restingHr())

    companion object {
        /** How long to wait for Health Services to report the end before finishing anyway. */
        const val END_TIMEOUT_MILLIS = 20_000L

        /** Waits between attempts to ask Health Services who owns the exercise at launch. */
        val RESTORE_BACKOFF_MILLIS = listOf(1_000L, 2_000L, 4_000L, 8_000L)
    }
}
