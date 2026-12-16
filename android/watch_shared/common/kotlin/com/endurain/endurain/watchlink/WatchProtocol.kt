package com.endurain.endurain.watchlink

import android.net.Uri
import java.io.InputStream
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException

/**
 * Wire contract between the Endurain phone app and its Wear OS app.
 *
 * Compiled into both apps. The watch publishes each finished session as a
 * Wearable Data Layer item at [handoffPath] whose [KEY_PAYLOAD] asset is
 * exactly the envelope the Dart `WatchSessionHandoff.fromJson` reads. Once
 * Dart has stored the activity, the phone publishes an item at [ackPath];
 * the watch then deletes its copy and its handoff item, and the phone drops
 * the acknowledgement when it sees the handoff item deleted.
 *
 * The phone also keeps one item at [SETTINGS_PATH] with its auto-pause
 * settings ([KEY_AUTO_PAUSE_ENABLED], [KEY_AUTO_PAUSE_DELAY_SECONDS]); the
 * watch reads the latest one.
 */
object WatchProtocol {
    /** Mirrors `WatchSessionHandoff.currentPayloadVersion` in Dart. */
    const val PAYLOAD_VERSION = 1

    /** Mirrors the Dart `WatchSource.wearOs` name. */
    const val SOURCE = "wearOs"

    /** Mirrors `ActiveActivitySession.currentSchemaVersion` in Dart. */
    const val SESSION_SCHEMA_VERSION = 3

    const val HANDOFF_PATH_PREFIX = "/endurain/handoff/"
    const val ACK_PATH_PREFIX = "/endurain/ack/"
    const val SETTINGS_PATH = "/endurain/settings"
    const val WATCH_INFO_PATH = "/endurain/watch_info"
    const val WEAR_APK_CHANNEL_PATH = "/endurain/channel/wear_apk"

    const val FIT_HANDOFF_PATH_PREFIX = "/endurain/fit_handoff"
    const val FIT_ACK_PATH_PREFIX = "/endurain/fit_ack"
    const val HEALTH_HANDOFF_PATH_PREFIX = "/endurain/health_handoff"
    const val HEALTH_ACK_PATH_PREFIX = "/endurain/health_ack"
    const val ROUTE_PATH_PREFIX = "/endurain/route"
    const val FIT_ASSET_KEY = "fit_bytes"
    const val HEALTH_ASSET_KEY = "health_json"
    const val ROUTE_ASSET_KEY = "route_json"

    const val KEY_SESSION_ID = "sessionId"
    const val KEY_VERSION = "version"
    const val KEY_PAYLOAD = "payload"
    const val KEY_HEALTH_DAY = "day_key"

    /** Keys carried on [WATCH_INFO_PATH] Data Layer items published by the watch. */
    const val KEY_WATCH_VERSION_NAME = "appVersionName"
    const val KEY_WATCH_VERSION_CODE = "appVersionCode"
    const val KEY_WATCH_CAN_INSTALL_PACKAGES = "canInstallPackages"
    const val KEY_WATCH_INSTALL_STATE = "installState"
    const val KEY_WATCH_INSTALL_MESSAGE = "installMessage"
    const val KEY_WATCH_UPDATED_AT_MS = "updatedAtMs"

    /** Values for [KEY_WATCH_INSTALL_STATE]. */
    const val INSTALL_STATE_IDLE = "idle"
    const val INSTALL_STATE_RECEIVING = "receiving"
    const val INSTALL_STATE_PENDING_CONFIRM = "pending_confirm"
    const val INSTALL_STATE_INSTALLED = "installed"
    const val INSTALL_STATE_PERMISSION_REQUIRED = "permission_required"
    const val INSTALL_STATE_FAILED = "failed"

    /** Offset added to the Flutter build number in `android/wear/build.gradle.kts`. */
    const val WEAR_VERSION_CODE_OFFSET = 1_000_000L

    /** Largest Wear OS APK accepted over [WEAR_APK_CHANNEL_PATH]. */
    const val MAX_WEAR_APK_BYTES = 128L * 1024L * 1024L

    /** Metadata keys carried on `/endurain/fit_handoff/<hex>` Data Layer items. */
    const val KEY_FIT_SESSION_ID = "session_id"
    const val KEY_ACTIVITY_TYPE = "activity_type"
    const val KEY_STARTED_AT = "started_at"
    const val KEY_ENDED_AT = "ended_at"
    const val KEY_ELAPSED_SECONDS = "elapsed_seconds"
    const val KEY_DISTANCE_METERS = "distance_meters"
    const val KEY_POINT_COUNT = "point_count"

    /** Mirror the Dart `WatchTransportChannelContract` argument names. */
    const val KEY_AUTO_PAUSE_ENABLED = "autoPauseEnabled"
    const val KEY_AUTO_PAUSE_DELAY_SECONDS = "autoPauseDelaySeconds"
    const val KEY_MAX_HR = "maxHr"
    const val KEY_RESTING_HR = "restingHr"
    const val KEY_DIRECT_UPLOAD_URL = "directUploadUrl"
    const val KEY_DIRECT_UPLOAD_API_KEY = "directUploadApiKey"
    const val KEY_PASSIVE_HEALTH_ENABLED = "passiveHealthEnabled"

    /** The shortest auto-pause delay a settings payload may carry, as `WatchProtocol.swift` checks. */
    const val MIN_AUTO_PAUSE_DELAY_SECONDS = 1

