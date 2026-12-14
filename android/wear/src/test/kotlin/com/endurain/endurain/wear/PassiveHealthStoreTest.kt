package com.endurain.endurain.wear

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalDate
import java.time.ZoneId

class PassiveHealthStoreTest {
    @get:Rule
    val tempFolder = TemporaryFolder()

    private val zone: ZoneId = ZoneId.of("UTC")

    @Test
    fun `keeps daily steps monotonic tracks sync status and builds batch JSON`() {
        val now = LocalDate.of(2026, 12, 14).atTime(10, 0).atZone(zone).toInstant().toEpochMilli()
        val store = PassiveHealthStore(tempFolder.newFolder("health"), nowMillis = { now }, zoneProvider = { zone })

        assertEquals(4200, store.recordDailySteps("2026-12-14", 4200))
        // Lower value must not regress today's steps.
        assertEquals(4200, store.recordDailySteps("2026-12-14", 3100))
        assertEquals(4200, store.snapshot.value.todaySteps)

        store.recordHeartRate(now - 120_000L, 58)
        store.recordHeartRate(now - 60_000L, 62)
        store.recordHeartRate(now, 64)
        assertEquals(64, store.snapshot.value.latestHrBpm)

        val pending = store.pendingPayloads()
        assertEquals(1, pending.size)
        val payload = pending.single()
        assertEquals("2026-12-14", payload.dayKey)
        val batch = JSONObject(String(payload.jsonBytes, Charsets.UTF_8))
        assertEquals(4200, batch.getJSONArray("steps").getJSONObject(0).getInt("steps"))

        store.markDaySynced("2026-12-14", 4200, payload.sleepFingerprint, HealthDaySyncStatus.UPLOADED_WIFI)
        assertTrue(store.pendingPayloads().isEmpty())

        // More steps later re-marks the day pending with delta 800.
        assertEquals(800, store.recordDailySteps("2026-12-14", 5000))
        assertEquals(1, store.pendingPayloads().size)
    }

    @Test
    fun `prunes records older than retention window`() {
        val now = LocalDate.of(2026, 12, 14).atTime(12, 0).atZone(zone).toInstant().toEpochMilli()
        val store = PassiveHealthStore(tempFolder.newFolder("prune"), nowMillis = { now }, zoneProvider = { zone })
        store.recordDailySteps("2026-10-01", 3000)
        store.recordDailySteps("2026-12-14", 6000)

        val removed = store.pruneOlderThan(30)
        assertEquals(listOf("2026-10-01"), removed)
        assertEquals(listOf("2026-12-14"), store.allDayKeys())
    }

    @Test
    fun `direct wifi health uploader posts batch JSON with X-API-Key`() {
        val settings =
            object : WatchSettingsStore {
                override fun autoPauseEnabled(): Boolean? = null
                override fun saveAutoPauseEnabled(enabled: Boolean) {}
                override fun directUploadUrl(): String = "https://tadej.local/"
                override fun directUploadApiKey(): String = "secret-key-123"
            }
        var capturedUrl: String? = null
        var capturedApiKey: String? = null
        var capturedContentType: String? = null
        val capturedBody = ByteArrayOutputStream()

        val uploader =
            DirectWifiHealthUploader(
                settingsStore = settings,
                isNetworkAvailable = { true },
                connectionFactory = { url ->
                    capturedUrl = url
                    object : HttpURLConnection(URL(url)) {
                        override fun connect() {}
                        override fun disconnect() {}
                        override fun usingProxy(): Boolean = false
                        override fun setRequestProperty(key: String?, value: String?) {
                            if (key == "X-API-Key") capturedApiKey = value
                            if (key == "Content-Type") capturedContentType = value
                        }
                        override fun getOutputStream() = capturedBody
                        override fun getResponseCode(): Int = 200
                    }
                },
            )

        val body = """{"steps":[{"date":"2026-12-14","steps":7500}]}""".toByteArray(Charsets.UTF_8)
        val result = uploader.uploadBatch(body)
        assertEquals(DirectUploadResult.Uploaded, result)
        assertEquals("https://tadej.local/api/v1/health/sync/batch", capturedUrl)
        assertEquals("secret-key-123", capturedApiKey)
        assertNotNull(capturedContentType)
        assertTrue(capturedContentType!!.startsWith("application/json"))
        assertEquals(String(body, Charsets.UTF_8), capturedBody.toString(Charsets.UTF_8.name()))
        assertFalse(DirectWifiHealthUploader(settings, isNetworkAvailable = { false }).uploadBatch(body) is DirectUploadResult.Uploaded)
    }
}
