package com.endurain.endurain.wear

import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.DeviceParametersBuilders
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.protolayout.material3.buttonGroup
import androidx.wear.protolayout.material3.materialScope
import androidx.wear.protolayout.material3.primaryLayout
import androidx.wear.protolayout.material3.text
import androidx.wear.protolayout.material3.textButton
import androidx.wear.protolayout.material3.textEdgeButton
import androidx.wear.protolayout.material3.titleCard
import androidx.wear.protolayout.types.layoutString
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.endurain.endurain.watchlink.WatchSport
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.guava.future

/**
 * A tile with quick-launch sport shortcuts ([MainActivity.EXTRA_QUICK_SPORT]),
 * the last workout summary, pending sync count, and an open-app button.
 */
class StartWorkoutTileService : TileService() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> =
        scope.future {
            val glance = WorkoutGlance.load(this@StartWorkoutTileService)
            TileBuilders.Tile.Builder()
                .setResourcesVersion(RESOURCES_VERSION)
                .setTileTimeline(
                    TimelineBuilders.Timeline.fromLayoutElement(layout(requestParams.deviceConfiguration, glance)),
                )
                .build()
        }

    override fun onTileResourcesRequest(
        requestParams: RequestBuilders.ResourcesRequest,
    ): ListenableFuture<ResourceBuilders.Resources> =
        Futures.immediateFuture(ResourceBuilders.Resources.Builder().setVersion(RESOURCES_VERSION).build())

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    private fun layout(
        deviceParameters: DeviceParametersBuilders.DeviceParameters,
        glance: WorkoutGlance,
    ): LayoutElementBuilders.LayoutElement {
        val opensApp = launchClickable(id = CLICKABLE_ID, sport = null)
        val last = glance.lastWorkout
        return materialScope(this, deviceParameters) {
            primaryLayout(
                titleSlot = { text(getString(R.string.app_name).layoutString) },
                mainSlot = {
                    if (last != null) {
                        LayoutElementBuilders.Column.Builder()
                            .addContent(
                                titleCard(
                                    onClick = launchClickable("quick_last_${last.sport.apiValue}", last.sport),
                                    title = { text(getString(last.sport.label).layoutString) },
                                    content = { text(resources.workoutMetrics(last).layoutString) },
                                    time = { text(workoutDate(last).layoutString) },
                                ),
                            )
                            .addContent(quickSportsRow())
                            .build()
                    } else {
                        quickSportsRow()
                    }
                },
                labelForBottomSlot =
                    if (glance.waitingCount > 0) {
                        { text(getString(R.string.waiting_to_sync, glance.waitingCount).layoutString) }
                    } else {
                        null
                    },
                bottomSlot = {
                    textEdgeButton(
                        onClick = opensApp,
                        labelContent = { text(getString(R.string.tile_start).layoutString) },
                    )
                },
            )
        }
    }

    private fun androidx.wear.protolayout.material3.MaterialScope.quickSportsRow(): LayoutElementBuilders.LayoutElement =
        buttonGroup {
            for (sport in QUICK_SPORTS) {
                buttonGroupItem {
                    textButton(
                        onClick = launchClickable("quick_${sport.apiValue}", sport),
                        labelContent = { text(getString(sport.label).layoutString) },
                    )
                }
            }
        }

    private fun launchClickable(
        id: String,
        sport: WatchSport?,
    ): ModifiersBuilders.Clickable {
        val activityBuilder =
            ActionBuilders.AndroidActivity.Builder()
                .setPackageName(packageName)
                .setClassName(MainActivity::class.java.name)
        if (sport != null) {
            activityBuilder.addKeyToExtraMapping(
                MainActivity.EXTRA_QUICK_SPORT,
                ActionBuilders.AndroidStringExtra.Builder().setValue(sport.apiValue).build(),
            )
        }
        return ModifiersBuilders.Clickable.Builder()
            .setId(id)
            .setOnClick(
                ActionBuilders.LaunchAction.Builder()
                    .setAndroidActivity(activityBuilder.build())
                    .build(),
            )
            .build()
    }

    private companion object {
        const val RESOURCES_VERSION = "2"
        const val CLICKABLE_ID = "start_workout"
        val QUICK_SPORTS = listOf(WatchSport.RUN, WatchSport.RIDE, WatchSport.TREADMILL)
    }
}
