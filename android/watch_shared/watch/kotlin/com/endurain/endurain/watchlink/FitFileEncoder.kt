package com.endurain.endurain.watchlink

import java.io.ByteArrayOutputStream
import kotlin.math.roundToInt
import kotlin.math.roundToLong

/** Garmin FIT sport and sub-sport enum codes. */
data class FitSportCode(
    val sport: Int,
    val subSport: Int,
) {
    companion object {
        fun forApiValue(apiValue: String): FitSportCode =
            when (apiValue) {
                "run" -> FitSportCode(sport = 1, subSport = 0)
                "ride" -> FitSportCode(sport = 2, subSport = 0)
                "walk" -> FitSportCode(sport = 11, subSport = 0)
                "hike" -> FitSportCode(sport = 17, subSport = 0)
                "treadmill" -> FitSportCode(sport = 1, subSport = 1)
                "indoor_ride" -> FitSportCode(sport = 2, subSport = 6)
                "strength" -> FitSportCode(sport = 10, subSport = 20)
                else -> FitSportCode(sport = 0, subSport = 0)
            }
    }
}

/** One time-series sample written into a FIT `record` (global msg 20). */
data class FitSample(
    val timestampMillis: Long,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val altitudeMeters: Double? = null,
    val heartRateBpm: Int? = null,
    val cadenceRpm: Int? = null,
    val powerWatts: Int? = null,
    val speedMetersPerSecond: Double? = null,
    val distanceMeters: Double? = null,
)

/** One lap written into a FIT `lap` (global msg 19). */
data class FitLap(
    val startTimeMillis: Long,
    val endTimeMillis: Long,
    val elapsedSeconds: Double,
    val timerSeconds: Double,
    val distanceMeters: Double? = null,
    val avgHeartRateBpm: Int? = null,
    val maxHeartRateBpm: Int? = null,
    val avgCadenceRpm: Int? = null,
    val avgPowerWatts: Int? = null,
    val avgSpeedMetersPerSecond: Double? = null,
)

/** Complete workout payload encoded into a Garmin FIT v2.0 binary file. */
data class FitWorkoutData(
    val sportApiValue: String,
    val startedAtMillis: Long,
    val endedAtMillis: Long,
    val elapsedMillis: Long,
    val totalDistanceMeters: Double? = null,
    val samples: List<FitSample> = emptyList(),
    val laps: List<FitLap> = emptyList(),
)

/**
 * Pure-Kotlin binary Garmin FIT v2.0 encoder.
 *
 * Encodes a complete activity file with:
 * - 14-byte FIT v2.0 header + header CRC-16
 * - `file_id` (msg 0)
 * - `event` (msg 21) timer start & stop_all
 * - `record` (msg 20) time-series samples (GPS optional for indoor sports)
 * - `lap` (msg 19) manual laps or a single full-workout lap
 * - `session` (msg 18) with sport/sub-sport and summary aggregates
 * - `activity` (msg 34)
 * - Trailing 2-byte CRC-16
 */
object FitFileEncoder {
    private const val HEADER_SIZE = 14
    private const val PROTOCOL_VERSION = 0x20 // FIT 2.0
    private const val PROFILE_VERSION = 2140 // 21.40
    private const val FIT_EPOCH_OFFSET_SECONDS = 631_065_600L // 1989-12-31T00:00:00Z

    // Base types (FIT SDK)
    private const val TYPE_ENUM = 0x00
    private const val TYPE_UINT8 = 0x02
    private const val TYPE_SINT32 = 0x85
    private const val TYPE_UINT16 = 0x84
    private const val TYPE_UINT32 = 0x86
    private const val TYPE_UINT32Z = 0x8C

    // Invalid sentinels
    private const val INVALID_UINT8 = 0xFF
    private const val INVALID_UINT16 = 0xFFFF
    private const val INVALID_SINT32 = 0x7FFF_FFFF
    private const val INVALID_UINT32 = -1 // 0xFFFF_FFFF

