package com.endurain.endurain.watch

import android.content.Context
import android.util.Log
import com.endurain.endurain.watchlink.HandoffFileStore
import com.endurain.endurain.watchlink.WatchProtocol
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.Asset
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.DataClient
import com.google.android.gms.wearable.DataItem
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

/**
 * [WatchLink] over the Wearable Data Layer.
 *
 * The watch publishes each session as a data item with the envelope or binary
 * `.fit` payload as an asset. Data items are stored by Google Play Services
 * and synced whenever the devices connect, so a workout finished out of range
 * still arrives, and an item stays available until the watch deletes it after
 * the phone's acknowledgement.
 */
class DataLayerWatchLink(private val context: Context) : WatchLink {
    private val dataClient by lazy { Wearable.getDataClient(context) }
    private val nodeClient by lazy { Wearable.getNodeClient(context) }
    private val capabilityClient by lazy { Wearable.getCapabilityClient(context) }
    private var capabilityListener: CapabilityClient.OnCapabilityChangedListener? = null

    override fun linkStatus(): String =
        try {
            val known = await(capabilityClient.getCapability(WatchProtocol.WEAR_APP_CAPABILITY, CapabilityClient.FILTER_ALL))
            val reachable =
                await(capabilityClient.getCapability(WatchProtocol.WEAR_APP_CAPABILITY, CapabilityClient.FILTER_REACHABLE))
            val connected = await(nodeClient.connectedNodes)
            WatchLinkState.status(
                isAvailable = true,
                appNodesKnown = known.nodes.isNotEmpty(),
                appNodeReachable = reachable.nodes.isNotEmpty(),
                anyNodeConnected = connected.isNotEmpty(),
            )
        } catch (error: Exception) {
            // ApiException: the Wearable API is missing on this phone (no
            // Play Services, or no Wear OS companion app installed).
            if (unwrap(error) !is ApiException) {
                Log.w(TAG, "Could not read the watch link state", error)
            }
            WatchLinkState.status(
                isAvailable = false,
                appNodesKnown = false,
                appNodeReachable = false,
                anyNodeConnected = false,
            )
        }

    override fun pullPendingHandoffs(inbox: HandoffFileStore) {
        val acknowledged =
            items(WatchProtocol.ACK_PATH_PREFIX)
                .mapNotNull { WatchProtocol.sessionIdFromPath(it.uri.path, WatchProtocol.ACK_PATH_PREFIX) }
                .toSet()
        for (item in items(WatchProtocol.HANDOFF_PATH_PREFIX)) {
            val sessionId = WatchProtocol.sessionIdFromPath(item.uri.path, WatchProtocol.HANDOFF_PATH_PREFIX)
            if (sessionId == null || sessionId in acknowledged || inbox.entry(sessionId) != null) {
                continue
            }
            storeHandoff(context, item, inbox)
        }
    }

    override fun acknowledge(sessionId: String) {
        val request =
            PutDataMapRequest.create(WatchProtocol.ackPath(sessionId)).apply {
                dataMap.putString(WatchProtocol.KEY_SESSION_ID, sessionId)
                dataMap.putInt(WatchProtocol.KEY_VERSION, WatchProtocol.PAYLOAD_VERSION)
            }
        // Stored locally by Play Services right away and synced when the
        // watch connects, so it survives the app closing in between.
        await(dataClient.putDataItem(request.asPutDataRequest().setUrgent()))
    }

    override fun pullPendingFitHandoffs(fitInbox: WatchFitInbox) {
        val acknowledged =
            items(WatchFitProtocol.FIT_ACK_PATH_PREFIX)
                .mapNotNull { WatchProtocol.sessionIdFromFitAckPath(it.uri.path) }
                .toSet()
        for (item in items(WatchFitProtocol.FIT_HANDOFF_PATH_PREFIX)) {
            val sessionId =
                WatchProtocol.sessionIdFromPath(item.uri.path, WatchFitProtocol.FIT_HANDOFF_PATH_PREFIX)
            if (sessionId == null || sessionId in acknowledged || fitInbox.has(sessionId)) {
                continue
            }
            storeFitHandoff(context, item, fitInbox)
        }
    }

    override fun acknowledgeFit(sessionId: String) {
        val request =
            PutDataMapRequest.create(WatchProtocol.fitAckPath(sessionId)).apply {
                dataMap.putString(WatchProtocol.KEY_FIT_SESSION_ID, sessionId)
                dataMap.putString(WatchProtocol.KEY_SESSION_ID, sessionId)
                dataMap.putInt(WatchProtocol.KEY_VERSION, WatchProtocol.PAYLOAD_VERSION)
            }
        await(dataClient.putDataItem(request.asPutDataRequest().setUrgent()))
    }

    override fun pullPendingHealthHandoffs(healthInbox: HandoffFileStore) {
        for (item in items(WatchProtocol.HEALTH_HANDOFF_PATH_PREFIX)) {
            val dayKey = WatchProtocol.dayKeyFromHealthHandoffPath(item.uri.path) ?: continue
            if (healthInbox.entry(dayKey) != null) continue
            storeHealthHandoff(context, item, healthInbox)
        }
    }

