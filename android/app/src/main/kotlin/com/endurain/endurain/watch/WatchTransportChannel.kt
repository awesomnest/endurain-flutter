package com.endurain.endurain.watch

import android.os.Handler
import android.os.Looper
import android.util.Log
import com.endurain.endurain.watchlink.HandoffFileStore
import com.endurain.endurain.watchlink.WatchProtocol
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Serves the Dart `WatchTransportChannelContract` from a [WatchLink] and the
 * phone's durable JSON and binary `.fit` inboxes.
 *
 * Methods: `linkStatus`, `drainHandoffs`, `acknowledgeHandoff`,
 * `drainFitHandoffs`, `acknowledgeFitHandoff`, `publishSettings`, `pushRoute`,
 * and `deleteRoute`, each with a `version` argument that must match
 * [WatchProtocol.PAYLOAD_VERSION].
 * Events: `linkStatusChanged` and `handoffAvailable`.
 */
class WatchTransportChannel(
    private val link: WatchLink,
    private val inbox: HandoffFileStore,
    private val executor: ExecutorService = Executors.newSingleThreadExecutor(),
    private val fitInbox: WatchFitInbox =
        WatchFitInbox(File(inbox.directory.parentFile ?: inbox.directory, WatchFitInbox.DIRECTORY_NAME)),
    private val healthInbox: HandoffFileStore =
        HandoffFileStore(File(inbox.directory.parentFile ?: inbox.directory, WatchHealthInbox.DIRECTORY_NAME)),
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private val handoffListener: () -> Unit = {
        mainHandler.post { send(mapOf("type" to "handoffAvailable")) }
    }
    private val watchInfoListener: () -> Unit = {
        mainHandler.post { send(mapOf("type" to "watchInfoChanged")) }
    }

    fun register(messenger: BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also { it.setMethodCallHandler(this) }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also { it.setStreamHandler(this) }
        WatchHandoffEvents.listener = handoffListener
        WatchInfoEvents.listener = watchInfoListener
    }

    fun unregister() {
        // Only this channel's own listener: a newer engine may have replaced it.
        WatchHandoffEvents.clearListener(handoffListener)
        WatchInfoEvents.clearListener(watchInfoListener)
        link.stopObserving()
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        eventSink = null
        executor.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method !in KNOWN_METHODS) {
            result.notImplemented()
            return
        }
        val version = (call.argument<Any>("version") as? Number)?.toInt()
        if (version != WatchProtocol.PAYLOAD_VERSION) {
            result.error(ERROR_UNSUPPORTED_VERSION, "Unsupported watch transport version", null)
            return
        }
        when (call.method) {
            "linkStatus" -> runInBackground(result) { link.linkStatus() }
            "watchInfo" -> runInBackground(result) { link.watchInfo()?.toChannelMap() }
            "pushWearApk" -> handlePushWearApk(call, result)
            "drainHandoffs" -> handleDrainHandoffs(result)
            "acknowledgeHandoff" -> handleAcknowledgeHandoff(call, result)
            "drainFitHandoffs" -> handleDrainFitHandoffs(result)
            "acknowledgeFitHandoff" -> handleAcknowledgeFitHandoff(call, result)
            "drainHealthHandoffs" -> handleDrainHealthHandoffs(result)
            "acknowledgeHealthHandoff" -> handleAcknowledgeHealthHandoff(call, result)
            "publishSettings" -> handlePublishSettings(call, result)
            "pushRoute" -> handlePushRoute(call, result)
            "deleteRoute" -> handleDeleteRoute(call, result)
        }
    }

    private fun handleDrainHandoffs(result: MethodChannel.Result) {
        executor.execute {
            val handoffs =
                try {
                    link.pullPendingHandoffs(inbox)
                    readInbox(inbox)
                } catch (error: Exception) {
                    Log.w(TAG, "Could not read the watch inbox", error)
                    mainHandler.post {
                        result.error(ERROR_STORE_READ_FAILED, "Could not read the watch inbox", null)
                    }
                    return@execute
                }
            mainHandler.post { result.success(handoffs) }
        }
    }

    private fun handleAcknowledgeHandoff(call: MethodCall, result: MethodChannel.Result) {
        val sessionId = call.argument<String>("sessionId")
        if (sessionId.isNullOrEmpty()) {
            result.error(ERROR_INVALID_ARGUMENTS, "Missing sessionId", null)
            return
        }
        runInBackground(result) {
            inbox.remove(sessionId)
            link.acknowledge(sessionId)
            null
        }
    }

    private fun handleDrainFitHandoffs(result: MethodChannel.Result) {
        executor.execute {
            val handoffs =
                try {
                    link.pullPendingFitHandoffs(fitInbox)
                    fitInbox.readChannelPayloads()
                } catch (error: Exception) {
                    Log.w(TAG, "Could not read the watch FIT inbox", error)
                    mainHandler.post {
                        result.error(ERROR_STORE_READ_FAILED, "Could not read the watch FIT inbox", null)
                    }
                    return@execute
                }
            mainHandler.post { result.success(handoffs) }
        }
    }

    private fun handleAcknowledgeFitHandoff(call: MethodCall, result: MethodChannel.Result) {
        val sessionId = call.argument<String>("sessionId")
        if (sessionId.isNullOrEmpty()) {
            result.error(ERROR_INVALID_ARGUMENTS, "Missing sessionId", null)
            return
        }
        runInBackground(result) {
            fitInbox.remove(sessionId)
            link.acknowledgeFit(sessionId)
            null
        }
    }

    private fun handleDrainHealthHandoffs(result: MethodChannel.Result) {
        executor.execute {
            val handoffs =
                try {
                    link.pullPendingHealthHandoffs(healthInbox)
                    readHealthInbox(healthInbox)
                } catch (error: Exception) {
                    Log.w(TAG, "Could not read the watch health inbox", error)
                    mainHandler.post {
                        result.error(ERROR_STORE_READ_FAILED, "Could not read the watch health inbox", null)
                    }
                    return@execute
                }
            mainHandler.post { result.success(handoffs) }
        }
    }

    private fun handleAcknowledgeHealthHandoff(call: MethodCall, result: MethodChannel.Result) {
        val dayKey = call.argument<String>("dayKey")
        if (dayKey.isNullOrEmpty()) {
            result.error(ERROR_INVALID_ARGUMENTS, "Missing dayKey", null)
            return
        }
        runInBackground(result) {
            healthInbox.remove(dayKey)
            link.acknowledgeHealth(dayKey)
            null
        }
    }

    private fun handlePublishSettings(call: MethodCall, result: MethodChannel.Result) {
        val enabled = call.argument<Any>(WatchProtocol.KEY_AUTO_PAUSE_ENABLED) as? Boolean
        val delaySeconds = (call.argument<Any>(WatchProtocol.KEY_AUTO_PAUSE_DELAY_SECONDS) as? Number)?.toInt()
        if (enabled == null || delaySeconds == null || delaySeconds < WatchProtocol.MIN_AUTO_PAUSE_DELAY_SECONDS) {
            result.error(ERROR_INVALID_ARGUMENTS, "Missing or malformed auto-pause settings", null)
            return
        }
        val maxHrRaw = call.argument<Any>(WatchProtocol.KEY_MAX_HR)
        val restingHrRaw = call.argument<Any>(WatchProtocol.KEY_RESTING_HR)
        val maxHr = (maxHrRaw as? Number)?.toInt()
        val restingHr = (restingHrRaw as? Number)?.toInt()
        if ((maxHrRaw != null && (maxHr == null || maxHr <= 0)) ||
            (restingHrRaw != null && (restingHr == null || restingHr <= 0))
        ) {
            result.error(ERROR_INVALID_ARGUMENTS, "Malformed heart rate settings", null)
            return
        }
        val directUploadUrlRaw = call.argument<Any>(WatchProtocol.KEY_DIRECT_UPLOAD_URL)
        val directUploadApiKeyRaw = call.argument<Any>(WatchProtocol.KEY_DIRECT_UPLOAD_API_KEY)
        if ((directUploadUrlRaw != null && directUploadUrlRaw !is String) ||
            (directUploadApiKeyRaw != null && directUploadApiKeyRaw !is String)
        ) {
            result.error(ERROR_INVALID_ARGUMENTS, "Malformed direct upload settings", null)
            return
        }
        val passiveHealthRaw = call.argument<Any>(WatchProtocol.KEY_PASSIVE_HEALTH_ENABLED)
        if (passiveHealthRaw != null && passiveHealthRaw !is Boolean) {
            result.error(ERROR_INVALID_ARGUMENTS, "Malformed passive health setting", null)
            return
        }
        val passiveHealthEnabled = (passiveHealthRaw as? Boolean) ?: true
        val directUploadUrl = (directUploadUrlRaw as? String)?.trim()?.takeIf { it.isNotEmpty() }
        val directUploadApiKey = (directUploadApiKeyRaw as? String)?.trim()?.takeIf { it.isNotEmpty() }
        runInBackground(result) {
            link.publishSettings(
                WatchSettings(
                    autoPauseEnabled = enabled,
                    autoPauseDelaySeconds = delaySeconds,
                    maxHr = maxHr,
                    restingHr = restingHr,
                    directUploadUrl = directUploadUrl,
                    directUploadApiKey = directUploadApiKey,
                    passiveHealthEnabled = passiveHealthEnabled,
                ),
            )
            null
        }
    }

    private fun handlePushRoute(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")?.trim()
        val name = call.argument<String>("name")?.trim()
        val pointsJson = call.argument<String>("pointsJson")
        if (id.isNullOrEmpty() || name.isNullOrEmpty() || pointsJson.isNullOrEmpty()) {
            result.error(ERROR_INVALID_ARGUMENTS, "Missing route id, name, or pointsJson", null)
            return
        }
        val payloadBytes =
            try {
                val points = JSONArray(pointsJson)
                if (points.length() == 0) {
                    result.error(ERROR_INVALID_ARGUMENTS, "Route must contain at least one point", null)
                    return
                }
                JSONObject()
                    .put("id", id)
                    .put("name", name)
                    .put("points", points)
                    .toString()
                    .toByteArray(Charsets.UTF_8)
            } catch (_: JSONException) {
                result.error(ERROR_INVALID_ARGUMENTS, "Malformed pointsJson", null)
                return
            }
        if (payloadBytes.size > WatchProtocol.MAX_PAYLOAD_BYTES) {
            result.error(ERROR_INVALID_ARGUMENTS, "Route payload exceeds size limit", null)
            return
        }
        runInBackground(result) {
            link.pushRoute(id, payloadBytes)
            null
        }
    }

    private fun handleDeleteRoute(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")?.trim()
        if (id.isNullOrEmpty()) {
            result.error(ERROR_INVALID_ARGUMENTS, "Missing route id", null)
            return
        }
        runInBackground(result) {
            link.deleteRoute(id)
            null
        }
    }

    private fun handlePushWearApk(call: MethodCall, result: MethodChannel.Result) {
        val filePath = call.argument<String>("filePath")?.trim()
        if (filePath.isNullOrEmpty()) {
            result.error(ERROR_INVALID_ARGUMENTS, "Missing filePath", null)
            return
        }
        executor.execute {
            try {
                link.pushWearApk(File(filePath)) { progress ->
                    mainHandler.post {
                        send(mapOf("type" to "wearApkProgress", "progress" to progress))
                    }
                }
                mainHandler.post { result.success(null) }
            } catch (error: Exception) {
                Log.w(TAG, "Wear APK transfer failed", error)
                val msg = error.message?.takeIf { it.isNotBlank() } ?: error.javaClass.simpleName
                mainHandler.post { result.error(ERROR_TRANSFER_FAILED, msg, null) }
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        eventSink = events
        link.startObserving { status ->
            mainHandler.post { send(mapOf("type" to "linkStatusChanged", "linkStatus" to status)) }
        }
        executor.execute {
            val status = link.linkStatus()
            val hasPending =
                inbox.entries().isNotEmpty() ||
                    fitInbox.entries().isNotEmpty() ||
                    healthInbox.entries().isNotEmpty()
            mainHandler.post {
                send(mapOf("type" to "linkStatusChanged", "linkStatus" to status))
                if (hasPending) send(mapOf("type" to "handoffAvailable"))
            }
        }
    }

    override fun onCancel(arguments: Any?) {
        link.stopObserving()
        eventSink = null
    }

    private fun send(event: Map<String, Any?>) {
        eventSink?.success(event)
    }

    private fun runInBackground(result: MethodChannel.Result, work: () -> Any?) {
        executor.execute {
            try {
                val value = work()
                mainHandler.post { result.success(value) }
            } catch (error: Exception) {
                Log.w(TAG, "Watch transport call failed", error)
                mainHandler.post { result.error(ERROR_STORE_READ_FAILED, error.javaClass.simpleName, null) }
            }
        }
    }

    companion object {
        private const val TAG = "EndurainWatch"
        const val METHOD_CHANNEL = "endurain/watch_transport/methods"
        const val EVENT_CHANNEL = "endurain/watch_transport/events"
        const val ERROR_INVALID_ARGUMENTS = "invalid_arguments"
        const val ERROR_UNSUPPORTED_VERSION = "unsupported_version"
        const val ERROR_STORE_READ_FAILED = "store_read_failed"
        const val ERROR_TRANSFER_FAILED = "transfer_failed"
        private val KNOWN_METHODS =
            setOf(
                "linkStatus",
                "watchInfo",
                "pushWearApk",
                "drainHandoffs",
                "acknowledgeHandoff",
                "drainFitHandoffs",
                "acknowledgeFitHandoff",
                "drainHealthHandoffs",
                "acknowledgeHealthHandoff",
                "publishSettings",
                "pushRoute",
                "deleteRoute",
            )

        /**
         * Every readable envelope in [inbox], as plain maps and lists the
         * Flutter codec accepts. An unreadable file is left in place (and
         * skipped) so a later app version can still read it.
         */
        fun readInbox(inbox: HandoffFileStore): List<Map<String, Any?>> =
            inbox.entries().mapNotNull { entry ->
                try {
                    toMap(JSONObject(entry.file.readText()))
                } catch (_: JSONException) {
                    null
                } catch (_: java.io.IOException) {
                    null
                }
            }

        /** Every readable daily passive health batch in [healthInbox] paired with its `dayKey`. */
        fun readHealthInbox(healthInbox: HandoffFileStore): List<Map<String, Any?>> =
            healthInbox.entries().mapNotNull { entry ->
                try {
                    mapOf(
                        "dayKey" to entry.sessionId,
                        "batch" to toMap(JSONObject(entry.file.readText())),
                    )
                } catch (_: JSONException) {
                    null
                } catch (_: java.io.IOException) {
                    null
                }
            }

        fun toMap(json: JSONObject): Map<String, Any?> =
            json.keys().asSequence().associateWith { key -> toPlain(json.get(key)) }

        private fun toPlain(value: Any?): Any? =
            when (value) {
                JSONObject.NULL -> null
                is JSONObject -> toMap(value)
                is JSONArray -> (0 until value.length()).map { toPlain(value.get(it)) }
                else -> value
            }
    }
}
