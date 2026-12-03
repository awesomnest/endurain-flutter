package com.endurain.endurain.wear

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.Text

/** Workout controls page: Pause/Resume, manual Lap, and End buttons. */
@Composable
internal fun ActiveControlsPage(
    paused: Boolean,
    ending: Boolean,
    lapCount: Int,
    contentPadding: PaddingValues,
    onPause: () -> Unit,
    onResume: () -> Unit,
    onLap: () -> Unit,
    onRequestEnd: () -> Unit,
) {
    CenteredColumn(contentPadding, Arrangement.spacedBy(6.dp, Alignment.CenterVertically)) {
        Button(
            onClick = if (paused) onResume else onPause,
            enabled = !ending,
            modifier = Modifier.fillMaxWidth(),
            label = { Text(stringResource(if (paused) R.string.resume else R.string.pause)) },
        )
        Button(
            onClick = onLap,
            enabled = !ending && !paused,
            colors = ButtonDefaults.filledTonalButtonColors(),
            modifier = Modifier.fillMaxWidth(),
            label = {
                val label =
                    if (lapCount > 0) {
                        "${stringResource(R.string.lap)} (${lapCount + 1})"
                    } else {
                        stringResource(R.string.lap)
                    }
                Text(label)
            },
        )
        Button(
            onClick = onRequestEnd,
            enabled = !ending,
            colors = ButtonDefaults.filledTonalButtonColors(),
            modifier = Modifier.fillMaxWidth(),
            label = { Text(stringResource(R.string.end)) },
        )
    }
}
