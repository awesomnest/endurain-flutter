package com.endurain.endurain.watch

import android.app.Application
import android.os.Looper
import com.endurain.endurain.watchlink.HandoffFileStore
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.io.File
import java.nio.file.Files
import java.util.concurrent.AbstractExecutorService
import java.util.concurrent.TimeUnit

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], application = Application::class)
class WatchOtaChannelTest {
    private lateinit var directory: File
    private lateinit var inbox: HandoffFileStore
    private lateinit var fitInbox: WatchFitInbox
    private val link = FakeOtaWatchLink()
    private lateinit var channel: WatchTransportChannel

    @Before
    fun setUp() {
        directory = Files.createTempDirectory("watch-ota").toFile()
        inbox = HandoffFileStore(File(directory, "watch_inbox"))
        fitInbox = WatchFitInbox(File(directory, WatchFitInbox.DIRECTORY_NAME))
        channel = WatchTransportChannel(link, inbox, SynchronousExecutor(), fitInbox)
    }

    @After
    fun tearDown() {
        directory.deleteRecursively()
    }

    @Test
    fun watchInfoReturnsFormattedWatchMetadata() {
        link.deviceInfo =
            WatchDeviceInfo(
                versionName = "0.12.7",
                versionCode = 1_000_032L,
                versionLabel = "0.12.7+32",
                canInstallPackages = true,
                installState = "idle",
                installMessage = null,
                updatedAtMs = 1_800_000_000_000L,
            )

        val res = call("watchInfo", mapOf("version" to 1))
        assertTrue(res.succeeded)
        @Suppress("UNCHECKED_CAST")
        val payload = res.value as Map<String, Any?>
        assertEquals("0.12.7", payload["versionName"])
        assertEquals(1_000_032L, payload["versionCode"])
        assertEquals("0.12.7+32", payload["versionLabel"])
        assertEquals(true, payload["canInstallPackages"])
        assertEquals("idle", payload["installState"])
    }

    @Test
    fun pushWearApkStreamsProgressEventsAndCompletes() {
        val apkFile = File(directory, "wear-release.apk").apply { writeBytes(byteArrayOf(1, 2, 3, 4)) }
        val emittedEvents = mutableListOf<Map<String, Any?>>()
        channel.onListen(
            null,
            object : EventChannel.EventSink {
                @Suppress("UNCHECKED_CAST")
                override fun success(event: Any?) {
                    if (event is Map<*, *>) {
                        emittedEvents += event as Map<String, Any?>
                    }
                }

                override fun error(errorCode: String?, errorMessage: String?, errorDetails: Any?) {}

                override fun endOfStream() {}
            },
        )
        shadowOf(Looper.getMainLooper()).idle()

        val res = call("pushWearApk", mapOf("version" to 1, "filePath" to apkFile.absolutePath))
        assertTrue(res.succeeded)
        assertEquals(apkFile.absolutePath, link.pushedApk?.absolutePath)

        val progressEvents = emittedEvents.filter { it["type"] == "wearApkProgress" }
        assertEquals(listOf(0.5, 1.0), progressEvents.map { it["progress"] })
    }

    @Test
    fun pushWearApkRequiresFilePath() {
        val res = call("pushWearApk", mapOf("version" to 1))
        assertEquals(WatchTransportChannel.ERROR_INVALID_ARGUMENTS, res.errorCode)
    }

    @Test
    fun watchInfoChangeSignalForwardsToEventStream() {
        val emittedEvents = mutableListOf<Map<String, Any?>>()
        channel.register(NoopBinaryMessenger)
        channel.onListen(
            null,
            object : EventChannel.EventSink {
                @Suppress("UNCHECKED_CAST")
                override fun success(event: Any?) {
                    if (event is Map<*, *>) {
                        emittedEvents += event as Map<String, Any?>
                    }
                }

                override fun error(errorCode: String?, errorMessage: String?, errorDetails: Any?) {}

                override fun endOfStream() {}
            },
        )
        shadowOf(Looper.getMainLooper()).idle()

        assertNotNull(WatchInfoEvents.listener)
        WatchInfoEvents.notifyWatchInfoChanged()
        shadowOf(Looper.getMainLooper()).idle()

        assertTrue(emittedEvents.any { it["type"] == "watchInfoChanged" })
        channel.unregister()
    }

    private fun call(method: String, arguments: Map<String, Any?>): CapturingMethodResult {
        val result = CapturingMethodResult()
        channel.onMethodCall(MethodCall(method, arguments), result)
        shadowOf(Looper.getMainLooper()).idle()
        return result
    }

    private class FakeOtaWatchLink : WatchLink {
        var deviceInfo: WatchDeviceInfo? = null
        var pushedApk: File? = null

        override fun linkStatus(): String = "connected"

        override fun watchInfo(): WatchDeviceInfo? = deviceInfo

        override fun pushWearApk(apkFile: File, onProgress: (Double) -> Unit) {
            pushedApk = apkFile
            onProgress(0.5)
            onProgress(1.0)
        }

        override fun pullPendingHandoffs(inbox: HandoffFileStore) {}

        override fun acknowledge(sessionId: String) {}

        override fun pullPendingFitHandoffs(fitInbox: WatchFitInbox) {}

        override fun acknowledgeFit(sessionId: String) {}

        override fun publishSettings(settings: WatchSettings) {}

        override fun pushRoute(routeId: String, routeJson: ByteArray) {}

        override fun deleteRoute(routeId: String) {}

        override fun startObserving(onLinkStatusChanged: (String) -> Unit) {}

        override fun stopObserving() {}
    }

    private class CapturingMethodResult : MethodChannel.Result {
        var value: Any? = null
        var succeeded = false
        var errorCode: String? = null

        override fun success(result: Any?) {
            succeeded = true
            value = result
        }

        override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
            this.errorCode = errorCode
        }

        override fun notImplemented() {
            errorCode = "notImplemented"
        }
    }

    private object NoopBinaryMessenger : io.flutter.plugin.common.BinaryMessenger {
        override fun send(channel: String, message: java.nio.ByteBuffer?) {}

        override fun send(
            channel: String,
            message: java.nio.ByteBuffer?,
            callback: io.flutter.plugin.common.BinaryMessenger.BinaryReply?,
        ) {}

        override fun setMessageHandler(
            channel: String,
            handler: io.flutter.plugin.common.BinaryMessenger.BinaryMessageHandler?,
        ) {}
    }

    private class SynchronousExecutor : AbstractExecutorService() {
        private var isDown = false

        override fun execute(command: Runnable) = command.run()

        override fun shutdown() {
            isDown = true
        }

        override fun shutdownNow(): MutableList<Runnable> = mutableListOf()

        override fun isShutdown(): Boolean = isDown

        override fun isTerminated(): Boolean = isDown

        override fun awaitTermination(timeout: Long, unit: TimeUnit): Boolean = true
    }
}
