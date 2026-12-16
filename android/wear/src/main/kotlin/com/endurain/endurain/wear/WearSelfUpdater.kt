package com.endurain.endurain.wear

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import com.endurain.endurain.watchlink.WatchProtocol
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

data class WatchInfoSnapshot(
    val versionName: String,
    val versionCode: Long,
    val canInstallPackages: Boolean,
    val installState: String,
    val installMessage: String? = null,
    val updatedAtMs: Long,
)

interface WatchInfoPublisher {
    fun publish(snapshot: WatchInfoSnapshot)
}

interface WearApkInstaller {
    fun canRequestPackageInstalls(): Boolean

    fun readArchivePackageName(apkFile: File): String?

    fun commitInstallSession(apkFile: File)

    fun openUnknownSourcesSettingsIfAvailable(): Boolean
}

interface WearUpdateNotifications {
    fun showConfirmationPrompt(confirmIntent: Intent?)

    fun showInstallFailed()

    fun clear()
}

interface WearUpdateStateStore {
    var installState: String
    var installMessage: String?
}

class InMemoryWearUpdateStateStore : WearUpdateStateStore {
    override var installState: String = WatchProtocol.INSTALL_STATE_IDLE
    override var installMessage: String? = null
}

class SharedPrefsWearUpdateStateStore(context: Context) : WearUpdateStateStore {
    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    override var installState: String
        get() = prefs.getString(KEY_STATE, WatchProtocol.INSTALL_STATE_IDLE) ?: WatchProtocol.INSTALL_STATE_IDLE
        set(value) {
            prefs.edit().putString(KEY_STATE, value).apply()
        }

    override var installMessage: String?
        get() = prefs.getString(KEY_MESSAGE, null)
        set(value) {
            prefs.edit().putString(KEY_MESSAGE, value).apply()
        }

    private companion object {
        const val PREFS_NAME = "wear_self_updater"
        const val KEY_STATE = "install_state"
        const val KEY_MESSAGE = "install_message"
    }
}

/**
 * Coordinates reporting the installed Wear OS app version and OTA install
 * readiness to the phone (`/endurain/watch_info`), and staging a `wear-release.apk`
 * streamed over `/endurain/channel/wear_apk` into Android's [PackageInstaller].
 */
