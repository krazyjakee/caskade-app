package dev.caskade.caskade_app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private lateinit var activeSessionNotifier: ActiveSessionNotifier
    private var activeSessionChannel: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        activeSessionNotifier = ActiveSessionNotifier(this)
        handleLaunchIntent(intent, isColdLaunch = true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (!::activeSessionNotifier.isInitialized) {
            activeSessionNotifier = ActiveSessionNotifier(this)
        }
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ActiveSessionNotifier.CHANNEL_NAME,
        )
        channel.setMethodCallHandler(::handleActiveSessionCall)
        activeSessionChannel = channel
        ActiveSessionNotifier.setActionSink { action ->
            activeSessionChannel?.invokeMethod("onAction", action)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        ActiveSessionNotifier.setActionSink(null)
        activeSessionChannel?.setMethodCallHandler(null)
        activeSessionChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleLaunchIntent(intent, isColdLaunch = false)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == REQUEST_POST_NOTIFICATIONS) {
            val callback = pendingPermissionResult
            pendingPermissionResult = null
            callback?.success(activeSessionNotifier.areNotificationsEnabled())
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        pendingPermissionResult = null
        super.onDestroy()
    }

    private fun handleLaunchIntent(intent: Intent?, isColdLaunch: Boolean) {
        if (intent?.action != ActiveSessionNotifier.ACTION_OPEN_REMOTE) {
            return
        }
        intent.action = null
        if (isColdLaunch) {
            ActiveSessionNotifier.recordPendingAction("openRemote")
        } else {
            ActiveSessionNotifier.dispatchAction("openRemote")
        }
    }

    private fun handleActiveSessionCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "areNotificationsEnabled" -> {
                result.success(activeSessionNotifier.areNotificationsEnabled())
            }
            "requestPermission" -> {
                requestNotificationPermission(result)
            }
            "showOrUpdate" -> {
                val gameTitle = call.argument<String>("gameTitle")
                val instanceName = call.argument<String>("instanceName")
                val startedAtMillis =
                    call.argument<Number>("startedAtMillis")?.toLong() ?: System.currentTimeMillis()
                if (gameTitle != null && instanceName != null) {
                    activeSessionNotifier.showOrUpdate(
                        gameTitle = gameTitle,
                        instanceName = instanceName,
                        startedAtMillis = startedAtMillis,
                    )
                }
                result.success(null)
            }
            "clear" -> {
                activeSessionNotifier.clear()
                result.success(null)
            }
            "takePendingAction" -> {
                result.success(ActiveSessionNotifier.takePendingAction())
            }
            else -> result.notImplemented()
        }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(activeSessionNotifier.areNotificationsEnabled())
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(activeSessionNotifier.areNotificationsEnabled())
            return
        }
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_POST_NOTIFICATIONS,
        )
    }

    companion object {
        private const val REQUEST_POST_NOTIFICATIONS = 4204
    }
}
