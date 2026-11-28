import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/device.dart';
import '../platform/deep_link_handler.dart';
import '../platform/qr_scanner_bridge.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/hud_panel.dart';
import '../widgets/pairing_sheet.dart';
import '../widgets/qr_scanner_sheet.dart';
import '../widgets/responsive_layout.dart';
import '../widgets/status_badge.dart';
import 'about_screen.dart';

/// Manage paired Caskade instances, nearby mDNS discovery, and pairing by
/// 6-digit code, QR code, or `caskade://pair` link.
class DevicesScreen extends StatelessWidget {
  const DevicesScreen({
    required this.controller,
    this.qrScannerBridge,
    this.linkInspector,
    super.key,
  });

  final CompanionController controller;
  final QrScannerBridge? qrScannerBridge;
  final PairingLinkInspectorCallback? linkInspector;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final activeId = controller.activeInstance?.id;
    final paired = controller.pairedInstances;
    final nearby = controller.nearbyInstances;

    final pairedChildren = <Widget>[
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Text(
            l10n.devicesPairedHeading,
            style: TextStyle(
              fontFamily: CaskadeTokens.fontDisplay,
              color: palette.fg,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _openQrScanner(context),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                label: Text(l10n.devicesScanQrButton),
              ),
              OutlinedButton.icon(
                onPressed: () => _openPairingLinkDialog(context),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: const Icon(Icons.link_rounded, size: 17),
                label: Text(l10n.devicesPairWithLinkButton),
              ),
            ],
          ),
        ],
      ),
      SizedBox(height: palette.listItemSpacing),
      if (paired.isEmpty)
        HudPanel(
          child: Text(
            l10n.devicesNoPairedEmpty,
            style: TextStyle(color: palette.fgMuted, fontSize: 13),
          ),
        )
      else
        for (final device in paired) ...[
          _PairedDeviceCard(
            device: device,
            isActive: device.id == activeId,
            isWaking: controller.isWaking(device.id),
            wakingElapsed: controller.isWaking(device.id)
                ? controller.wakingElapsed
                : null,
            onSelect: () => controller.selectInstance(device.id),
            onSync: () => controller.syncNow(device.id),
            onWake:
                !controller.isWaking(device.id) &&
                    device.canWake &&
                    device.link == LinkQuality.offline
                ? () => controller.wakeInstance(device.id)
                : null,
            onCancelWake: controller.isWaking(device.id)
                ? () => controller.cancelWake(device.id)
                : null,
            onForget: () => _confirmForget(context, device),
          ),
          SizedBox(height: palette.listItemSpacing),
        ],
    ];

    final nearbyAndAboutChildren = <Widget>[
      Text(
        l10n.devicesNearbyHeading,
        style: TextStyle(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        l10n.devicesNearbyDescription,
        style: TextStyle(color: palette.fgMuted, fontSize: 12),
      ),
      SizedBox(height: palette.listItemSpacing),
      if (nearby.isEmpty)
        HudPanel(
          child: Text(
            l10n.devicesLookingForNearby,
            style: TextStyle(color: palette.fgMuted, fontSize: 13),
          ),
        )
      else
        for (final device in nearby) ...[
          HudPanel(
            padding: EdgeInsets.symmetric(
              horizontal: palette.isCompact ? 12 : 14,
              vertical: palette.isCompact ? 10 : 12,
            ),
            child: Row(
              children: [
                Icon(
                  _iconForKind(device.kind),
                  color: palette.accentAlt,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        device.name,
                        style: TextStyle(
                          color: palette.fg,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${device.kind.localizedLabel(l10n)} · ${device.os.label}',
                        style: TextStyle(color: palette.fgMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: () => _startNearbyPairing(context, device),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: Text(l10n.actionPairPrompt),
                ),
              ],
            ),
          ),
          SizedBox(height: palette.listItemSpacing),
        ],
      SizedBox(height: palette.sectionSpacing),
      Text(
        l10n.devicesAboutLegalHeading,
        style: TextStyle(
          fontFamily: CaskadeTokens.fontDisplay,
          color: palette.fg,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      SizedBox(height: palette.listItemSpacing),
      HudPanel(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: () => _openAboutScreen(context),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: palette.isCompact ? 12 : 14,
              vertical: palette.isCompact ? 11 : 14,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: palette.accentAlt,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.devicesAboutTileTitle,
                        style: TextStyle(
                          color: palette.fg,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.devicesAboutTileSubtitle,
                        style: TextStyle(color: palette.fgMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: palette.fgMuted,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final basePad = palette.screenPadding;
        final horizontalPad = CaskadeBreakpoints.centeredHorizontalPadding(
          availableWidth: constraints.maxWidth,
          maxWidth: CaskadeBreakpoints.maxDevicesContentWidth,
          minPadding: basePad.left,
        );
        final useTwoColumns =
            constraints.maxWidth >= CaskadeBreakpoints.devicesTwoColumn;

        return ListView(
          key: CaskadeScrollKeys.devicesList,
          padding: EdgeInsets.fromLTRB(
            horizontalPad,
            basePad.top,
            horizontalPad,
            basePad.bottom,
          ),
          children: [
            if (useTwoColumns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: pairedChildren,
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: nearbyAndAboutChildren,
                    ),
                  ),
                ],
              )
            else ...[
              ...pairedChildren,
              SizedBox(height: palette.sectionSpacing),
              ...nearbyAndAboutChildren,
            ],
          ],
        );
      },
    );
  }

  Future<void> _openAboutScreen(BuildContext context) {
    return Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: (_) => const AboutScreen()));
  }

  Future<void> _startNearbyPairing(
    BuildContext context,
    NearbyInstance device,
  ) async {
    final session = await controller.startCodePairing(device.id);
    if (session == null || !context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isDismissible: false,
      builder: (sheetContext) => CodePairingSheet(
        session: session,
        onConfirm: () async {
          final ok = await controller.confirmCodePairing();
          if (ok && sheetContext.mounted) {
            Navigator.of(sheetContext).pop();
          }
        },
        onCancel: () async {
          await controller.cancelCodePairing();
          if (sheetContext.mounted) {
            Navigator.of(sheetContext).pop();
          }
        },
      ),
    );
  }

  Future<void> _openQrScanner(BuildContext context) async {
    final ownsBridge = qrScannerBridge == null;
    final bridge = qrScannerBridge ?? createDefaultQrScannerBridge();
    QrScanSheetResult? result;
    try {
      result = await showQrScannerSheet(context, bridge: bridge);
    } finally {
      if (ownsBridge) {
        bridge.dispose();
      }
    }
    if (result == null || !context.mounted) return;
    if (result.pasteInstead) {
      await _openPairingLinkDialog(context);
      return;
    }
    final rawLink = result.scannedLink;
    if (rawLink == null) return;

    final inspector = linkInspector ?? PairingLinkInspector.inspect;
    final preview = await inspector(rawLink);
    if (!context.mounted) return;
    await showPairingLinkConfirmDialog(
      context,
      preview: preview,
      source: PairingLinkSource.qrCode,
      onConfirm: () => controller.acceptPairingLink(rawLink),
    );
  }

  Future<void> _openPairingLinkDialog(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (context) =>
          PairingLinkDialog(onSubmit: controller.acceptPairingLink),
    );
  }

  Future<void> _confirmForget(
    BuildContext context,
    PairedInstance device,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final palette = CaskadePalette.of(dialogContext);
        final l10n = l10nOf(dialogContext);
        return AlertDialog(
          title: Text(l10n.devicesForgetDialogTitle(device.name)),
          content: Text(l10n.devicesForgetDialogBody(device.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: palette.danger,
                foregroundColor: accessibleForegroundFor(palette.danger),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.actionForget),
            ),
          ],
        );
      },
    );
    if (confirmed ?? false) {
      await controller.forgetInstance(device.id);
    }
  }
}

