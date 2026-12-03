package com.endurain.endurain.wear

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class BleSensorParserTest {
    @Test
    fun parses8BitHeartRateMeasurement() {
        val frame = byteArrayOf(0x00, 152.toByte())
        assertEquals(152, BleSensorParser.parseHeartRate(frame))
    }

    @Test
    fun parses16BitHeartRateMeasurement() {
        // flags bit 0 = 1 -> 16-bit LE: 175 = 0x00AF
        val frame = byteArrayOf(0x01, 0xAF.toByte(), 0x00)
        assertEquals(175, BleSensorParser.parseHeartRate(frame))
    }

    @Test
    fun rejectsMalformedOrZeroHeartRateFrames() {
        assertNull(BleSensorParser.parseHeartRate(byteArrayOf()))
        assertNull(BleSensorParser.parseHeartRate(byteArrayOf(0x00)))
        assertNull(BleSensorParser.parseHeartRate(byteArrayOf(0x01, 0x50))) // truncated 16-bit
        assertNull(BleSensorParser.parseHeartRate(byteArrayOf(0x00, 0x00))) // 0 bpm
    }

    @Test
    fun parsesCscCrankSampleWithAndWithoutWheelData() {
        // Crank-only: flags=0x02, revs=100 (0x0064), time=2048 (0x0800)
        val crankOnly = byteArrayOf(0x02, 0x64, 0x00, 0x00, 0x08)
        assertEquals(CscCrankSample(100, 2048), BleSensorParser.parseCscCrankSample(crankOnly))

        // Wheel + Crank: flags=0x03, 6 dummy wheel bytes, revs=103 (0x0067), time=4096 (0x1000)
        val wheelAndCrank = byteArrayOf(0x03, 1, 2, 3, 4, 5, 6, 0x67, 0x00, 0x00, 0x10)
        assertEquals(CscCrankSample(103, 4096), BleSensorParser.parseCscCrankSample(wheelAndCrank))

        // Wheel-only: flags=0x01 -> null
        assertNull(BleSensorParser.parseCscCrankSample(byteArrayOf(0x01, 1, 2, 3, 4, 5, 6)))
    }

    @Test
    fun computesCadenceRpmIncludingUint16Rollover() {
        // 3 revolutions in 2.0 seconds (2048 / 1024) -> 90 RPM
        val prev = CscCrankSample(cumulativeRevolutions = 100, lastEventTime1024 = 2048)
        val curr = CscCrankSample(cumulativeRevolutions = 103, lastEventTime1024 = 4096)
        assertEquals(90, BleSensorParser.computeCadenceRpm(prev, curr))

        // Rollover across 65535 -> 2 revs in 1.5s (1536 ticks) -> 80 RPM
        val beforeWrap = CscCrankSample(cumulativeRevolutions = 65535, lastEventTime1024 = 65000)
        val afterWrap = CscCrankSample(cumulativeRevolutions = 1, lastEventTime1024 = (65000 + 1536) and 0xFFFF)
        assertEquals(80, BleSensorParser.computeCadenceRpm(beforeWrap, afterWrap))

        // Zero delta time -> null
        assertNull(BleSensorParser.computeCadenceRpm(prev, prev))
    }

    @Test
    fun parsesCyclingPowerWithAndWithoutOptionalCrankData() {
        // Basic power: flags=0x0000, power=265W (0x0109)
        val basic = byteArrayOf(0x00, 0x00, 0x09, 0x01)
        val parsedBasic = BleSensorParser.parseCyclingPower(basic)
        assertNotNull(parsedBasic)
        assertEquals(265, parsedBasic!!.instantaneousPowerWatts)
        assertNull(parsedBasic.crankSample)

        // Power with pedal balance (bit 0 = +1 byte) + crank data (bit 5 = 0x0020):
        // flags = 0x0021, power = 310W (0x0136), balance = 50%, crank revs = 42, time = 1024
        val withCrank =
            byteArrayOf(
                0x21,
                0x00,
                0x36,
                0x01,
                50,
                42,
                0x00,
                0x00,
                0x04,
            )
        val parsedCrank = BleSensorParser.parseCyclingPower(withCrank)
        assertNotNull(parsedCrank)
        assertEquals(310, parsedCrank!!.instantaneousPowerWatts)
        assertEquals(CscCrankSample(42, 1024), parsedCrank.crankSample)

        // Negative sint16 power clamps to 0W
        val negative = byteArrayOf(0x00, 0x00, 0xFE.toByte(), 0xFF.toByte())
        assertEquals(0, BleSensorParser.parseCyclingPower(negative)?.instantaneousPowerWatts)
    }
}
