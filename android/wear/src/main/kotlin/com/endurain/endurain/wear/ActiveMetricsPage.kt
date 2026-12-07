package com.endurain.endurain.wear

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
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
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.Text
import com.endurain.endurain.watchlink.WatchSport
import kotlinx.coroutines.delay

private const val AMBIENT_PRIMARY_ALPHA = 0.78f
private const val AMBIENT_SECONDARY_ALPHA = 0.62f
private const val AMBIENT_MUTED_ALPHA = 0.48f
private const val AMBIENT_SHIFT_PX = 2

/**
 * Primary live workout metrics page: elapsed time, pace or speed,
 * zone-colored heart rate + `Z1..Z5` badge, distance, optional live BLE
 * cadence/power, optional lap split readout, and at most one note.
 *
 * In Always-On Display (ambient) mode, renders a burn-in-safe dimmed
 * low-alpha layout on pure black with subtle per-update pixel shifting,
 * showing elapsed time, pace/speed, live HR + zone (`Z1..Z5`), and distance.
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
    val isAmbient = ambient.isAmbient
    val ambientShift =
        if (isAmbient) {
            when (ambient.updateCount % 4) {
                0 -> IntOffset(-AMBIENT_SHIFT_PX, -AMBIENT_SHIFT_PX)
                1 -> IntOffset(AMBIENT_SHIFT_PX, -AMBIENT_SHIFT_PX)
                2 -> IntOffset(AMBIENT_SHIFT_PX, AMBIENT_SHIFT_PX)
                else -> IntOffset(-AMBIENT_SHIFT_PX, AMBIENT_SHIFT_PX)
            }
        } else {
            IntOffset.Zero
        }
    val containerModifier =
        if (isAmbient) {
            Modifier
                .fillMaxSize()
                .background(Color.Black)
                .offset { ambientShift }
        } else {
            Modifier.fillMaxSize()
        }
    val ambientSecondaryColor = Color.White.copy(alpha = AMBIENT_SECONDARY_ALPHA)
    Box(modifier = containerModifier) {
        CenteredColumn(contentPadding, Arrangement.Center) {
            activeSport?.let {
                Text(
                    stringResource(it.label),
                    style = MaterialTheme.typography.labelSmall,
                    color =
                        if (isAmbient) {
                            Color.White.copy(alpha = AMBIENT_MUTED_ALPHA)
                        } else {
                            MaterialTheme.colorScheme.onSurfaceVariant
                        },
                )
            }
            MetricLine(
                MetricText(elapsed, elapsed),
                style = MaterialTheme.typography.numeralSmall,
                color =
                    when {
                        isAmbient -> Color.White.copy(alpha = AMBIENT_PRIMARY_ALPHA)
                        paused -> MaterialTheme.colorScheme.tertiary
                        else -> MaterialTheme.colorScheme.primary
                    },
            )
            val missing = state.missingMetrics
            if (WorkoutMetric.SPEED !in missing && activeSport != WatchSport.STRENGTH) {
                activeSport?.let {
                    MetricLine(
                        metric = resources.paceOrSpeedMetric(it, shownSpeed(state)),
                        color = if (isAmbient) ambientSecondaryColor else MaterialTheme.colorScheme.onSurface,
                    )
                }
            }
            if (WorkoutMetric.HEART_RATE !in missing || state.externalHrConnected) {
                HeartRateRow(state = state, isAmbient = isAmbient)
            }
            if (WorkoutMetric.DISTANCE !in missing && activeSport != WatchSport.STRENGTH) {
                MetricLine(
                    metric = resources.distanceMetric(state.distanceMeters),
                    color = if (isAmbient) ambientSecondaryColor else MaterialTheme.colorScheme.onSurface,
                )
            }
            if (isAmbient) return@CenteredColumn
            ExternalSensorRow(cadenceRpm = state.cadenceRpm, powerWatts = state.powerWatts)
            if (state.lapCount > 0) {
                val split = WorkoutFormat.duration(state.lastLapDurationMillis ?: 0L)
                FootnoteText(stringResource(R.string.lap_counter, state.lapCount, split), maxLines = 1)
            }
            workoutNote(state, ending)?.let { FootnoteText(stringResource(it), maxLines = 1) }
        }
    }
}

@Composable
private fun HeartRateRow(
    state: WorkoutUiState,
    isAmbient: Boolean = false,
) {
    val resources = LocalResources.current
    val bpm = state.heartRateBpm
    val zone = state.hrZone ?: HrZoneCalculator.zoneFor(bpm)
    val hrColor =
        if (isAmbient) {
            Color.White.copy(alpha = AMBIENT_SECONDARY_ALPHA)
        } else {
            zone?.color ?: MaterialTheme.colorScheme.onSurface
        }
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
            val badgeModifier =
                if (isAmbient) {
                    // Hairline outline instead of solid fill for OLED burn-in safety.
                    Modifier
                        .border(
                            width = 1.dp,
                            color = Color.White.copy(alpha = AMBIENT_MUTED_ALPHA),
                            shape = RoundedCornerShape(6.dp),
                        )
                        .padding(horizontal = 5.dp, vertical = 1.dp)
                } else {
                    Modifier
                        .background(color = zone.color, shape = RoundedCornerShape(6.dp))
                        .padding(horizontal = 5.dp, vertical = 1.dp)
                }
            Text(
                text = zone.badge,
                style = MaterialTheme.typography.labelSmall,
                color = if (isAmbient) Color.White.copy(alpha = AMBIENT_SECONDARY_ALPHA) else Color.Black,
                modifier = badgeModifier,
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
