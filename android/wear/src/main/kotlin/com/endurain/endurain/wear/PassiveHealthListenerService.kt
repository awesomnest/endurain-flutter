package com.endurain.endurain.wear

import android.os.SystemClock
import android.util.Log
import androidx.health.services.client.PassiveListenerService
import androidx.health.services.client.data.DataPointContainer
import androidx.health.services.client.data.DataType
import androidx.health.services.client.data.UserActivityInfo
import androidx.health.services.client.data.UserActivityState
import java.time.Instant
import kotlin.math.roundToInt

/**
 * Background Wear OS Health Services listener invoked directly by the OS sensor
 * hub with batched daily steps, heart rate, calories/distance/floors, and
 * sleep/awake user-activity transitions — even when the app UI is closed.
 */
class PassiveHealthListenerService : PassiveListenerService() {
    override fun onNewDataPointsReceived(dataPoints: DataPointContainer) {
        val app = application as? EndurainWearApplication ?: return
        val store = app.passiveHealthStore
        val bootInstant = Instant.now().minusMillis(SystemClock.elapsedRealtime())
        var maxUnsyncedDelta = 0

        try {
            val dailySteps = dataPoints.getData(DataType.STEPS_DAILY)
            if (dailySteps.isNotEmpty()) {
                for (point in dailySteps) {
                    val endMillis = point.getEndInstant(bootInstant).toEpochMilli()
                    val dayKey = store.dayKeyFor(endMillis)
                    val delta = store.recordDailySteps(dayKey, point.value.toInt())
                    if (delta > maxUnsyncedDelta) maxUnsyncedDelta = delta
                }
            } else {
                for (point in dataPoints.getData(DataType.STEPS)) {
                    val endMillis = point.getEndInstant(bootInstant).toEpochMilli()
                    val dayKey = store.dayKeyFor(endMillis)
                    val delta = store.recordStepsDelta(dayKey, point.value.toInt())
                    if (delta > maxUnsyncedDelta) maxUnsyncedDelta = delta
                }
            }

            for (point in dataPoints.getData(DataType.HEART_RATE_BPM)) {
                val bpm = point.value.roundToInt()
                val timeMillis = point.getTimeInstant(bootInstant).toEpochMilli()
                store.recordHeartRate(timeMillis, bpm)
            }

            for (point in dataPoints.getData(DataType.CALORIES_DAILY)) {
                val dayKey = store.dayKeyFor(point.getEndInstant(bootInstant).toEpochMilli())
                store.recordDailyCalories(dayKey, point.value)
            }

            for (point in dataPoints.getData(DataType.DISTANCE_DAILY)) {
                val dayKey = store.dayKeyFor(point.getEndInstant(bootInstant).toEpochMilli())
                store.recordDailyDistance(dayKey, point.value)
            }

            for (point in dataPoints.getData(DataType.FLOORS_DAILY)) {
                val dayKey = store.dayKeyFor(point.getEndInstant(bootInstant).toEpochMilli())
                store.recordDailyFloors(dayKey, point.value)
            }

            if (maxUnsyncedDelta > 0) {
                app.passiveHealthManager.maybeAutoSync(unsyncedStepDelta = maxUnsyncedDelta)
            }
        } catch (error: Exception) {
            Log.w(TAG, "Error handling passive health data points", error)
        }
    }

    override fun onUserActivityInfoReceived(info: UserActivityInfo) {
        val app = application as? EndurainWearApplication ?: return
        try {
            val kind =
                when (info.userActivityState) {
                    UserActivityState.USER_ACTIVITY_ASLEEP -> PassiveActivityKind.ASLEEP
                    UserActivityState.USER_ACTIVITY_PASSIVE -> PassiveActivityKind.PASSIVE
                    UserActivityState.USER_ACTIVITY_EXERCISE -> PassiveActivityKind.EXERCISE
                    else -> PassiveActivityKind.UNKNOWN
                }
            val wokeUp = app.passiveHealthStore.recordActivityTransition(kind, info.stateChangeTime.toEpochMilli())
            if (wokeUp) {
                app.passiveHealthManager.maybeAutoSync(wokeUp = true)
            }
        } catch (error: Exception) {
            Log.w(TAG, "Error handling passive user activity transition", error)
        }
    }

    override fun onPermissionLost() {
        val app = application as? EndurainWearApplication ?: return
        Log.w(TAG, "Passive health sensor permission lost")
        app.passiveHealthManager.refreshPermissionsAndRegister()
    }
}
