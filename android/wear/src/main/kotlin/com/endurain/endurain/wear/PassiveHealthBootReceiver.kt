package com.endurain.endurain.wear

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Re-registers [PassiveHealthListenerService] automatically after a watch
 * reboot or app update so 24/7 steps and sleep tracking never silently stops.
 */
class PassiveHealthBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action != Intent.ACTION_BOOT_COMPLETED && action != Intent.ACTION_MY_PACKAGE_REPLACED) {
            return
        }
        val app = context.applicationContext as? EndurainWearApplication ?: return
        app.passiveHealthManager.refreshPermissionsAndRegister()
        if (action == Intent.ACTION_BOOT_COMPLETED) {
            app.selfUpdater.publishCurrentInfoAsync()
        }
    }
}
