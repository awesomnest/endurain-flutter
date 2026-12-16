package com.endurain.endurain.watch

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.os.Build
import com.endurain.endurain.watchlink.WatchProtocol
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.DataClient
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import java.io.File
import java.io.IOException
import java.security.MessageDigest
import java.util.concurrent.TimeUnit

/**
 * Phone-side Data Layer helper that reads `/endurain/watch_info` published by
 * the Wear OS app and streams a validated `wear-release.apk` over
 * `/endurain/channel/wear_apk` (`ChannelClient`).
 */
internal object WearApkStreamer {
    private const val UPDATES_SUBDIR = "updates"
    private const val STREAM_BUFFER_BYTES = 64 * 1024
    private const val CHANNEL_TIMEOUT_SECONDS = 30L

    fun readWatchInfo(dataClient: DataClient): WatchDeviceInfo? {
        val uri = WatchProtocol.dataLayerUri(WatchProtocol.WATCH_INFO_PATH)
        val buffer = DataLayerWatchLink.await(dataClient.getDataItems(uri))
        return try {
            val item = buffer.firstOrNull() ?: return null
            val dataMap = DataMapItem.fromDataItem(item).dataMap
            val version = if (dataMap.containsKey(WatchProtocol.KEY_VERSION)) dataMap.getInt(WatchProtocol.KEY_VERSION) else null
            if (!WatchProtocol.isSupportedVersion(version)) return null
            val versionName = dataMap.getString(WatchProtocol.KEY_WATCH_VERSION_NAME)?.trim().orEmpty()
            val versionCode = dataMap.getLong(WatchProtocol.KEY_WATCH_VERSION_CODE, 0L)
            val versionLabel = WatchProtocol.formatWatchVersionLabel(versionName, versionCode)
            WatchDeviceInfo(
                versionName = versionName,
                versionCode = versionCode,
                versionLabel = versionLabel,
                canInstallPackages = dataMap.getBoolean(WatchProtocol.KEY_WATCH_CAN_INSTALL_PACKAGES, false),
                installState =
                    dataMap.getString(WatchProtocol.KEY_WATCH_INSTALL_STATE)
                        ?.takeIf { it.isNotBlank() }
                        ?: WatchProtocol.INSTALL_STATE_IDLE,
                installMessage = dataMap.getString(WatchProtocol.KEY_WATCH_INSTALL_MESSAGE)?.takeIf { it.isNotBlank() },
                updatedAtMs = dataMap.getLong(WatchProtocol.KEY_WATCH_UPDATED_AT_MS, 0L),
            )
        } finally {
            buffer.release()
        }
    }