    // Global message numbers
    private const val MSG_FILE_ID = 0
    private const val MSG_SESSION = 18
    private const val MSG_LAP = 19
    private const val MSG_RECORD = 20
    private const val MSG_EVENT = 21
    private const val MSG_ACTIVITY = 34

    // Local message numbers
    private const val LOCAL_FILE_ID = 0
    private const val LOCAL_EVENT = 1
    private const val LOCAL_RECORD = 2
    private const val LOCAL_LAP = 3
    private const val LOCAL_SESSION = 4
    private const val LOCAL_ACTIVITY = 5

    private data class FieldDef(
        val fieldNum: Int,
        val size: Int,
        val baseType: Int,
    )

    fun encode(workout: FitWorkoutData): ByteArray {
        val sortedSamples = workout.samples.sortedBy { it.timestampMillis }
        val startMs = workout.startedAtMillis
        val endMs = maxOf(workout.endedAtMillis, startMs)
        val elapsedSec = maxOf(0.0, (endMs - startMs) / 1000.0)
        val timerSec = maxOf(0.0, workout.elapsedMillis / 1000.0)
        val sportCode = FitSportCode.forApiValue(workout.sportApiValue)

        val hrValues = sortedSamples.mapNotNull { it.heartRateBpm }.filter { it in 1..254 }
        val cadenceValues = sortedSamples.mapNotNull { it.cadenceRpm }.filter { it in 1..254 }
        val powerValues = sortedSamples.mapNotNull { it.powerWatts }.filter { it in 0..65534 }
        val speedValues = sortedSamples.mapNotNull { it.speedMetersPerSecond }.filter { it.isFinite() && it >= 0.0 }

        val avgHr = hrValues.takeIf { it.isNotEmpty() }?.average()?.roundToInt()
        val maxHr = hrValues.maxOrNull()
        val avgCadence = cadenceValues.takeIf { it.isNotEmpty() }?.average()?.roundToInt()
        val avgPower = powerValues.takeIf { it.isNotEmpty() }?.average()?.roundToInt()
        val totalDistance = workout.totalDistanceMeters ?: sortedSamples.mapNotNull { it.distanceMeters }.lastOrNull()
        val avgSpeed =
            if (totalDistance != null && timerSec > 0.0) {
                totalDistance / timerSec
            } else {
                speedValues.takeIf { it.isNotEmpty() }?.average()
            }

        val laps =
            workout.laps.ifEmpty {
                listOf(
                    FitLap(
                        startTimeMillis = startMs,
                        endTimeMillis = endMs,
                        elapsedSeconds = elapsedSec,
                        timerSeconds = timerSec,
                        distanceMeters = totalDistance,
                        avgHeartRateBpm = avgHr,
                        maxHeartRateBpm = maxHr,
                        avgCadenceRpm = avgCadence,
                        avgPowerWatts = avgPower,
                        avgSpeedMetersPerSecond = avgSpeed,
                    ),
                )
            }

        val data = ByteArrayOutputStream(maxOf(256, sortedSamples.size * 32 + 256))

        // 1. file_id (msg 0)
        writeDefinition(
            data,
            LOCAL_FILE_ID,
            MSG_FILE_ID,
            listOf(
                FieldDef(0, 1, TYPE_ENUM), // type = activity (4)
                FieldDef(1, 2, TYPE_UINT16), // manufacturer = development (255)
                FieldDef(2, 2, TYPE_UINT16), // product = 1
                FieldDef(3, 4, TYPE_UINT32Z), // serial_number
                FieldDef(4, 4, TYPE_UINT32), // time_created
            ),
        )
        data.write(LOCAL_FILE_ID)
        data.write(4) // activity
        writeUInt16LE(data, 255)
        writeUInt16LE(data, 1)
        writeUInt32LE(data, 1L)
        writeUInt32LE(data, fitTimestamp(startMs))

        // 2. event (msg 21): timer start
        writeDefinition(
            data,
            LOCAL_EVENT,
            MSG_EVENT,
            listOf(
                FieldDef(253, 4, TYPE_UINT32), // timestamp
                FieldDef(0, 1, TYPE_ENUM), // event = timer (0)
                FieldDef(1, 1, TYPE_ENUM), // event_type = start (0) / stop_all (4)
                FieldDef(4, 1, TYPE_UINT8), // event_group = 0
            ),
        )
        writeEvent(data, startMs, eventType = 0)

        // 3. record (msg 20)
        writeDefinition(
            data,
            LOCAL_RECORD,
            MSG_RECORD,
            listOf(
                FieldDef(253, 4, TYPE_UINT32), // timestamp
                FieldDef(0, 4, TYPE_SINT32), // position_lat (semicircles)
                FieldDef(1, 4, TYPE_SINT32), // position_long (semicircles)
                FieldDef(5, 4, TYPE_UINT32), // distance (m * 100)
                FieldDef(78, 4, TYPE_UINT32), // enhanced_altitude ((m + 500) * 5)
                FieldDef(73, 4, TYPE_UINT32), // enhanced_speed (m/s * 1000)
                FieldDef(3, 1, TYPE_UINT8), // heart_rate (bpm)
                FieldDef(4, 1, TYPE_UINT8), // cadence (rpm)
                FieldDef(7, 2, TYPE_UINT16), // power (watts)
            ),
        )
        for (sample in sortedSamples) {
            data.write(LOCAL_RECORD)
            writeUInt32LE(data, fitTimestamp(sample.timestampMillis))
            writeSInt32LE(data, degreesToSemicircles(sample.latitude))
            writeSInt32LE(data, degreesToSemicircles(sample.longitude))
            writeUInt32LE(data, encodeDistance(sample.distanceMeters))
            writeUInt32LE(data, encodeAltitude(sample.altitudeMeters))
            writeUInt32LE(data, encodeSpeed(sample.speedMetersPerSecond))
            data.write(encodeUInt8(sample.heartRateBpm))
            data.write(encodeUInt8(sample.cadenceRpm))
            writeUInt16LE(data, encodeUInt16(sample.powerWatts))
        }

        // 4. event (msg 21): timer stop_all
        writeEvent(data, endMs, eventType = 4)

        // 5. lap (msg 19)
        writeDefinition(
            data,
            LOCAL_LAP,
            MSG_LAP,
            listOf(
                FieldDef(253, 4, TYPE_UINT32), // timestamp
                FieldDef(2, 4, TYPE_UINT32), // start_time
                FieldDef(7, 4, TYPE_UINT32), // total_elapsed_time (s * 1000)
                FieldDef(8, 4, TYPE_UINT32), // total_timer_time (s * 1000)
                FieldDef(9, 4, TYPE_UINT32), // total_distance (m * 100)
                FieldDef(15, 1, TYPE_UINT8), // avg_heart_rate
                FieldDef(16, 1, TYPE_UINT8), // max_heart_rate
                FieldDef(17, 1, TYPE_UINT8), // avg_cadence
                FieldDef(19, 2, TYPE_UINT16), // avg_power
                FieldDef(110, 4, TYPE_UINT32), // enhanced_avg_speed
                FieldDef(24, 1, TYPE_ENUM), // lap_trigger = manual (0)
                FieldDef(25, 1, TYPE_ENUM), // sport
            ),
        )
        for (lap in laps) {
            data.write(LOCAL_LAP)
            writeUInt32LE(data, fitTimestamp(lap.endTimeMillis))
            writeUInt32LE(data, fitTimestamp(lap.startTimeMillis))
            writeUInt32LE(data, encodeDurationMs(lap.elapsedSeconds))
            writeUInt32LE(data, encodeDurationMs(lap.timerSeconds))
            writeUInt32LE(data, encodeDistance(lap.distanceMeters))
            data.write(encodeUInt8(lap.avgHeartRateBpm))
            data.write(encodeUInt8(lap.maxHeartRateBpm))
            data.write(encodeUInt8(lap.avgCadenceRpm))
            writeUInt16LE(data, encodeUInt16(lap.avgPowerWatts))
            writeUInt32LE(data, encodeSpeed(lap.avgSpeedMetersPerSecond))
            data.write(0) // manual
            data.write(sportCode.sport and 0xFF)
        }

        // 6. session (msg 18)
        writeDefinition(
            data,
            LOCAL_SESSION,
            MSG_SESSION,
            listOf(
                FieldDef(253, 4, TYPE_UINT32), // timestamp
                FieldDef(2, 4, TYPE_UINT32), // start_time
                FieldDef(5, 1, TYPE_ENUM), // sport
                FieldDef(6, 1, TYPE_ENUM), // sub_sport
                FieldDef(7, 4, TYPE_UINT32), // total_elapsed_time
                FieldDef(8, 4, TYPE_UINT32), // total_timer_time
                FieldDef(9, 4, TYPE_UINT32), // total_distance
                FieldDef(16, 1, TYPE_UINT8), // avg_heart_rate
                FieldDef(17, 1, TYPE_UINT8), // max_heart_rate
                FieldDef(18, 1, TYPE_UINT8), // avg_cadence
                FieldDef(20, 2, TYPE_UINT16), // avg_power
                FieldDef(124, 4, TYPE_UINT32), // enhanced_avg_speed
                FieldDef(25, 2, TYPE_UINT16), // first_lap_index
                FieldDef(26, 2, TYPE_UINT16), // num_laps
                FieldDef(0, 1, TYPE_ENUM), // event = session (9)
                FieldDef(1, 1, TYPE_ENUM), // event_type = stop (1)
            ),
        )
        data.write(LOCAL_SESSION)
        writeUInt32LE(data, fitTimestamp(endMs))
        writeUInt32LE(data, fitTimestamp(startMs))
        data.write(sportCode.sport and 0xFF)
        data.write(sportCode.subSport and 0xFF)
        writeUInt32LE(data, encodeDurationMs(elapsedSec))
        writeUInt32LE(data, encodeDurationMs(timerSec))
        writeUInt32LE(data, encodeDistance(totalDistance))
        data.write(encodeUInt8(avgHr))
        data.write(encodeUInt8(maxHr))
        data.write(encodeUInt8(avgCadence))
        writeUInt16LE(data, encodeUInt16(avgPower))
        writeUInt32LE(data, encodeSpeed(avgSpeed))
        writeUInt16LE(data, 0)
        writeUInt16LE(data, laps.size.coerceAtMost(65534))
        data.write(9) // session
        data.write(1) // stop

        // 7. activity (msg 34)
        writeDefinition(
            data,
            LOCAL_ACTIVITY,
            MSG_ACTIVITY,
            listOf(
                FieldDef(253, 4, TYPE_UINT32), // timestamp
                FieldDef(0, 4, TYPE_UINT32), // total_timer_time
                FieldDef(1, 2, TYPE_UINT16), // num_sessions
                FieldDef(2, 1, TYPE_ENUM), // type = manual (0)
                FieldDef(3, 1, TYPE_ENUM), // event = activity (26)
                FieldDef(4, 1, TYPE_ENUM), // event_type = stop (1)
            ),
        )
        data.write(LOCAL_ACTIVITY)
        writeUInt32LE(data, fitTimestamp(endMs))
        writeUInt32LE(data, encodeDurationMs(timerSec))
        writeUInt16LE(data, 1)
        data.write(0)
        data.write(26)
        data.write(1)

        val dataBytes = data.toByteArray()
        val header = buildHeader(dataBytes.size)
        val out = ByteArrayOutputStream(HEADER_SIZE + dataBytes.size + 2)
        out.write(header)
        out.write(dataBytes)
        val fileCrc = FitCrc.compute(dataBytes)
        writeUInt16LE(out, fileCrc)
        return out.toByteArray()
    }

