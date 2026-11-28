package dev.caskade.caskade_app

import android.content.Context
import android.net.wifi.WifiManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Manages Android's [WifiManager.MulticastLock] over the
 * `dev.caskade.app/multicast_lock` channel so mDNS (`_caskade._udp`) discovery
 * receives multicast packets while the Devices screen is open and releases the
 * lock when leaving to save battery.
 */
class MulticastLockChannel(private val context: Context) {
    private val lockGuard = Any()
    private var multicastLock: WifiManager.MulticastLock? = null
    private var holdCount: Int = 0

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "acquire" -> result.success(acquire())
            "release" -> {
                release()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun acquire(): Boolean = synchronized(lockGuard) {
        val lock = getOrCreateLock() ?: return false
        if (holdCount == 0 && !lock.isHeld) {
            try {
                lock.acquire()
            } catch (_: SecurityException) {
                return false
            } catch (_: RuntimeException) {
                return false
            }
        }
        holdCount += 1
        true
    }

    fun release() = synchronized(lockGuard) {
        if (holdCount <= 0) {
            holdCount = 0
            return
        }
        holdCount -= 1
        if (holdCount == 0) {
            releaseUnderlyingLock()
        }
    }

    fun releaseAll() = synchronized(lockGuard) {
        holdCount = 0
        releaseUnderlyingLock()
    }

    private fun getOrCreateLock(): WifiManager.MulticastLock? {
        multicastLock?.let { return it }
        val wifiManager =
            context.applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
                ?: return null
        return wifiManager.createMulticastLock(LOCK_TAG).apply {
            setReferenceCounted(false)
            multicastLock = this
        }
    }

    private fun releaseUnderlyingLock() {
        val lock = multicastLock ?: return
        if (lock.isHeld) {
            try {
                lock.release()
            } catch (_: RuntimeException) {
                // Ignore if already released by the OS.
            }
        }
    }

    companion object {
        const val CHANNEL_NAME = "dev.caskade.app/multicast_lock"
        private const val LOCK_TAG = "caskade-mdns"
    }
}
