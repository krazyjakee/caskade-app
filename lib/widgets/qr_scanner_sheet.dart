import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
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
  bool _invalidQrNotice = false;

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
      _invalidQrNotice = false;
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
        _invalidQrNotice = true;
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
    final l10n = l10nOf(context);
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
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.qrScannerTitle,
                      style: TextStyle(
                        fontFamily: CaskadeTokens.fontDisplay,
                        color: palette.fg,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.actionClose,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: palette.fgMuted),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              l10n.qrScannerSubtitle,
              style: TextStyle(color: palette.fgMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),
            _buildBody(palette, l10n),
            if (_invalidQrNotice) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                container: true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.isHighContrast
                        ? palette.surfaceOverlay
                        : palette.warning.withValues(
                            alpha: palette.isDark ? 0.16 : 0.12,
                          ),
                    borderRadius: BorderRadius.circular(palette.radiusInput),
                    border: Border.all(
                      color: palette.isHighContrast
                          ? palette.warning
                          : palette.warning.withValues(alpha: 0.5),
                      width: palette.isHighContrast ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: palette.warning,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.qrScannerNotCaskadeNotice,
                          style: TextStyle(color: palette.fg, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Semantics(
              container: true,
              label: l10n.qrScannerPasteInsteadSemantics,
              button: true,
              excludeSemantics: true,
              onTap: () {
                unawaited(_stopScanning());
                Navigator.of(
                  context,
                ).pop(const QrScanSheetResult.pasteInstead());
              },
              child: OutlinedButton.icon(
                onPressed: () {
                  unawaited(_stopScanning());
                  Navigator.of(
                    context,
                  ).pop(const QrScanSheetResult.pasteInstead());
                },
                icon: const ExcludeSemantics(
                  child: Icon(Icons.link_rounded, size: 18),
                ),
                label: Text(l10n.qrScannerPasteInstead),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(CaskadePalette palette, AppLocalizations l10n) {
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
                l10n.qrScannerCheckingCamera,
                style: TextStyle(color: palette.fgMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return switch (_permissionState ?? CameraPermissionState.unavailable) {
      CameraPermissionState.granted => _buildViewfinder(palette, l10n),
      CameraPermissionState.denied => _buildPermissionPanel(
        palette,
        icon: Icons.photo_camera_outlined,
        badgeLabel: l10n.qrScannerPermissionNeededBadge,
        badgeColor: palette.warning,
        title: l10n.qrScannerPermissionNeededTitle,
        body: l10n.qrScannerPermissionNeededBody,
        actions: [
          FilledButton(
            onPressed: _retryPermission,
            child: Text(l10n.actionTryAgain),
          ),
        ],
      ),
      CameraPermissionState.permanentlyDenied => _buildPermissionPanel(
        palette,
        icon: Icons.no_photography_outlined,
        badgeLabel: l10n.qrScannerBlockedBadge,
        badgeColor: palette.danger,
        title: l10n.qrScannerBlockedTitle,
        body: l10n.qrScannerBlockedBody,
        actions: [
          FilledButton(
            onPressed: () => unawaited(widget.bridge.openAppSettings()),
            child: Text(l10n.actionOpenSettings),
          ),
          OutlinedButton(
            onPressed: _retryPermission,
            child: Text(l10n.actionTryAgain),
          ),
        ],
      ),
      CameraPermissionState.unavailable => _buildPermissionPanel(
        palette,
        icon: Icons.videocam_off_outlined,
        badgeLabel: l10n.qrScannerUnavailableBadge,
        badgeColor: palette.statusMissing,
        title: l10n.qrScannerUnavailableTitle,
        body: l10n.qrScannerUnavailableBody,
        actions: const [],
      ),
    };
  }

  Widget _buildViewfinder(CaskadePalette palette, AppLocalizations l10n) {
    return Container(
      key: QrScannerSheet.viewfinderKey,
      constraints: const BoxConstraints(minHeight: 240),
      decoration: BoxDecoration(
        color: palette.surfaceBase,
        borderRadius: BorderRadius.circular(palette.radiusPanel),
        border: Border.all(
          color: palette.borderStrong,
          width: palette.isHighContrast ? 1.5 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: _ScannerReticlePainter(
                  accent: palette.accentAlt,
                  border: palette.borderStrong,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    Icons.qr_code_scanner_rounded,
                    size: 40,
                    color: palette.accentAlt,
                  ),
                ),
                const SizedBox(height: 12),
                _ScannerStatusBadge(
                  icon: Icons.camera_alt_outlined,
                  label: l10n.qrScannerCameraReady,
                  color: palette.statusInstalled,
                  liveRegion: true,
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    l10n.qrScannerAlignHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.fgMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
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
          _ScannerStatusBadge(
            icon: icon,
            label: badgeLabel,
            color: badgeColor,
            liveRegion: true,
          ),
          const SizedBox(height: 10),
          Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                fontFamily: CaskadeTokens.fontDisplay,
                color: palette.fg,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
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
    this.liveRegion = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Semantics(
      container: true,
      liveRegion: liveRegion,
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: palette.isHighContrast
              ? palette.surfaceOverlay
              : color.withValues(alpha: palette.isDark ? 0.16 : 0.12),
          borderRadius: BorderRadius.circular(palette.radiusControl),
          border: Border.all(
            color: palette.isHighContrast
                ? color
                : color.withValues(alpha: palette.isDark ? 0.45 : 0.55),
            width: palette.isHighContrast ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 13, color: color)),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CaskadeTheme.monoBadgeStyle.copyWith(color: color),
              ),
            ),
          ],
        ),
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
