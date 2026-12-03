package com.endurain.endurain.wear

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import com.endurain.endurain.watchlink.WatchSport
import kotlinx.coroutines.delay

/**
 * Primary live workout metrics page: elapsed time, pace or speed,
 * zone-colored heart rate + `Z1..Z5` badge, distance, optional live BLE
 * cadence/power, optional lap split readout, and at most one note.
 */
@Composable
internal fun ActiveMetricsPage(
    state: WorkoutUiState,
    ambient: AmbientState,
    paused: Boolean,
    ending: Boolean,
    contentPadding: PaddingValues,
) {
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    // Ambient mode refreshes once per system update instead of every second.
    LaunchedEffect(ambient) {
        now = System.currentTimeMillis()
        while (!ambient.isAmbient) {
            delay(1_000)
            now = System.currentTimeMillis()
        }
    }
    val elapsed = WorkoutFormat.duration(state.recording?.elapsedMillis(now) ?: 0)
    val resources = LocalResources.current
    val activeSport = state.sport ?: state.activityType?.let(WatchSport::fromActivityType)
    CenteredColumn(contentPadding, Arrangement.Center) {
        activeSport?.let {
            Text(
                stringResource(it.label),
                style = MaterialTheme.typography.labelSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        MetricLine(
            MetricText(elapsed, elapsed),
            style = MaterialTheme.typography.numeralSmall,
            color =
                when {
                    ambient.isAmbient -> MaterialTheme.colorScheme.onSurfaceVariant
                    paused -> MaterialTheme.colorScheme.tertiary
                    else -> MaterialTheme.colorScheme.primary
                },
        )
        // Ambient mode shows the elapsed time only: the other metrics Health
        // Services batches there could be stale.
        if (ambient.isAmbient) return@CenteredColumn
        val missing = state.missingMetrics
        if (WorkoutMetric.SPEED !in missing && activeSport != WatchSport.STRENGTH) {
            activeSport?.let { MetricLine(resources.paceOrSpeedMetric(it, shownSpeed(state))) }
        }
        if (WorkoutMetric.HEART_RATE !in missing || state.externalHrConnected) {
            HeartRateRow(state = state)
        }
        if (WorkoutMetric.DISTANCE !in missing && activeSport != WatchSport.STRENGTH) {
            MetricLine(resources.distanceMetric(state.distanceMeters))
        }
        ExternalSensorRow(cadenceRpm = state.cadenceRpm, powerWatts = state.powerWatts)
        if (state.lapCount > 0) {
            val split = WorkoutFormat.duration(state.lastLapDurationMillis ?: 0L)
            FootnoteText(stringResource(R.string.lap_counter, state.lapCount, split), maxLines = 1)
        }
        workoutNote(state, ending)?.let { FootnoteText(stringResource(it), maxLines = 1) }
    }
}

@Composable
private fun HeartRateRow(state: WorkoutUiState) {
    val resources = LocalResources.current
    val bpm = state.heartRateBpm
    val zone = state.hrZone ?: HrZoneCalculator.zoneFor(bpm)
    val hrColor = zone?.color ?: MaterialTheme.colorScheme.onSurface
    val description =
        if (bpm != null) {
            stringResource(R.string.heart_rate_description, bpm)
        } else {
            stringResource(R.string.hr_unavailable)
        }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
    ) {
        MetricLine(
            metric = resources.heartRateMetric(bpm),
            color = hrColor,
            description = description,
        )
        if (zone != null && bpm != null) {
            Text(
                text = zone.badge,
                style = MaterialTheme.typography.labelSmall,
                color = Color.Black,
                modifier =
                    Modifier
                        .background(color = zone.color, shape = RoundedCornerShape(6.dp))
                        .padding(horizontal = 5.dp, vertical = 1.dp),
            )
        }
    }
}

@Composable
private fun ExternalSensorRow(
    cadenceRpm: Int?,
    powerWatts: Int?,
) {
    if (cadenceRpm == null && powerWatts == null) return
    val parts =
        buildList {
            cadenceRpm?.let { add(stringResource(R.string.cadence_rpm, it)) }
            powerWatts?.let { add(stringResource(R.string.power_watts, it)) }
        }
    FootnoteText(parts.joinToString(stringResource(R.string.metric_separator)), maxLines = 1)
}

/**
 * One metric on a single line: the number in [style], with tabular figures
 * so it does not shift as it changes, and the unit around it smaller.
 */
@Composable
internal fun MetricLine(
    metric: MetricText,
    style: TextStyle = MaterialTheme.typography.numeralExtraSmall,
    color: Color = MaterialTheme.colorScheme.onSurface,
    description: String? = null,
) {
    val unit = SpanStyle(fontSize = MaterialTheme.typography.labelMedium.fontSize)
    val text =
        buildAnnotatedString {
            append(metric.text)
            val start = metric.text.indexOf(metric.value)
            if (start >= 0) {
                val end = start + metric.value.length
                if (start > 0) addStyle(unit, 0, start)
                if (end < metric.text.length) addStyle(unit, end, metric.text.length)
            }
        }
    Text(
        text,
        style = style,
        color = color,
        maxLines = 1,
        modifier = if (description != null) Modifier.semantics { contentDescription = description } else Modifier,
    )
}