class _PairedDeviceCard extends StatelessWidget {
  const _PairedDeviceCard({
    required this.device,
    required this.isActive,
    required this.isWaking,
    required this.onSelect,
    required this.onSync,
    required this.onForget,
    this.wakingElapsed,
    this.onWake,
    this.onCancelWake,
  });

  final PairedInstance device;
  final bool isActive;
  final bool isWaking;
  final Duration? wakingElapsed;
  final VoidCallback onSelect;
  final VoidCallback onSync;
  final VoidCallback? onWake;
  final VoidCallback? onCancelWake;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return HudPanel(
      highlighted: isActive || isWaking,
      padding: EdgeInsets.all(palette.isCompact ? 11 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _iconForKind(device.kind),
                color: isActive || isWaking
                    ? palette.accentAlt
                    : palette.fgMuted,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      style: TextStyle(
                        color: palette.fg,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${device.kind.localizedLabel(l10n)} · ${device.os.label} · ${device.activeAccount}',
                      style: TextStyle(color: palette.fgMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (isWaking)
                WakingStatusBadge(elapsed: wakingElapsed ?? Duration.zero)
              else
                LinkStatusBadge(link: device.link),
            ],
          ),
          if (isWaking) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.accentAlt,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.homeWaitingForLan(device.name),
                    style: TextStyle(color: palette.fgMuted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ] else if (device.isPlaying) ...[
            const SizedBox(height: 8),
            Text(
              l10n.devicesPlayingGame(device.runningGameTitle ?? ''),
              style: TextStyle(
                color: palette.accentAlt,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!isActive)
                FilledButton(
                  onPressed: onSelect,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: Text(l10n.devicesControlButton),
                )
              else
                Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: palette.accent.withValues(
                      alpha: palette.isDark ? 0.2 : 0.14,
                    ),
                    borderRadius: BorderRadius.circular(palette.radiusControl),
                  ),
                  child: Text(
                    l10n.devicesActiveBadge,
                    style: TextStyle(
                      fontFamily: CaskadeTokens.fontMono,
                      color: palette.isDark
                          ? palette.accentAlt
                          : palette.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (isWaking)
                OutlinedButton(
                  onPressed: onCancelWake,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: Text(l10n.actionCancel),
                )
              else if (onWake != null)
                OutlinedButton.icon(
                  onPressed: onWake,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const Icon(Icons.power_settings_new_rounded, size: 16),
                  label: Text(l10n.actionWake),
                )
              else if (device.link.isReachable)
                OutlinedButton(
                  onPressed: onSync,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: Text(l10n.actionSyncNow),
                ),
              OutlinedButton(
                onPressed: onForget,
                style: OutlinedButton.styleFrom(
                  foregroundColor: palette.danger,
                  side: BorderSide(
                    color: palette.danger.withValues(alpha: 0.45),
                  ),
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text(l10n.actionForgetPrompt),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

IconData _iconForKind(DeviceKind kind) {
  return switch (kind) {
    DeviceKind.desktop => Icons.computer_rounded,
    DeviceKind.laptop => Icons.laptop_rounded,
    DeviceKind.handheld => Icons.sports_esports_rounded,
    DeviceKind.tv => Icons.tv_rounded,
  };
}
