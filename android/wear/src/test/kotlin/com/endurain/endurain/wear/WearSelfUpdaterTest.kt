package com.endurain.endurain.wear

import android.content.pm.PackageInstaller
import com.endurain.endurain.watchlink.WatchProtocol
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.File
import java.nio.file.Files

class WearSelfUpdaterTest {
    private lateinit var tempDir: File
    private lateinit var cacheDir: File
    private val publisher = FakeWatchInfoPublisher()
    private val installer = FakeWearApkInstaller()
    private val notifications = FakeWearUpdateNotifications()
    private var nowMs = 1_800_000_000_000L

    @Before
    fun setUp() {
        tempDir = Files.createTempDirectory("wear-updater").toFile()
        cacheDir = File(tempDir, "cache").apply { mkdirs() }
    }

    @After
    fun tearDown() {
        tempDir.deleteRecursively()
    }

    private fun createUpdater(): WearSelfUpdater =
        WearSelfUpdater(
            packageName = "com.endurain.endurain",
            versionName = "0.12.7",
            versionCode = 1_000_032L,
            cacheDir = cacheDir,
            publisher = publisher,
            installer = installer,
            notifications = notifications,
            stateStore = InMemoryWearUpdateStateStore(),
            nowMillis = { nowMs },
            executor = { it.run() },
        )

    @Test
    fun watchVersionFormattingSubtractsTheWearOffset() {
        assertEquals(32, WatchProtocol.wearBuildNumber(1_000_032L))
        assertEquals("0.12.7+32", WatchProtocol.formatWatchVersionLabel("0.12.7", 1_000_032L))
        assertEquals("0.12.7+32", WatchProtocol.formatWatchVersionLabel("0.12.7+32", 1_000_032L))
        assertNull(WatchProtocol.formatWatchVersionLabel("  ", 1_000_032L))
    }

    @Test
    fun publishCurrentInfoReportsVersionAndPermissionState() {
        installer.canInstall = false
        val updater = createUpdater()

        updater.publishCurrentInfoSync()

        val last = publisher.published.last()
        assertEquals("0.12.7", last.versionName)
        assertEquals(1_000_032L, last.versionCode)
        assertFalse(last.canInstallPackages)
        assertEquals(WatchProtocol.INSTALL_STATE_IDLE, last.installState)
    }

    @Test
    fun receiveAndStageApkCommitsSessionAndCleansTempFileWhenPermitted() {
        installer.canInstall = true
        installer.archivePackage = "com.endurain.endurain"
        val updater = createUpdater()
        val payload = ByteArray(4096) { (it % 251).toByte() }

        updater.receiveAndStageApk(ByteArrayInputStream(payload))

        assertEquals(1, installer.committedBytes.size)
        assertTrue(payload.contentEquals(installer.committedBytes.single()))
        assertFalse(File(cacheDir, "updates/wear-update.apk").exists())
        assertEquals(
            listOf(WatchProtocol.INSTALL_STATE_RECEIVING),
            publisher.published.map { it.installState },
        )
    }

    @Test
    fun receiveAndStageApkReportsPermissionRequiredWhenUnknownSourcesDisabled() {
        installer.canInstall = false
        installer.archivePackage = "com.endurain.endurain"
        val updater = createUpdater()

        updater.receiveAndStageApk(ByteArrayInputStream(byteArrayOf(1, 2, 3, 4)))

        assertTrue(installer.committedBytes.isEmpty())
        assertFalse(File(cacheDir, "updates/wear-update.apk").exists())
        assertEquals(WatchProtocol.INSTALL_STATE_PERMISSION_REQUIRED, publisher.published.last().installState)

        // Once the one-time appops grant is enabled, refreshing info clears permission_required to idle.
        installer.canInstall = true
        updater.publishCurrentInfoSync()
        assertTrue(publisher.published.last().canInstallPackages)
        assertEquals(WatchProtocol.INSTALL_STATE_IDLE, publisher.published.last().installState)
    }

    @Test
    fun receiveAndStageApkRejectsForeignOrCorruptPackage() {
        installer.canInstall = true
        installer.archivePackage = "com.other.app"
        val updater = createUpdater()

        updater.receiveAndStageApk(ByteArrayInputStream(byteArrayOf(9, 8, 7)))

        assertTrue(installer.committedBytes.isEmpty())
        assertFalse(File(cacheDir, "updates/wear-update.apk").exists())
        assertEquals(WatchProtocol.INSTALL_STATE_FAILED, publisher.published.last().installState)
    }

    @Test
    fun pendingConfirmationAndPackageReplacedTransitionCleanly() {
        installer.canInstall = true
        val updater = createUpdater()

        updater.onPendingUserConfirmation(launchDirectly = false)
        assertEquals(1, notifications.confirmCount)
        assertEquals(WatchProtocol.INSTALL_STATE_PENDING_CONFIRM, publisher.published.last().installState)

        updater.onPackageReplaced()
        assertEquals(1, notifications.clearCount)
        assertEquals(WatchProtocol.INSTALL_STATE_INSTALLED, publisher.published.last().installState)
    }

    @Test
    fun userAbortedConfirmationReturnsToIdleWithoutFailureNotification() {
        val updater = createUpdater()

        updater.onInstallFailed(PackageInstaller.STATUS_FAILURE_ABORTED, "Aborted")
        assertEquals(WatchProtocol.INSTALL_STATE_IDLE, publisher.published.last().installState)
        assertEquals(0, notifications.failureCount)

        updater.onInstallFailed(PackageInstaller.STATUS_FAILURE_CONFLICT, "Signature mismatch")
        assertEquals(WatchProtocol.INSTALL_STATE_FAILED, publisher.published.last().installState)
        assertEquals(1, notifications.failureCount)
    }

    private class FakeWatchInfoPublisher : WatchInfoPublisher {
        val published = mutableListOf<WatchInfoSnapshot>()

        override fun publish(snapshot: WatchInfoSnapshot) {
            published += snapshot
        }
    }

    private class FakeWearApkInstaller : WearApkInstaller {
        var canInstall = true
        var archivePackage: String? = "com.endurain.endurain"
        val committedBytes = mutableListOf<ByteArray>()

        override fun canRequestPackageInstalls(): Boolean = canInstall

        override fun readArchivePackageName(apkFile: File): String? = archivePackage

        override fun commitInstallSession(apkFile: File) {
            committedBytes += apkFile.readBytes()
        }

        override fun openUnknownSourcesSettingsIfAvailable(): Boolean = false
    }

    private class FakeWearUpdateNotifications : WearUpdateNotifications {
        var confirmCount = 0
        var failureCount = 0
        var clearCount = 0

        override fun showConfirmationPrompt(confirmIntent: android.content.Intent?) {
            confirmCount++
        }

        override fun showInstallFailed() {
            failureCount++
        }

        override fun clear() {
            clearCount++
        }
    }
}
