package com.endurain.endurain.wear

import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin
import kotlin.math.sqrt

/** Live navigation status against a selected [WatchRoute]. */
data class BreadcrumbStatus(
    val nearestPointIndex: Int,
    val distanceFromRouteMeters: Double,
    val isOffRoute: Boolean,
    val remainingDistanceMeters: Double,
    val currentLatitude: Double,
    val currentLongitude: Double,
)

/**
 * Pure-Kotlin spherical and local-plane geometry for breadcrumb navigation:
 * haversine distance, point-to-segment distance, off-route detection (> 40m),
 * and remaining distance to the end of the route.
 */
object BreadcrumbMath {
    const val OFF_ROUTE_THRESHOLD_METERS = 40.0
    private const val EARTH_RADIUS_METERS = 6_371_000.0

    fun haversineMeters(
        lat1: Double,
        lon1: Double,
        lat2: Double,
        lon2: Double,
    ): Double {
        val dLat = Math.toRadians(lat2 - lat1)
        val dLon = Math.toRadians(lon2 - lon1)
        val rLat1 = Math.toRadians(lat1)
        val rLat2 = Math.toRadians(lat2)
        val sinLat = sin(dLat / 2.0)
        val sinLon = sin(dLon / 2.0)
        val a = sinLat * sinLat + cos(rLat1) * cos(rLat2) * sinLon * sinLon
        val c = 2.0 * atan2(sqrt(a), sqrt(maxOf(0.0, 1.0 - a)))
        return EARTH_RADIUS_METERS * c
    }

    /**
     * Shortest distance in meters from `(lat, lon)` to the segment `[start, end]`,
     * using a local equirectangular tangent-plane projection around [start].
     */
    fun pointToSegmentDistanceMeters(
        lat: Double,
        lon: Double,
        start: RoutePoint,
        end: RoutePoint,
    ): Double {
        val cosLat = cos(Math.toRadians((start.latitude + end.latitude) / 2.0))
        val metersPerDegLat = Math.toRadians(1.0) * EARTH_RADIUS_METERS
        val metersPerDegLon = metersPerDegLat * cosLat

        val px = (lon - start.longitude) * metersPerDegLon
        val py = (lat - start.latitude) * metersPerDegLat
        val bx = (end.longitude - start.longitude) * metersPerDegLon
        val by = (end.latitude - start.latitude) * metersPerDegLat

        val segLenSq = bx * bx + by * by
        if (segLenSq <= 1e-9) {
            return hypot(px, py)
        }
        val t = ((px * bx + py * by) / segLenSq).coerceIn(0.0, 1.0)
        val projX = t * bx
        val projY = t * by
        return hypot(px - projX, py - projY)
    }

    /** Total length of [points] in meters. */
    fun totalDistanceMeters(points: List<RoutePoint>): Double {
        if (points.size < 2) return 0.0
        var sum = 0.0
        for (i in 0 until points.lastIndex) {
            sum += haversineMeters(
                points[i].latitude,
                points[i].longitude,
                points[i + 1].latitude,
                points[i + 1].longitude,
            )
        }
        return sum
    }

    /**
     * Evaluates the user's current position against [route]: nearest segment,
     * cross-track distance, off-route flag (`> 40m`), and remaining distance.
     */
    fun evaluate(
        route: WatchRoute,
        currentLat: Double,
        currentLon: Double,
    ): BreadcrumbStatus? {
        val pts = route.points
        if (pts.isEmpty()) return null
        if (pts.size == 1) {
            val dist = haversineMeters(currentLat, currentLon, pts[0].latitude, pts[0].longitude)
            return BreadcrumbStatus(
                nearestPointIndex = 0,
                distanceFromRouteMeters = dist,
                isOffRoute = dist > OFF_ROUTE_THRESHOLD_METERS,
                remainingDistanceMeters = 0.0,
                currentLatitude = currentLat,
                currentLongitude = currentLon,
            )
        }

        var bestSegIndex = 0
        var bestDist = Double.POSITIVE_INFINITY
        for (i in 0 until pts.lastIndex) {
            val d = pointToSegmentDistanceMeters(currentLat, currentLon, pts[i], pts[i + 1])
            if (d < bestDist) {
                bestDist = d
                bestSegIndex = i
            }
        }

        val nearestVertex =
            if (haversineMeters(currentLat, currentLon, pts[bestSegIndex].latitude, pts[bestSegIndex].longitude) <=
                haversineMeters(currentLat, currentLon, pts[bestSegIndex + 1].latitude, pts[bestSegIndex + 1].longitude)
            ) {
                bestSegIndex
            } else {
                bestSegIndex + 1
            }

        var remaining = haversineMeters(currentLat, currentLon, pts[bestSegIndex + 1].latitude, pts[bestSegIndex + 1].longitude)
        for (i in (bestSegIndex + 1) until pts.lastIndex) {
            remaining += haversineMeters(
                pts[i].latitude,
                pts[i].longitude,
                pts[i + 1].latitude,
                pts[i + 1].longitude,
            )
        }

        return BreadcrumbStatus(
            nearestPointIndex = nearestVertex,
            distanceFromRouteMeters = bestDist,
            isOffRoute = bestDist > OFF_ROUTE_THRESHOLD_METERS,
            remainingDistanceMeters = remaining,
            currentLatitude = currentLat,
            currentLongitude = currentLon,
        )
    }
}
