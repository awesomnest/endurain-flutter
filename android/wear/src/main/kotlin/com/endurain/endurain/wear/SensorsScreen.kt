package com.endurain.endurain.wear

import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight

/**
 * Scan, pair/save, and remove external BLE HR, cadence, and power sensors
 * directly on the Wear OS watch.
 */
@Composable
internal fun SensorsScreen(
    bleState: BleSensorUiState,
    onStartScan: () -> Unit,
    onStopScan: () -> Unit,
    onSaveSensor: (SavedBleSensor) -> Unit,
    onRemoveSensor: (String) -> Unit,
    onBack: () -> Unit,
) {
    val permissionLauncher =
        rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { results ->
            if (results.values.all { it }) onStartScan()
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
                ) { Text(stringResource(R.string.sensors)) }
            }
            item {
                Button(
                    onClick = {
                        if (bleState.scanning) {
                            onStopScan()
                        } else {
                            val needed = ExercisePermissions.bluetoothPermissions(Build.VERSION.SDK_INT)
                            if (needed.isEmpty()) {
                                onStartScan()
                            } else {
                                permissionLauncher.launch(needed)
                            }
                        }
                    },
                    modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                    transformation = SurfaceTransformation(transformationSpec),
                    label = {
                        Text(
                            stringResource(
                                if (bleState.scanning) R.string.sensors_stop_scan else R.string.sensors_scan,
                            ),
                        )
                    },
                )
            }
            if (bleState.saved.isEmpty()) {
                item {
                    FootnoteText(
                        stringResource(R.string.sensors_empty),
                        Modifier.transformedHeight(this, transformationSpec),
                    )
                }
            } else {
                item {
                    ListHeader(
                        modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                    ) { Text(stringResource(R.string.sensors_saved_header)) }
                }
                items(bleState.saved, key = { "saved_${it.address}" }) { sensor ->
                    val connected = sensor.address in bleState.connectedAddresses
                    val typeLabel = stringResource(sensor.type.labelRes)
                    val subtitle =
                        if (connected) {
                            "$typeLabel · ${stringResource(R.string.sensors_connected)}"
                        } else {
                            "$typeLabel · ${stringResource(R.string.sensors_remove)}"
                        }
                    Button(
                        onClick = { onRemoveSensor(sensor.address) },
                        colors = ButtonDefaults.filledTonalButtonColors(),
                        modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        label = { Text(sensor.name, maxLines = 1) },
                        secondaryLabel = { Text(subtitle, maxLines = 1) },
                    )
                }
            }
            val unsavedDiscovered =
                bleState.discovered.filter { candidate ->
                    bleState.saved.none { it.address == candidate.address }
                }
            if (unsavedDiscovered.isNotEmpty()) {
                item {
                    ListHeader(
                        modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                    ) { Text(stringResource(R.string.sensors_found_header)) }
                }
                items(unsavedDiscovered, key = { "found_${it.address}" }) { sensor ->
                    Button(
                        onClick = { onSaveSensor(sensor) },
                        modifier = Modifier.fillMaxWidth().transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        label = { Text(sensor.name, maxLines = 1) },
                        secondaryLabel = { Text(stringResource(sensor.type.labelRes), maxLines = 1) },
                    )
                }
            }
            item {
                Button(
                    onClick = {
                        onStopScan()
                        onBack()
                    },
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
private val BleSensorType.labelRes: Int
    get() =
        when (this) {
            BleSensorType.HEART_RATE -> R.string.sensor_type_hr
            BleSensorType.CADENCE -> R.string.sensor_type_cadence
            BleSensorType.POWER -> R.string.sensor_type_power
        }
