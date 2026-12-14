package com.endurain.endurain.wear

import android.content.Context
import android.util.Log
import com.endurain.endurain.watchlink.WatchProtocol
import com.google.android.gms.wearable.Asset
import com.google.android.gms.wearable.DataClient
import com.google.android.gms.wearable.DataMap
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import kotlinx.coroutines.tasks.await

/**
 * The Wearable Data Layer items [PhoneLink] reads and writes, so the outbox
 * and FIT sync logic runs on the JVM. Every call throws when Play Services fails.
 */
interface PhoneDataLayer {
    /** Publishes the legacy JSON handoff item of [sessionId], which the phone downloads. */
    suspend fun publishHandoff(
        sessionId: String,
        data: ByteArray,
    )

    suspend fun deleteHandoff(sessionId: String)

    /** Session ids of the legacy acknowledgement items the phone left. */
    suspend fun acknowledgedSessionIds(): List<String>

    /** The auto-pause choice in the settings item the phone last published, or null when there is none. */
    suspend fun autoPauseEnabled(): Boolean?

    /** Publishes a binary Garmin FIT file and metadata at `/endurain/fit_handoff/<hex>`. */
    suspend fun publishFitHandoff(
        entry: WorkoutHistoryEntry,
        fitBytes: ByteArray,
    ) {}

    suspend fun deleteFitHandoff(sessionId: String) {}

    /** Session ids of `/endurain/fit_ack/<hex>` items left by the phone. */
    suspend fun acknowledgedFitSessionIds(): List<String> = emptyList()

    /** Publishes one daily passive health batch JSON at `/endurain/health_handoff/<hex>`. */
    suspend fun publishHealthHandoff(
        dayKey: String,
        jsonBytes: ByteArray,
    ) {}

    suspend fun deleteHealthHandoff(dayKey: String) {}

    /** Day keys of `/endurain/health_ack/<hex>` items left by the phone. */
    suspend fun acknowledgedHealthDayKeys(): List<String> = emptyList()

    /** Full settings payload from `/endurain/settings`. */
    suspend fun watchSettings(): SyncedWatchSettings? =
        autoPauseEnabled()?.let { SyncedWatchSettings(autoPauseEnabled = it) }

    /** Synced breadcrumb routes at `/endurain/route/<hex>` as `(routeId, jsonBytes)` pairs. */
    suspend fun pullRoutes(): List<Pair<String, ByteArray>> = emptyList()
}

/**
 * The auto-pause choice of a settings item, or null when it has none or is
 * from a newer phone app.
 */
fun DataMap.autoPauseEnabled(): Boolean? = readWatchSettings()?.autoPauseEnabled

/** Reads all supported watch settings from a `/endurain/settings` [DataMap]. */
fun DataMap.readWatchSettings(): SyncedWatchSettings? {
    val version = if (containsKey(WatchProtocol.KEY_VERSION)) getInt(WatchProtocol.KEY_VERSION) else null
    if (!WatchProtocol.isSupportedVersion(version)) return null
    val autoPause =
        if (containsKey(WatchProtocol.KEY_AUTO_PAUSE_ENABLED)) {
            getBoolean(WatchProtocol.KEY_AUTO_PAUSE_ENABLED)
        } else {
            null
        }
    val maxHr = if (containsKey(WatchProtocol.KEY_MAX_HR)) getInt(WatchProtocol.KEY_MAX_HR) else null
    val restingHr = if (containsKey(WatchProtocol.KEY_RESTING_HR)) getInt(WatchProtocol.KEY_RESTING_HR) else null
    val directUrl = getString(WatchProtocol.KEY_DIRECT_UPLOAD_URL)?.takeIf { it.isNotBlank() }
    val directApiKey = getString(WatchProtocol.KEY_DIRECT_UPLOAD_API_KEY)?.takeIf { it.isNotBlank() }
    val passiveHealth =
        if (containsKey(WatchProtocol.KEY_PASSIVE_HEALTH_ENABLED)) {
            getBoolean(WatchProtocol.KEY_PASSIVE_HEALTH_ENABLED)
        } else {
            null
        }
    if (
        autoPause == null &&
        maxHr == null &&
        restingHr == null &&
        directUrl == null &&
        directApiKey == null &&
        passiveHealth == null
    ) {
        return null
    }
    return SyncedWatchSettings(
        autoPauseEnabled = autoPause,
        maxHr = maxHr,
        restingHr = restingHr,
        directUploadUrl = directUrl,
        directUploadApiKey = directApiKey,
        passiveHealthEnabled = passiveHealth,
    )
}

class WearablePhoneDataLayer(context: Context) : PhoneDataLayer {
    private val dataClient by lazy { Wearable.getDataClient(context.applicationContext) }

    override suspend fun publishHandoff(
        sessionId: String,
        data: ByteArray,
    ) {
        val request =
            PutDataMapRequest.create(WatchProtocol.handoffPath(sessionId)).apply {
                dataMap.putString(WatchProtocol.KEY_SESSION_ID, sessionId)
                dataMap.putInt(WatchProtocol.KEY_VERSION, WatchProtocol.PAYLOAD_VERSION)
                dataMap.putAsset(WatchProtocol.KEY_PAYLOAD, Asset.createFromBytes(data))
            }
        dataClient.putDataItem(request.asPutDataRequest().setUrgent()).await()
    }

    override suspend fun deleteHandoff(sessionId: String) {
        dataClient.deleteDataItems(WatchProtocol.dataLayerUri(WatchProtocol.handoffPath(sessionId))).await()
    }

