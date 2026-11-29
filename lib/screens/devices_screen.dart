import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/device.dart';
import '../platform/deep_link_handler.dart';
import '../platform/qr_scanner_bridge.dart';
import '../state/companion_controller.dart';
import '../state/install_queue_controller.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/hud_panel.dart';
import '../widgets/install_flow.dart';
import '../widgets/pairing_sheet.dart';
import '../widgets/power_action_sheet.dart';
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
    this.installQueue,
    this.onOpenInstallQueue,
    super.key,
  });

  final CompanionController controller;
  final QrScannerBridge? qrScannerBridge;
  final PairingLinkInspectorCallback? linkInspector;

  /// Takes scanned `caskade://install?url=…` codes; without it they're
  /// ignored here.
  final InstallQueueController? installQueue;
  final VoidCallback? onOpenInstallQueue;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final stackTight = MediaQuery.textScalerOf(context).scale(14) >= 19;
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
          Semantics(
            header: true,
            child: Text(
              l10n.devicesPairedHeading,
              style: TextStyle(
                fontFamily: CaskadeTokens.fontDisplay,
                color: palette.fg,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Semantics(
                container: true,
                label: l10n.devicesScanQrSemantics,
                button: true,
                excludeSemantics: true,
                onTap: () => _openQrScanner(context),
                child: OutlinedButton.icon(
                  onPressed: () => _openQrScanner(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const ExcludeSemantics(
                    child: Icon(Icons.qr_code_scanner_rounded, size: 17),
                  ),
                  label: Text(l10n.devicesScanQrButton),
                ),
              ),
              Semantics(
                container: true,
                label: l10n.devicesPairWithLinkSemantics,
                button: true,
                excludeSemantics: true,
                onTap: () => _openPairingLinkDialog(context),
                child: OutlinedButton.icon(
                  onPressed: () => _openPairingLinkDialog(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: const ExcludeSemantics(
                    child: Icon(Icons.link_rounded, size: 17),
                  ),
                  label: Text(l10n.devicesPairWithLinkButton),
                ),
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
            onPower:
                !controller.isWaking(device.id) &&
                    device.canPowerControl &&
                    !controller.isSendingPowerAction(device.id)
                ? () => _openPowerSheet(context, device)
                : null,
            onEditWakeMac: !controller.isWaking(device.id)
                ? () => _openWakeMacDialog(context, device)
                : null,
            onForget: () => _confirmForget(context, device),
          ),
          SizedBox(height: palette.listItemSpacing),
        ],
    ];

    final nearbyAndAboutChildren = <Widget>[
      Semantics(
        header: true,
        child: Text(
          l10n.devicesNearbyHeading,
          style: TextStyle(
            fontFamily: CaskadeTokens.fontDisplay,
            color: palette.fg,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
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
            child: stackTight
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          ExcludeSemantics(
                            child: Icon(
                              _iconForKind(device.kind),
                              color: palette.accentAlt,
                              size: 22,
                            ),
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
                                  style: TextStyle(
                                    color: palette.fgMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Semantics(
                        container: true,
                        label: l10n.devicesPairDeviceSemantics(device.name),
                        button: true,
                        excludeSemantics: true,
                        onTap: () => _startNearbyPairing(context, device),
                        child: FilledButton(
                          onPressed: () => _startNearbyPairing(context, device),
                          child: Text(l10n.actionPairPrompt),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          _iconForKind(device.kind),
                          color: palette.accentAlt,
                          size: 22,
                        ),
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
                              style: TextStyle(
                                color: palette.fgMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Semantics(
                        container: true,
                        label: l10n.devicesPairDeviceSemantics(device.name),
                        button: true,
                        excludeSemantics: true,
                        onTap: () => _startNearbyPairing(context, device),
                        child: FilledButton(
                          onPressed: () => _startNearbyPairing(context, device),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          child: Text(l10n.actionPairPrompt),
                        ),
                      ),
                    ],
                  ),
          ),
          SizedBox(height: palette.listItemSpacing),
        ],
      SizedBox(height: palette.sectionSpacing),
      Semantics(
        header: true,
        child: Text(
          l10n.devicesAboutLegalHeading,
          style: TextStyle(
            fontFamily: CaskadeTokens.fontDisplay,
            color: palette.fg,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      SizedBox(height: palette.listItemSpacing),
      HudPanel(
        padding: EdgeInsets.zero,
        child: Semantics(
          button: true,
          child: MergeSemantics(
            child: InkWell(
              onTap: () => _openAboutScreen(context),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: palette.isCompact ? 12 : 14,
                  vertical: palette.isCompact ? 11 : 14,
                ),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Icons.info_outline_rounded,
                        color: palette.accentAlt,
                        size: 22,
                      ),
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
                            style: TextStyle(
                              color: palette.fgMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ExcludeSemantics(
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: palette.fgMuted,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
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
    final installLink = result.installLink;
    final queue = installQueue;
    if (installLink != null) {
      if (queue != null) {
        await startInstallFlow(
          context,
          queue: queue,
          link: installLink,
          onOpenQueue: onOpenInstallQueue,
        );
      }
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
          content: SingleChildScrollView(
            child: Text(l10n.devicesForgetDialogBody(device.name)),
          ),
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

  Future<void> _openPowerSheet(
    BuildContext context,
    PairedInstance device,
  ) async {
    await showPowerActionSheet(
      context,
      instance: device,
      onSelectAction: (action) => controller.sendPowerAction(device.id, action),
    );
  }

  Future<void> _openWakeMacDialog(
    BuildContext context,
    PairedInstance device,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _WakeMacDialog(
        device: device,
        onSave: (rawMac) => controller.updateWakeMacOverride(device.id, rawMac),
      ),
    );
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
    this.onPower,
    this.onEditWakeMac,
  });

  final PairedInstance device;
  final bool isActive;
  final bool isWaking;
  final Duration? wakingElapsed;
  final VoidCallback onSelect;
  final VoidCallback onSync;
  final VoidCallback? onWake;
  final VoidCallback? onCancelWake;
  final VoidCallback? onPower;
  final VoidCallback? onEditWakeMac;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final stackTight = MediaQuery.textScalerOf(context).scale(14) >= 19;
    final statusBadge = isWaking
        ? WakingStatusBadge(elapsed: wakingElapsed ?? Duration.zero)
        : LinkStatusBadge(link: device.link);

    final editMacButton = onEditWakeMac == null
        ? null
        : Semantics(
            container: true,
            label: l10n.devicesWakeMacButtonSemantics(device.name),
            button: true,
            excludeSemantics: true,
            onTap: onEditWakeMac,
            child: IconButton(
              tooltip: l10n.devicesWakeMacButtonSemantics(device.name),
              onPressed: onEditWakeMac,
              constraints: const BoxConstraints(
                minWidth: kMinInteractiveDimension,
                minHeight: kMinInteractiveDimension,
              ),
              padding: EdgeInsets.zero,
              icon: Icon(
                Icons.settings_ethernet_rounded,
                size: 18,
                color: palette.fgMuted,
              ),
            ),
          );

    return Semantics(
      container: true,
      selected: isActive,
      child: HudPanel(
        highlighted: isActive || isWaking,
        padding: EdgeInsets.symmetric(
          horizontal: palette.isCompact ? 10 : 12,
          vertical: palette.isCompact ? 9 : 10,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Icon(
                    _iconForKind(device.kind),
                    color: isActive || isWaking
                        ? palette.accentAlt
                        : palette.fgMuted,
                    size: 22,
                  ),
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
                if (!stackTight) ...[const SizedBox(width: 8), statusBadge],
              ],
            ),
            if (stackTight) ...[
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: statusBadge),
            ],
            if (!isWaking && device.primaryWakeMac != null) ...[
              const SizedBox(height: 3),
              Text(
                device.wakeMacsAutoDiscovered
                    ? l10n.devicesWolMacAuto(device.primaryWakeMac!)
                    : device.wakeMacsUserEdited
                    ? l10n.devicesWolMacManual(device.primaryWakeMac!)
                    : l10n.devicesWolMacSaved(device.primaryWakeMac!),
                maxLines: stackTight ? null : 1,
                overflow: stackTight ? null : TextOverflow.ellipsis,
                style: TextStyle(color: palette.fgMuted, fontSize: 11),
              ),
            ],
            if (isWaking) ...[
              const SizedBox(height: 10),
              Semantics(
                liveRegion: true,
                container: true,
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: palette.accentAlt,
                        ),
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
              ),
            ] else if (device.isPlaying) ...[
              const SizedBox(height: 3),
              Text(
                l10n.devicesPlayingGame(device.runningGameTitle ?? ''),
                style: TextStyle(
                  color: palette.accentAlt,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 0,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!isActive)
                  Semantics(
                    container: true,
                    label: l10n.devicesControlDeviceSemantics(device.name),
                    button: true,
                    excludeSemantics: true,
                    onTap: onSelect,
                    child: FilledButton(
                      onPressed: onSelect,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: Text(l10n.devicesControlButton),
                    ),
                  )
                else
                  Semantics(
                    container: true,
                    label: l10n.devicesActiveBadge,
                    excludeSemantics: true,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 34),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: palette.isHighContrast
                            ? palette.surfaceOverlay
                            : palette.accent.withValues(
                                alpha: palette.isDark ? 0.2 : 0.14,
                              ),
                        borderRadius: BorderRadius.circular(
                          palette.radiusControl,
                        ),
                        border: palette.isHighContrast
                            ? Border.all(
                                color: palette.isDark
                                    ? palette.accentAlt
                                    : palette.accent,
                                width: 1.5,
                              )
                            : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ExcludeSemantics(
                            child: Icon(
                              Icons.check_circle_rounded,
                              size: 14,
                              color: palette.isDark
                                  ? palette.accentAlt
                                  : palette.accent,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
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
                        ],
                      ),
                    ),
                  ),
                if (isWaking)
                  OutlinedButton(
                    onPressed: onCancelWake,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: Text(l10n.actionCancel),
                  )
                else if (onWake != null)
                  Semantics(
                    container: true,
                    label: l10n.devicesWakeDeviceSemantics(device.name),
                    button: true,
                    excludeSemantics: true,
                    onTap: onWake,
                    child: OutlinedButton.icon(
                      onPressed: onWake,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const ExcludeSemantics(
                        child: Icon(Icons.power_settings_new_rounded, size: 16),
                      ),
                      label: Text(l10n.actionWake),
                    ),
                  )
                else if (device.link.isReachable)
                  Semantics(
                    container: true,
                    label: l10n.devicesSyncDeviceSemantics(device.name),
                    button: true,
                    excludeSemantics: true,
                    onTap: onSync,
                    child: OutlinedButton(
                      onPressed: onSync,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: Text(l10n.actionSyncNow),
                    ),
                  ),
                if (onPower != null)
                  Semantics(
                    container: true,
                    label: l10n.powerButtonSemantics(device.name),
                    button: true,
                    excludeSemantics: true,
                    onTap: onPower,
                    child: OutlinedButton.icon(
                      onPressed: onPower,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(kMinInteractiveDimension, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: const ExcludeSemantics(
                        child: Icon(Icons.power_settings_new_rounded, size: 15),
                      ),
                      label: Text(l10n.actionPowerPrompt),
                    ),
                  ),
                Semantics(
                  container: true,
                  label: l10n.devicesForgetDeviceSemantics(device.name),
                  button: true,
                  excludeSemantics: true,
                  onTap: onForget,
                  child: OutlinedButton(
                    onPressed: onForget,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.danger,
                      side: BorderSide(
                        color: palette.isHighContrast
                            ? palette.danger
                            : palette.danger.withValues(alpha: 0.45),
                        width: palette.isHighContrast ? 1.5 : 1.0,
                      ),
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: Text(l10n.actionForgetPrompt),
                  ),
                ),
                ?editMacButton,
              ],
            ),
          ],
        ),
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

class _WakeMacDialog extends StatefulWidget {
  const _WakeMacDialog({required this.device, required this.onSave});

  final PairedInstance device;
  final Future<String?> Function(String rawMac) onSave;

  @override
  State<_WakeMacDialog> createState() => _WakeMacDialogState();
}

class _WakeMacDialogState extends State<_WakeMacDialog> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.device.primaryWakeMac ?? '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit(String rawValue) async {
    if (_saving) return;
    final l10n = l10nOf(context);
    final trimmed = rawValue.trim();
    if (trimmed.isNotEmpty && WakeMacParser.parse(trimmed) == null) {
      setState(() => _error = l10n.devicesWolInvalidMac);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onSave(trimmed);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);

    return AlertDialog(
      title: Text(l10n.devicesWolDialogTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.devicesWolDialogBody(widget.device.name),
              style: TextStyle(color: palette.fgMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              enabled: !_saving,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l10n.devicesWolDialogFieldLabel,
                hintText: l10n.devicesWolDialogFieldHint,
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) {
                  setState(() => _error = null);
                }
              },
              onSubmitted: _submit,
            ),
          ],
        ),
      ),
      actions: [
        if (widget.device.wakeMacsUserEdited)
          TextButton(
            onPressed: _saving ? null : () => _submit(''),
            child: Text(l10n.devicesWolUseAutomatic),
          ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: _saving ? null : () => _submit(_controller.text),
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}