    override fun acknowledgeHealth(dayKey: String) {
        val request =
            PutDataMapRequest.create(WatchProtocol.healthAckPath(dayKey)).apply {
                dataMap.putString(WatchProtocol.KEY_HEALTH_DAY, dayKey)
                dataMap.putLong("acked_at_ms", System.currentTimeMillis())
                dataMap.putInt(WatchProtocol.KEY_VERSION, WatchProtocol.PAYLOAD_VERSION)
            }
        await(dataClient.putDataItem(request.asPutDataRequest().setUrgent()))
    }

    override fun publishSettings(settings: WatchSettings) {
        val request =
            PutDataMapRequest.create(WatchProtocol.SETTINGS_PATH).apply {
                dataMap.putInt(WatchProtocol.KEY_VERSION, WatchProtocol.PAYLOAD_VERSION)
                dataMap.putBoolean(WatchProtocol.KEY_AUTO_PAUSE_ENABLED, settings.autoPauseEnabled)
                dataMap.putInt(WatchProtocol.KEY_AUTO_PAUSE_DELAY_SECONDS, settings.autoPauseDelaySeconds)
                dataMap.putBoolean(WatchProtocol.KEY_PASSIVE_HEALTH_ENABLED, settings.passiveHealthEnabled)
                settings.maxHr?.let { dataMap.putInt(WatchProtocol.KEY_MAX_HR, it) }
                settings.restingHr?.let { dataMap.putInt(WatchProtocol.KEY_RESTING_HR, it) }
                settings.directUploadUrl?.takeIf { it.isNotBlank() }?.let {
                    dataMap.putString(WatchProtocol.KEY_DIRECT_UPLOAD_URL, it)
                }
                settings.directUploadApiKey?.takeIf { it.isNotBlank() }?.let {
                    dataMap.putString(WatchProtocol.KEY_DIRECT_UPLOAD_API_KEY, it)
                }
            }
        // An unchanged item is not synced again, so publishing at every launch is cheap.
        await(dataClient.putDataItem(request.asPutDataRequest().setUrgent()))
    }

    override fun pushRoute(routeId: String, routeJson: ByteArray) {
        val request =
            PutDataMapRequest.create(WatchProtocol.routePath(routeId)).apply {
                dataMap.putInt(WatchProtocol.KEY_VERSION, WatchProtocol.PAYLOAD_VERSION)
                dataMap.putString(WatchFitProtocol.KEY_ROUTE_ID, routeId)
                dataMap.putAsset(WatchProtocol.ROUTE_ASSET_KEY, Asset.createFromBytes(routeJson))
            }
        await(dataClient.putDataItem(request.asPutDataRequest().setUrgent()))
    }

    override fun deleteRoute(routeId: String) {
        val uri = WatchProtocol.dataLayerUri(WatchProtocol.routePath(routeId))
        await(dataClient.deleteDataItems(uri))
    }

    override fun watchInfo(): WatchDeviceInfo? =
        try {
            WearApkStreamer.readWatchInfo(dataClient)
        } catch (error: Exception) {
            if (unwrap(error) !is ApiException) {
                Log.w(TAG, "Could not read watch info item", error)
            }
            null
        }

    override fun pushWearApk(
        apkFile: java.io.File,
        onProgress: (Double) -> Unit,
    ) {
        WearApkStreamer.streamWearApk(context, apkFile, onProgress)
    }

    override fun startObserving(onLinkStatusChanged: (String) -> Unit) {
        stopObserving()
        val listener =
            CapabilityClient.OnCapabilityChangedListener {
                Thread { onLinkStatusChanged(linkStatus()) }.start()
            }
        capabilityListener = listener
        capabilityClient.addListener(listener, WatchProtocol.WEAR_APP_CAPABILITY)
    }

    override fun stopObserving() {
        capabilityListener?.let { capabilityClient.removeListener(it) }
        capabilityListener = null
    }

    private fun items(prefix: String): List<DataItem> {
        val buffer = await(dataClient.getDataItems(WatchProtocol.dataLayerUri(prefix), DataClient.FILTER_PREFIX))
        return try {
            buffer.map { it.freeze() }
        } finally {
            buffer.release()
        }
    }

