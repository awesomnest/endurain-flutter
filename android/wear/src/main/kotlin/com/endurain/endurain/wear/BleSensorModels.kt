package com.endurain.endurain.wear

import kotlinx.coroutines.flow.StateFlow

/** External BLE sensor profiles supported directly on the watch. */
enum class BleSensorType(val key: String) {
    HEART_RATE("hr"),
    CADENCE("csc"),
    POWER("power"),
    ;

    companion object {
        fun fromKey(key: String?): BleSensorType? = entries.firstOrNull { it.key == key }
    }
}

/** A BLE sensor saved or discovered on the watch. */
data class SavedBleSensor(
    val address: String,
    val name: String,
    val type: BleSensorType,
)

/** Latest values received from connected external BLE sensors. */
data class BleSensorReading(
    val heartRateBpm: Int? = null,
    val heartRateAtMillis: Long? = null,
    val cadenceRpm: Int? = null,
    val cadenceAtMillis: Long? = null,
    val powerWatts: Int? = null,
    val powerAtMillis: Long? = null,
)

/** UI and recorder snapshot of BLE sensor discovery and live values. */
data class BleSensorUiState(
    val scanning: Boolean = false,
    val saved: List<SavedBleSensor> = emptyList(),
    val discovered: List<SavedBleSensor> = emptyList(),
    val connectedAddresses: Set<String> = emptySet(),
    val reading: BleSensorReading = BleSensorReading(),
) {
    val isHeartRateConnected: Boolean
        get() = saved.any { it.type == BleSensorType.HEART_RATE && it.address in connectedAddresses }
}

/** Minimal contract [WorkoutRecorder] needs from BLE sensors, testable on the JVM. */
interface BleSensorSource {
    val state: StateFlow<BleSensorUiState>

    fun connectSaved()

    fun disconnectAll()
}
