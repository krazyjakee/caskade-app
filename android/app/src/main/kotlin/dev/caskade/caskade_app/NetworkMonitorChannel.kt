package dev.caskade.caskade_app

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Platform channel handler observing Android active network transitions
 * (`dev.caskade.app/network_monitor`) via [ConnectivityManager.registerDefaultNetworkCallback].
 *
 * Emits Wi-Fi <-> cellular <-> ethernet <-> none transitions on the main thread
 * so Dart can immediately notify `iroh` (`Endpoint::network_change`) and
 * recover active `Purpose::Control` streams cleanly.
 */
class NetworkMonitorChannel(context: Context) {
    private val appContext = context.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val lock = Any()

    private var channel: MethodChannel? = null
    private var callback: ConnectivityManager.NetworkCallback? = null
    private var lastKind: String? = null
    private var lastNetwork: Network? = null

    fun attach(methodChannel: MethodChannel) {
        synchronized(lock) {
            channel = methodChannel
        }
        startMonitoring()
    }

    fun detach() {
        stopMonitoring()
        synchronized(lock) {
            channel = null
            lastKind = null
            lastNetwork = null
        }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                startMonitoring()
                result.success(currentInterfaceKind())
            }
            "stop" -> {
                stopMonitoring()
                result.success(null)
            }
            "currentInterface" -> {
                result.success(currentInterfaceKind())
            }
            else -> result.notImplemented()
        }
    }

    private fun startMonitoring() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            return
        }
        val manager = connectivityManager() ?: return
        synchronized(lock) {
            if (callback != null) {
                return
            }
            val initialNetwork = manager.activeNetwork
            lastNetwork = initialNetwork
            lastKind = classify(manager.getNetworkCapabilities(initialNetwork))

            val networkCallback = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) {
                    val caps = manager.getNetworkCapabilities(network)
                    emitIfChanged(network = network, kind = classify(caps))
                }

                override fun onCapabilitiesChanged(
                    network: Network,
                    networkCapabilities: NetworkCapabilities,
                ) {
                    emitIfChanged(network = network, kind = classify(networkCapabilities))
                }

                override fun onLost(network: Network) {
                    val active = manager.activeNetwork
                    if (active == null || active == network) {
                        emitIfChanged(network = null, kind = KIND_NONE)
                    } else {
                        val caps = manager.getNetworkCapabilities(active)
                        emitIfChanged(network = active, kind = classify(caps))
                    }
                }

                override fun onUnavailable() {
                    emitIfChanged(network = null, kind = KIND_NONE)
                }
            }

            try {
                manager.registerDefaultNetworkCallback(networkCallback)
                callback = networkCallback
            } catch (_: SecurityException) {
                callback = null
            } catch (_: RuntimeException) {
                callback = null
            }
        }
    }

    private fun stopMonitoring() {
        val manager = connectivityManager()
        val activeCallback = synchronized(lock) {
            val cb = callback
            callback = null
            cb
        }
        if (manager != null && activeCallback != null) {
            try {
                manager.unregisterNetworkCallback(activeCallback)
            } catch (_: IllegalArgumentException) {
                // Already unregistered by the platform.
            } catch (_: RuntimeException) {
                // Best-effort cleanup during teardown.
            }
        }
    }

    private fun currentInterfaceKind(): String {
        val manager = connectivityManager() ?: return KIND_OTHER
        return try {
            val active = manager.activeNetwork
            classify(manager.getNetworkCapabilities(active))
        } catch (_: SecurityException) {
            KIND_OTHER
        }
    }

    private fun emitIfChanged(network: Network?, kind: String) {
        val dispatch: Pair<MethodChannel, Map<String, String>>? = synchronized(lock) {
            val previousKind = lastKind
            val previousNetwork = lastNetwork
            val kindChanged = previousKind != null && previousKind != kind
            val networkSwitched =
                previousNetwork != null && network != null && previousNetwork != network
            lastKind = kind
            lastNetwork = network

            val targetChannel = channel
            if (targetChannel == null || (!kindChanged && !networkSwitched)) {
                null
            } else {
                val payload = buildMap {
                    put("kind", kind)
                    if (previousKind != null) {
                        put("previousKind", previousKind)
                    }
                }
                Pair(targetChannel, payload)
            }
        }

        if (dispatch != null) {
            val (targetChannel, payload) = dispatch
            mainHandler.post {
                val stillAttached = synchronized(lock) { channel === targetChannel }
                if (stillAttached) {
                    targetChannel.invokeMethod("onNetworkChanged", payload)
                }
            }
        }
    }

    private fun connectivityManager(): ConnectivityManager? {
        return appContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
    }

    private fun classify(capabilities: NetworkCapabilities?): String {
        if (capabilities == null) {
            return KIND_NONE
        }
        return when {
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> KIND_WIFI
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> KIND_CELLULAR
            capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> KIND_ETHERNET
            else -> KIND_OTHER
        }
    }

    companion object {
        const val CHANNEL_NAME = "dev.caskade.app/network_monitor"
        private const val KIND_WIFI = "wifi"
        private const val KIND_CELLULAR = "cellular"
        private const val KIND_ETHERNET = "ethernet"
        private const val KIND_NONE = "none"
        private const val KIND_OTHER = "other"
    }
}
