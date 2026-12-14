package com.endurain.endurain.wear

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

/**
 * Uploads a daily passive health JSON batch directly from the watch to the
 * user's Endurain server (`POST {url}/api/v1/health/sync/batch` with `X-API-Key`)
 * over active Wi-Fi/network when configured in watch settings.
 *
 * Returning [DirectUploadResult.Uploaded] skips Bluetooth handoff for that day
 * so the watch can sync directly to the home NAS without needing the phone.
 */
class DirectWifiHealthUploader(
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

    fun uploadBatch(batchJsonBytes: ByteArray): DirectUploadResult {
        val baseUrl = settingsStore.directUploadUrl()?.trim()?.trimEnd('/')
        val apiKey = settingsStore.directUploadApiKey()?.trim()
        if (baseUrl.isNullOrEmpty() || apiKey.isNullOrEmpty()) return DirectUploadResult.Skipped
        if (!isNetworkAvailable()) return DirectUploadResult.Skipped

        val endpoint = "$baseUrl/api/v1/health/sync/batch"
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
            connection.setRequestProperty("Content-Type", "application/json; charset=utf-8")

            connection.outputStream.use { out ->
                out.write(batchJsonBytes)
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