    companion object {
        private const val TAG = "EndurainWatch"
        private const val TIMEOUT_SECONDS = 10L

        /**
         * Downloads the envelope asset of a handoff [item] into [inbox].
         * Returns false when the item carries no usable session.
         */
        fun storeHandoff(context: Context, item: DataItem, inbox: HandoffFileStore): Boolean {
            val sessionId = WatchProtocol.sessionIdFromPath(item.uri.path, WatchProtocol.HANDOFF_PATH_PREFIX) ?: return false
            val dataMap = DataMapItem.fromDataItem(item).dataMap
            val version = if (dataMap.containsKey(WatchProtocol.KEY_VERSION)) dataMap.getInt(WatchProtocol.KEY_VERSION) else null
            if (!WatchProtocol.isSupportedVersion(version)) {
                // Left in the Data Layer, unacknowledged, for an app version that understands it.
                Log.w(TAG, "Ignoring a session with unsupported version $version")
                return false
            }
            val asset = dataMap.getAsset(WatchProtocol.KEY_PAYLOAD) ?: return false
            return try {
                val response = await(Wearable.getDataClient(context).getFdForAsset(asset))
                val bytes = response.inputStream.use { WatchProtocol.readCapped(it) }
                if (bytes == null) {
                    Log.w(TAG, "Dropping a session larger than ${WatchProtocol.MAX_PAYLOAD_BYTES} bytes")
                    return false
                }
                inbox.save(bytes, sessionId)
                true
            } catch (error: Exception) {
                Log.w(TAG, "Could not store a session from the watch", error)
                false
            }
        }

        /**
         * Downloads the binary `.fit` asset and summary metadata of a handoff
         * [item] into [fitInbox]. Returns false when the item carries no usable
         * FIT session.
         */
        fun storeFitHandoff(context: Context, item: DataItem, fitInbox: WatchFitInbox): Boolean {
            val pathSessionId =
                WatchProtocol.sessionIdFromPath(item.uri.path, WatchFitProtocol.FIT_HANDOFF_PATH_PREFIX)
                    ?: return false
            val dataMap = DataMapItem.fromDataItem(item).dataMap
            val version = if (dataMap.containsKey(WatchProtocol.KEY_VERSION)) dataMap.getInt(WatchProtocol.KEY_VERSION) else null
            if (!WatchProtocol.isSupportedVersion(version)) {
                Log.w(TAG, "Ignoring a FIT session with unsupported version $version")
                return false
            }
            val asset = dataMap.getAsset(WatchProtocol.FIT_ASSET_KEY) ?: return false
            val sessionId =
                dataMap.getString(WatchProtocol.KEY_FIT_SESSION_ID)?.takeIf { it.isNotEmpty() }
                    ?: pathSessionId
            val startedAt =
                dataMap.getString(WatchProtocol.KEY_STARTED_AT)?.takeIf { it.isNotEmpty() }
                    ?: return false
            val endedAt =
                dataMap.getString(WatchProtocol.KEY_ENDED_AT)?.takeIf { it.isNotEmpty() }
                    ?: startedAt
            val metadata =
                WatchFitMetadata(
                    sessionId = sessionId,
                    activityType =
                        dataMap.getString(WatchProtocol.KEY_ACTIVITY_TYPE)?.takeIf { it.isNotEmpty() }
                            ?: "other",
                    startedAt = startedAt,
                    endedAt = endedAt,
                    elapsedSeconds = dataMap.getInt(WatchProtocol.KEY_ELAPSED_SECONDS, 0),
                    distanceMeters = dataMap.getDouble(WatchProtocol.KEY_DISTANCE_METERS, 0.0),
                    pointCount = dataMap.getInt(WatchProtocol.KEY_POINT_COUNT, 0),
                )
            return try {
                val response = await(Wearable.getDataClient(context).getFdForAsset(asset))
                val bytes = response.inputStream.use { WatchProtocol.readCapped(it) }
                if (bytes == null || bytes.isEmpty()) {
                    Log.w(TAG, "Dropping an empty or oversize FIT session")
                    return false
                }
                fitInbox.save(metadata, bytes)
                true
            } catch (error: Exception) {
                Log.w(TAG, "Could not store a FIT session from the watch", error)
                false
            }
        }

        /**
         * Downloads the JSON asset of a daily passive health handoff [item] into [healthInbox].
         */
        fun storeHealthHandoff(context: Context, item: DataItem, healthInbox: HandoffFileStore): Boolean {
            val dayKey = WatchProtocol.dayKeyFromHealthHandoffPath(item.uri.path) ?: return false
            val dataMap = DataMapItem.fromDataItem(item).dataMap
            val version = if (dataMap.containsKey(WatchProtocol.KEY_VERSION)) dataMap.getInt(WatchProtocol.KEY_VERSION) else null
            if (!WatchProtocol.isSupportedVersion(version)) {
                Log.w(TAG, "Ignoring a health handoff with unsupported version $version")
                return false
            }
            val asset = dataMap.getAsset(WatchProtocol.HEALTH_ASSET_KEY) ?: return false
            return try {
                val response = await(Wearable.getDataClient(context).getFdForAsset(asset))
                val bytes = response.inputStream.use { WatchProtocol.readCapped(it) }
                if (bytes == null || bytes.isEmpty()) {
                    Log.w(TAG, "Dropping an empty or oversize health handoff for $dayKey")
                    return false
                }
                healthInbox.save(bytes, dayKey)
                true
            } catch (error: Exception) {
                Log.w(TAG, "Could not store a health handoff from the watch", error)
                false
            }
        }

        fun <T> await(task: com.google.android.gms.tasks.Task<T>): T = Tasks.await(task, TIMEOUT_SECONDS, TimeUnit.SECONDS)

        private fun unwrap(error: Throwable): Throwable =
            if (error is ExecutionException || error is TimeoutException) error.cause ?: error else error
    }
}
