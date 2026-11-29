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
    private lateinit var secureKeystoreChannelHandler: SecureKeystoreChannel
    private lateinit var multicastLockChannelHandler: MulticastLockChannel
    private lateinit var deepLinkChannelHandler: DeepLinkChannel
    private lateinit var qrScannerChannelHandler: QrScannerChannel
    private lateinit var networkMonitorChannelHandler: NetworkMonitorChannel
    private lateinit var moonlightChannelHandler: MoonlightChannel
    private var activeSessionChannel: MethodChannel? = null
    private var secureKeystoreChannel: MethodChannel? = null
    private var multicastLockChannel: MethodChannel? = null
    private var deepLinkChannel: MethodChannel? = null
    private var qrScannerChannel: MethodChannel? = null
    private var networkMonitorChannel: MethodChannel? = null
    private var moonlightChannel: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // FlutterActivity calls configureFlutterEngine() inside super.onCreate(),
        // which binds the handlers to their MethodChannels. Never reassign them
        // here: permission results, intents and cleanup must reach the same
        // instances the channels call into.
        super.onCreate(savedInstanceState)
        ensureHandlersInitialized()
        handleLaunchIntent(intent, isColdLaunch = true)
    }

    /**
     * Creates each channel handler exactly once per activity; later calls are
     * no-ops, so every path shares the instance bound to its MethodChannel.
     */
    private fun ensureHandlersInitialized() {
        if (!::activeSessionNotifier.isInitialized) {
            activeSessionNotifier = ActiveSessionNotifier(this)
        }
        if (!::secureKeystoreChannelHandler.isInitialized) {
            secureKeystoreChannelHandler = SecureKeystoreChannel(this)
        }
        if (!::multicastLockChannelHandler.isInitialized) {
            multicastLockChannelHandler = MulticastLockChannel(this)
        }
        if (!::deepLinkChannelHandler.isInitialized) {
            deepLinkChannelHandler = DeepLinkChannel()
        }
        if (!::qrScannerChannelHandler.isInitialized) {
            qrScannerChannelHandler = QrScannerChannel(this)
        }
        if (!::networkMonitorChannelHandler.isInitialized) {
            networkMonitorChannelHandler = NetworkMonitorChannel(this)
        }
        if (!::moonlightChannelHandler.isInitialized) {
            moonlightChannelHandler = MoonlightChannel(this)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ensureHandlersInitialized()
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ActiveSessionNotifier.CHANNEL_NAME,
        )
        channel.setMethodCallHandler(::handleActiveSessionCall)
        activeSessionChannel = channel
        ActiveSessionNotifier.setActionSink { action ->
            activeSessionChannel?.invokeMethod("onAction", action)
        }

        val keystoreChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SecureKeystoreChannel.CHANNEL_NAME,
        )
        keystoreChannel.setMethodCallHandler(secureKeystoreChannelHandler::handle)
        secureKeystoreChannel = keystoreChannel

        val multicastChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MulticastLockChannel.CHANNEL_NAME,
        )
        multicastChannel.setMethodCallHandler(multicastLockChannelHandler::handle)
        multicastLockChannel = multicastChannel

        val linkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DeepLinkChannel.CHANNEL_NAME,
        )
        deepLinkChannelHandler.attach(linkChannel)
        linkChannel.setMethodCallHandler(deepLinkChannelHandler::handle)
        deepLinkChannel = linkChannel

        val scannerChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            QrScannerChannel.CHANNEL_NAME,
        )
        qrScannerChannelHandler.attach(scannerChannel)
        scannerChannel.setMethodCallHandler(qrScannerChannelHandler::handle)
        qrScannerChannel = scannerChannel
        flutterEngine.platformViewsController.registry.registerViewFactory(
            QrScannerChannel.PREVIEW_VIEW_TYPE,
            qrScannerChannelHandler.previewViewFactory,
        )

        val netChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NetworkMonitorChannel.CHANNEL_NAME,
        )
        networkMonitorChannelHandler.attach(netChannel)
        netChannel.setMethodCallHandler(networkMonitorChannelHandler::handle)
        networkMonitorChannel = netChannel

        val streamChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MoonlightChannel.CHANNEL_NAME,
        )
        streamChannel.setMethodCallHandler(moonlightChannelHandler::handle)
        moonlightChannel = streamChannel
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        ActiveSessionNotifier.setActionSink(null)
        activeSessionChannel?.setMethodCallHandler(null)
        activeSessionChannel = null
        secureKeystoreChannel?.setMethodCallHandler(null)
        secureKeystoreChannel = null
        multicastLockChannel?.setMethodCallHandler(null)
        multicastLockChannel = null
        if (::multicastLockChannelHandler.isInitialized) {
            multicastLockChannelHandler.releaseAll()
        }
        if (::deepLinkChannelHandler.isInitialized) {
            deepLinkChannelHandler.detach()
        }
        deepLinkChannel?.setMethodCallHandler(null)
        deepLinkChannel = null
        if (::qrScannerChannelHandler.isInitialized) {
            qrScannerChannelHandler.detach()
        }
        qrScannerChannel?.setMethodCallHandler(null)
        qrScannerChannel = null
        if (::networkMonitorChannelHandler.isInitialized) {
            networkMonitorChannelHandler.detach()
        }
        networkMonitorChannel?.setMethodCallHandler(null)
        networkMonitorChannel = null
        moonlightChannel?.setMethodCallHandler(null)
        moonlightChannel = null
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
        if (::qrScannerChannelHandler.isInitialized &&
            qrScannerChannelHandler.onRequestPermissionsResult(requestCode, grantResults)
        ) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        pendingPermissionResult = null
        if (::multicastLockChannelHandler.isInitialized) {
            multicastLockChannelHandler.releaseAll()
        }
        if (::qrScannerChannelHandler.isInitialized) {
            qrScannerChannelHandler.detach()
        }
        if (::networkMonitorChannelHandler.isInitialized) {
            networkMonitorChannelHandler.detach()
        }
        super.onDestroy()
    }

    private fun handleLaunchIntent(intent: Intent?, isColdLaunch: Boolean) {
        if (intent == null) {
            return
        }
        if (intent.action == ActiveSessionNotifier.ACTION_OPEN_REMOTE) {
            intent.action = null
            if (isColdLaunch) {
                ActiveSessionNotifier.recordPendingAction("openRemote")
            } else {
                ActiveSessionNotifier.dispatchAction("openRemote")
            }
            return
        }
        if (::deepLinkChannelHandler.isInitialized) {
            deepLinkChannelHandler.handleIntent(intent, isColdLaunch = isColdLaunch)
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
