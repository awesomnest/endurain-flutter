package com.endurain.endurain.wear

import android.os.PowerManager
import android.util.Log
import com.endurain.endurain.watchlink.WatchProtocol
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.ChannelClient
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import java.util.concurrent.TimeUnit

/**
 * Receives the phone's items: legacy and FIT workout acknowledgements,
 * synced breadcrumb routes (`/endurain/route/<hex>`), settings (`/endurain/settings`),
 * and OTA Wear OS APK update streams (`/endurain/channel/wear_apk`).
 */
class PhoneListenerService : WearableListenerService() {
    override fun onDataChanged(dataEvents: DataEventBuffer) {
        val app = application as EndurainWearApplication
        for (event in dataEvents) {
            try {
                val item = event.dataItem
                val path = item.uri.path
                if (event.type == DataEvent.TYPE_DELETED) {
                    WatchProtocol.routeIdFromPath(path)?.let(app.routeStore::delete)
                    continue
                }
                if (event.type != DataEvent.TYPE_CHANGED) continue

                when {
                    path == WatchProtocol.SETTINGS_PATH -> {
                        DataMapItem.fromDataItem(item)
                            .dataMap
                            .readWatchSettings()
                            ?.let { settings ->
                                app.phoneSettings.saveSyncedSettings(settings)
                                app.passiveHealthManager.refreshPermissionsAndRegister()
                            }
                    }
                    WatchProtocol.sessionIdFromFitAckPath(path) != null -> {
                        WatchProtocol.sessionIdFromFitAckPath(path)?.let(app.phoneLink::fitAcknowledged)
                    }
                    WatchProtocol.dayKeyFromHealthAckPath(path) != null -> {
                        WatchProtocol.dayKeyFromHealthAckPath(path)?.let(app.phoneLink::healthAcknowledged)
                    }
                    WatchProtocol.routeIdFromPath(path) != null -> {
                        val routeId = WatchProtocol.routeIdFromPath(path) ?: continue
                        val asset = DataMapItem.fromDataItem(item).dataMap.getAsset(WatchProtocol.ROUTE_ASSET_KEY) ?: continue
                        val fd = Tasks.await(Wearable.getDataClient(this).getFdForAsset(asset), ASSET_TIMEOUT_SECONDS, TimeUnit.SECONDS)
                        val bytes = fd.inputStream.use { WatchProtocol.readCapped(it) }
                        if (bytes != null) app.routeStore.save(routeId, bytes)
                    }
                    else -> {
                        val sessionId = AcknowledgementReader.sessionIds(listOf(path)).firstOrNull() ?: continue
                        app.phoneLink.acknowledged(sessionId)
                    }
                }
            } catch (error: Exception) {
                // One malformed item must not stop the others from being handled.
                Log.w(TAG, "Could not read an item from the phone", error)
            }
        }
    }

    override fun onChannelOpened(channel: ChannelClient.Channel) {
        if (channel.path != WatchProtocol.WEAR_APK_CHANNEL_PATH) {
            return
        }
        val app = application as EndurainWearApplication
        val powerManager = getSystemService(PowerManager::class.java)
        val wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "EndurainWear:ApkReceive")
        wakeLock.acquire(CHANNEL_TRANSFER_TIMEOUT_MS)
        val channelClient = Wearable.getChannelClient(this)
        try {
            val input = Tasks.await(channelClient.getInputStream(channel), CHANNEL_OPEN_TIMEOUT_SECONDS, TimeUnit.SECONDS)
            input.use { stream -> app.selfUpdater.receiveAndStageApk(stream) }
        } catch (error: Exception) {
            Log.w(TAG, "Could not receive Wear OS update APK over channel", error)
        } finally {
            runCatching { channelClient.close(channel) }
            if (wakeLock.isHeld) {
                wakeLock.release()
            }
        }
    }

    private companion object {
        const val ASSET_TIMEOUT_SECONDS = 10L
        const val CHANNEL_OPEN_TIMEOUT_SECONDS = 30L
        val CHANNEL_TRANSFER_TIMEOUT_MS = TimeUnit.MINUTES.toMillis(10)
    }
}
