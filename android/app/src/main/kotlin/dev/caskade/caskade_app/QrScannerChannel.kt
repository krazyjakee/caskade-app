package dev.caskade.caskade_app

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Platform channel handler for camera permission checks and on-device QR code
 * pairing scans (`dev.caskade.app/qr_scanner`).
 *
 * Raw QR payloads may contain single-use pairing tickets and are never logged.
 */
class QrScannerChannel(private val activity: Activity) {
    private val mainHandler = Handler(Looper.getMainLooper())

    private var channel: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var isScanning: Boolean = false

    fun attach(channel: MethodChannel) {
        this.channel = channel
    }

    fun detach() {
        isScanning = false
        channel = null
        pendingPermissionResult?.success("denied")
        pendingPermissionResult = null
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkCameraPermission" -> {
                result.success(checkPermissionState())
            }
            "requestCameraPermission" -> {
                requestCameraPermission(result)
            }
            "startScan" -> {
                if (checkPermissionState() == "granted") {
                    isScanning = true
                }
                result.success(null)
            }
            "stopScan" -> {
                isScanning = false
                result.success(null)
            }
            "openAppSettings" -> {
                openAppSettings()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CAMERA_PERMISSION) {
            return false
        }
        val callback = pendingPermissionResult
        pendingPermissionResult = null
        if (callback == null) {
            return true
        }
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val state = when {
            granted -> "granted"
            !activity.shouldShowRequestPermissionRationale(Manifest.permission.CAMERA) ->
                "permanentlyDenied"
            else -> "denied"
        }
        callback.success(state)
        return true
    }

    /**
     * Forwards a decoded QR payload to Flutter without logging the value.
     */
    fun dispatchScannedCode(payload: String) {
        if (!isScanning || payload.isBlank()) {
            return
        }
        mainHandler.post {
            channel?.invokeMethod("onQrCode", payload)
        }
    }

    private fun hasCameraHardware(): Boolean {
        return activity.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)
    }

    private fun checkPermissionState(): String {
        if (!hasCameraHardware()) {
            return "unavailable"
        }
        val granted = activity.checkSelfPermission(Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
        return if (granted) "granted" else "denied"
    }

    private fun requestCameraPermission(result: MethodChannel.Result) {
        if (!hasCameraHardware()) {
            result.success("unavailable")
            return
        }
        if (activity.checkSelfPermission(Manifest.permission.CAMERA) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success("granted")
            return
        }
        pendingPermissionResult?.success("denied")
        pendingPermissionResult = result
        activity.requestPermissions(
            arrayOf(Manifest.permission.CAMERA),
            REQUEST_CAMERA_PERMISSION,
        )
    }

    private fun openAppSettings() {
        val intent = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", activity.packageName, null),
        ).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            activity.startActivity(intent)
        } catch (_: Exception) {
            // Best-effort settings launch; never crash.
        }
    }

    companion object {
        const val CHANNEL_NAME = "dev.caskade.app/qr_scanner"
        const val REQUEST_CAMERA_PERMISSION = 4205
    }
}