class WearSelfUpdater(
    private val packageName: String,
    private val versionName: String,
    private val versionCode: Long,
    private val cacheDir: File,
    private val publisher: WatchInfoPublisher,
    private val installer: WearApkInstaller,
    private val notifications: WearUpdateNotifications,
    private val stateStore: WearUpdateStateStore,
    private val nowMillis: () -> Long = System::currentTimeMillis,
    private val executor: Executor = Executors.newSingleThreadExecutor(),
) {
    @Volatile
    var isAppInForeground: Boolean = false

    fun publishCurrentInfoAsync() {
        executor.execute {
            runCatching { publishCurrentInfoSync() }
                .onFailure { error -> Log.w(TAG, "Could not publish watch info", error) }
        }
    }

    @Synchronized
    fun publishCurrentInfoSync() {
        removeStaleTempApk()
        val canInstall = installer.canRequestPackageInstalls()
        var currentState = stateStore.installState
        var currentMessage = stateStore.installMessage
        if (canInstall && currentState == WatchProtocol.INSTALL_STATE_PERMISSION_REQUIRED) {
            currentState = WatchProtocol.INSTALL_STATE_IDLE
            currentMessage = null
            stateStore.installState = currentState
            stateStore.installMessage = null
        }
        publishSnapshot(currentState, currentMessage, canInstall)
    }

    @Synchronized
    fun receiveAndStageApk(input: InputStream) {
        updateStateAndPublish(WatchProtocol.INSTALL_STATE_RECEIVING, null)
        val updatesDir = File(cacheDir, UPDATES_SUBDIR).apply { mkdirs() }
        val apkFile = File(updatesDir, TEMP_APK_NAME)
        try {
            val written = copyBounded(input, apkFile, WatchProtocol.MAX_WEAR_APK_BYTES)
            if (written <= 0L) {
                updateStateAndPublish(WatchProtocol.INSTALL_STATE_FAILED, "Received empty or oversized Wear APK.")
                return
            }
            val archivePkg = installer.readArchivePackageName(apkFile)
            if (archivePkg != packageName) {
                updateStateAndPublish(WatchProtocol.INSTALL_STATE_FAILED, "APK does not match watch package.")
                return
            }
            if (!installer.canRequestPackageInstalls()) {
                if (isAppInForeground) {
                    installer.openUnknownSourcesSettingsIfAvailable()
                }
                updateStateAndPublish(
                    WatchProtocol.INSTALL_STATE_PERMISSION_REQUIRED,
                    "Allow unknown app installs on watch first.",
                )
                return
            }
            installer.commitInstallSession(apkFile)
        } catch (error: Exception) {
            Log.w(TAG, "Could not stage Wear OS update APK", error)
            updateStateAndPublish(
                WatchProtocol.INSTALL_STATE_FAILED,
                error.message?.take(120) ?: error.javaClass.simpleName,
            )
        } finally {
            apkFile.delete()
        }
    }

    fun onPendingUserConfirmation(
        confirmIntent: Intent? = null,
        launchDirectly: Boolean = isAppInForeground,
        startConfirmActivity: ((Intent) -> Unit)? = null,
    ) {
        notifications.showConfirmationPrompt(confirmIntent)
        if (launchDirectly && confirmIntent != null && startConfirmActivity != null) {
            runCatching { startConfirmActivity(confirmIntent) }
                .onFailure { error -> Log.d(TAG, "Background confirm launch deferred to notification", error) }
        }
        executor.execute {
            runCatching {
                updateStateAndPublish(WatchProtocol.INSTALL_STATE_PENDING_CONFIRM, "Confirm update on your watch.")
            }
        }
    }

    fun onPackageReplaced() {
        notifications.clear()
        File(cacheDir, UPDATES_SUBDIR).deleteRecursively()
        executor.execute {
            runCatching {
                updateStateAndPublish(WatchProtocol.INSTALL_STATE_INSTALLED, null)
            }.onFailure { error -> Log.w(TAG, "Could not publish post-update watch info", error) }
        }
    }

    fun onInstallFailed(
        status: Int,
        statusMessage: String?,
    ) {
        notifications.clear()
        if (status == PackageInstaller.STATUS_FAILURE_ABORTED) {
            executor.execute {
                runCatching { updateStateAndPublish(WatchProtocol.INSTALL_STATE_IDLE, null) }
            }
            return
        }
        notifications.showInstallFailed()
        executor.execute {
            runCatching {
                updateStateAndPublish(
                    WatchProtocol.INSTALL_STATE_FAILED,
                    statusMessage?.take(120) ?: "Install failed (status $status).",
                )
            }
        }
    }

    @Synchronized
    private fun updateStateAndPublish(
        state: String,
        message: String?,
    ) {
        stateStore.installState = state
        stateStore.installMessage = message
        publishSnapshot(state, message, installer.canRequestPackageInstalls())
    }

    private fun publishSnapshot(
        state: String,
        message: String?,
        canInstall: Boolean,
    ) {
        publisher.publish(
            WatchInfoSnapshot(
                versionName = versionName,
                versionCode = versionCode,
                canInstallPackages = canInstall,
                installState = state,
                installMessage = message,
                updatedAtMs = nowMillis(),
            ),
        )
    }

    private fun removeStaleTempApk() {
        val stale = File(File(cacheDir, UPDATES_SUBDIR), TEMP_APK_NAME)
        if (stale.isFile && nowMillis() - stale.lastModified() > STALE_TEMP_APK_MS) {
            stale.delete()
        }
    }

    private fun copyBounded(
        input: InputStream,
        destination: File,
        maxBytes: Long,
    ): Long {
        var total = 0L
        val buffer = ByteArray(64 * 1024)
        destination.outputStream().use { output ->
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                total += read
                if (total > maxBytes) {
                    throw IOException("Wear APK exceeds $maxBytes bytes")
                }
                output.write(buffer, 0, read)
            }
            output.flush()
        }
        return total
    }

    companion object {
        const val UPDATES_SUBDIR = "updates"
        const val TEMP_APK_NAME = "wear-update.apk"
        private val STALE_TEMP_APK_MS = TimeUnit.MINUTES.toMillis(15)

        fun create(context: Context): WearSelfUpdater {
            val appContext = context.applicationContext
            val pkgInfo = readOwnPackageInfo(appContext)
            return WearSelfUpdater(
                packageName = appContext.packageName,
                versionName = pkgInfo?.versionName ?: "",
                versionCode = pkgInfo?.longVersionCode ?: 0L,
                cacheDir = appContext.cacheDir,
                publisher = DataLayerWatchInfoPublisher(appContext),
                installer = AndroidWearApkInstaller(appContext),
                notifications = AndroidWearUpdateNotifications(appContext),
                stateStore = SharedPrefsWearUpdateStateStore(appContext),
            )
        }

        private fun readOwnPackageInfo(context: Context) =
            runCatching {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    context.packageManager.getPackageInfo(
                        context.packageName,
                        PackageManager.PackageInfoFlags.of(0),
                    )
                } else {
                    @Suppress("DEPRECATION")
                    context.packageManager.getPackageInfo(context.packageName, 0)
                }
            }.getOrNull()
    }
}

