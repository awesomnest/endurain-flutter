package com.endurain.endurain.wear

import java.util.UUID
import kotlin.math.roundToInt

/** Crank revolution sample parsed from BLE CSC (`0x2A5B`) or Cycling Power (`0x2A63`). */
data class CscCrankSample(
    val cumulativeRevolutions: Int,
    val lastEventTime1024: Int,
)

/** Parsed Cycling Power Measurement (`0x2A63`) frame. */
data class CyclingPowerReading(
    val instantaneousPowerWatts: Int,
    val crankSample: CscCrankSample? = null,
)

/**
 * Pure-Kotlin Bluetooth SIG GATT characteristic parsers for:
 * - Heart Rate Measurement (`0x2A37`)
 * - Cycling Speed and Cadence Measurement (`0x2A5B`)
 * - Cycling Power Measurement (`0x2A63`)
 */
object BleSensorParser {
    val HEART_RATE_SERVICE_UUID: UUID = UUID.fromString("0000180d-0000-1000-8000-00805f9b34fb")
    val HEART_RATE_MEASUREMENT_UUID: UUID = UUID.fromString("00002a37-0000-1000-8000-00805f9b34fb")

    val CSC_SERVICE_UUID: UUID = UUID.fromString("00001816-0000-1000-8000-00805f9b34fb")
    val CSC_MEASUREMENT_UUID: UUID = UUID.fromString("00002a5b-0000-1000-8000-00805f9b34fb")

    val CYCLING_POWER_SERVICE_UUID: UUID = UUID.fromString("00001818-0000-1000-8000-00805f9b34fb")
    val CYCLING_POWER_MEASUREMENT_UUID: UUID = UUID.fromString("00002a63-0000-1000-8000-00805f9b34fb")

    val CLIENT_CHARACTERISTIC_CONFIG_UUID: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")

    /**
     * Parses Heart Rate Measurement (`0x2A37`).
     * Bit 0 of flags == 0 -> UINT8 at offset 1; Bit 0 == 1 -> UINT16 LE at offset 1..2.
     */
    fun parseHeartRate(bytes: ByteArray): Int? {
        if (bytes.size < 2) return null
        val flags = bytes[0].toInt() and 0xFF
        val is16Bit = (flags and 0x01) != 0
        val bpm =
            if (is16Bit) {
                if (bytes.size < 3) return null
                uint16LE(bytes, 1)
            } else {
                bytes[1].toInt() and 0xFF
            }
        return bpm.takeIf { it in 1..254 }
    }

    /**
     * Parses Cycling Speed and Cadence Measurement (`0x2A5B`) crank revolutions.
     * Bit 0 = Wheel Revolution Data Present (6 bytes: uint32 revs + uint16 time).
     * Bit 1 = Crank Revolution Data Present (4 bytes: uint16 revs + uint16 time in 1/1024 s).
     */
    fun parseCscCrankSample(bytes: ByteArray): CscCrankSample? {
        if (bytes.isEmpty()) return null
        val flags = bytes[0].toInt() and 0xFF
        val hasWheel = (flags and 0x01) != 0
        val hasCrank = (flags and 0x02) != 0
        if (!hasCrank) return null
        val offset = 1 + if (hasWheel) 6 else 0
        if (bytes.size < offset + 4) return null
        return CscCrankSample(
            cumulativeRevolutions = uint16LE(bytes, offset),
            lastEventTime1024 = uint16LE(bytes, offset + 2),
        )
    }

    /**
     * Computes instantaneous cadence (RPM) from two successive [CscCrankSample]s,
     * handling 16-bit counter rollover for both revolutions and 1/1024 s timestamps.
     */
    fun computeCadenceRpm(
        previous: CscCrankSample,
        current: CscCrankSample,
    ): Int? {
        val deltaRevs = (current.cumulativeRevolutions - previous.cumulativeRevolutions) and 0xFFFF
        val deltaTime = (current.lastEventTime1024 - previous.lastEventTime1024) and 0xFFFF
        if (deltaTime == 0) return null
        val seconds = deltaTime / 1024.0
        val rpm = ((deltaRevs / seconds) * 60.0).roundToInt()
        return rpm.takeIf { it in 0..254 }
    }

    /**
     * Parses Cycling Power Measurement (`0x2A63`).
     * Bytes 0..1: flags (uint16 LE).
     * Bytes 2..3: instantaneous power in Watts (sint16 LE).
     * Optional crank revolution data is extracted when flags bit 5 is set.
     */
    fun parseCyclingPower(bytes: ByteArray): CyclingPowerReading? {
        if (bytes.size < 4) return null
        val flags = uint16LE(bytes, 0)
        val rawPower = sint16LE(bytes, 2)
        val powerWatts = maxOf(0, rawPower)

        var offset = 4
        if ((flags and 0x0001) != 0) offset += 1 // Pedal Power Balance
        if ((flags and 0x0004) != 0) offset += 2 // Accumulated Torque
        if ((flags and 0x0010) != 0) offset += 6 // Wheel Revolution Data
        val crank =
            if ((flags and 0x0020) != 0 && bytes.size >= offset + 4) {
                CscCrankSample(
                    cumulativeRevolutions = uint16LE(bytes, offset),
                    lastEventTime1024 = uint16LE(bytes, offset + 2),
                )
            } else {
                null
            }
        return CyclingPowerReading(instantaneousPowerWatts = powerWatts, crankSample = crank)
    }

    private fun uint16LE(
        bytes: ByteArray,
        offset: Int,
    ): Int = (bytes[offset].toInt() and 0xFF) or ((bytes[offset + 1].toInt() and 0xFF) shl 8)

    private fun sint16LE(
        bytes: ByteArray,
        offset: Int,
    ): Int = uint16LE(bytes, offset).toShort().toInt()
}
