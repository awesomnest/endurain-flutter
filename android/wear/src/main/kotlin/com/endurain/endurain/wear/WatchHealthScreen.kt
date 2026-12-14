package com.endurain.endurain.wear

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
import java.util.Locale

/**
 * On-watch 24/7 Health summary and sync screen (Steps, Calories, Distance,
 * Last Sleep, Resting HR, latest HR, permission grant, 24/7 toggle, Sync Now).
 */
@Composable
internal fun WatchHealthScreen(
    snapshot: PassiveHealthSnapshot,
    status: PassiveHealthStatus,
    onToggleEnabled: (Boolean) -> Unit,
    onPermissionsResult: () -> Unit,
    onSyncNow: () -> Unit,
    onBack: () -> Unit,
) {
    val permissionLauncher =
        rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
            onPermissionsResult()
        }

    val listState = rememberTransformingLazyColumnState()
    val transformationSpec = rememberTransformationSpec()

    ScreenScaffold(scrollState = listState) { contentPadding ->
        TransformingLazyColumn(
            state = listState,
            contentPadding = contentPadding,
            modifier = Modifier.fillMaxSize(),
        ) {
            item {
                ListHeader(
                    modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                    transformation = SurfaceTransformation(transformationSpec),
                ) { Text(stringResource(R.string.health_title)) }
            }

            if (!status.hasPermissions) {
                item {
                    FootnoteText(
                        stringResource(R.string.health_permission_rationale),
                        Modifier.transformedHeight(this, transformationSpec),
                    )
                }
                item {
                    Button(
                        onClick = { permissionLauncher.launch(PassiveHealthManager.requiredPermissions()) },
                        modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        label = { Text(stringResource(R.string.health_grant_sensors)) },
                    )
                }
            }

            item {
                FootnoteText(
                    stringResource(R.string.health_steps_value, formatInt(snapshot.todaySteps)),
                    Modifier.transformedHeight(this, transformationSpec),
                )
            }

            if (snapshot.todayCaloriesKcal > 0 || snapshot.todayDistanceMeters > 0.0) {
                val km = String.format(Locale.getDefault(), "%.1f", snapshot.todayDistanceMeters / 1000.0)
                item {
                    FootnoteText(
                        stringResource(R.string.health_active_summary, snapshot.todayCaloriesKcal, km),
                        Modifier.transformedHeight(this, transformationSpec),
                    )
                }
            }

            item {
                val sleepLabel =
                    snapshot.lastSleepSeconds?.let(::formatSleepDuration)
                        ?: stringResource(R.string.health_none)
                val rhrLabel =
                    snapshot.lastRestingHr?.let { stringResource(R.string.health_bpm_short, it) }
                        ?: stringResource(R.string.health_none)
                FootnoteText(
                    stringResource(R.string.health_sleep_rhr, sleepLabel, rhrLabel),
                    Modifier.transformedHeight(this, transformationSpec),
                )
            }

            snapshot.latestHrBpm?.let { bpm ->
                item {
                    FootnoteText(
                        stringResource(R.string.health_latest_hr, bpm),
                        Modifier.transformedHeight(this, transformationSpec),
                    )
                }
            }

            item {
                val toggleText =
                    if (status.enabled) {
                        stringResource(R.string.health_tracking_on)
                    } else {
                        stringResource(R.string.health_tracking_off)
                    }
                Button(
                    onClick = { onToggleEnabled(!status.enabled) },
                    colors = ButtonDefaults.filledTonalButtonColors(),
                    modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                    transformation = SurfaceTransformation(transformationSpec),
                    label = { Text(toggleText) },
                )
            }

            item {
                val syncLabel =
                    if (status.syncing) {
                        stringResource(R.string.health_syncing)
                    } else {
                        stringResource(R.string.health_sync_now)
                    }
                Button(
                    onClick = onSyncNow,
                    enabled = !status.syncing,
                    modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                    transformation = SurfaceTransformation(transformationSpec),
                    label = { Text(syncLabel) },
                )
            }

            if (!snapshot.lastSyncError.isNullOrBlank() ||
                snapshot.pendingDaysCount > 0 ||
                snapshot.lastSyncedMillis != null
            ) {
                item {
                    val statusMessage =
                        when {
                            !snapshot.lastSyncError.isNullOrBlank() -> snapshot.lastSyncError
                            snapshot.pendingDaysCount > 0 ->
                                stringResource(R.string.health_pending_days, snapshot.pendingDaysCount)
                            else -> stringResource(R.string.health_synced)
                        }
                    FootnoteText(
                        statusMessage,
                        Modifier.transformedHeight(this, transformationSpec),
                    )
                }
            }

            item {
                Button(
                    onClick = onBack,
                    colors = ButtonDefaults.filledTonalButtonColors(),
                    modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                    transformation = SurfaceTransformation(transformationSpec),
                    label = { Text(stringResource(R.string.back)) },
                )
            }
        }
    }
}

private fun formatInt(value: Int): String = String.format(Locale.getDefault(), "%,d", value)

private fun formatSleepDuration(totalSeconds: Int): String {
    val hours = totalSeconds / 3600
    val minutes = (totalSeconds % 3600) / 60
    return "${hours}h ${minutes}m"
}
