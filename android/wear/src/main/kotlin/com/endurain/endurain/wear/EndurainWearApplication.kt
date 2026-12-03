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

    /** Currently selected breadcrumb route id for the next outdoor workout. */
    val selectedRouteId = MutableStateFlow<String?>(null)

    override fun onCreate() {
        super.onCreate()
        ExerciseService.createNotificationChannel(this)
        phoneSettings = WatchSettingsPreferences(this)
        historyStore = WorkoutHistoryStore(File(noBackupFilesDir, "fit_history"))
        directUploader = DirectWifiUploader(this, phoneSettings)
        routeStore = WatchRouteStore(File(noBackupFilesDir, "watch_routes"))
        bleSensors = BleSensorManager(this)
        phoneLink = PhoneLink(this, phoneSettings, historyStore, directUploader, routeStore)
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
        recorder.restoreUnfinishedRecording()
    }
}