    /** The Dart `AutoPauseSettingsRepository.defaultDelaySeconds`. */
    const val DEFAULT_AUTO_PAUSE_DELAY_SECONDS = 5

    /** `PutDataRequest.WEAR_URI_SCHEME`, spelled out so the build without Play Services compiles too. */
    private const val DATA_LAYER_SCHEME = "wear"

    /**
     * The largest handoff payload read into memory. A real session (hours of
     * one-second GPS fixes) is a few MB, so anything beyond this is corrupt or
     * hostile and is dropped instead of exhausting the heap.
     */
    const val MAX_PAYLOAD_BYTES = 32 * 1024 * 1024

    /** Capability the watch app advertises (`res/values/wear.xml`). */
    const val WEAR_APP_CAPABILITY = "endurain_wear_app"

    fun handoffPath(sessionId: String): String =
        HANDOFF_PATH_PREFIX + HandoffFileStore.encode(sessionId)

    fun ackPath(sessionId: String): String =
        ACK_PATH_PREFIX + HandoffFileStore.encode(sessionId)

    fun fitHandoffPath(sessionId: String): String =
        "$FIT_HANDOFF_PATH_PREFIX/${HandoffFileStore.encode(sessionId)}"

    fun fitAckPath(sessionId: String): String =
        "$FIT_ACK_PATH_PREFIX/${HandoffFileStore.encode(sessionId)}"

    fun healthHandoffPath(dayKey: String): String =
        "$HEALTH_HANDOFF_PATH_PREFIX/${HandoffFileStore.encode(dayKey)}"

    fun healthAckPath(dayKey: String): String =
        "$HEALTH_ACK_PATH_PREFIX/${HandoffFileStore.encode(dayKey)}"

    fun routePath(routeId: String): String =
        "$ROUTE_PATH_PREFIX/${HandoffFileStore.encode(routeId)}"

    fun sessionIdFromFitAckPath(path: String?): String? =
        sessionIdFromPath(path, "$FIT_ACK_PATH_PREFIX/")

    fun dayKeyFromHealthHandoffPath(path: String?): String? =
        sessionIdFromPath(path, "$HEALTH_HANDOFF_PATH_PREFIX/")

    fun dayKeyFromHealthAckPath(path: String?): String? =
        sessionIdFromPath(path, "$HEALTH_ACK_PATH_PREFIX/")

    fun routeIdFromPath(path: String?): String? =
        sessionIdFromPath(path, "$ROUTE_PATH_PREFIX/")

    /** The Data Layer URI of an item at [path], for `getDataItems` and `deleteDataItems`. */
    fun dataLayerUri(path: String): Uri = Uri.Builder().scheme(DATA_LAYER_SCHEME).path(path).build()

    /**
     * Whether a receiver can process an item written with [version], null
     * when the item carries none. Older versions stay readable, and so does a
     * missing one (written before items carried it); a newer one comes from
     * an app this build does not understand yet, so it is neither processed
     * nor acknowledged. Dart and Swift apply the same rule.
     */
    fun isSupportedVersion(version: Int?): Boolean = version == null || version <= PAYLOAD_VERSION

    /**
     * Reads [stream] fully, or returns null once it holds more than
     * [maxBytes], without ever buffering more than that.
     */
    fun readCapped(stream: InputStream, maxBytes: Int = MAX_PAYLOAD_BYTES): ByteArray? {
        val buffer = java.io.ByteArrayOutputStream()
        val chunk = ByteArray(8192)
        while (true) {
            val read = stream.read(chunk)
            if (read < 0) return buffer.toByteArray()
            if (buffer.size() + read > maxBytes) return null
            buffer.write(chunk, 0, read)
        }
    }

    /** The session id a handoff or acknowledgement path names, or null. */
    fun sessionIdFromPath(path: String?, prefix: String): String? {
        if (path == null || !path.startsWith(prefix)) return null
        return HandoffFileStore.decode(path.removePrefix(prefix))
    }

    /** UTC ISO-8601 with milliseconds, the format the Dart models write. */
    fun timestamp(epochMillis: Long): String =
        isoFormatter.format(Instant.ofEpochMilli(epochMillis))

    fun parseTimestamp(value: String): Long? =
        try {
            Instant.parse(value).toEpochMilli()
        } catch (_: DateTimeParseException) {
            null
        }

    /**
     * Recovers the Flutter build number from a Wear OS [versionCode] offset by
     * [WEAR_VERSION_CODE_OFFSET] (`android/wear/build.gradle.kts`).
     */
    fun wearBuildNumber(versionCode: Long): Int? =
        when {
            versionCode > WEAR_VERSION_CODE_OFFSET -> (versionCode - WEAR_VERSION_CODE_OFFSET).toInt()
            versionCode > 0L -> versionCode.toInt()
            else -> null
        }

    /**
     * Formats a Wear OS [versionName] and [versionCode] as `<versionName>+<build>`
     * so it compares directly with GitHub Release tags (`vX.Y.Z+BUILD`).
     */
    fun formatWatchVersionLabel(versionName: String?, versionCode: Long): String? {
        val trimmed = versionName?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        if ('+' in trimmed) return trimmed
        val build = wearBuildNumber(versionCode)
        return if (build != null) "$trimmed+$build" else trimmed
    }

    private val isoFormatter: DateTimeFormatter =
        DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(ZoneOffset.UTC)
}
