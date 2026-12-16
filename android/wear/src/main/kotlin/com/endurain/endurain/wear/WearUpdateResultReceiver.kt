package com.endurain.endurain.wear

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import androidx.core.content.IntentCompat

/**
 * Receives [PackageInstaller] callbacks for on-watch OTA self-updates committed
 * by [WearSelfUpdater].
 */
class WearUpdateResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext as? EndurainWearApplication ?: return
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            app.selfUpdater.onPackageReplaced()
            return
        }
        if (intent.action != ACTION_INSTALL_RESULT) {
            return
        }

        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                val confirmIntent =
                    IntentCompat.getParcelableExtra(intent, Intent.EXTRA_INTENT, Intent::class.java) ?: return
                confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                app.selfUpdater.onPendingUserConfirmation(
                    confirmIntent = confirmIntent,
                    startConfirmActivity = context::startActivity,
                )
            }
            PackageInstaller.STATUS_SUCCESS -> app.selfUpdater.onPackageReplaced()
            else -> {
                val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                app.selfUpdater.onInstallFailed(status, message)
            }
        }
    }

    companion object {
        const val ACTION_INSTALL_RESULT = "com.endurain.endurain.wear.INSTALL_RESULT"
    }
}
