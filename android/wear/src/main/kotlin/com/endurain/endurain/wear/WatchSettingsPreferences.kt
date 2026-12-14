package com.endurain.endurain.wear

import android.content.Context
import androidx.core.content.edit

/** Settings payload synced from the phone at `/endurain/settings`. */
data class SyncedWatchSettings(
    val autoPauseEnabled: Boolean? = null,
    val maxHr: Int? = null,
    val restingHr: Int? = null,
    val directUploadUrl: String? = null,
    val directUploadApiKey: String? = null,
    val passiveHealthEnabled: Boolean? = null,
)

/**
 * Where the watch keeps settings synced from the phone: auto-pause, HR zone
 * thresholds (`maxHr`/`restingHr`), optional direct Wi-Fi upload settings,
 * and 24/7 passive health tracking.
 */
interface WatchSettingsStore {
    /** Whether the phone has auto-pause on, or null while it never published its settings. */
    fun autoPauseEnabled(): Boolean?

    fun saveAutoPauseEnabled(enabled: Boolean)

    fun maxHr(): Int? = null

    fun restingHr(): Int? = null

    fun directUploadUrl(): String? = null

    fun directUploadApiKey(): String? = null

    fun passiveHealthEnabled(): Boolean = true

    fun savePassiveHealthEnabled(enabled: Boolean) {}

    fun saveSyncedSettings(settings: SyncedWatchSettings) {
        settings.autoPauseEnabled?.let(::saveAutoPauseEnabled)
        settings.passiveHealthEnabled?.let(::savePassiveHealthEnabled)
    }
}

/** The phone's settings, kept in shared preferences so a workout started out of range uses them. */
class WatchSettingsPreferences(context: Context) : WatchSettingsStore {
    private val preferences =
        context.applicationContext.getSharedPreferences(PREFERENCES_NAME, Context.MODE_PRIVATE)

    override fun autoPauseEnabled(): Boolean? {
        if (!preferences.contains(KEY_AUTO_PAUSE_ENABLED)) return null
        return preferences.getBoolean(KEY_AUTO_PAUSE_ENABLED, false)
    }

    override fun saveAutoPauseEnabled(enabled: Boolean) {
        preferences.edit { putBoolean(KEY_AUTO_PAUSE_ENABLED, enabled) }
    }

    override fun maxHr(): Int? =
        if (preferences.contains(KEY_MAX_HR)) preferences.getInt(KEY_MAX_HR, HrZoneCalculator.DEFAULT_MAX_HR) else null

    override fun restingHr(): Int? =
        if (preferences.contains(KEY_RESTING_HR)) {
            preferences.getInt(KEY_RESTING_HR, HrZoneCalculator.DEFAULT_RESTING_HR)
        } else {
            null
        }

    override fun directUploadUrl(): String? =
        preferences.getString(KEY_DIRECT_UPLOAD_URL, null)?.takeIf { it.isNotBlank() }

    override fun directUploadApiKey(): String? =
        preferences.getString(KEY_DIRECT_UPLOAD_API_KEY, null)?.takeIf { it.isNotBlank() }

    override fun passiveHealthEnabled(): Boolean =
        preferences.getBoolean(KEY_PASSIVE_HEALTH_ENABLED, true)

    override fun savePassiveHealthEnabled(enabled: Boolean) {
        preferences.edit { putBoolean(KEY_PASSIVE_HEALTH_ENABLED, enabled) }
    }

    override fun saveSyncedSettings(settings: SyncedWatchSettings) {
        preferences.edit {
            settings.autoPauseEnabled?.let { putBoolean(KEY_AUTO_PAUSE_ENABLED, it) }
            if (settings.maxHr != null) putInt(KEY_MAX_HR, settings.maxHr) else remove(KEY_MAX_HR)
            if (settings.restingHr != null) putInt(KEY_RESTING_HR, settings.restingHr) else remove(KEY_RESTING_HR)
            val url = settings.directUploadUrl?.takeIf { it.isNotBlank() }
            if (url != null) putString(KEY_DIRECT_UPLOAD_URL, url) else remove(KEY_DIRECT_UPLOAD_URL)
            val key = settings.directUploadApiKey?.takeIf { it.isNotBlank() }
            if (key != null) putString(KEY_DIRECT_UPLOAD_API_KEY, key) else remove(KEY_DIRECT_UPLOAD_API_KEY)
            settings.passiveHealthEnabled?.let { putBoolean(KEY_PASSIVE_HEALTH_ENABLED, it) }
        }
    }

    private companion object {
        const val PREFERENCES_NAME = "endurain_wear_phone_settings"
        const val KEY_AUTO_PAUSE_ENABLED = "auto_pause_enabled"
        const val KEY_MAX_HR = "max_hr"
        const val KEY_RESTING_HR = "resting_hr"
        const val KEY_DIRECT_UPLOAD_URL = "direct_upload_url"
        const val KEY_DIRECT_UPLOAD_API_KEY = "direct_upload_api_key"
        const val KEY_PASSIVE_HEALTH_ENABLED = "passive_health_enabled"
    }
}
