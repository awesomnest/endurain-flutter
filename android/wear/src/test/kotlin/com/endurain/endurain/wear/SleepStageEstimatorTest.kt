package com.endurain.endurain.wear

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

class SleepStageEstimatorTest {
    private val zone: ZoneId = ZoneId.of("Europe/Bratislava")

    @Test
    fun `estimates overnight sleep with stages naps and resting HR`() {
        val wakeDate = LocalDate.of(2026, 12, 14)
        val bedMillis = wakeDate.minusDays(1).atTime(23, 0).atZone(zone).toInstant().toEpochMilli()
        val wakeBriefStart = wakeDate.atTime(3, 0).atZone(zone).toInstant().toEpochMilli()
        val wakeBriefEnd = wakeDate.atTime(3, 10).atZone(zone).toInstant().toEpochMilli()
        val wakeMillis = wakeDate.atTime(7, 0).atZone(zone).toInstant().toEpochMilli()
        val napStart = wakeDate.atTime(14, 0).atZone(zone).toInstant().toEpochMilli()
        val napEnd = wakeDate.atTime(14, 45).atZone(zone).toInstant().toEpochMilli()

        val segments =
            listOf(
                ActivitySegment(PassiveActivityKind.ASLEEP, bedMillis, wakeBriefStart),
                ActivitySegment(PassiveActivityKind.PASSIVE, wakeBriefStart, wakeBriefEnd),
                ActivitySegment(PassiveActivityKind.ASLEEP, wakeBriefEnd, wakeMillis),
                ActivitySegment(PassiveActivityKind.ASLEEP, napStart, napEnd),
            )

        // Generate overnight HR samples every 5 minutes with lower HR early (deep) and variable HR late (REM).
        val hrSamples = mutableListOf<HrSample>()
        var t = bedMillis
        while (t <= wakeMillis) {
            val hoursIn = (t - bedMillis) / 3_600_000.0
            val bpm =
                when {
                    t in wakeBriefStart..wakeBriefEnd -> 74
                    hoursIn < 2.0 -> 46
                    hoursIn < 5.0 -> 52
                    else -> if ((t / 300_000L) % 2L == 0L) 59 else 51
                }
            hrSamples += HrSample(t, bpm)
            t += 5L * 60_000L
        }

        val session = SleepStageEstimator.estimateForWakeDate(wakeDate, segments, hrSamples, zone)
        assertNotNull(session)
        session!!
        assertEquals("2026-12-14", session.date)
        assertEquals(bedMillis, session.startMillis)
        assertEquals(wakeMillis, session.endMillis)
        assertEquals(45 * 60, session.napTimeSeconds)
        assertEquals(46, session.restingHeartRate)
        assertTrue(session.deepSleepSeconds > 0)
        assertTrue(session.lightSleepSeconds >= 0)
        assertTrue(session.remSleepSeconds > 0)
        assertTrue(session.awakeCount >= 1)
        assertEquals(
            session.totalSleepSeconds,
            session.deepSleepSeconds + session.lightSleepSeconds + session.remSleepSeconds,
        )

        val json = session.toBatchJson(zone)
        assertEquals("2026-12-14", json.getString("date"))
        // Local timestamps must be naive (no Z) while GMT timestamps end in Z.
        assertEquals("2026-12-13T23:00:00", json.getString("sleep_start_time_local"))
        assertEquals("2026-12-14T07:00:00", json.getString("sleep_end_time_local"))
        assertTrue(json.getString("sleep_start_time_gmt").endsWith("Z"))
        assertTrue(json.getString("sleep_end_time_gmt").endsWith("Z"))
        assertTrue(json.getJSONArray("sleep_stages").length() > 0)
    }

    @Test
    fun `falls back to overnight calm HR when asleep state is absent`() {
        val wakeDate = LocalDate.of(2026, 12, 14)
        val bedMillis = wakeDate.minusDays(1).atTime(23, 30).atZone(zone).toInstant().toEpochMilli()
        val wakeMillis = wakeDate.atTime(6, 30).atZone(zone).toInstant().toEpochMilli()
        val hrSamples =
            buildList {
                var t = bedMillis
                while (t <= wakeMillis) {
                    add(HrSample(t, 49))
                    t += 15L * 60_000L
                }
            }

        val session = SleepStageEstimator.estimateForWakeDate(wakeDate, emptyList(), hrSamples, zone)
        assertNotNull(session)
        assertEquals("2026-12-14", session!!.date)
        assertEquals(49, session.restingHeartRate)
        assertTrue(session.totalSleepSeconds >= 6 * 3600)
    }

    @Test
    fun `returns null RHR with fewer than three valid samples`() {
        assertNull(SleepStageEstimator.estimateRestingHeartRate(listOf(HrSample(1L, 52), HrSample(2L, 54))))
    }
}
