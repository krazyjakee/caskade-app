import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/device.dart';
import '../platform/qr_scanner_bridge.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import 'hud_panel.dart';

/// Outcome returned by [QrScannerSheet] when closed.
///
/// Raw scanned pairing payloads are redacted in [toString] so credentials never
/// appear in logs or diagnostics.
@immutable
class QrScanSheetResult {
  const QrScanSheetResult._({this.scannedLink, required this.pasteInstead});

  /// A structurally valid `caskade://pair` link was scanned from a QR code.
  const QrScanSheetResult.scanned(String rawLink)
    : this._(scannedLink: rawLink, pasteInstead: false);

  /// The user chose to fall back to pasting a pairing link manually.
  const QrScanSheetResult.pasteInstead()
    : this._(scannedLink: null, pasteInstead: true);

  final String? scannedLink;
  final bool pasteInstead;

  @override
  String toString() => pasteInstead
      ? 'QrScanSheetResult.pasteInstead()'
      : 'QrScanSheetResult.scanned(${PairingLinkParser.redactedPlaceholder})';
}

/// Opens [QrScannerSheet] as a modal bottom sheet.
Future<QrScanSheetResult?> showQrScannerSheet(
  BuildContext context, {
  required QrScannerBridge bridge,
}) {
  return showModalBottomSheet<QrScanSheetResult>(
    context: context,
    isScrollControlled: true,
    builder: (_) => QrScannerSheet(bridge: bridge),
  );
}

/// Bottom sheet presenting a Nexus-framed QR scanner viewfinder with runtime
/// camera permission handling and a persistent fallback to paste a pairing
/// link manually.
class QrScannerSheet extends StatefulWidget {
  const QrScannerSheet({required this.bridge, super.key});

  /// Key attached to the viewfinder frame when camera permission is granted.
  static const Key viewfinderKey = ValueKey<String>('qr-scanner-viewfinder');

  final QrScannerBridge bridge;

  @override
  State<QrScannerSheet> createState() => _QrScannerSheetState();
}