internal class DataLayerWatchInfoPublisher(context: Context) : WatchInfoPublisher {
    private val dataClient by lazy { Wearable.getDataClient(context.applicationContext) }

    override fun publish(snapshot: WatchInfoSnapshot) {
        val request =
            PutDataMapRequest.create(WatchProtocol.WATCH_INFO_PATH).apply {
                dataMap.putInt(WatchProtocol.KEY_VERSION, WatchProtocol.PAYLOAD_VERSION)
                dataMap.putString(WatchProtocol.KEY_WATCH_VERSION_NAME, snapshot.versionName)
                dataMap.putLong(WatchProtocol.KEY_WATCH_VERSION_CODE, snapshot.versionCode)
                dataMap.putBoolean(WatchProtocol.KEY_WATCH_CAN_INSTALL_PACKAGES, snapshot.canInstallPackages)
                dataMap.putString(WatchProtocol.KEY_WATCH_INSTALL_STATE, snapshot.installState)
                if (!snapshot.installMessage.isNullOrBlank()) {
                    dataMap.putString(WatchProtocol.KEY_WATCH_INSTALL_MESSAGE, snapshot.installMessage)
                }
                dataMap.putLong(WatchProtocol.KEY_WATCH_UPDATED_AT_MS, snapshot.updatedAtMs)
            }
        Tasks.await(dataClient.putDataItem(request.asPutDataRequest().setUrgent()), 10L, TimeUnit.SECONDS)
    }
}

internal class AndroidWearApkInstaller(private val context: Context) : WearApkInstaller {
    override fun canRequestPackageInstalls(): Boolean = context.packageManager.canRequestPackageInstalls()

    override fun readArchivePackageName(apkFile: File): String? {
        val info =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.packageManager.getPackageArchiveInfo(
                    apkFile.absolutePath,
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                context.packageManager.getPackageArchiveInfo(apkFile.absolutePath, 0)
            }
        return info?.packageName
    }

    override fun commitInstallSession(apkFile: File) {
        val installer = context.packageManager.packageInstaller
        for (existing in installer.mySessions) {
            runCatching { installer.abandonSession(existing.sessionId) }
        }
        val params =
            PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
                setAppPackageName(context.packageName)
                setSize(apkFile.length())
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
                }
            }
        val sessionId = installer.createSession(params)
        installer.openSession(sessionId).use { session ->
            session.openWrite(WearSelfUpdater.TEMP_APK_NAME, 0L, apkFile.length()).use { out ->
                apkFile.inputStream().use { input -> input.copyTo(out, 64 * 1024) }
                session.fsync(out)
            }
            val callbackIntent =
                Intent(context, WearUpdateResultReceiver::class.java)
                    .setAction(WearUpdateResultReceiver.ACTION_INSTALL_RESULT)
                    .setPackage(context.packageName)
            val mutableFlag = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            val pending =
                PendingIntent.getBroadcast(
                    context,
                    sessionId,
                    callbackIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or mutableFlag,
                )
            session.commit(pending.intentSender)
        }
    }

    override fun openUnknownSourcesSettingsIfAvailable(): Boolean {
        val intent =
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}"),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (intent.resolveActivity(context.packageManager) == null) return false
        return runCatching {
            context.startActivity(intent)
            true
        }.getOrDefault(false)
    }
}

internal class AndroidWearUpdateNotifications(private val context: Context) : WearUpdateNotifications {
    override fun showConfirmationPrompt(confirmIntent: Intent?) {
        val intent = confirmIntent ?: return
        ensureChannel()
        val tapIntent =
            PendingIntent.getActivity(
                context,
                NOTIFICATION_ID,
                Intent(intent).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val notification =
            NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_workout)
                .setContentTitle(context.getString(R.string.update_ready_title))
                .setContentText(context.getString(R.string.update_ready_tap))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setContentIntent(tapIntent)
                .setAutoCancel(true)
                .build()
        runCatching { manager().notify(NOTIFICATION_ID, notification) }
    }

    override fun showInstallFailed() {
        ensureChannel()
        val notification =
            NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_workout)
                .setContentTitle(context.getString(R.string.update_ready_title))
                .setContentText(context.getString(R.string.update_failed_body))
                .setAutoCancel(true)
                .build()
        runCatching { manager().notify(NOTIFICATION_ID, notification) }
    }

    override fun clear() {
        runCatching { manager().cancel(NOTIFICATION_ID) }
    }

    private fun ensureChannel() {
        manager().createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                context.getString(R.string.update_notification_channel),
                NotificationManager.IMPORTANCE_HIGH,
            ),
        )
    }

    private fun manager(): NotificationManager = context.getSystemService(NotificationManager::class.java)

    companion object {
        const val CHANNEL_ID = "app_updates"
        const val NOTIFICATION_ID = 42
    }
}