    override suspend fun publishFitHandoff(
        entry: WorkoutHistoryEntry,
        fitBytes: ByteArray,
    ) {
        val request =
            PutDataMapRequest.create(WatchProtocol.fitHandoffPath(entry.sessionId)).apply {
                dataMap.putInt(WatchProtocol.KEY_VERSION, WatchProtocol.PAYLOAD_VERSION)
                dataMap.putString(WatchProtocol.KEY_FIT_SESSION_ID, entry.sessionId)
                dataMap.putString(WatchProtocol.KEY_ACTIVITY_TYPE, entry.sport.apiValue)
                dataMap.putString(WatchProtocol.KEY_STARTED_AT, WatchProtocol.timestamp(entry.startedAtMillis))
                dataMap.putString(WatchProtocol.KEY_ENDED_AT, WatchProtocol.timestamp(entry.endedAtMillis))
                dataMap.putInt(WatchProtocol.KEY_ELAPSED_SECONDS, (entry.elapsedMillis / 1000L).toInt())
                dataMap.putDouble(WatchProtocol.KEY_DISTANCE_METERS, entry.distanceMeters ?: 0.0)
                dataMap.putInt(WatchProtocol.KEY_POINT_COUNT, entry.pointCount)
                dataMap.putAsset(WatchProtocol.FIT_ASSET_KEY, Asset.createFromBytes(fitBytes))
            }
        dataClient.putDataItem(request.asPutDataRequest().setUrgent()).await()
    }

    override suspend fun deleteFitHandoff(sessionId: String) {
        dataClient.deleteDataItems(WatchProtocol.dataLayerUri(WatchProtocol.fitHandoffPath(sessionId))).await()
    }

    override suspend fun publishHealthHandoff(
        dayKey: String,
        jsonBytes: ByteArray,
    ) {
        val request =
            PutDataMapRequest.create(WatchProtocol.healthHandoffPath(dayKey)).apply {
                dataMap.putInt(WatchProtocol.KEY_VERSION, WatchProtocol.PAYLOAD_VERSION)
                dataMap.putString(WatchProtocol.KEY_HEALTH_DAY, dayKey)
                // Always include a fresh timestamp so re-syncing the same day pushes a DataEvent.
                dataMap.putLong("updated_at_ms", System.currentTimeMillis())
                dataMap.putAsset(WatchProtocol.HEALTH_ASSET_KEY, Asset.createFromBytes(jsonBytes))
            }
        dataClient.putDataItem(request.asPutDataRequest().setUrgent()).await()
    }

    override suspend fun deleteHealthHandoff(dayKey: String) {
        dataClient.deleteDataItems(WatchProtocol.dataLayerUri(WatchProtocol.healthHandoffPath(dayKey))).await()
    }

    override suspend fun autoPauseEnabled(): Boolean? = watchSettings()?.autoPauseEnabled

    override suspend fun watchSettings(): SyncedWatchSettings? {
        val uri = WatchProtocol.dataLayerUri(WatchProtocol.SETTINGS_PATH)
        val buffer = dataClient.getDataItems(uri).await()
        return try {
            buffer.firstOrNull()?.let { DataMapItem.fromDataItem(it).dataMap.readWatchSettings() }
        } finally {
            buffer.release()
        }
    }

    override suspend fun acknowledgedSessionIds(): List<String> {
        val uri = WatchProtocol.dataLayerUri(WatchProtocol.ACK_PATH_PREFIX)
        val buffer = dataClient.getDataItems(uri, DataClient.FILTER_PREFIX).await()
        return try {
            AcknowledgementReader.sessionIds(buffer.map { it.uri.path })
        } finally {
            buffer.release()
        }
    }

    override suspend fun acknowledgedFitSessionIds(): List<String> {
        val uri = WatchProtocol.dataLayerUri(WatchProtocol.FIT_ACK_PATH_PREFIX)
        val buffer = dataClient.getDataItems(uri, DataClient.FILTER_PREFIX).await()
        return try {
            buffer.mapNotNull { WatchProtocol.sessionIdFromFitAckPath(it.uri.path) }
        } finally {
            buffer.release()
        }
    }

    override suspend fun acknowledgedHealthDayKeys(): List<String> {
        val uri = WatchProtocol.dataLayerUri(WatchProtocol.HEALTH_ACK_PATH_PREFIX)
        val buffer = dataClient.getDataItems(uri, DataClient.FILTER_PREFIX).await()
        return try {
            buffer.mapNotNull { WatchProtocol.dayKeyFromHealthAckPath(it.uri.path) }
        } finally {
            buffer.release()
        }
    }

    override suspend fun pullRoutes(): List<Pair<String, ByteArray>> {
        val uri = WatchProtocol.dataLayerUri(WatchProtocol.ROUTE_PATH_PREFIX)
        val buffer = dataClient.getDataItems(uri, DataClient.FILTER_PREFIX).await()
        val frozen =
            try {
                buffer.map { it.freeze() }
            } finally {
                buffer.release()
            }
        val routes = mutableListOf<Pair<String, ByteArray>>()
        for (item in frozen) {
            val routeId = WatchProtocol.routeIdFromPath(item.uri.path) ?: continue
            val dataMap = DataMapItem.fromDataItem(item).dataMap
            val asset = dataMap.getAsset(WatchProtocol.ROUTE_ASSET_KEY) ?: continue
            try {
                val fd = dataClient.getFdForAsset(asset).await()
                val bytes = fd.inputStream.use { WatchProtocol.readCapped(it) }
                if (bytes != null) routes += routeId to bytes
            } catch (error: Exception) {
                Log.w(TAG, "Could not read route asset $routeId", error)
            }
        }
        return routes
    }
}
