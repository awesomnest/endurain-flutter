package com.endurain.endurain.watch

import android.util.Log
import com.endurain.endurain.watchlink.WatchProtocol
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService

/**
 * Receives sessions from the Wear OS app, even when Endurain is not running.
 *
 * Each published session is downloaded into the durable inbox right away;
 * Dart drains the inbox whenever it runs. When the watch deletes a session
 * (after the phone's acknowledgement), the acknowledgement item is dropped.
 */
class WatchDataLayerListenerService : WearableListenerService() {
    override fun onDataChanged(dataEvents: DataEventBuffer) {
        val inbox = WatchInbox.create(applicationContext)
        val fitInbox = WatchFitInbox.create(applicationContext)
        val healthInbox = WatchHealthInbox.create(applicationContext)
        var received = false
        for (event in dataEvents) {
            val path = event.dataItem.uri.path
            val handoffId = WatchProtocol.sessionIdFromPath(path, WatchProtocol.HANDOFF_PATH_PREFIX)
            if (handoffId != null) {
                when (event.type) {
                    DataEvent.TYPE_CHANGED ->
                        if (DataLayerWatchLink.storeHandoff(applicationContext, event.dataItem, inbox)) {
                            received = true
                        }
                    DataEvent.TYPE_DELETED -> deleteAcknowledgement(WatchProtocol.ackPath(handoffId))
                }
                continue
            }
            val fitSessionId = WatchProtocol.sessionIdFromPath(path, WatchFitProtocol.FIT_HANDOFF_PATH_PREFIX)
            if (fitSessionId != null) {
                when (event.type) {
                    DataEvent.TYPE_CHANGED ->
                        if (DataLayerWatchLink.storeFitHandoff(applicationContext, event.dataItem, fitInbox)) {
                            received = true
                        }
                    DataEvent.TYPE_DELETED -> deleteAcknowledgement(WatchProtocol.fitAckPath(fitSessionId))
                }
                continue
            }
            val healthDayKey = WatchProtocol.dayKeyFromHealthHandoffPath(path)
            if (healthDayKey != null) {
                when (event.type) {
                    DataEvent.TYPE_CHANGED ->
                        if (DataLayerWatchLink.storeHealthHandoff(applicationContext, event.dataItem, healthInbox)) {
                            received = true
                        }
                    DataEvent.TYPE_DELETED -> deleteAcknowledgement(WatchProtocol.healthAckPath(healthDayKey))
                }
                continue
            }
            if (path == WatchProtocol.WATCH_INFO_PATH && event.type == DataEvent.TYPE_CHANGED) {
                WatchInfoEvents.notifyWatchInfoChanged()
            }
        }
        if (received) {
            WatchHandoffEvents.notifyHandoffReceived()
        }
    }

    private fun deleteAcknowledgement(ackPath: String) {
        val uri = WatchProtocol.dataLayerUri(ackPath)
        Wearable.getDataClient(applicationContext).deleteDataItems(uri).addOnFailureListener { error ->
            Log.w("EndurainWatch", "Could not drop a watch acknowledgement", error)
        }
    }
}
