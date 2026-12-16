package com.endurain.endurain.wear

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.wear.ambient.AmbientLifecycleObserver
import androidx.wear.compose.material3.AppScaffold
import com.endurain.endurain.watchlink.WatchSport
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update

/**
 * Whether the watch is in ambient mode. [updateCount] changes with every
 * enter, exit and ambient update, so the ambient layout redraws once per
 * system update instead of on its own timers.
 */
data class AmbientState(
    val isAmbient: Boolean = false,
    val updateCount: Int = 0,
)

private enum class IdleDestination { START, HEALTH, HISTORY, SENSORS }

class MainActivity : ComponentActivity() {
    private val ambient = MutableStateFlow(AmbientState())
    private val quickLaunchSport = MutableStateFlow<WatchSport?>(null)

    private val ambientObserver =
        AmbientLifecycleObserver(
            this,
            object : AmbientLifecycleObserver.AmbientLifecycleCallback {
                override fun onEnterAmbient(ambientDetails: AmbientLifecycleObserver.AmbientDetails) {
                    ambient.update { AmbientState(isAmbient = true, updateCount = it.updateCount + 1) }
                }

                override fun onExitAmbient() {
                    ambient.update { AmbientState(isAmbient = false, updateCount = it.updateCount + 1) }
                }

                override fun onUpdateAmbient() {
                    ambient.update { it.copy(updateCount = it.updateCount + 1) }
                }
            },
        )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        lifecycle.addObserver(ambientObserver)
        handleQuickLaunchIntent(intent)
        val app = application as EndurainWearApplication
        setContent {
            TadejWearTheme {
                AppScaffold {
                    EndurainWearScreen(
                        app = app,
                        ambientState = ambient,
                        quickLaunchState = quickLaunchSport,
                        onQuickLaunchConsumed = { quickLaunchSport.value = null },
                    )
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        val updater = (application as EndurainWearApplication).selfUpdater
        updater.isAppInForeground = true
        updater.publishCurrentInfoAsync()
    }

    override fun onPause() {
        (application as EndurainWearApplication).selfUpdater.isAppInForeground = false
        super.onPause()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleQuickLaunchIntent(intent)
    }

    private fun handleQuickLaunchIntent(intent: Intent?) {
        val sportApi = intent?.getStringExtra(EXTRA_QUICK_SPORT) ?: return
        val sport = WatchSport.fromApiValue(sportApi) ?: return
        quickLaunchSport.value = sport
        intent.removeExtra(EXTRA_QUICK_SPORT)
    }

    companion object {
        /** Tile / shortcut intent extra holding a [WatchSport.apiValue] to launch immediately. */
        const val EXTRA_QUICK_SPORT = "com.endurain.endurain.wear.EXTRA_QUICK_SPORT"

        /** Opens the app, or brings it to the front, from a notification or complication. */
        fun openAppIntent(context: Context): PendingIntent =
            PendingIntent.getActivity(
                context,
                0,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
    }
}

@Composable
private fun EndurainWearScreen(
    app: EndurainWearApplication,
    ambientState: StateFlow<AmbientState>,
    quickLaunchState: StateFlow<WatchSport?>,
    onQuickLaunchConsumed: () -> Unit,
) {
    val recorder = app.recorder
    val phoneLink = app.phoneLink
    val state by recorder.state.collectAsStateWithLifecycle()
    val ambient by ambientState.collectAsStateWithLifecycle()
    val waiting by phoneLink.waitingCount.collectAsStateWithLifecycle()
    val countdownSeconds by recorder.countdownSeconds.collectAsStateWithLifecycle()
    val historyEntries by app.historyStore.entries.collectAsStateWithLifecycle()
    val bleState by app.bleSensors.state.collectAsStateWithLifecycle()
    val routes by app.routeStore.routes.collectAsStateWithLifecycle()
    val selectedRouteId by app.selectedRouteId.collectAsStateWithLifecycle()
    val quickLaunch by quickLaunchState.collectAsStateWithLifecycle()
    val healthSnapshot by app.passiveHealthStore.snapshot.collectAsStateWithLifecycle()
    val healthStatus by app.passiveHealthManager.status.collectAsStateWithLifecycle()
    var destination by remember { mutableStateOf(IdleDestination.START) }

    val error = state.errorMessage
    when {
        error != null -> MessageScreen(stringResource(error)) { recorder.dismissError() }
        else ->
            when (val phase = state.phase) {
                WorkoutPhase.Idle, WorkoutPhase.Starting ->
                    when (destination) {
                        IdleDestination.HEALTH ->
                            WatchHealthScreen(
                                snapshot = healthSnapshot,
                                status = healthStatus,
                                onToggleEnabled = app.passiveHealthManager::setEnabled,
                                onPermissionsResult = app.passiveHealthManager::refreshPermissionsAndRegister,
                                onSyncNow = { app.passiveHealthManager.syncPending(flushSensors = true) },
                                onBack = { destination = IdleDestination.START },
                            )
                        IdleDestination.HISTORY ->
                            HistoryScreen(
                                entries = historyEntries,
                                onRetry = phoneLink::retryHistoryEntry,
                                onBack = { destination = IdleDestination.START },
                            )
                        IdleDestination.SENSORS ->
                            SensorsScreen(
                                bleState = bleState,
                                onStartScan = app.bleSensors::startScan,
                                onStopScan = app.bleSensors::stopScan,
                                onSaveSensor = app.bleSensors::saveSensor,
                                onRemoveSensor = app.bleSensors::removeSensor,
                                onBack = { destination = IdleDestination.START },
                            )
                        IdleDestination.START ->
                            StartScreen(
                                enabled = phase == WorkoutPhase.Idle,
                                waitingCount = waiting,
                                countdownSeconds = countdownSeconds,
                                onStartSport = recorder::start,
                                onCycleCountdown = recorder::cycleCountdown,
                                onOpenHealth = { destination = IdleDestination.HEALTH },
                                todaySteps = healthSnapshot.todaySteps,
                                onOpenHistory = { destination = IdleDestination.HISTORY },
                                onOpenSensors = { destination = IdleDestination.SENSORS },
                                routes = routes,
                                selectedRouteId = selectedRouteId,
                                onSelectRoute = { app.selectedRouteId.value = it },
                                quickLaunchSport = quickLaunch,
                                onQuickLaunchConsumed = onQuickLaunchConsumed,
                            )
                    }
                WorkoutPhase.ConfirmingTakeover ->
                    ConfirmScreen(
                        message = stringResource(R.string.takeover_confirm),
                        confirmLabel = stringResource(R.string.takeover_start),
                        onConfirm = recorder::confirmTakeover,
                        onCancel = recorder::cancelTakeover,
                    )
                is WorkoutPhase.CountingDown ->
                    CountdownScreen(
                        state = state,
                        ambient = ambient,
                        endsAtMillis = phase.endsAtMillis,
                        onCancel = recorder::cancelCountdown,
                        onStartNow = recorder::skipCountdown,
                    )
                is WorkoutPhase.Active, WorkoutPhase.Ending -> {
                    val activeRoute = selectedRouteId?.let { id -> routes.firstOrNull { it.id == id } }
                    ActiveScreen(
                        state = state,
                        ambient = ambient,
                        onPause = recorder::pause,
                        onResume = recorder::resume,
                        onEnd = recorder::end,
                        onLap = recorder::markLap,
                        activeRoute = activeRoute,
                    )
                }
                is WorkoutPhase.Finished -> SummaryScreen(phase.summary, recorder::dismissSummary)
            }
    }
}
