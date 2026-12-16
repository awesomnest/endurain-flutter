package com.endurain.endurain.wear

import android.app.Application
import kotlinx.coroutines.flow.MutableStateFlow
import java.io.File

class EndurainWearApplication : Application() {
    lateinit var phoneLink: PhoneLink
        private set

    lateinit var recorder: WorkoutRecorder
        private set

    lateinit var lastWorkout: LastWorkoutPreferences
        private set

    /** The settings the phone shares with the watch (auto-pause, HR zones, direct Wi-Fi upload). */
    lateinit var phoneSettings: WatchSettingsPreferences
        private set

    /** Local `.fit` workout history and upload queue. */
    lateinit var historyStore: WorkoutHistoryStore
        private set

    /** Direct Wi-Fi `.fit` uploader when configured in phone settings. */
    lateinit var directUploader: DirectWifiUploader
        private set

    /** External BLE HR, cadence, and power sensor manager. */
    lateinit var bleSensors: BleSensorManager
        private set

    /** Breadcrumb routes synced from the phone. */
    lateinit var routeStore: WatchRouteStore
        private set

    /** 30-day local store for 24/7 passive steps, HR, and sleep tracking. */
    lateinit var passiveHealthStore: PassiveHealthStore
        private set

    /** Direct Wi-Fi batch health uploader when configured in phone settings. */
    lateinit var directHealthUploader: DirectWifiHealthUploader
        private set

    /** Coordinator for Wear OS Health Services 24/7 passive monitoring & sync. */
    lateinit var passiveHealthManager: PassiveHealthManager
        private set

    /** Reports watch version/install readiness and stages incoming OTA APK updates. */
    lateinit var selfUpdater: WearSelfUpdater
        private set

    /** Currently selected breadcrumb route id for the next outdoor workout. */
    val selectedRouteId = MutableStateFlow<String?>(null)

    override fun onCreate() {
        super.onCreate()
        ExerciseService.createNotificationChannel(this)
        selfUpdater = WearSelfUpdater.create(this)
        phoneSettings = WatchSettingsPreferences(this)
        historyStore = WorkoutHistoryStore(File(noBackupFilesDir, "fit_history"))
        directUploader = DirectWifiUploader(this, phoneSettings)
        routeStore = WatchRouteStore(File(noBackupFilesDir, "watch_routes"))
        passiveHealthStore = PassiveHealthStore(File(noBackupFilesDir, PassiveHealthStore.DIRECTORY_NAME))
        directHealthUploader = DirectWifiHealthUploader(this, phoneSettings)
        bleSensors = BleSensorManager(this)
        phoneLink =
            PhoneLink(
                context = this,
                settingsStore = phoneSettings,
                historyStore = historyStore,
                directUploader = directUploader,
                routeStore = routeStore,
                passiveHealthStore = passiveHealthStore,
                onSettingsSynced = {
                    if (::passiveHealthManager.isInitialized) {
                        passiveHealthManager.refreshPermissionsAndRegister()
                    }
                },
            )
        passiveHealthManager =
            PassiveHealthManager(
                context = this,
                store = passiveHealthStore,
                settingsStore = phoneSettings,
                directUploader = directHealthUploader,
                publishToPhone = phoneLink::publishHealthHandoff,
            )
        lastWorkout = LastWorkoutPreferences(this)
        recorder =
            WorkoutRecorder(
                context = this,
                phoneLink = phoneLink,
                lastWorkout = lastWorkout,
                phoneSettings = phoneSettings,
                bleSensors = bleSensors,
                routeProvider = { selectedRouteId.value?.let(routeStore::get) },
            )
        phoneLink.republishPending()
        selfUpdater.publishCurrentInfoAsync()
        passiveHealthManager.refreshPermissionsAndRegister()
        passiveHealthManager.syncPending(flushSensors = false)
        recorder.restoreUnfinishedRecording()
    }
}