class _QrScannerSheetState extends State<QrScannerSheet> {
  CameraPermissionState? _permissionState;
  StreamSubscription<String>? _scanSub;
  bool _checking = true;
  bool _scanning = false;
  bool _completed = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    unawaited(_initialiseScanner());
  }

  @override
  void dispose() {
    unawaited(_stopScanning());
    super.dispose();
  }

  Future<void> _initialiseScanner() async {
    var status = await widget.bridge.checkCameraPermission();
    if (!mounted) return;
    if (status == CameraPermissionState.denied) {
      status = await widget.bridge.requestCameraPermission();
      if (!mounted) return;
    }
    setState(() {
      _permissionState = status;
      _checking = false;
    });
    if (status == CameraPermissionState.granted) {
      await _startScanning();
    }
  }

  Future<void> _retryPermission() async {
    setState(() {
      _checking = true;
      _notice = null;
    });
    var status = await widget.bridge.checkCameraPermission();
    if (!mounted) return;
    if (status != CameraPermissionState.granted) {
      status = await widget.bridge.requestCameraPermission();
      if (!mounted) return;
    }
    setState(() {
      _permissionState = status;
      _checking = false;
    });
    if (status == CameraPermissionState.granted) {
      await _startScanning();
    }
  }

  Future<void> _startScanning() async {
    if (_scanning || _completed || !mounted) return;
    _scanning = true;
    _scanSub = widget.bridge.scannedCodes.listen(_handleScannedPayload);
    await widget.bridge.startScan();
  }

  Future<void> _stopScanning() async {
    final sub = _scanSub;
    _scanSub = null;
    if (sub != null) {
      await sub.cancel();
    }
    if (_scanning) {
      _scanning = false;
      await widget.bridge.stopScan();
    }
  }

  void _handleScannedPayload(String payload) {
    if (_completed || !mounted) return;
    final trimmed = payload.trim();
    if (trimmed.isEmpty) return;

    if (!PairingLinkParser.looksValid(trimmed)) {
      setState(() {
        _notice =
            'That QR code is not a Caskade pairing code. Point the camera at the QR code shown in Settings → Devices.';
      });
      return;
    }

    _completed = true;
    unawaited(_stopScanning());
    Navigator.of(context).pop(QrScanSheetResult.scanned(trimmed));
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Scan pairing QR code',
                    style: TextStyle(
                      fontFamily: CaskadeTokens.fontDisplay,
                      color: palette.fg,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: palette.fgMuted),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Point your camera at the QR code shown in Settings → Devices on your Caskade computer.',
              style: TextStyle(color: palette.fgMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            _buildBody(palette),
            if (_notice != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: palette.warning.withValues(
                    alpha: palette.isDark ? 0.16 : 0.12,
                  ),
                  borderRadius: BorderRadius.circular(palette.radiusInput),
                  border: Border.all(
                    color: palette.warning.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: palette.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _notice!,
                        style: TextStyle(color: palette.fg, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () {
                unawaited(_stopScanning());
                Navigator.of(
                  context,
                ).pop(const QrScanSheetResult.pasteInstead());
              },
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('Paste link instead…'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(CaskadePalette palette) {
    if (_checking) {
      return HudPanel(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: palette.accentAlt,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Checking camera access…',
                style: TextStyle(color: palette.fgMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return switch (_permissionState ?? CameraPermissionState.unavailable) {
      CameraPermissionState.granted => _buildViewfinder(palette),
      CameraPermissionState.denied => _buildPermissionPanel(
        palette,
        icon: Icons.photo_camera_outlined,
        badgeLabel: 'Permission needed',
        badgeColor: palette.warning,
        title: 'Camera permission needed',
        body:
            'Allow camera access to scan a pairing QR code. Camera frames stay on this device and are never saved or sent anywhere.',
        actions: [
          FilledButton(
            onPressed: _retryPermission,
            child: const Text('Try again'),
          ),
        ],
      ),
      CameraPermissionState.permanentlyDenied => _buildPermissionPanel(
        palette,
        icon: Icons.no_photography_outlined,
        badgeLabel: 'Camera blocked',
        badgeColor: palette.danger,
        title: 'Camera access is turned off',
        body:
            'Caskade does not have permission to use the camera. Enable camera access in system settings, or paste the pairing link instead.',
        actions: [
          FilledButton(
            onPressed: () => unawaited(widget.bridge.openAppSettings()),
            child: const Text('Open settings'),
          ),
          OutlinedButton(
            onPressed: _retryPermission,
            child: const Text('Try again'),
          ),
        ],
      ),
      CameraPermissionState.unavailable => _buildPermissionPanel(
        palette,
        icon: Icons.videocam_off_outlined,
        badgeLabel: 'Unavailable',
        badgeColor: palette.statusMissing,
        title: 'Camera unavailable',
        body:
            'No camera is available on this device right now. Copy the pairing link from Caskade and paste it instead.',
        actions: const [],
      ),
    };
  }

  Widget _buildViewfinder(CaskadePalette palette) {
    return Container(
      key: QrScannerSheet.viewfinderKey,
      height: 240,
      decoration: BoxDecoration(
        color: palette.surfaceBase,
        borderRadius: BorderRadius.circular(palette.radiusPanel),
        border: Border.all(color: palette.borderStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _ScannerReticlePainter(
                accent: palette.accentAlt,
                border: palette.borderStrong,
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.qr_code_scanner_rounded,
                size: 40,
                color: palette.accentAlt,
              ),
              const SizedBox(height: 12),
              _ScannerStatusBadge(
                icon: Icons.camera_alt_outlined,
                label: 'Camera ready',
                color: palette.statusInstalled,
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  'Align the QR code inside the frame',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.fgMuted, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionPanel(
    CaskadePalette palette, {
    required IconData icon,
    required String badgeLabel,
    required Color badgeColor,
    required String title,
    required String body,
    required List<Widget> actions,
  }) {
    return HudPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ScannerStatusBadge(icon: icon, label: badgeLabel, color: badgeColor),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontFamily: CaskadeTokens.fontDisplay,
              color: palette.fg,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(body, style: TextStyle(color: palette.fgMuted, fontSize: 13)),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}

class _ScannerStatusBadge extends StatelessWidget {
  const _ScannerStatusBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: palette.isDark ? 0.16 : 0.12),
        borderRadius: BorderRadius.circular(palette.radiusControl),
        border: Border.all(
          color: color.withValues(alpha: palette.isDark ? 0.45 : 0.55),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: CaskadeTheme.monoBadgeStyle.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

class _ScannerReticlePainter extends CustomPainter {
  const _ScannerReticlePainter({required this.accent, required this.border});

  final Color accent;
  final Color border;

  @override
  void paint(Canvas canvas, Size size) {
    final frameSize = (size.shortestSide * 0.68).clamp(120.0, 190.0);
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: frameSize,
      height: frameSize,
    );

    final borderPaint = Paint()
      ..color = border
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      borderPaint,
    );

    const corner = 22.0;
    final cornerPaint = Paint()
      ..color = accent
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.top + corner)
        ..lineTo(rect.left, rect.top)
        ..lineTo(rect.left + corner, rect.top),
      cornerPaint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - corner, rect.top)
        ..lineTo(rect.right, rect.top)
        ..lineTo(rect.right, rect.top + corner),
      cornerPaint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(rect.left, rect.bottom - corner)
        ..lineTo(rect.left, rect.bottom)
        ..lineTo(rect.left + corner, rect.bottom),
      cornerPaint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(rect.right - corner, rect.bottom)
        ..lineTo(rect.right, rect.bottom)
        ..lineTo(rect.right, rect.bottom - corner),
      cornerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerReticlePainter oldDelegate) {
    return oldDelegate.accent != accent || oldDelegate.border != border;
  }
}
