package com.endurain.endurain.wear

import com.endurain.endurain.watchlink.FitCrc
import com.endurain.endurain.watchlink.FitFileEncoder
import com.endurain.endurain.watchlink.FitLap
import com.endurain.endurain.watchlink.FitSample
import com.endurain.endurain.watchlink.FitSportCode
import com.endurain.endurain.watchlink.FitWorkoutData
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.ByteBuffer
import java.nio.ByteOrder

class FitFileEncoderTest {
    private val baseTime = 1_800_000_000_000L

    private fun readUInt16LE(bytes: ByteArray, offset: Int): Int =
        (bytes[offset].toInt() and 0xFF) or ((bytes[offset + 1].toInt() and 0xFF) shl 8)

    private fun readUInt32LE(bytes: ByteArray, offset: Int): Long =
        ByteBuffer.wrap(bytes, offset, 4).order(ByteOrder.LITTLE_ENDIAN).int.toLong() and 0xFFFF_FFFFL

    private fun assertValidFitContainer(fit: ByteArray) {
        assertTrue("FIT file must contain 14-byte header + 2-byte CRC", fit.size > 16)
        assertEquals(14, fit[0].toInt() and 0xFF)
        assertEquals(0x20, fit[1].toInt() and 0xFF) // FIT 2.0
        assertEquals(".FIT", String(fit, 8, 4, Charsets.US_ASCII))

        val expectedHeaderCrc = FitCrc.compute(fit, 0, 12)
        val actualHeaderCrc = readUInt16LE(fit, 12)
        assertEquals("Header CRC-16 must match", expectedHeaderCrc, actualHeaderCrc)

        val dataSize = readUInt32LE(fit, 4).toInt()
        assertEquals("Total size must equal 14 + dataSize + 2", 14 + dataSize + 2, fit.size)

        val expectedFileCrc = FitCrc.compute(fit, 14, dataSize)
        val actualFileCrc = readUInt16LE(fit, 14 + dataSize)
        assertEquals("Trailing CRC-16 must match data section", expectedFileCrc, actualFileCrc)
    }

    @Test
    fun encodesOutdoorGpsWorkoutWithValidHeaderAndCrcs() {
        val workout =
            FitWorkoutData(
                sportApiValue = "run",
                startedAtMillis = baseTime,
                endedAtMillis = baseTime + 120_000L,
                elapsedMillis = 120_000L,
                totalDistanceMeters = 450.0,
                samples =
                    listOf(
                        FitSample(
                            timestampMillis = baseTime + 1_000L,
                            latitude = 38.7223,
                            longitude = -9.1393,
                            altitudeMeters = 42.0,
                            heartRateBpm = 148,
                            cadenceRpm = 88,
                            powerWatts = 240,
                            speedMetersPerSecond = 3.75,
                            distanceMeters = 3.75,
                        ),
                        FitSample(
                            timestampMillis = baseTime + 60_000L,
                            latitude = 38.7240,
                            longitude = -9.1380,
                            altitudeMeters = 45.0,
                            heartRateBpm = 156,
                            cadenceRpm = 90,
                            powerWatts = 255,
                            speedMetersPerSecond = 3.85,
                            distanceMeters = 225.0,
                        ),
                    ),
            )

        val fit = FitFileEncoder.encode(workout)
        assertValidFitContainer(fit)
    }

    @Test
    fun encodesIndoorRouteLessWorkoutWithBlePowerAndCadence() {
        val workout =
            FitWorkoutData(
                sportApiValue = "indoor_ride",
                startedAtMillis = baseTime,
                endedAtMillis = baseTime + 1_800_000L,
                elapsedMillis = 1_800_000L,
                totalDistanceMeters = null,
                samples =
                    listOf(
                        FitSample(
                            timestampMillis = baseTime + 10_000L,
                            heartRateBpm = 145,
                            cadenceRpm = 92,
                            powerWatts = 215,
                        ),
                        FitSample(
                            timestampMillis = baseTime + 20_000L,
                            heartRateBpm = 152,
                            cadenceRpm = 95,
                            powerWatts = 235,
                        ),
                    ),
            )

        val fit = FitFileEncoder.encode(workout)
        assertValidFitContainer(fit)
        assertEquals(FitSportCode(sport = 2, subSport = 6), FitSportCode.forApiValue("indoor_ride"))
        assertEquals(FitSportCode(sport = 1, subSport = 1), FitSportCode.forApiValue("treadmill"))
        assertEquals(FitSportCode(sport = 10, subSport = 20), FitSportCode.forApiValue("strength"))
    }

    @Test
    fun encodesMultipleManualLapsAndGrowsPayloadAccordingly() {
        val laps =
            listOf(
                FitLap(
                    startTimeMillis = baseTime,
                    endTimeMillis = baseTime + 300_000L,
                    elapsedSeconds = 300.0,
                    timerSeconds = 300.0,
                    distanceMeters = 1_000.0,
                    avgHeartRateBpm = 150,
                    maxHeartRateBpm = 160,
                    avgCadenceRpm = 88,
                    avgPowerWatts = 250,
                    avgSpeedMetersPerSecond = 3.33,
                ),
                FitLap(
                    startTimeMillis = baseTime + 300_000L,
                    endTimeMillis = baseTime + 600_000L,
                    elapsedSeconds = 300.0,
                    timerSeconds = 300.0,
                    distanceMeters = 1_050.0,
                    avgHeartRateBpm = 162,
                    maxHeartRateBpm = 172,
                    avgCadenceRpm = 91,
                    avgPowerWatts = 275,
                    avgSpeedMetersPerSecond = 3.50,
                ),
            )
        val singleLap =
            FitFileEncoder.encode(
                FitWorkoutData(
                    sportApiValue = "run",
                    startedAtMillis = baseTime,
                    endedAtMillis = baseTime + 600_000L,
                    elapsedMillis = 600_000L,
                    totalDistanceMeters = 2_050.0,
                ),
            )
        val multiLap =
            FitFileEncoder.encode(
                FitWorkoutData(
                    sportApiValue = "run",
                    startedAtMillis = baseTime,
                    endedAtMillis = baseTime + 600_000L,
                    elapsedMillis = 600_000L,
                    totalDistanceMeters = 2_050.0,
                    laps = laps,
                ),
            )

        assertValidFitContainer(singleLap)
        assertValidFitContainer(multiLap)
        assertTrue("Two laps must produce more bytes than one default lap", multiLap.size > singleLap.size)
    }

    @Test
    fun degreesToSemicirclesConvertsKnownCoordinatesAndHandlesNull() {
        assertEquals(0x7FFF_FFFF, FitFileEncoder.degreesToSemicircles(null))
        assertEquals(0, FitFileEncoder.degreesToSemicircles(0.0))
        val semi90 = FitFileEncoder.degreesToSemicircles(90.0)
        assertEquals(1_073_741_824, semi90)
    }
}
