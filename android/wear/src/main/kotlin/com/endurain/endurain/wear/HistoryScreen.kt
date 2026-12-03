package com.endurain.endurain.wear

import android.text.format.DateUtils
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalResources
import androidx.compose.ui.res.stringResource
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.TitleCard
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight

/**
 * Lists recent workouts saved in [WorkoutHistoryStore] with their sync status
 * chip (`Pending`, `Synced`, `Wi-Fi uploaded`, `Failed`) and a Retry button
 * for workouts that have not yet finished syncing.
 */
@Composable
internal fun HistoryScreen(
    entries: List<WorkoutHistoryEntry>,
    onRetry: (String) -> Unit,
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    val resources = LocalResources.current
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
                ) { Text(stringResource(R.string.history)) }
            }
            if (entries.isEmpty()) {
                item {
                    FootnoteText(
                        stringResource(R.string.history_empty),
                        Modifier.transformedHeight(this, transformationSpec),
                    )
                }
            } else {
                items(entries, key = { it.sessionId }) { entry ->
                    val date =
                        DateUtils.formatDateTime(
                            context,
                            entry.endedAtMillis,
                            DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_MONTH,
                        )
                    val metrics =
                        listOfNotNull(
                            entry.distanceMeters?.let { resources.distanceText(it) },
                            WorkoutFormat.duration(entry.elapsedMillis),
                        ).joinToString(stringResource(R.string.metric_separator))
                    TitleCard(
                        onClick = { if (entry.status.needsSync) onRetry(entry.sessionId) },
                        title = { Text(stringResource(entry.sport.label)) },
                        time = { Text(date) },
                        modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                    ) {
                        Text(metrics, style = MaterialTheme.typography.bodySmall)
                        Text(
                            text = stringResource(entry.status.labelRes),
                            style = MaterialTheme.typography.labelSmall,
                            color = entry.status.chipColor,
                        )
                        entry.lastError?.takeIf { entry.status == WorkoutSyncStatus.FAILED }?.let { err ->
                            Text(
                                text = err,
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.error,
                                maxLines = 2,
                            )
                        }
                        if (entry.status.needsSync) {
                            Button(
                                onClick = { onRetry(entry.sessionId) },
                                colors = ButtonDefaults.filledTonalButtonColors(),
                                modifier = Modifier.fillMaxWidth(),
                                label = { Text(stringResource(R.string.retry)) },
                            )
                        }
                    }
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

@get:StringRes
private val WorkoutSyncStatus.labelRes: Int
    get() =
        when (this) {
            WorkoutSyncStatus.PENDING -> R.string.status_pending
            WorkoutSyncStatus.SYNCED_PHONE -> R.string.status_synced_phone
            WorkoutSyncStatus.UPLOADED_WIFI -> R.string.status_uploaded_wifi
            WorkoutSyncStatus.FAILED -> R.string.status_failed
        }

private val WorkoutSyncStatus.chipColor: Color
    get() =
        when (this) {
            WorkoutSyncStatus.PENDING -> Color(0xFFFFA726)
            WorkoutSyncStatus.SYNCED_PHONE -> Color(0xFF42A5F5)
            WorkoutSyncStatus.UPLOADED_WIFI -> Color(0xFF66BB6A)
            WorkoutSyncStatus.FAILED -> Color(0xFFEF5350)
        }
