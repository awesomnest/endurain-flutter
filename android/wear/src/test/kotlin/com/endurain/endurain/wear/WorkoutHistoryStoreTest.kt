package com.endurain.endurain.wear

import com.endurain.endurain.watchlink.HandoffFileStore
import com.endurain.endurain.watchlink.WatchRecordingStore
import com.endurain.endurain.watchlink.WatchSport
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.nio.file.Files

@OptIn(ExperimentalCoroutinesApi::class)
class WorkoutHistoryStoreTest {
    private lateinit var root: File
    private lateinit var historyStore: WorkoutHistoryStore

    @Before
    fun setUp() {
        root = Files.createTempDirectory("fit-history").toFile()
        historyStore = WorkoutHistoryStore(File(root, "fit_history"))
    }

    @After
    fun tearDown() {
        root.deleteRecursively()
    }

    private fun sampleEntry(
        sessionId: String = "sess-1",
        sport: WatchSport = WatchSport.TREADMILL,
        endedAt: Long = 1_800_000_600_000L,
    ) = WorkoutHistoryEntry(
        sessionId = sessionId,
        sport = sport,
        startedAtMillis = endedAt - 600_000L,
        endedAtMillis = endedAt,
        elapsedMillis = 600_000L,
        distanceMeters = 2_000.0,
        pointCount = 120,
        status = WorkoutSyncStatus.PENDING,
    )

    @Test
    fun persistsFitBytesMetadataAndStatusTransitions() {
        val bytes = byteArrayOf(14, 0x20, 1, 2, 3)
        historyStore.save(sampleEntry("s1", endedAt = 1_000L), bytes)
        historyStore.save(sampleEntry("s2", endedAt = 2_000L), byteArrayOf(9, 8, 7))

        val listed = historyStore.list()
        assertEquals(listOf("s2", "s1"), listed.map { it.sessionId })
        assertArrayEquals(bytes, historyStore.readFitBytes("s1"))
        assertEquals(2, historyStore.pendingCount())

        historyStore.updateStatus("s1", WorkoutSyncStatus.FAILED, lastError = "HTTP 500")
        assertEquals(WorkoutSyncStatus.FAILED, historyStore.get("s1")?.status)
        assertEquals("HTTP 500", historyStore.get("s1")?.lastError)
        assertEquals(2, historyStore.pendingCount())

        historyStore.updateStatus("s1", WorkoutSyncStatus.SYNCED_PHONE, lastError = null)
        assertEquals(WorkoutSyncStatus.SYNCED_PHONE, historyStore.get("s1")?.status)
        assertNull(historyStore.get("s1")?.lastError)
        assertEquals(1, historyStore.pendingCount())

        historyStore.updateStatus("s2", WorkoutSyncStatus.UPLOADED_WIFI)
        assertEquals(0, historyStore.pendingCount())
    }

    @Test
    fun directWifiUploadMarksUploadedWifiAndSkipsBluetoothHandoff() =
        runTest {
            val dataLayer = FakeFitDataLayer()
            val settings = FakeExtendedSettings(url = "https://endurain.local", apiKey = "secret-key")
            var capturedHeader: String? = null
            val uploader =
                DirectWifiUploader(
                    settingsStore = settings,
                    isNetworkAvailable = { true },
                    connectionFactory = { endpoint ->
                        FakeHttpConnection(endpoint, responseCodeToReturn = 201) { header ->
                            capturedHeader = header
                        }
                    },
                )
            val link =
                PhoneLink(
                    outbox = HandoffFileStore(File(root, "outbox")),
                    dataLayer = dataLayer,
                    settingsStore = settings,
                    scope = TestScope(StandardTestDispatcher(testScheduler)),
                    nowMillis = { 1_800_000_700_000L },
                    onWaitingCountChanged = {},
                    historyStore = historyStore,
                    directUploader = uploader,
                )

            link.enqueueFit(sampleEntry("wifi-1"), byteArrayOf(1, 2, 3, 4))
            runCurrent()

            assertEquals("secret-key", capturedHeader)
            assertEquals(WorkoutSyncStatus.UPLOADED_WIFI, historyStore.get("wifi-1")?.status)
            assertTrue("Bluetooth handoff must be skipped after Wi-Fi upload", dataLayer.publishedFit.isEmpty())
            assertEquals(0, link.waitingCount.value)
        }