    private fun buildHeader(dataSize: Int): ByteArray {
        val header = ByteArray(HEADER_SIZE)
        header[0] = HEADER_SIZE.toByte()
        header[1] = PROTOCOL_VERSION.toByte()
        header[2] = (PROFILE_VERSION and 0xFF).toByte()
        header[3] = ((PROFILE_VERSION ushr 8) and 0xFF).toByte()
        header[4] = (dataSize and 0xFF).toByte()
        header[5] = ((dataSize ushr 8) and 0xFF).toByte()
        header[6] = ((dataSize ushr 16) and 0xFF).toByte()
        header[7] = ((dataSize ushr 24) and 0xFF).toByte()
        header[8] = '.'.code.toByte()
        header[9] = 'F'.code.toByte()
        header[10] = 'I'.code.toByte()
        header[11] = 'T'.code.toByte()
        val headerCrc = FitCrc.compute(header, 0, 12)
        header[12] = (headerCrc and 0xFF).toByte()
        header[13] = ((headerCrc ushr 8) and 0xFF).toByte()
        return header
    }

    private fun writeDefinition(
        out: ByteArrayOutputStream,
        localMsgNum: Int,
        globalMsgNum: Int,
        fields: List<FieldDef>,
    ) {
        out.write(0x40 or (localMsgNum and 0x0F)) // definition message header
        out.write(0) // reserved
        out.write(0) // little-endian architecture
        writeUInt16LE(out, globalMsgNum)
        out.write(fields.size)
        for (field in fields) {
            out.write(field.fieldNum and 0xFF)
            out.write(field.size and 0xFF)
            out.write(field.baseType and 0xFF)
        }
    }

