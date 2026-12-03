package com.endurain.endurain.wear

import android.content.ComponentName
import android.content.Context
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester

/** What the tile and the complication show: the last workout and how many workouts wait to sync. */
internal data class WorkoutGlance(
    val lastWorkout: WorkoutSummary?,
    val waitingCount: Int,
) {
    companion object {
        /** Reads the last workout and counts pending outbox + FIT history items; call off the main thread. */
        fun load(context: Context): WorkoutGlance {
            val app = context.applicationContext as EndurainWearApplication
            val waiting = app.phoneLink.outbox.entries().size + app.historyStore.pendingCount()
            return WorkoutGlance(app.lastWorkout.load(), waiting)
        }

        /** Asks the system to fetch the tile and the complication again. */
        fun requestUpdate(context: Context) {
            TileService.getUpdater(context).requestUpdate(StartWorkoutTileService::class.java)
            ComplicationDataSourceUpdateRequester
                .create(context, ComponentName(context, WorkoutComplicationService::class.java))
                .requestUpdateAll()
        }
    }
}
