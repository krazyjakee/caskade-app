package dev.caskade.caskade_app

import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Platform channel handler for incoming `caskade://pair` and
 * `caskade://install?url=…` OS deep links (`dev.caskade.app/deep_links`).
 *
 * Security contract:
 * - Forwards strictly `caskade://pair` and `caskade://install` URIs
 *   (ignoring other schemes/hosts); Dart validates install URLs.
 * - Never logs raw URIs, query strings, pairing tickets, or download URLs.
 * - Clears consumed intent data so Activity recreation does not replay a link.
 */
class DeepLinkChannel {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val lock = Any()

    private var linkSink: ((String) -> Unit)? = null
    private var pendingLink: String? = null
    private var dartReady: Boolean = false

    fun attach(channel: MethodChannel) {
        synchronized(lock) {
            linkSink = { rawUri ->
                channel.invokeMethod("onLink", rawUri)
            }
        }
    }

    fun detach() {
        synchronized(lock) {
            linkSink = null
            dartReady = false
        }
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "takeInitialLink" -> {
                val initial = synchronized(lock) {
                    dartReady = true
                    val link = pendingLink
                    pendingLink = null
                    link
                }
                result.success(initial)
            }
            else -> result.notImplemented()
        }
    }

    fun handleIntent(intent: Intent?, isColdLaunch: Boolean): Boolean {
        if (intent?.action != Intent.ACTION_VIEW) {
            return false
        }
        val uri = intent.data ?: return false
        if (!isCaskadeLinkUri(uri)) {
            return false
        }
        val rawUri = uri.toString()
        intent.data = null

        val sinkToInvoke: ((String) -> Unit)? = synchronized(lock) {
            val sink = linkSink
            if (isColdLaunch || !dartReady || sink == null) {
                pendingLink = rawUri
                null
            } else {
                sink
            }
        }
        if (sinkToInvoke != null) {
            mainHandler.post {
                val activeSink = synchronized(lock) {
                    if (dartReady) linkSink else null
                }
                if (activeSink != null) {
                    activeSink.invoke(rawUri)
                } else {
                    synchronized(lock) {
                        pendingLink = rawUri
                    }
                }
            }
        }
        return true
    }

    private fun isCaskadeLinkUri(uri: Uri): Boolean {
        return uri.scheme.equals("caskade", ignoreCase = true) &&
            (uri.host.equals("pair", ignoreCase = true) ||
                uri.host.equals("install", ignoreCase = true))
    }

    companion object {
        const val CHANNEL_NAME = "dev.caskade.app/deep_links"
    }
}
