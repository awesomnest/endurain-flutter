package com.endurain.endurain.wear

import com.endurain.endurain.watchlink.HandoffFileStore
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException

/** One GPS coordinate along a synced navigation route. */
data class RoutePoint(
    val latitude: Double,
    val longitude: Double,
)

/** A breadcrumb route synced from the phone at `/endurain/route/<hex>`. */
data class WatchRoute(
    val id: String,
    val name: String,
    val points: List<RoutePoint>,
)

/**
 * Durable store for GPX breadcrumb routes synced from the phone app.
 *
 * Each route is stored as `<hex(routeId)>.json` under [directory] containing
 * `{"id", "name", "points": [[lat, lon], ...]}`.
 */
class WatchRouteStore(val directory: File) {
    private val mutableRoutes = MutableStateFlow(loadAll())
    val routes: StateFlow<List<WatchRoute>> = mutableRoutes.asStateFlow()

    @Synchronized
    fun save(
        routeId: String,
        jsonBytes: ByteArray,
    ): WatchRoute? {
        val parsed = parseRoute(jsonBytes, fallbackId = routeId) ?: return null
        val encoded = HandoffFileStore.encode(parsed.id)
        try {
            if (!directory.mkdirs() && !directory.isDirectory) return null
            val target = File(directory, "$encoded.json")
            val tmp = File(directory, "$encoded.json.tmp")
            tmp.writeBytes(jsonBytes)
            if (!tmp.renameTo(target)) {
                tmp.delete()
                return null
            }
            mutableRoutes.value = loadAll()
            return parsed
        } catch (_: IOException) {
            return null
        }
    }

    @Synchronized
    fun delete(routeId: String) {
        val encoded = HandoffFileStore.encode(routeId)
        File(directory, "$encoded.json").delete()
        mutableRoutes.value = loadAll()
    }

    @Synchronized
    fun list(): List<WatchRoute> {
        val loaded = loadAll()
        mutableRoutes.value = loaded
        return loaded
    }

    @Synchronized
    fun get(routeId: String): WatchRoute? {
        val encoded = HandoffFileStore.encode(routeId)
        val file = File(directory, "$encoded.json")
        if (!file.isFile) return null
        return try {
            parseRoute(file.readBytes(), fallbackId = routeId)
        } catch (_: IOException) {
            null
        }
    }

    private fun loadAll(): List<WatchRoute> {
        val files = directory.listFiles { file -> file.isFile && file.name.endsWith(".json") } ?: return emptyList()
        return files
            .sortedByDescending { it.lastModified() }
            .mapNotNull { file ->
                val fallbackId = HandoffFileStore.decode(file.name.removeSuffix(".json"))
                try {
                    parseRoute(file.readBytes(), fallbackId = fallbackId)
                } catch (_: IOException) {
                    null
                }
            }
    }

    companion object {
        fun parseRoute(
            jsonBytes: ByteArray,
            fallbackId: String? = null,
        ): WatchRoute? {
            return try {
                val obj = JSONObject(jsonBytes.toString(Charsets.UTF_8))
                val id = obj.optString("id", "").ifBlank { fallbackId ?: "" }
                if (id.isEmpty()) return null
                val name = obj.optString("name", "").ifBlank { id }
                val pointsArray = obj.optJSONArray("points") ?: return null
                val points =
                    buildList(pointsArray.length()) {
                        for (i in 0 until pointsArray.length()) {
                            val pair = pointsArray.optJSONArray(i) ?: continue
                            if (pair.length() < 2) continue
                            val lat = pair.optDouble(0, Double.NaN)
                            val lon = pair.optDouble(1, Double.NaN)
                            if (lat.isFinite() && lon.isFinite() && lat in -90.0..90.0 && lon in -180.0..180.0) {
                                add(RoutePoint(latitude = lat, longitude = lon))
                            }
                        }
                    }
                if (points.size < 2) return null
                WatchRoute(id = id, name = name, points = points)
            } catch (_: JSONException) {
                null
            }
        }
    }
}
