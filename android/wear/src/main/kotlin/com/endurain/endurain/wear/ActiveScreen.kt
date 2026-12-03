package com.endurain.endurain.wear

import androidx.annotation.StringRes
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.wear.compose.foundation.pager.HorizontalPager
import androidx.wear.compose.foundation.pager.rememberPagerState
import androidx.wear.compose.foundation.rotary.RotaryScrollableDefaults
import androidx.wear.compose.material3.HorizontalPagerScaffold
import androidx.wear.compose.material3.ScreenScaffold

@Composable
internal fun ActiveScreen(
    state: WorkoutUiState,
    ambient: AmbientState,
    onPause: () -> Unit,
    onResume: () -> Unit,
    onEnd: () -> Unit,
    onLap: () -> Unit = {},
    activeRoute: WatchRoute? = null,
) {
    val paused = (state.phase as? WorkoutPhase.Active)?.paused == true
    val ending = state.phase == WorkoutPhase.Ending
    var confirmingEnd by remember { mutableStateOf(false) }
    if (ambient.isAmbient) {
        // Only the elapsed time, dimmed: Health Services batches the other
        // metrics in ambient mode, so they could be stale, and there are no
        // buttons to press with the screen off.
        ScreenScaffold { contentPadding -> ActiveMetricsPage(state, ambient, paused, ending, contentPadding) }
        return
    }
    if (confirmingEnd) {
        ConfirmScreen(
            message = stringResource(R.string.end_confirm),
            confirmLabel = stringResource(R.string.end_workout),
            onConfirm = {
                confirmingEnd = false
                onEnd()
            },
            onCancel = { confirmingEnd = false },
        )
        return
    }
    val hasRoutePage = activeRoute != null && state.sport?.requiresGps != false
    val pageCount = if (hasRoutePage) 3 else 2
    val pagerState = rememberPagerState(initialPage = 1, pageCount = { pageCount })
    LaunchedEffect(paused) {
        if (!paused) pagerState.animateScrollToPage(1)
    }
    // The scaffold adds the page indicator that shows the available pages.
    HorizontalPagerScaffold(pagerState = pagerState) {
        HorizontalPager(
            state = pagerState,
            modifier = Modifier.fillMaxSize(),
            // A horizontal pager has no rotary input by default: let the crown
            // or bezel turn the pages, one per notch.
            rotaryScrollableBehavior = RotaryScrollableDefaults.snapBehavior(pagerState),
        ) { page ->
            ScreenScaffold { contentPadding ->
                when (page) {
                    0 ->
                        ActiveControlsPage(
                            paused = paused,
                            ending = ending,
                            lapCount = state.lapCount,
                            contentPadding = contentPadding,
                            onPause = onPause,
                            onResume = onResume,
                            onLap = onLap,
                            onRequestEnd = { confirmingEnd = true },
                        )
                    1 -> ActiveMetricsPage(state, ambient, paused, ending, contentPadding)
                    else ->
                        if (activeRoute != null) {
                            BreadcrumbPage(
                                route = activeRoute,
                                status = state.breadcrumbStatus,
                                contentPadding = contentPadding,
                            )
                        }
                }
            }
        }
    }
}

private val WorkoutUiState.isRunning: Boolean
    get() = phase == WorkoutPhase.Active(paused = false)

/** The speed the pace or speed line shows: none unless the workout runs, since a paused one is not moving. */
internal fun shownSpeed(state: WorkoutUiState): Double? = if (state.isRunning) state.speedMetersPerSecond else null

/**
 * Whether distance and speed are left out for a missing activity-recognition
 * permission: the Apple Watch's "location off" note, as location itself is
 * required to start an outdoor workout on Wear OS.
 */
private val WorkoutUiState.isRouteMetricMissing: Boolean
    get() = WorkoutMetric.DISTANCE in missingMetrics || WorkoutMetric.SPEED in missingMetrics

/**
 * The one note the metrics page has room for, the most pressing first, in
 * the Apple Watch app's order (`test/fixtures/watch_note_vectors.json`):
 * saving, an automatic pause, distance and speed left out for a missing
 * permission, then, only while the workout runs (the sensors stop while
 * paused, so their state says nothing then), the GPS signal (for outdoor
 * sports), no heart rate for a missing permission, and a heart-rate sensor
 * that fails.
 */
@StringRes
internal fun workoutNote(
    state: WorkoutUiState,
    ending: Boolean,
): Int? {
    val needsGps = state.sport?.requiresGps != false
    return when {
        ending -> R.string.saving
        state.recording?.pausedAutomatically == true -> R.string.auto_paused
        state.isRouteMetricMissing -> R.string.distance_not_recorded
        !state.isRunning -> null
        needsGps && state.locationStatus == SensorStatus.ACQUIRING -> R.string.gps_acquiring
        needsGps && state.locationStatus == SensorStatus.UNAVAILABLE -> R.string.gps_lost
        WorkoutMetric.HEART_RATE in state.missingMetrics && !state.externalHrConnected -> R.string.hr_not_recorded
        state.heartRateStatus == SensorStatus.UNAVAILABLE && !state.externalHrConnected -> R.string.hr_unavailable
        else -> null
    }
}

/**
 * The note of the start countdown while GPS warms up, as on the Apple Watch
 * (`countdownNotes` in `test/fixtures/watch_note_vectors.json`): distance and
 * speed left out for a missing permission, then the GPS warm-up (for outdoor
 * sports). No fix yet is not a lost signal, since no workout runs.
 */
@StringRes
internal fun countdownNote(state: WorkoutUiState): Int? {
    val needsGps = state.sport?.requiresGps != false
    return when {
        state.isRouteMetricMissing -> R.string.distance_not_recorded
        needsGps && state.locationStatus == SensorStatus.ACQUIRING -> R.string.gps_acquiring
        else -> null
    }
}
