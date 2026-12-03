package com.endurain.endurain.wear

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class HrZoneCalculatorTest {
    @Test
    fun returnsNullForMissingOrNonPositiveHeartRate() {
        assertNull(HrZoneCalculator.zoneFor(null))
        assertNull(HrZoneCalculator.zoneFor(0))
        assertNull(HrZoneCalculator.zoneFor(-10))
    }

    @Test
    fun calculatesKarvonenZonesWithDefaultMax190AndResting60() {
        // Reserve = 130. Thresholds:
        // < 60% -> < 138 (Z1)
        // 60..70% -> 138..150 (Z2)
        // 70..80% -> 151..163 (Z3)
        // 80..90% -> 164..176 (Z4)
        // >= 90% -> >= 177 (Z5)
        assertEquals(HrZone.Z1, HrZoneCalculator.zoneFor(120))
        assertEquals(HrZone.Z1, HrZoneCalculator.zoneFor(137))
        assertEquals(HrZone.Z2, HrZoneCalculator.zoneFor(138))
        assertEquals(HrZone.Z2, HrZoneCalculator.zoneFor(150))
        assertEquals(HrZone.Z3, HrZoneCalculator.zoneFor(151))
        assertEquals(HrZone.Z3, HrZoneCalculator.zoneFor(163))
        assertEquals(HrZone.Z4, HrZoneCalculator.zoneFor(164))
        assertEquals(HrZone.Z4, HrZoneCalculator.zoneFor(176))
        assertEquals(HrZone.Z5, HrZoneCalculator.zoneFor(177))
        assertEquals(HrZone.Z5, HrZoneCalculator.zoneFor(195))
    }

    @Test
    fun respectsSyncedCustomMaxAndRestingHeartRate() {
        // max=200, resting=50 -> reserve=150
        // 60% = 140, 70% = 155, 80% = 170, 90% = 185
        assertEquals(HrZone.Z1, HrZoneCalculator.zoneFor(139, maxHr = 200, restingHr = 50))
        assertEquals(HrZone.Z2, HrZoneCalculator.zoneFor(140, maxHr = 200, restingHr = 50))
        assertEquals(HrZone.Z3, HrZoneCalculator.zoneFor(155, maxHr = 200, restingHr = 50))
        assertEquals(HrZone.Z4, HrZoneCalculator.zoneFor(170, maxHr = 200, restingHr = 50))
        assertEquals(HrZone.Z5, HrZoneCalculator.zoneFor(185, maxHr = 200, restingHr = 50))
    }

    @Test
    fun zoneBadgesMatchZ1ThroughZ5() {
        assertEquals(listOf("Z1", "Z2", "Z3", "Z4", "Z5"), HrZone.entries.map { it.badge })
    }
}
