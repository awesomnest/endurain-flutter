package com.endurain.endurain.watch

import android.content.Context
import com.endurain.endurain.watchlink.HandoffFileStore
import java.io.File

/**
 * Phone end of the link to the Endurain Wear OS app.
 *
 * Two implementations exist, picked at build time by the `endurain.wearable`
 * Gradle property (see `android/app/build.gradle.kts`): the Wearable Data
 * Layer one (`src/watchLinkPlay`, play-services-wearable) and an inert one
 * (`src/watchLinkNone`) for builds published without the Wear OS link.
 *
 * Every method may block; call them off the main thread.
 */
interface WatchLink {
    /** A Dart `WatchLinkStatus` name. */
    fun linkStatus(): String

    /**
     * Copies every session the watch published, and the phone has not
     * acknowledged yet, into [inbox]. Covers sessions whose delivery the
     * phone missed (for example while the app was being updated).
     */
    fun pullPendingHandoffs(inbox: HandoffFileStore)

    /** Tells the watch it may delete its copy of [sessionId]. */
    fun acknowledge(sessionId: String)

    /**
     * Copies every binary `.fit` session the watch published, and the phone
     * has not acknowledged yet, into [fitInbox].
     */
    fun pullPendingFitHandoffs(fitInbox: WatchFitInbox)

    /** Tells the watch it may delete its binary `.fit` copy of [sessionId]. */
    fun acknowledgeFit(sessionId: String)

    /** Copies every passive daily health batch the watch published into [healthInbox]. */
    fun pullPendingHealthHandoffs(healthInbox: HandoffFileStore) {}

    /** Tells the watch the phone has synced passive health for [dayKey]. */
    fun acknowledgeHealth(dayKey: String) {}

    /** Replaces the settings the watch records with; it reads them when it next connects. */
    fun publishSettings(settings: WatchSettings)

    /** Pushes a simplified breadcrumb route JSON payload to `/endurain/route/<hex>`. */
    fun pushRoute(routeId: String, routeJson: ByteArray)

    /** Removes a previously pushed breadcrumb route from `/endurain/route/<hex>`. */
    fun deleteRoute(routeId: String)

    /** Latest version and OTA install capability published by the paired Wear OS app, or null. */
    fun watchInfo(): WatchDeviceInfo? = null

    /** Streams a validated `wear-release.apk` file to the paired watch over `ChannelClient`. */
    fun pushWearApk(
        apkFile: File,
        onProgress: (Double) -> Unit,
    ) {
        throw UnsupportedOperationException("Wear OS APK streaming is unsupported on this build.")
    }

    /** Starts reporting link changes to [onLinkStatusChanged]. */
    fun startObserving(onLinkStatusChanged: (String) -> Unit)

    fun stopObserving()
}

/** Reported app version and OTA self-update capability of the paired Wear OS watch. */
data class WatchDeviceInfo(
    val versionName: String,
    val versionCode: Long,
    val versionLabel: String?,
    val canInstallPackages: Boolean,
    val installState: String,
    val installMessage: String? = null,
    val updatedAtMs: Long = 0L,
) {
    fun toChannelMap(): Map<String, Any?> =
        mapOf(
            "versionName" to versionName,
            "versionCode" to versionCode,
            "versionLabel" to versionLabel,
            "canInstallPackages" to canInstallPackages,
            "installState" to installState,
            "installMessage" to installMessage,
            "updatedAtMs" to updatedAtMs,
        )
}

/**
 * The recording and companion settings the phone shares with the watch (the
 * Dart `WatchSettings`). The Wear OS app reads [autoPauseEnabled],
 * [passiveHealthEnabled], plus the optional HR zone and Home-LAN direct upload
 * keys; [autoPauseDelaySeconds] stays in the item for compatibility.
 */
data class WatchSettings(
    val autoPauseEnabled: Boolean,
    val autoPauseDelaySeconds: Int,
    val maxHr: Int? = null,
    val restingHr: Int? = null,
    val directUploadUrl: String? = null,
    val directUploadApiKey: String? = null,
    val passiveHealthEnabled: Boolean = true,
)

/** Maps the link state to a Dart `WatchLinkStatus` name. */
object WatchLinkState {
    fun status(
        isAvailable: Boolean,
        appNodesKnown: Boolean,
        appNodeReachable: Boolean,
        anyNodeConnected: Boolean,
    ): String =
        when {
            !isAvailable -> "unavailable"
            appNodeReachable -> "connected"
            appNodesKnown -> "disconnected"
            anyNodeConnected -> "appNotInstalled"
            else -> "unpaired"
        }
}

/**
 * Process-wide signal that a session landed in the inbox. The Data Layer
 * listener service may run without any Flutter engine; when one is attached
 * the channel registers here to forward the event to Dart.
 */
object WatchHandoffEvents {
    @Volatile
    var listener: (() -> Unit)? = null

    fun notifyHandoffReceived() {
        listener?.invoke()
    }

    /** Clears [expected] if it is still the registered listener (another engine's stays). */
    fun clearListener(expected: () -> Unit) {
        if (listener === expected) {
            listener = null
        }
    }
}

/** Process-wide signal that `/endurain/watch_info` was updated by the paired watch. */
object WatchInfoEvents {
    @Volatile
    var listener: (() -> Unit)? = null

    fun notifyWatchInfoChanged() {
        listener?.invoke()
    }

    fun clearListener(expected: () -> Unit) {
        if (listener === expected) {
            listener = null
        }
    }
}

object WatchInbox {
    /** `noBackupFilesDir` keeps workout routes out of device backups. */
    fun create(context: Context): HandoffFileStore =
        HandoffFileStore(File(context.noBackupFilesDir, "watch_inbox"))
}

object WatchHealthInbox {
    const val DIRECTORY_NAME = "watch_health_inbox"

    /** `noBackupFilesDir` keeps daily watch health batches out of cloud backups. */
    fun create(context: Context): HandoffFileStore =
        HandoffFileStore(File(context.noBackupFilesDir, DIRECTORY_NAME))
}
