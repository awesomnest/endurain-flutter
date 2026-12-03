package com.endurain.endurain.wear

import android.util.Log
import com.endurain.endurain.watchlink.WatchActivityType
import com.endurain.endurain.watchlink.WatchRecording
import com.endurain.endurain.watchlink.WatchRecordingStore
import com.endurain.endurain.watchlink.WatchSport
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * Starts a workout (outdoor or indoor): checks what the watch can record,
 * asks before taking over another app's workout, runs the optional countdown
 * and begins the exercise.
 */
internal class WorkoutStarter(
    private val session: WorkoutSession,
    private val store: WatchRecordingStore,
    private val gateway: ExerciseGateway,
    private val platform: WorkoutPlatform,
    private val subscription: ExerciseSubscription,
    private val countdownSeconds: StateFlow<Int>,
    private val phoneSettings: WatchSettingsStore,
    private val bleSensors: BleSensorSource?,
    private val routeProvider: () -> WatchRoute?,
    private val scope: CoroutineScope,
    countdownTickMillis: Long,
) {
    private val countdown =
        CountdownController(
            scope = scope,
            nowMillis = platform::nowMillis,
            onCue = platform::vibrateTick,
            onFinished = ::finishCountdown,
            tickMillis = countdownTickMillis,
        )

    /** A start waiting for the takeover confirmation or the countdown. */
    private data class PlannedStart(
        val sport: WatchSport,
        val metrics: Set<WorkoutMetric>,
        val autoPauseSupported: Boolean,
    )

    private var pendingStart: PlannedStart? = null

    /** Whether the start flow prepared or started an exercise that [failStart] must end. */
    private var exerciseNeedsEnding = false

    fun start(type: WatchActivityType) = start(WatchSport.fromActivityType(type))

    fun start(sport: WatchSport) {
        session.state.update { it.copy(phase = WorkoutPhase.Starting, errorMessage = null) }
        exerciseNeedsEnding = false
        scope.launch {
            try {
                val support = gateway.support(sport)
                if (support == null) {
                    session.fail(R.string.exercise_unsupported)
                    return@launch
                }
                val supportedMetrics =
                    if (sport.requiresGps) support.metrics else support.metrics - WorkoutMetric.LOCATION
                // Leave out metrics whose permission the user declined: Health
                // Services rejects an exercise when any requested data type
                // lacks its permission.
                val metrics =
                    ExercisePermissions.permitted(platform.sdkInt, platform::isGranted)
                        .filter { it in supportedMetrics }
                        .toSet()
                session.noteMissingPermissions(supportedMetrics)
                val plan = PlannedStart(sport, metrics, support.autoPause)

                if (gateway.otherAppHasExerciseOrFalse()) {
                    // Starting would end that workout: ask first.
                    pendingStart = plan
                    session.state.update {
                        it.copy(
                            phase = WorkoutPhase.ConfirmingTakeover,
                            activityType = sport.legacyActivityType,
                            sport = sport,
                        )
                    }
                    return@launch
                }
                proceedStart(plan)
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                failStart(error)
            }
        }
    }

    /** Starts the workout that [start] held back until the user agreed to end the other app's. */
    fun confirmTakeover() {
        if (session.state.value.phase != WorkoutPhase.ConfirmingTakeover) return
        val plan = pendingStart ?: return
        pendingStart = null
        session.state.update { it.copy(phase = WorkoutPhase.Starting) }
        scope.launch {
            try {
                proceedStart(plan)
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                failStart(error)
            }
        }
    }

    /** Backs out of starting while another app's workout runs. */
    fun cancelTakeover() {
        if (session.state.value.phase != WorkoutPhase.ConfirmingTakeover) return
        pendingStart = null
        session.state.update { WorkoutUiState() }
    }

    private suspend fun proceedStart(plan: PlannedStart) {
        val seconds = countdownSeconds.value
        if (seconds > 0) {
            beginCountdown(plan, seconds)
        } else {
            beginExercise(plan)
        }
    }

    // MARK: - Countdown

    /** Starts the workout now instead of waiting for the countdown. */
    fun skipCountdown() {
        if (session.state.value.phase !is WorkoutPhase.CountingDown) return
        countdown.cancel()
        scope.launch { finishCountdown() }
    }

    /** Stops the countdown without recording anything. */
    fun cancelCountdown() {
        if (session.state.value.phase !is WorkoutPhase.CountingDown) return
        countdown.cancel()
        pendingStart = null
        session.state.update { WorkoutUiState() }
        platform.stopService()
        bleSensors?.disconnectAll()
        // Ends the prepared exercise so the sensors stop warming up.
        subscription.unregister()
        scope.launchLogged("end the prepared exercise") { gateway.end() }
    }

    private suspend fun beginCountdown(
        plan: PlannedStart,
        seconds: Int,
    ) {
        // Registered first so the warm-up's GPS availability reaches the screen.
        subscription.register()
        bleSensors?.connectSaved()
        try {
            gateway.prepare(plan.sport, plan.metrics)
            exerciseNeedsEnding = true
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            // Only the warm-up is lost: the countdown and the workout still run.
            Log.w(TAG, "Could not prepare the exercise", error)
        }
        // Keeps the app alive while the wrist is down during the countdown.
        platform.startService(countingDown = true)
        pendingStart = plan
        val endsAt = platform.nowMillis() + seconds * 1000L
        session.state.update {
            it.copy(
                phase = WorkoutPhase.CountingDown(endsAt),
                activityType = plan.sport.legacyActivityType,
                sport = plan.sport,
            )
        }
        countdown.start(endsAt)
    }

    private suspend fun finishCountdown() {
        if (session.state.value.phase !is WorkoutPhase.CountingDown) return
        val plan = pendingStart ?: return
        pendingStart = null
        session.state.update { it.copy(phase = WorkoutPhase.Starting) }
        try {
            beginExercise(plan)
            platform.vibrateStart()
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            failStart(error)
        }
    }

    // MARK: - Starting

    private suspend fun beginExercise(plan: PlannedStart) {
        // The phone's choice is read now, so one that arrived during the
        // countdown applies; until the phone shares one, auto-pause stays off.
        val autoPause = plan.autoPauseSupported && phoneSettings.autoPauseEnabled() == true
        val newRecording =
            WatchRecording(
                sessionId = UUID.randomUUID().toString(),
                activityType = plan.sport.legacyActivityType,
                startedAtMillis = platform.nowMillis(),
                autoPauseEnabled = autoPause,
                sportApiValue = plan.sport.apiValue,
            )
        session.writer.submit { store.begin(newRecording) }
        session.attach(newRecording, emptyList(), route = routeProvider())
        subscription.register()
        bleSensors?.connectSaved()
        gateway.start(plan.sport, plan.metrics, autoPause)
        exerciseNeedsEnding = true
        // After a countdown the service is already in the foreground; this
        // only switches its notification to "recording". Android can refuse
        // the call when the countdown ended with the app in the background,
        // which must not fail a workout Health Services is already recording.
        session.updateServiceStatus()
        exerciseNeedsEnding = false
        session.state.update { it.copy(phase = WorkoutPhase.Active(paused = false)) }
    }

    private fun failStart(error: Exception) {
        Log.w(TAG, "Could not start a workout", error)
        platform.stopService()
        bleSensors?.disconnectAll()
        session.writer.postClear()
        session.detach()
        subscription.unregister()
        if (exerciseNeedsEnding) {
            // Nothing records it any more: end the prepared or started
            // exercise so Health Services does not keep the sensors on.
            exerciseNeedsEnding = false
            scope.launchLogged("end the exercise") { gateway.end() }
        }
        session.fail(R.string.start_failed)
    }
}