    private fun writeEvent(
        out: ByteArrayOutputStream,
        timestampMillis: Long,
        eventType: Int,
    ) {
        out.write(LOCAL_EVENT)
        writeUInt32LE(out, fitTimestamp(timestampMillis))
        out.write(0) // timer
        out.write(eventType and 0xFF)
        out.write(0) // event_group
    }

    internal fun fitTimestamp(epochMillis: Long): Long =
        maxOf(0L, (epochMillis / 1000L) - FIT_EPOCH_OFFSET_SECONDS)

    internal fun degreesToSemicircles(degrees: Double?): Int {
        if (degrees == null || !degrees.isFinite()) return INVALID_SINT32
        return (degrees * (2147483648.0 / 180.0)).roundToInt()
    }

    private fun encodeAltitude(meters: Double?): Long {
        if (meters == null || !meters.isFinite()) return INVALID_UINT32.toLong() and 0xFFFF_FFFFL
        val raw = ((meters + 500.0) * 5.0).roundToLong()
        return if (raw < 0L) 0L else raw
    }

    private fun encodeSpeed(mps: Double?): Long {
        if (mps == null || !mps.isFinite() || mps < 0.0) return INVALID_UINT32.toLong() and 0xFFFF_FFFFL
        return (mps * 1000.0).roundToLong()
    }

