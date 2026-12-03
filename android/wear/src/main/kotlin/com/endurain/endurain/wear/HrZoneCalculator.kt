package com.endurain.endurain.wear

import androidx.compose.ui.graphics.Color

/** Five standard heart-rate training zones (Z1 recovery through Z5 peak). */
enum class HrZone(
    val number: Int,
    val badge: String,
    val colorArgb: Long,
) {
    Z1(1, "Z1", 0xFF90A4AE), // Cool grey-blue
    Z2(2, "Z2", 0xFF42A5F5), // Blue
    Z3(3, "Z3", 0xFF66BB6A), // Green
    Z4(4, "Z4", 0xFFFFA726), // Orange
    Z5(5, "Z5", 0xFFEF5350), // Red
    ;

    val color: Color
        get() = Color(colorArgb)
}

/**
 * Pure-Kotlin heart-rate zone calculator driven by the user's synced
 * [maxHr] and [restingHr] (defaults 190 / 60 bpm).
 *
 * Uses the Karvonen heart-rate reserve formula when `maxHr > restingHr`:
 * `intensity = (bpm - restingHr) / (maxHr - restingHr)`
 * and falls back to `% maxHr` otherwise.
 */
object HrZoneCalculator {
    const val DEFAULT_MAX_HR = 190
    const val DEFAULT_RESTING_HR = 60

    fun zoneFor(
        heartRateBpm: Int?,
        maxHr: Int? = null,
        restingHr: Int? = null,
    ): HrZone? {
        if (heartRateBpm == null || heartRateBpm <= 0) return null
        val effectiveMax = (maxHr ?: DEFAULT_MAX_HR).coerceIn(100, 240)
        val effectiveResting = (restingHr ?: DEFAULT_RESTING_HR).coerceIn(30, effectiveMax - 10)
        val reserve = effectiveMax - effectiveResting
        val intensity =
            if (reserve > 0) {
                (heartRateBpm - effectiveResting).toDouble() / reserve.toDouble()
            } else {
                heartRateBpm.toDouble() / effectiveMax.toDouble()
            }
        return when {
            intensity < 0.60 -> HrZone.Z1
            intensity < 0.70 -> HrZone.Z2
            intensity < 0.80 -> HrZone.Z3
            intensity < 0.90 -> HrZone.Z4
            else -> HrZone.Z5
        }
    }
}
