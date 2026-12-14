package com.endurain.endurain.wear

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.health.services.client.HealthServices
import androidx.health.services.client.data.DataType
import androidx.health.services.client.data.PassiveListenerConfig
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.guava.await
import kotlinx.coroutines.launch

/** Registration state of Wear OS Health Services 24/7 passive monitoring. */
data class PassiveHealthStatus(
    val enabled: Boolean = true,
    val hasPermissions: Boolean = false,
    val registered: Boolean = false,
    val syncing: Boolean = false,
    val error: String? = null,
)

/**
 * Coordinates Wear OS [androidx.health.services.client.PassiveMonitoringClient]
 * registration for 24/7 on-watch steps, heart rate, and sleep detection (zero
 * Samsung Health, zero Health Connect) and dual-path sync (direct Wi-Fi first,
 * Bluetooth Data Layer fallback to the phone).
 */
class PassiveHealthManager(
    private val context: Context,
    val store: PassiveHealthStore,
    private val settingsStore: WatchSettingsStore,
    private val directUploader: DirectWifiHealthUploader,
    private val publishToPhone: suspend (dayKey: String, jsonBytes: ByteArray) -> Unit,
    private val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.IO),
) {
    private val appContext = context.applicationContext
    private val passiveClient by lazy { HealthServices.getClient(appContext).passiveMonitoringClient }

    private val _status =
        MutableStateFlow(
            PassiveHealthStatus(
                enabled = settingsStore.passiveHealthEnabled(),
                hasPermissions = hasRequiredPermissions(appContext),
            ),
        )
    val status: StateFlow<PassiveHealthStatus> = _status.asStateFlow()

    @Volatile
    private var lastAutoSyncMillis: Long = 0L

    fun refreshPermissionsAndRegister() {
        val enabled = settingsStore.passiveHealthEnabled()
        val granted = hasRequiredPermissions(appContext)
        _status.value = _status.value.copy(enabled = enabled, hasPermissions = granted)
        if (enabled && granted) {
            ensureRegistered()
        } else if (!enabled) {
            unregister()
        }
    }

    fun setEnabled(enabled: Boolean) {
        settingsStore.savePassiveHealthEnabled(enabled)
        _status.value = _status.value.copy(enabled = enabled)
        if (enabled) {
            refreshPermissionsAndRegister()
        } else {
            unregister()
        }
    }

    fun ensureRegistered() {
        if (!settingsStore.passiveHealthEnabled()) return
        val granted = hasRequiredPermissions(appContext)
        _status.value = _status.value.copy(enabled = true, hasPermissions = granted)
        if (!granted) return

        scope.launch {
            try {
                val capabilities = passiveClient.getCapabilitiesAsync().await()
                val supported = capabilities.supportedDataTypesPassiveMonitoring
                val wanted =
                    buildSet {
                        if (DataType.STEPS_DAILY in supported) {
                            add(DataType.STEPS_DAILY)
                        } else if (DataType.STEPS in supported) {
                            add(DataType.STEPS)
                        }
                        if (DataType.HEART_RATE_BPM in supported) add(DataType.HEART_RATE_BPM)
                        if (DataType.CALORIES_DAILY in supported) add(DataType.CALORIES_DAILY)
                        if (DataType.DISTANCE_DAILY in supported) add(DataType.DISTANCE_DAILY)
                        if (DataType.FLOORS_DAILY in supported) add(DataType.FLOORS_DAILY)
                    }
                val supportsUserActivity = capabilities.supportedUserActivityStates.isNotEmpty()
                if (wanted.isEmpty() && !supportsUserActivity) {
                    _status.value =
                        _status.value.copy(
                            registered = false,
                            error = "Watch sensors unavailable",
                        )
                    return@launch
                }
                val config =
                    PassiveListenerConfig
                        .builder()
                        .setDataTypes(wanted)
                        .setShouldUserActivityInfoBeRequested(supportsUserActivity)
                        .build()
                passiveClient.setPassiveListenerServiceAsync(PassiveHealthListenerService::class.java, config).await()
                _status.value = _status.value.copy(registered = true, error = null)
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.w(TAG, "Could not register PassiveHealthListenerService", error)
                _status.value = _status.value.copy(registered = false, error = error.message)
            }
        }
    }

    fun unregister() {
        scope.launch {
            try {
                passiveClient.clearPassiveListenerServiceAsync().await()
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.w(TAG, "Could not clear PassiveHealthListenerService", error)
            } finally {
                _status.value = _status.value.copy(registered = false)
            }
        }
    }

    /** Called by [PassiveHealthListenerService] when sensors report fresh steps or a wake-up transition. */
    fun maybeAutoSync(
        wokeUp: Boolean = false,
        unsyncedStepDelta: Int = 0,
    ) {
        if (!settingsStore.passiveHealthEnabled()) return
        val now = System.currentTimeMillis()
        val elapsed = now - lastAutoSyncMillis
        val shouldSync =
            wokeUp ||
                (unsyncedStepDelta >= STEP_SYNC_THRESHOLD && elapsed >= MIN_AUTO_SYNC_INTERVAL_MS)
        if (!shouldSync) return
        lastAutoSyncMillis = now
        syncPending(flushSensors = false)
    }

    /** Flushes buffered sensor data (optional) and delivers all pending days via Wi-Fi or Phone Data Layer. */
    fun syncPending(flushSensors: Boolean = true) {
        scope.launch {
            _status.value = _status.value.copy(syncing = true, error = null)
            try {
                if (flushSensors && _status.value.registered) {
                    runCatching { passiveClient.flushAsync().await() }
                }
                store.pruneOlderThan()
                val payloads = store.pendingPayloads()
                for (payload in payloads) {
                    deliverDay(payload)
                }
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.w(TAG, "Passive health sync failed", error)
                store.recordSyncError(error.message ?: "Sync failed")
                _status.value = _status.value.copy(error = error.message)
            } finally {
                _status.value = _status.value.copy(syncing = false)
            }
        }
    }

    private suspend fun deliverDay(payload: PassiveHealthStore.DaySyncPayload) {
        var wifiFailure: String? = null
        if (directUploader.isConfigured()) {
            when (val result = directUploader.uploadBatch(payload.jsonBytes)) {
                DirectUploadResult.Uploaded -> {
                    store.markDaySynced(
                        dayKey = payload.dayKey,
                        syncedSteps = payload.steps,
                        sleepFingerprint = payload.sleepFingerprint,
                        status = HealthDaySyncStatus.UPLOADED_WIFI,
                    )
                    return
                }
                DirectUploadResult.Skipped -> Unit
                is DirectUploadResult.Failed -> {
                    wifiFailure = result.reason
                    Log.w(TAG, "Direct Wi-Fi health upload failed (${result.reason}); falling back to phone handoff")
                }
            }
        }
        try {
            publishToPhone(payload.dayKey, payload.jsonBytes)
            store.recordSyncError(null)
        } catch (error: CancellationException) {
            throw error
        } catch (error: Exception) {
            Log.w(TAG, "Could not publish health handoff ${payload.dayKey} to phone", error)
            store.recordSyncError(wifiFailure ?: error.message ?: "Phone sync unavailable")
        }
    }

    companion object {
        private const val STEP_SYNC_THRESHOLD = 500
        private const val MIN_AUTO_SYNC_INTERVAL_MS = 15L * 60L * 1000L

        fun requiredPermissions(sdkInt: Int = Build.VERSION.SDK_INT): Array<String> {
            val hrPermission =
                if (sdkInt >= 36) {
                    "android.permission.health.READ_HEART_RATE"
                } else {
                    Manifest.permission.BODY_SENSORS
                }
            return arrayOf(Manifest.permission.ACTIVITY_RECOGNITION, hrPermission)
        }

        fun hasRequiredPermissions(context: Context): Boolean =
            requiredPermissions(Build.VERSION.SDK_INT).all { perm ->
                ContextCompat.checkSelfPermission(context, perm) == PackageManager.PERMISSION_GRANTED
            }
    }
}
