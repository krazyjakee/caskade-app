package dev.caskade.caskade_app

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Hands games to the phone's own Moonlight app over the
 * `dev.caskade.app/moonlight` channel.
 *
 * Moonlight exports `com.limelight.ShortcutTrampoline`, which starts a game
 * given the host's `UUID` (its `/serverinfo` `uniqueid`) and the game's
 * `AppName` on the host. The host must already be paired in Moonlight;
 * otherwise Moonlight says so itself.
 */
class MoonlightChannel(private val context: Context) {
    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isInstalled" -> result.success(isInstalled())
            "startGame" -> {
                val hostId = call.argument<String>("hostId")
                val appName = call.argument<String>("appName")
                if (hostId.isNullOrBlank() || appName.isNullOrBlank()) {
                    result.success(false)
                } else {
                    result.success(startGame(hostId, appName))
                }
            }
            "openApp" -> result.success(openApp())
            "openStore" -> result.success(openStore())
            else -> result.notImplemented()
        }
    }

    private fun isInstalled(): Boolean =
        try {
            context.packageManager.getPackageInfo(PACKAGE, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }

    private fun startGame(hostId: String, appName: String): Boolean {
        val intent = Intent(Intent.ACTION_MAIN)
            .setClassName(PACKAGE, TRAMPOLINE)
            .putExtra(EXTRA_UUID, hostId)
            .putExtra(EXTRA_APP_NAME, appName)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return launch(intent)
    }

    private fun openApp(): Boolean {
        val intent = context.packageManager.getLaunchIntentForPackage(PACKAGE)
            ?: return false
        return launch(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    private fun openStore(): Boolean {
        val market = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$PACKAGE"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (launch(market)) return true
        val web = Intent(
            Intent.ACTION_VIEW,
            Uri.parse("https://play.google.com/store/apps/details?id=$PACKAGE"),
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return launch(web)
    }

    private fun launch(intent: Intent): Boolean =
        try {
            context.startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }

    companion object {
        const val CHANNEL_NAME = "dev.caskade.app/moonlight"
        private const val PACKAGE = "com.limelight"
        private const val TRAMPOLINE = "com.limelight.ShortcutTrampoline"
        private const val EXTRA_UUID = "UUID"
        private const val EXTRA_APP_NAME = "AppName"
    }
}
