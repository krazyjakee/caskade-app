package dev.caskade.caskade_app

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.View
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.lifecycle.LifecycleOwner
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.ReaderException
import com.google.zxing.common.HybridBinarizer
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.concurrent.Executor
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Platform channel handler for camera permission checks and on-device QR code
 * pairing scans (`dev.caskade.app/qr_scanner`).
 *
 * CameraX shows a live preview in the [PREVIEW_VIEW_TYPE] platform view and
 * feeds frames to a ZXing decoder on a single analysis thread. Frames are
 * never stored or sent anywhere, and raw QR payloads may contain single-use
 * pairing tickets, so they are never logged.
 */
class QrScannerChannel(private val activity: Activity) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val mainExecutor = Executor { mainHandler.post(it) }

    private var channel: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    @Volatile
    private var isScanning: Boolean = false

    // Camera state below is touched on the main thread only.
    private var scanGeneration = 0
    private var cameraProvider: ProcessCameraProvider? = null
    private var preview: Preview? = null
    private var imageAnalysis: ImageAnalysis? = null
    private var analysisExecutor: ExecutorService? = null
    private var previewView: PreviewView? = null

    /** Creates the live preview surfaces Flutter embeds in the scanner sheet. */
    val previewViewFactory: PlatformViewFactory =
        object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
            override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
                return QrPreviewPlatformView(context)
            }
        }

    fun attach(channel: MethodChannel) {
        this.channel = channel
    }

    fun detach() {
        stopScan()
        analysisExecutor?.shutdown()
        analysisExecutor = null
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
                startScan()
                result.success(null)
            }
            "stopScan" -> {
                stopScan()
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
            if (isScanning) {
                channel?.invokeMethod("onQrCode", payload)
            }
        }
    }

    private fun startScan() {
        if (isScanning || checkPermissionState() != "granted") {
            return
        }
        val owner = activity as? LifecycleOwner ?: return
        isScanning = true
        val generation = ++scanGeneration
        val providerFuture = ProcessCameraProvider.getInstance(activity)
        providerFuture.addListener(
            {
                if (!isScanning || generation != scanGeneration) {
                    return@addListener
                }
                val provider = try {
                    providerFuture.get()
                } catch (_: Exception) {
                    isScanning = false
                    return@addListener
                }
                bindCamera(owner, provider)
            },
            mainExecutor,
        )
    }

    private fun bindCamera(owner: LifecycleOwner, provider: ProcessCameraProvider) {
        val executor = analysisExecutor
            ?: Executors.newSingleThreadExecutor().also { analysisExecutor = it }
        val previewUseCase = Preview.Builder().build()
        val analysis = ImageAnalysis.Builder()
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()
        analysis.setAnalyzer(executor, QrFrameAnalyzer(::dispatchScannedCode))
        val selector = try {
            if (provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA)) {
                CameraSelector.DEFAULT_BACK_CAMERA
            } else {
                CameraSelector.DEFAULT_FRONT_CAMERA
            }
        } catch (_: Exception) {
            CameraSelector.DEFAULT_BACK_CAMERA
        }
        try {
            provider.unbindAll()
            provider.bindToLifecycle(owner, selector, previewUseCase, analysis)
        } catch (_: Exception) {
            // No usable camera right now; the sheet keeps its paste-link fallback.
            analysis.clearAnalyzer()
            isScanning = false
            return
        }
        cameraProvider = provider
        preview = previewUseCase
        imageAnalysis = analysis
        previewView?.let { previewUseCase.setSurfaceProvider(it.surfaceProvider) }
    }

    private fun stopScan() {
        isScanning = false
        scanGeneration++
        preview?.setSurfaceProvider(null)
        preview = null
        imageAnalysis?.clearAnalyzer()
        imageAnalysis = null
        cameraProvider?.unbindAll()
        cameraProvider = null
    }

    private fun attachPreviewView(view: PreviewView) {
        previewView = view
        preview?.setSurfaceProvider(view.surfaceProvider)
    }

    private fun detachPreviewView(view: PreviewView) {
        if (previewView !== view) {
            return
        }
        previewView = null
        preview?.setSurfaceProvider(null)
    }

    private inner class QrPreviewPlatformView(context: Context) : PlatformView {
        private val view = PreviewView(context).apply {
            // TextureView-backed so the preview composes inside Flutter's
            // platform view layer.
            implementationMode = PreviewView.ImplementationMode.COMPATIBLE
            scaleType = PreviewView.ScaleType.FILL_CENTER
        }

        init {
            attachPreviewView(view)
        }

        override fun getView(): View = view

        override fun dispose() {
            detachPreviewView(view)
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
        const val PREVIEW_VIEW_TYPE = "dev.caskade.app/qr_scanner_preview"
        const val REQUEST_CAMERA_PERMISSION = 4205
    }
}

/**
 * Decodes QR codes from the luminance plane of each CameraX frame with ZXing.
 *
 * Runs on the analysis thread. Frame bytes live only in a reused buffer and
 * are overwritten by the next frame; payloads are passed on, never kept or
 * logged (only a hash is held to skip repeats of the same code).
 */
private class QrFrameAnalyzer(
    private val onDecoded: (String) -> Unit,
) : ImageAnalysis.Analyzer {
    private val reader = MultiFormatReader().apply {
        setHints(
            mapOf<DecodeHintType, Any>(
                DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE),
                // Dark themes may render light-on-dark codes.
                DecodeHintType.ALSO_INVERTED to true,
            ),
        )
    }
    private var luminance = ByteArray(0)
    private var lastPayloadHash = 0
    private var lastDecodedAt = 0L

    override fun analyze(image: ImageProxy) {
        try {
            val plane = image.planes.firstOrNull() ?: return
            val buffer = plane.buffer
            buffer.rewind()
            val size = buffer.remaining()
            if (luminance.size != size) {
                luminance = ByteArray(size)
            }
            buffer.get(luminance)
            val source = PlanarYUVLuminanceSource(
                luminance,
                plane.rowStride,
                image.height,
                0,
                0,
                image.width,
                image.height,
                false,
            )
            val payload = try {
                reader.decodeWithState(BinaryBitmap(HybridBinarizer(source))).text
            } catch (_: ReaderException) {
                null
            } finally {
                reader.reset()
            }
            if (payload.isNullOrBlank()) {
                return
            }
            val now = SystemClock.elapsedRealtime()
            val hash = payload.hashCode()
            if (hash == lastPayloadHash && now - lastDecodedAt < REPEAT_WINDOW_MS) {
                return
            }
            lastPayloadHash = hash
            lastDecodedAt = now
            onDecoded(payload)
        } catch (_: Exception) {
            // Skip frames that cannot be read; never crash the analysis thread.
        } finally {
            image.close()
        }
    }

    private companion object {
        const val REPEAT_WINDOW_MS = 1500L
    }
}
