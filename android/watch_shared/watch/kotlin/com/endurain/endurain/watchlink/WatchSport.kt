package com.endurain.endurain.watchlink

/**
 * Sports the Wear OS app can record: the four outdoor [WatchActivityType]
 * sports plus GPS-free indoor sports.
 *
 * Kept separate from [WatchActivityType] so the upstream vector tests for the
 * four outdoor wire types remain unchanged.
 */
enum class WatchSport(
    val apiValue: String,
    val requiresGps: Boolean,
    val activityType: WatchActivityType?,
) {
    RUN("run", true, WatchActivityType.RUN),
    RIDE("ride", true, WatchActivityType.RIDE),
    WALK("walk", true, WatchActivityType.WALK),
    HIKE("hike", true, WatchActivityType.HIKE),
    TREADMILL("treadmill", false, null),
    INDOOR_RIDE("indoor_ride", false, null),
    STRENGTH("strength", false, null),
    ;

    /** Outdoor activity fallback for legacy surfaces that only carry [WatchActivityType]. */
    val legacyActivityType: WatchActivityType
        get() =
            activityType ?: when (this) {
                TREADMILL -> WatchActivityType.RUN
                INDOOR_RIDE -> WatchActivityType.RIDE
                STRENGTH -> WatchActivityType.RUN
                else -> WatchActivityType.RUN
            }

    /** Whether this sport displays speed (km/h or mph) instead of pace (/km or /mi). */
    val showsSpeed: Boolean
        get() = this == RIDE || this == INDOOR_RIDE

    companion object {
        fun fromActivityType(type: WatchActivityType): WatchSport =
            when (type) {
                WatchActivityType.RUN -> RUN
                WatchActivityType.RIDE -> RIDE
                WatchActivityType.WALK -> WALK
                WatchActivityType.HIKE -> HIKE
            }

        fun fromApiValue(value: String?): WatchSport? =
            entries.firstOrNull { it.apiValue == value }
    }
}
