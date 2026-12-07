package com.endurain.endurain.updates

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

/**
 * Platform channel for Android in-app APK self-updates.
 *
 * Supports checking the "install unknown apps" permission, opening the system
 * settings screen for that permission, and handing a verified APK inside
 * `cacheDir/updates/` to Android's package installer via [FileProvider].
 */
class AppUpdaterChannel(
    private val activity: Activity,
) : MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            METHOD_CAN_INSTALL_PACKAGES -> {
                result.success(activity.packageManager.canRequestPackageInstalls())
            }

            METHOD_OPEN_INSTALL_PERMISSION_SETTINGS -> {
                openInstallPermissionSettings(result)
            }

            METHOD_INSTALL_APK -> {
                val filePath = call.argument<String>(ARG_FILE_PATH)
                installApk(filePath, result)
            }

            else -> result.notImplemented()
        }
    }

    private fun openInstallPermissionSettings(result: MethodChannel.Result) {
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${activity.packageName}"),
        )
        try {
            activity.startActivity(intent)
            result.success(null)
        } catch (error: RuntimeException) {
            result.error(
                "SETTINGS_UNAVAILABLE",
                error.message ?: "Unable to open install permission settings.",
                null,
            )
        }
    }

    private fun installApk(filePath: String?, result: MethodChannel.Result) {
        if (filePath.isNullOrBlank()) {
            result.error("INVALID_ARGS", "Missing filePath argument.", null)
            return
        }

        val apkFile = try {
            resolveValidatedUpdateFile(filePath)
        } catch (error: IOException) {
            result.error(
                "INVALID_PATH",
                error.message ?: "Unable to resolve APK path.",
                null,
            )
            return
        }

        if (apkFile == null) {
            result.error(
                "INVALID_PATH",
                "APK file must exist inside the app updates cache directory.",
                null,
            )
            return
        }

        try {
            val authority = "${activity.packageName}.fileprovider"
            val apkUri = FileProvider.getUriForFile(activity, authority, apkFile)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(apkUri, APK_MIME_TYPE)
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_ACTIVITY_NEW_TASK,
                )
            }
            activity.startActivity(intent)
            result.success(null)
        } catch (error: RuntimeException) {
            result.error(
                "INSTALL_FAILED",
                error.message ?: "Unable to launch package installer.",
                null,
            )
        }
    }

    private fun resolveValidatedUpdateFile(filePath: String): File? {
        val updatesDir = File(activity.cacheDir, UPDATES_SUBDIR).canonicalFile
        val updatesPrefix = "${updatesDir.path}${File.separator}"
        val candidate = File(filePath).canonicalFile
        if (!candidate.path.startsWith(updatesPrefix)) {
            return null
        }
        if (!candidate.isFile) {
            return null
        }
        return candidate
    }

    internal companion object {
        const val CHANNEL_NAME = "com.endurain.endurain/app_updater"
        const val METHOD_CAN_INSTALL_PACKAGES = "canInstallPackages"
        const val METHOD_OPEN_INSTALL_PERMISSION_SETTINGS =
            "openInstallPermissionSettings"
        const val METHOD_INSTALL_APK = "installApk"
        const val ARG_FILE_PATH = "filePath"
        const val UPDATES_SUBDIR = "updates"
        const val APK_MIME_TYPE = "application/vnd.android.package-archive"
    }
}