    private fun encodeDistance(meters: Double?): Long {
        if (meters == null || !meters.isFinite() || meters < 0.0) return INVALID_UINT32.toLong() and 0xFFFF_FFFFL
        return (meters * 100.0).roundToLong()
    }

    private fun encodeDurationMs(seconds: Double): Long {
        if (!seconds.isFinite() || seconds < 0.0) return 0L
        return (seconds * 1000.0).roundToLong()
    }

    private fun encodeUInt8(value: Int?): Int =
        if (value == null || value !in 0..254) INVALID_UINT8 else value

    private fun encodeUInt16(value: Int?): Int =
        if (value == null || value !in 0..65534) INVALID_UINT16 else value

    private fun writeUInt16LE(
        out: ByteArrayOutputStream,
        value: Int,
    ) {
        out.write(value and 0xFF)
        out.write((value ushr 8) and 0xFF)
    }

    private fun writeUInt32LE(
        out: ByteArrayOutputStream,
        value: Long,
    ) {
        out.write((value and 0xFF).toInt())
        out.write(((value ushr 8) and 0xFF).toInt())
        out.write(((value ushr 16) and 0xFF).toInt())
        out.write(((value ushr 24) and 0xFF).toInt())
    }

    private fun writeSInt32LE(
        out: ByteArrayOutputStream,
        value: Int,
    ) {
        out.write(value and 0xFF)
        out.write((value ushr 8) and 0xFF)
        out.write((value ushr 16) and 0xFF)
        out.write((value ushr 24) and 0xFF)
    }
}