    fun streamWearApk(
        context: Context,
        apkFile: File,
        onProgress: (Double) -> Unit,
    ) {
        val validatedFile = validateWearApk(context, apkFile)
        val capabilityClient = Wearable.getCapabilityClient(context)
        val reachable =
            Tasks.await(
                capabilityClient.getCapability(WatchProtocol.WEAR_APP_CAPABILITY, CapabilityClient.FILTER_REACHABLE),
                CHANNEL_TIMEOUT_SECONDS,
                TimeUnit.SECONDS,
            )
        val targetNode = reachable.nodes.firstOrNull()
        if (targetNode == null) {
            val known =
                Tasks.await(
                    capabilityClient.getCapability(WatchProtocol.WEAR_APP_CAPABILITY, CapabilityClient.FILTER_ALL),
                    CHANNEL_TIMEOUT_SECONDS,
                    TimeUnit.SECONDS,
                )
            if (known.nodes.isEmpty()) {
                throw IOException(
                    "tadej is not installed on your paired watch yet. Install wear-release.apk once via Wear Installer or ADB first.",
                )
            }
            throw IOException("Watch is out of range or asleep. Wake your watch and ensure Bluetooth is connected.")
        }

        val totalBytes = validatedFile.length()
        val channelClient = Wearable.getChannelClient(context)
        val channel =
            Tasks.await(
                channelClient.openChannel(targetNode.id, WatchProtocol.WEAR_APK_CHANNEL_PATH),
                CHANNEL_TIMEOUT_SECONDS,
                TimeUnit.SECONDS,
            )
        try {
            val output =
                Tasks.await(
                    channelClient.getOutputStream(channel),
                    CHANNEL_TIMEOUT_SECONDS,
                    TimeUnit.SECONDS,
                )
            var sentBytes = 0L
            var lastReportedStep = -1
            validatedFile.inputStream().use { input ->
                output.use { stream ->
                    val buffer = ByteArray(STREAM_BUFFER_BYTES)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        stream.write(buffer, 0, read)
                        sentBytes += read
                        val step = ((sentBytes * 50L) / totalBytes).toInt()
                        if (step > lastReportedStep) {
                            lastReportedStep = step
                            onProgress((sentBytes.toDouble() / totalBytes.toDouble()).coerceIn(0.0, 1.0))
                        }
                    }
                    stream.flush()
                }
            }
            onProgress(1.0)
        } catch (error: Exception) {
            runCatching { channelClient.close(channel) }
            throw IOException(error.message ?: "Bluetooth transfer to watch was interrupted.", error)
        }
    }

    private fun validateWearApk(
        context: Context,
        candidate: File,
    ): File {
        val updatesDir = File(context.cacheDir, UPDATES_SUBDIR).canonicalFile
        val updatesPrefix = "${updatesDir.path}${File.separator}"
        val canonical = candidate.canonicalFile
        if (!canonical.path.startsWith(updatesPrefix) || !canonical.isFile) {
            throw IOException("Wear OS APK must reside in the app updates cache directory.")
        }
        val length = canonical.length()
        if (length <= 0L || length > WatchProtocol.MAX_WEAR_APK_BYTES) {
            throw IOException("Downloaded Wear OS APK file is empty or exceeds size limits.")
        }

        val archiveInfo = readArchiveSigningInfo(context.packageManager, canonical.absolutePath)
            ?: throw IOException("Downloaded file is not a valid Android APK.")
        if (archiveInfo.packageName != context.packageName) {
            throw IOException("Downloaded APK package (${archiveInfo.packageName}) does not match ${context.packageName}.")
        }

        val phoneDigests = signerSha256Digests(readInstalledSigningInfo(context.packageManager, context.packageName))
        val wearDigests = signerSha256Digests(archiveInfo)
        if (phoneDigests.isNotEmpty() && wearDigests.isNotEmpty() && phoneDigests.intersect(wearDigests).isEmpty()) {
            throw IOException("Downloaded Wear OS APK is signed with a different key than the installed phone app.")
        }
        return canonical
    }

    private fun readInstalledSigningInfo(
        pm: PackageManager,
        packageName: String,
    ): PackageInfo? =
        runCatching {
            when {
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ->
                    pm.getPackageInfo(
                        packageName,
                        PackageManager.PackageInfoFlags.of(PackageManager.GET_SIGNING_CERTIFICATES.toLong()),
                    )
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.P ->
                    @Suppress("DEPRECATION")
                    pm.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                else ->
                    @Suppress("DEPRECATION")
                    pm.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
            }
        }.getOrNull()

    private fun readArchiveSigningInfo(
        pm: PackageManager,
        archivePath: String,
    ): PackageInfo? =
        runCatching {
            when {
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU ->
                    pm.getPackageArchiveInfo(
                        archivePath,
                        PackageManager.PackageInfoFlags.of(PackageManager.GET_SIGNING_CERTIFICATES.toLong()),
                    )
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.P ->
                    @Suppress("DEPRECATION")
                    pm.getPackageArchiveInfo(archivePath, PackageManager.GET_SIGNING_CERTIFICATES)
                else ->
                    @Suppress("DEPRECATION")
                    pm.getPackageArchiveInfo(archivePath, PackageManager.GET_SIGNATURES)
            }
        }.getOrNull()

    private fun signerSha256Digests(info: PackageInfo?): Set<String> {
        if (info == null) return emptySet()
        val signatures: Array<out Signature> =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val signingInfo = info.signingInfo ?: return emptySet()
                if (signingInfo.hasMultipleSigners()) {
                    signingInfo.apkContentsSigners
                } else {
                    signingInfo.signingCertificateHistory
                }
            } else {
                @Suppress("DEPRECATION")
                info.signatures
            } ?: return emptySet()

        return signatures.map { sig ->
            val digest = MessageDigest.getInstance("SHA-256").digest(sig.toByteArray())
            digest.joinToString("") { "%02x".format(it) }
        }.toSet()
    }
}
