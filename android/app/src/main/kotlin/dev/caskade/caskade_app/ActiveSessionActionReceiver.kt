package dev.caskade.caskade_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receives quick-action broadcasts from the active-session ongoing
 * notification (such as Stop) and relays them to Flutter over the platform
 * channel.
 */
class ActiveSessionActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        when (intent?.action) {
            ActiveSessionNotifier.ACTION_STOP_GAME -> {
                ActiveSessionNotifier.dispatchAction("stopGame")
            }
            ActiveSessionNotifier.ACTION_OPEN_REMOTE -> {
                ActiveSessionNotifier.dispatchAction("openRemote")
            }
        }
    }
}
