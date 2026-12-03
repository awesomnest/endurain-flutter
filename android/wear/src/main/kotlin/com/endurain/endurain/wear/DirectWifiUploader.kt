package com.endurain.endurain.wear

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import java.io.DataOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID

/** Outcome of attempting a direct Wi-Fi `.fit` upload to the Endurain server. */
sealed interface DirectUploadResult {
    data object Uploaded : DirectUploadResult

    /** Direct upload is not configured or Wi-Fi/network is unavailable. */
    data object Skipped : DirectUploadResult

    data class Failed(val reason: String) : DirectUploadResult
}

/**
 * Uploads a binary `.fit` file directly from the watch to the user's Endurain
 * server (`POST {url}/api/v1/activities/upload` with `X-API-Key`) when
 * configured and an active Wi-Fi/network connection is available.
 *
 * Returning [DirectUploadResult.Uploaded] tells the sync pipeline to mark the
 * workout `UPLOADED_WIFI` and skip Bluetooth handoff to prevent duplicates.
 */
class DirectWifiUploader(
    private val settingsStore: WatchSettingsStore,
    private val isNetworkAvailable: () -> Boolean,
    private val connectionFactory: (String) -> HttpURLConnection = { url ->
        URL(url).openConnection() as HttpURLConnection
    },
) {
    constructor(context: Context, settingsStore: WatchSettingsStore) : this(
        settingsStore = settingsStore,
        isNetworkAvailable = { hasActiveWifiOrNetwork(context.applicationContext) },
    )

    fun isConfigured(): Boolean =
        !settingsStore.directUploadUrl().isNullOrBlank() &&
            !settingsStore.directUploadApiKey().isNullOrBlank()

    fun upload(
        sessionId: String,
        fitBytes: ByteArray,
    ): DirectUploadResult {
        val baseUrl = settingsStore.directUploadUrl()?.trim()?.trimEnd('/')
        val apiKey = settingsStore.directUploadApiKey()?.trim()
        if (baseUrl.isNullOrEmpty() || apiKey.isNullOrEmpty()) return DirectUploadResult.Skipped
        if (!isNetworkAvailable()) return DirectUploadResult.Skipped

        val endpoint = "$baseUrl/api/v1/activities/upload"
        val boundary = "----EndurainWear${UUID.randomUUID().toString().replace("-", "")}"
        val connection =
            try {
                connectionFactory(endpoint)
            } catch (error: Exception) {
                return DirectUploadResult.Failed(error.message ?: "Invalid server URL")
            }

        return try {
            connection.requestMethod = "POST"
            connection.connectTimeout = CONNECT_TIMEOUT_MS
            connection.readTimeout = READ_TIMEOUT_MS
            connection.doOutput = true
            connection.useCaches = false
            connection.setRequestProperty("X-API-Key", apiKey)
            connection.setRequestProperty("Content-Type", "multipart/form-data; boundary=$boundary")

            DataOutputStream(connection.outputStream).use { out ->
                out.writeBytes("--$boundary\r\n")
                out.writeBytes("Content-Disposition: form-data; name=\"file\"; filename=\"$sessionId.fit\"\r\n")
                out.writeBytes("Content-Type: application/octet-stream\r\n\r\n")
                out.write(fitBytes)
                out.writeBytes("\r\n--$boundary--\r\n")
                out.flush()
            }

            val code = connection.responseCode
            if (code in 200..299) {
                DirectUploadResult.Uploaded
            } else {
                DirectUploadResult.Failed("HTTP $code")
            }
        } catch (error: IOException) {
            DirectUploadResult.Failed(error.message ?: "Network error")
        } catch (error: Exception) {
            DirectUploadResult.Failed(error.message ?: "Upload error")
        } finally {
            connection.disconnect()
        }
    }

    companion object {
        private const val CONNECT_TIMEOUT_MS = 10_000
        private const val READ_TIMEOUT_MS = 20_000

        private fun hasActiveWifiOrNetwork(context: Context): Boolean {
            val cm = context.getSystemService(ConnectivityManager::class.java) ?: return false
            val network = cm.activeNetwork ?: return false
            val caps = cm.getNetworkCapabilities(network) ?: return false
            return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                (
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                        caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ||
                        caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
                )
        }
    }
}