    @Test
    fun bluetoothFitHandoffMarksSyncedOnAckAndSupportsRetryAfterFailure() =
        runTest {
            val dataLayer = FakeFitDataLayer()
            dataLayer.fitPublishFailure = IOException("watch offline")
            val settings = FakeExtendedSettings()
            val link =
                PhoneLink(
                    outbox = HandoffFileStore(File(root, "outbox")),
                    dataLayer = dataLayer,
                    settingsStore = settings,
                    scope = TestScope(StandardTestDispatcher(testScheduler)),
                    nowMillis = { 1_800_000_700_000L },
                    onWaitingCountChanged = {},
                    historyStore = historyStore,
                )

            link.enqueueFit(sampleEntry("bt-1"), byteArrayOf(5, 6, 7))
            runCurrent()

            assertEquals(WorkoutSyncStatus.FAILED, historyStore.get("bt-1")?.status)
            assertEquals(1, link.waitingCount.value)

            dataLayer.fitPublishFailure = null
            link.retryHistoryEntry("bt-1")
            runCurrent()

            assertEquals(listOf("bt-1"), dataLayer.publishedFit)
            assertEquals(WorkoutSyncStatus.PENDING, historyStore.get("bt-1")?.status)

            link.fitAcknowledged("bt-1")
            runCurrent()

            assertEquals(WorkoutSyncStatus.SYNCED_PHONE, historyStore.get("bt-1")?.status)
            assertEquals(listOf("bt-1"), dataLayer.deletedFit)
            assertEquals(0, link.waitingCount.value)
        }

    @Test
    fun indoorWorkoutWithManualLapAndBleOverridesEncodesValidFit() =
        runTest {
            val gateway = FakeGateway()
            val platform = FakePlatform { 1_800_000_000_000L + testScheduler.currentTime }
            val bleFlow =
                MutableStateFlow(
                    BleSensorUiState(
                        saved = listOf(SavedBleSensor("AA:BB", "Chest", BleSensorType.HEART_RATE)),
                        connectedAddresses = setOf("AA:BB"),
                        reading = BleSensorReading(heartRateBpm = 165, cadenceRpm = 90, powerWatts = 240),
                    ),
                )
            val bleSource =
                object : BleSensorSource {
                    override val state = bleFlow

                    override fun connectSaved() {}

                    override fun disconnectAll() {}
                }
            var savedFit: Pair<WorkoutHistoryEntry, ByteArray>? = null
            val recorder =
                WorkoutRecorder(
                    gateway = gateway,
                    store = WatchRecordingStore(File(root, "recording")),
                    handoffs = HandoffSink { _, _ -> },
                    lastWorkout = LastWorkoutSink {},
                    platform = platform,
                    countdownSetting = FakeCountdownSetting(),
                    phoneSettings = FakeExtendedSettings(),
                    scope = this,
                    ioDispatcher = StandardTestDispatcher(testScheduler),
                    fitHandoffs = FitHandoffSink { entry, bytes -> savedFit = entry to bytes },
                    bleSensors = bleSource,
                )

            recorder.start(WatchSport.INDOOR_RIDE)
            runCurrent()

            // Wrist HR 120 must be overridden by chest strap 165
            gateway.registered!!.onUpdate(
                ExerciseSnapshot(GatewayExerciseState.ACTIVE, heartRateBpm = 120, heartRateAtMillis = 1_800_000_001_000L),
            )
            assertEquals(165, recorder.state.value.heartRateBpm)
            assertEquals(90, recorder.state.value.cadenceRpm)
            assertEquals(240, recorder.state.value.powerWatts)

            recorder.markLap()
            assertEquals(1, recorder.state.value.lapCount)

            recorder.end()
            runCurrent()

            val fit = savedFit
            assertNotNull(fit)
            assertEquals(WatchSport.INDOOR_RIDE, fit!!.first.sport)
            assertEquals(".FIT", String(fit.second, 8, 4, Charsets.US_ASCII))
        }

    private class FakeExtendedSettings(
        private val url: String? = null,
        private val apiKey: String? = null,
    ) : WatchSettingsStore {
        private var autoPause: Boolean? = null

        override fun autoPauseEnabled(): Boolean? = autoPause

        override fun saveAutoPauseEnabled(enabled: Boolean) {
            autoPause = enabled
        }

        override fun directUploadUrl(): String? = url

        override fun directUploadApiKey(): String? = apiKey
    }

    private class FakeFitDataLayer : PhoneDataLayer {
        val publishedFit = mutableListOf<String>()
        val deletedFit = mutableListOf<String>()
        var fitPublishFailure: Exception? = null

        override suspend fun publishHandoff(sessionId: String, data: ByteArray) {}

        override suspend fun deleteHandoff(sessionId: String) {}

        override suspend fun acknowledgedSessionIds(): List<String> = emptyList()

        override suspend fun autoPauseEnabled(): Boolean? = null

        override suspend fun publishFitHandoff(entry: WorkoutHistoryEntry, fitBytes: ByteArray) {
            fitPublishFailure?.let { throw it }
            publishedFit += entry.sessionId
        }

        override suspend fun deleteFitHandoff(sessionId: String) {
            deletedFit += sessionId
        }
    }

    private class FakeHttpConnection(
        endpoint: String,
        private val responseCodeToReturn: Int,
        private val onApiKey: (String?) -> Unit,
    ) : HttpURLConnection(URL(endpoint)) {
        private val out = ByteArrayOutputStream()

        override fun setRequestProperty(key: String?, value: String?) {
            super.setRequestProperty(key, value)
            if (key == "X-API-Key") onApiKey(value)
        }

        override fun getOutputStream(): OutputStream = out

        override fun getResponseCode(): Int = responseCodeToReturn

        override fun disconnect() {}

        override fun usingProxy(): Boolean = false

        override fun connect() {}
    }
}
