package com.endurain.endurain.wear

import android.content.Context
import androidx.core.content.edit
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** Persistent store for external BLE sensors saved by the user on the watch. */
class BleSensorPreferences(context: Context) {
    private val preferences =
        context.applicationContext.getSharedPreferences(PREFERENCES_NAME, Context.MODE_PRIVATE)

    fun load(): List<SavedBleSensor> {
        val raw = preferences.getString(KEY_SENSORS, null) ?: return emptyList()
        return parseJson(raw)
    }

    fun save(sensor: SavedBleSensor): List<SavedBleSensor> {
        val updated = load().filterNot { it.address == sensor.address } + sensor
        write(updated)
        return updated
    }

    fun remove(address: String): List<SavedBleSensor> {
        val updated = load().filterNot { it.address == address }
        write(updated)
        return updated
    }

    private fun write(sensors: List<SavedBleSensor>) {
        preferences.edit { putString(KEY_SENSORS, toJson(sensors)) }
    }

    companion object {
        private const val PREFERENCES_NAME = "endurain_wear_ble_sensors"
        private const val KEY_SENSORS = "saved_sensors"

        internal fun toJson(sensors: List<SavedBleSensor>): String {
            val array = JSONArray()
            for (sensor in sensors) {
                array.put(
                    JSONObject()
                        .put("address", sensor.address)
                        .put("name", sensor.name)
                        .put("type", sensor.type.key),
                )
            }
            return array.toString()
        }

        internal fun parseJson(raw: String): List<SavedBleSensor> =
            try {
                val array = JSONArray(raw)
                buildList {
                    for (i in 0 until array.length()) {
                        val obj = array.optJSONObject(i) ?: continue
                        val address = obj.optString("address", "")
                        val name = obj.optString("name", "")
                        val type = BleSensorType.fromKey(obj.optString("type", ""))
                        if (address.isNotEmpty() && type != null) {
                            add(SavedBleSensor(address = address, name = name.ifBlank { address }, type = type))
                        }
                    }
                }
            } catch (_: JSONException) {
                emptyList()
            }
    }
}
