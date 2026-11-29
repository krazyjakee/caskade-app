import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show BuildContext, Widget;

import 'qr_scanner_preview.dart';

/// Method channel bridging Dart QR scanner controls and camera permissions to
/// Android and iOS native handlers.
const String qrScannerChannelName = 'dev.caskade.app/qr_scanner';

/// Whether the current host runtime has a native QR scanner channel.
bool get isQrScannerPlatformSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Current camera permission status reported by the OS.
enum CameraPermissionState {
  granted('granted'),
  denied('denied'),
  permanentlyDenied('permanentlyDenied'),
  unavailable('unavailable');

  const CameraPermissionState(this.wireName);

  final String wireName;

  /// Parses a wire value returned over the platform channel.
  static CameraPermissionState tryParse(Object? raw) {
    if (raw is! String) return CameraPermissionState.unavailable;
    return switch (raw.trim().toLowerCase()) {
      'granted' || 'authorized' => CameraPermissionState.granted,
      'denied' ||
      'notdetermined' ||
      'not_determined' => CameraPermissionState.denied,
      'permanentlydenied' ||
      'permanently_denied' ||
      'restricted' => CameraPermissionState.permanentlyDenied,
      _ => CameraPermissionState.unavailable,
    };
  }
}

/// Platform bridge abstraction for camera permissions and on-device QR code
/// scanning.
///
/// Decoded QR payloads may contain single-use pairing tickets and must never
/// be logged.
abstract class QrScannerBridge {
  const QrScannerBridge();

  /// Checks the current camera permission status without prompting the user.
  Future<CameraPermissionState> checkCameraPermission();

  /// Requests runtime camera permission from the OS.
  Future<CameraPermissionState> requestCameraPermission();

  /// Starts on-device QR scanning when camera permission is granted.
  Future<void> startScan();

  /// Stops active QR scanning and releases camera resources.
  Future<void> stopScan();

  /// Broadcast stream of raw QR code strings detected by the scanner.
  Stream<String> get scannedCodes;

  /// Opens OS app settings so the user can re-enable camera access when
  /// permission was permanently denied.
  Future<void> openAppSettings() async {}

  /// Releases resources owned by this bridge.
  void dispose() {}
}

/// No-op [QrScannerBridge] used on unsupported platforms and headless tests.
class NoopQrScannerBridge extends QrScannerBridge {
  const NoopQrScannerBridge();

  @override
  Future<CameraPermissionState> checkCameraPermission() async =>
      CameraPermissionState.unavailable;

  @override
  Future<CameraPermissionState> requestCameraPermission() async =>
      CameraPermissionState.unavailable;

  @override
  Future<void> startScan() async {}

  @override
  Future<void> stopScan() async {}

  @override
  Stream<String> get scannedCodes => const Stream<String>.empty();
}

/// Returns a [MethodChannelQrScannerBridge] on Android and iOS, or a
/// [NoopQrScannerBridge] on unsupported platforms and test hosts.
QrScannerBridge createDefaultQrScannerBridge() {
  if (isQrScannerPlatformSupported) {
    return MethodChannelQrScannerBridge();
  }
  return const NoopQrScannerBridge();
}

/// Default [QrScannerBridge] backed by Flutter's [MethodChannel], with the
/// native live camera preview ([NativeQrScannerPreview]).
///
/// Catches [MissingPluginException] and uninitialised-binding errors cleanly so
/// unsupported platforms and tests fall back gracefully to pasting a link.
class MethodChannelQrScannerBridge extends QrScannerBridge
    implements QrScannerPreviewSource {
  MethodChannelQrScannerBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(qrScannerChannelName) {
    _ensureHandlerRegistered();
  }

  final MethodChannel _channel;
  final StreamController<String> _codesController =
      StreamController<String>.broadcast();
  bool _handlerRegistered = false;
  bool _disposed = false;

  @override
  Stream<String> get scannedCodes => _codesController.stream;

  @override
  Widget buildPreview(BuildContext context) => const NativeQrScannerPreview();

  @override
  Future<CameraPermissionState> checkCameraPermission() async {
    if (_disposed || !_ensureHandlerRegistered()) {
      return CameraPermissionState.unavailable;
    }
    try {
      final raw = await _channel.invokeMethod<Object?>('checkCameraPermission');
      return CameraPermissionState.tryParse(raw);
    } on MissingPluginException {
      return CameraPermissionState.unavailable;
    } on PlatformException {
      return CameraPermissionState.unavailable;
    }
  }

  @override
  Future<CameraPermissionState> requestCameraPermission() async {
    if (_disposed || !_ensureHandlerRegistered()) {
      return CameraPermissionState.unavailable;
    }
    try {
      final raw = await _channel.invokeMethod<Object?>(
        'requestCameraPermission',
      );
      return CameraPermissionState.tryParse(raw);
    } on MissingPluginException {
      return CameraPermissionState.unavailable;
    } on PlatformException {
      return CameraPermissionState.unavailable;
    }
  }

  @override
  Future<void> startScan() async {
    if (_disposed || !_ensureHandlerRegistered()) return;
    try {
      await _channel.invokeMethod<void>('startScan');
    } on MissingPluginException {
      // No-op on unsupported platforms and in tests.
    } on PlatformException {
      // Fall back gracefully without crashing.
    }
  }

  @override
  Future<void> stopScan() async {
    if (_disposed || !_ensureHandlerRegistered()) return;
    try {
      await _channel.invokeMethod<void>('stopScan');
    } on MissingPluginException {
      // No-op on unsupported platforms and in tests.
    } on PlatformException {
      // Ignore camera teardown errors.
    }
  }

  @override
  Future<void> openAppSettings() async {
    if (_disposed || !_ensureHandlerRegistered()) return;
    try {
      await _channel.invokeMethod<void>('openAppSettings');
    } on MissingPluginException {
      // No-op on unsupported platforms and in tests.
    } on PlatformException {
      // Ignore settings launch failure.
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_handlerRegistered && _isBindingReady()) {
      _channel.setMethodCallHandler(null);
    }
    _handlerRegistered = false;
    unawaited(_codesController.close());
  }

  bool _ensureHandlerRegistered() {
    if (_disposed) return false;
    if (_handlerRegistered) return true;
    if (!_isBindingReady()) return false;
    _channel.setMethodCallHandler(_handleNativeCall);
    _handlerRegistered = true;
    return true;
  }

  bool _isBindingReady() {
    try {
      ServicesBinding.instance;
      return true;
    } on FlutterError {
      return false;
    } on AssertionError {
      return false;
    }
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (_disposed || _codesController.isClosed) return;
    if (call.method != 'onQrCode' && call.method != 'onCodeScanned') return;
    final args = call.arguments;
    final String? payload = args is String
        ? args
        : args is Map<Object?, Object?>
        ? args['code'] as String? ?? args['payload'] as String?
        : null;
    if (payload != null && payload.trim().isNotEmpty) {
      _codesController.add(payload);
    }
  }
}
