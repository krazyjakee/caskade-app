import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

/// Platform view type of the native live camera preview registered by
/// `MainActivity.kt` (CameraX `PreviewView`) and `QrScannerChannel.swift`
/// (`AVCaptureVideoPreviewLayer`).
const String qrScannerPreviewViewType = 'dev.caskade.app/qr_scanner_preview';

/// Optional capability of a QR scanner bridge that can show a live camera
/// preview behind the scanner reticle.
///
/// Bridges without it (fakes, unsupported platforms) keep the static
/// viewfinder placeholder, so widget tests never create platform views.
abstract interface class QrScannerPreviewSource {
  /// Builds the live camera preview surface. Frames are displayed natively
  /// and never reach Dart.
  Widget buildPreview(BuildContext context);
}

/// Embeds the native live camera preview on Android and iOS; renders nothing
/// elsewhere.
class NativeQrScannerPreview extends StatelessWidget {
  const NativeQrScannerPreview({super.key});

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink();
    if (Platform.isAndroid) {
      return const AndroidView(
        viewType: qrScannerPreviewViewType,
        layoutDirection: TextDirection.ltr,
      );
    }
    if (Platform.isIOS) {
      return const UiKitView(
        viewType: qrScannerPreviewViewType,
        layoutDirection: TextDirection.ltr,
      );
    }
    return const SizedBox.shrink();
  }
}
