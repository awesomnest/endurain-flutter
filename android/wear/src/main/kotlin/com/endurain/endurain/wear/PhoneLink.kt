package com.endurain.endurain.wear

import android.content.Context
import android.util.Log
import com.endurain.endurain.watchlink.HandoffFileStore
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.getAndUpdate
import kotlinx.coroutines.launch
import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit

/**
 * Watch end of the link to the Endurain phone app and optional direct Wi-Fi
 * Endurain server upload.
 *
 * Finished `.fit` workouts are stored durably in [historyStore]. When direct
 * Wi-Fi upload is configured and a network is active, the watch uploads
 * directly to Endurain (`UPLOADED_WIFI`) and skips Bluetooth handoff to
 * prevent duplicates. Otherwise it publishes the binary `.fit` Asset to
 * `/endurain/fit_handoff/<hex>` and marks `SYNCED_PHONE` on `/endurain/fit_ack/<hex>`.
 */
class PhoneLink(
    val outbox: HandoffFileStore,
    private val dataLayer: PhoneDataLayer,
    private val settingsStore: WatchSettingsStore,
    private val scope: CoroutineScope,
    private val nowMillis: () -> Long,
    private val onWaitingCountChanged: () -> Unit,
    val historyStore: WorkoutHistoryStore? = null,
    private val directUploader: DirectWifiUploader? = null,
    private val routeStore: WatchRouteStore? = null,
    private val passiveHealthStore: PassiveHealthStore? = null,
    private val onSettingsSynced: (() -> Unit)? = null,
) : HandoffSink, FitHandoffSink {
    constructor(
        context: Context,
        settingsStore: WatchSettingsStore,
        historyStore: WorkoutHistoryStore,
        directUploader: DirectWifiUploader,
        routeStore: WatchRouteStore,
        passiveHealthStore: PassiveHealthStore? = null,
        onSettingsSynced: (() -> Unit)? = null,
    ) : this(
        // noBackupFilesDir keeps workout routes out of device backups.
        outbox = HandoffFileStore(File(context.applicationContext.noBackupFilesDir, "watch_outbox")),
        dataLayer = WearablePhoneDataLayer(context),
        settingsStore = settingsStore,
        scope = CoroutineScope(SupervisorJob() + Dispatchers.IO),
        nowMillis = System::currentTimeMillis,
        onWaitingCountChanged = { WorkoutGlance.requestUpdate(context.applicationContext) },
        historyStore = historyStore,
        directUploader = directUploader,
        routeStore = routeStore,
        passiveHealthStore = passiveHealthStore,
        onSettingsSynced = onSettingsSynced,
    )

    private val waiting = MutableStateFlow(0)

    /** Workouts not yet confirmed by the phone or uploaded over Wi-Fi. */
    val waitingCount: StateFlow<Int> = waiting.asStateFlow()

    @Throws(IOException::class)
    override fun enqueue(data: ByteArray, sessionId: String) {
        outbox.save(data, sessionId)
        refreshWaitingCount()
        scope.launch { publish(sessionId, data) }
    }

    @Throws(IOException::class)
    override fun enqueueFit(entry: WorkoutHistoryEntry, fitBytes: ByteArray) {
        historyStore?.save(entry, fitBytes)
        refreshWaitingCount()
        scope.launch { deliverFit(entry, fitBytes) }
    }

    /** Publishes a daily passive health JSON batch to `/endurain/health_handoff/<hex>`. */
    suspend fun publishHealthHandoff(dayKey: String, jsonBytes: ByteArray) {
        dataLayer.publishHealthHandoff(dayKey, jsonBytes)
    }

    /** Retries delivery of a pending or failed workout from [historyStore]. */
    fun retryHistoryEntry(sessionId: String) {
        scope.launch {
            val store = historyStore ?: return@launch
            val entry = store.get(sessionId) ?: return@launch
            val bytes = store.readFitBytes(sessionId)
            if (bytes == null) {
                store.updateStatus(sessionId, WorkoutSyncStatus.FAILED, "Missing FIT file")
                refreshWaitingCount()
                return@launch
            }
            val pending = store.updateStatus(sessionId, WorkoutSyncStatus.PENDING, null) ?: entry
            refreshWaitingCount()
            deliverFit(pending, bytes)
        }
    }

    /**
     * Reconciles with the phone at launch: syncs settings and routes, drops
     * acknowledged legacy, FIT, and health items, prunes expired items, and
     * retries pending uploads.
     */
    fun republishPending() {
        scope.launch {
            readWatchSettings()?.let {
                settingsStore.saveSyncedSettings(it)
                onSettingsSynced?.invoke()
            }
            pullSyncedRoutes()
            readAcknowledgedSessions().forEach { acknowledged(it) }
            readAcknowledgedFitSessions().forEach { fitAcknowledged(it) }
            readAcknowledgedHealthDays().forEach { healthAcknowledged(it) }
            val cutoff = nowMillis() - RETENTION_MILLIS
            outbox.pruneSavedBefore(cutoff).forEach { deleteHandoffItem(it) }
            historyStore?.pruneOlderThan(cutoff)?.forEach { deleteFitHandoffItem(it) }
            for (entry in outbox.entries()) {
                val data =
                    try {
                        entry.file.readBytes()
                    } catch (_: IOException) {
                        continue
                    }
                publish(entry.sessionId, data)
            }
            for (entry in historyStore?.pendingEntries().orEmpty()) {
                val bytes = historyStore?.readFitBytes(entry.sessionId) ?: continue
                deliverFit(entry, bytes)
            }
            refreshWaitingCount()
        }
    }

    /** The phone stored legacy [sessionId]: drop the watch's copy. */
    fun acknowledged(sessionId: String) {
        outbox.remove(sessionId)
        refreshWaitingCount()
        scope.launch { deleteHandoffItem(sessionId) }
    }

    /** The phone stored FIT [sessionId]: mark SYNCED_PHONE and clean up the Data Layer item. */
    fun fitAcknowledged(sessionId: String) {
        historyStore?.updateStatus(sessionId, WorkoutSyncStatus.SYNCED_PHONE, lastError = null)
        refreshWaitingCount()
        scope.launch { deleteFitHandoffItem(sessionId) }
    }

    /** The phone synced passive health [dayKey]: mark SYNCED_PHONE and drop the Data Layer item. */
    fun healthAcknowledged(dayKey: String) {
        passiveHealthStore?.markDayAcknowledged(dayKey)
        scope.launch { deleteHealthHandoffItem(dayKey) }
    }

    private suspend fun deliverFit(
        entry: WorkoutHistoryEntry,
        fitBytes: ByteArray,
    ) {
        var wifiFailure: String? = null
        if (directUploader != null && directUploader.isConfigured()) {
            when (val result = directUploader.upload(entry.sessionId, fitBytes)) {
                DirectUploadResult.Uploaded -> {
                    historyStore?.updateStatus(entry.sessionId, WorkoutSyncStatus.UPLOADED_WIFI, lastError = null)
                    refreshWaitingCount()
                    return
                }
                DirectUploadResult.Skipped -> Unit
                is DirectUploadResult.Failed -> {
                    wifiFailure = result.reason
                    Log.w(TAG, "Direct Wi-Fi upload failed (${result.reason}); falling back to phone handoff")
                }
            }
        }
        try {
            dataLayer.publishFitHandoff(entry, fitBytes)
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not publish FIT workout to the phone", error)
            val reason = wifiFailure ?: error.message ?: "Phone sync unavailable"
            historyStore?.updateStatus(entry.sessionId, WorkoutSyncStatus.FAILED, lastError = reason)
            refreshWaitingCount()
        }
    }

    private suspend fun publish(sessionId: String, data: ByteArray) {
        try {
            dataLayer.publishHandoff(sessionId, data)
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not publish a workout to the phone", error)
        }
    }

    private suspend fun readWatchSettings(): SyncedWatchSettings? =
        try {
            dataLayer.watchSettings()
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not read the phone's settings", error)
            null
        }

    private suspend fun pullSyncedRoutes() {
        val store = routeStore ?: return
        val pulled =
            try {
                dataLayer.pullRoutes()
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.w(TAG, "Could not pull synced routes", error)
                return
            }
        for ((routeId, bytes) in pulled) {
            store.save(routeId, bytes)
        }
    }

    private suspend fun readAcknowledgedSessions(): List<String> =
        try {
            dataLayer.acknowledgedSessionIds()
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not read the phone's acknowledgements", error)
            emptyList()
        }

    private suspend fun readAcknowledgedFitSessions(): List<String> =
        try {
            dataLayer.acknowledgedFitSessionIds()
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not read FIT acknowledgements", error)
            emptyList()
        }

    private suspend fun readAcknowledgedHealthDays(): List<String> =
        try {
            dataLayer.acknowledgedHealthDayKeys()
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not read health acknowledgements", error)
            emptyList()
        }

    private suspend fun deleteHandoffItem(sessionId: String) {
        try {
            dataLayer.deleteHandoff(sessionId)
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not delete a delivered workout item", error)
        }
    }

    private suspend fun deleteFitHandoffItem(sessionId: String) {
        try {
            dataLayer.deleteFitHandoff(sessionId)
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not delete a delivered FIT workout item", error)
        }
    }

    private suspend fun deleteHealthHandoffItem(dayKey: String) {
        try {
            dataLayer.deleteHealthHandoff(dayKey)
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not delete a delivered health handoff item", error)
        }
    }

    /** Recounts pending workouts, and reports a changed count (the tile and complication show it). */
    private fun refreshWaitingCount() {
        val count = outbox.entries().size + (historyStore?.pendingCount() ?: 0)
        if (waiting.getAndUpdate { count } != count) onWaitingCountChanged()
    }

    companion object {
        val RETENTION_MILLIS = TimeUnit.DAYS.toMillis(90)
    }
}
