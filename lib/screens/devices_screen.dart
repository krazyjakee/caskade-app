import 'package:material_ui/material_ui.dart';

import '../models/device.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/hud_panel.dart';
import '../widgets/pairing_sheet.dart';
import '../widgets/status_badge.dart';
import 'about_screen.dart';

/// Manage paired Caskade instances, nearby mDNS discovery, and pairing by
/// 6-digit code or `caskade://pair` link.
class DevicesScreen extends StatelessWidget {
  const DevicesScreen({required this.controller, super.key});

  final CompanionController controller;

  @override
  Widget build(BuildContext context) {
    final activeId = controller.activeInstance?.id;
    final paired = controller.pairedInstances;
    final nearby = controller.nearbyInstances;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Paired devices',
                style: TextStyle(
                  fontFamily: CaskadeTokens.fontDisplay,
                  color: CaskadeTokens.fg,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _openPairingLinkDialog(context),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              icon: const Icon(Icons.link_rounded, size: 17),
              label: const Text('Pair with link…'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (paired.isEmpty)
          const HudPanel(
            child: Text(
              'No paired devices yet. Pair with a nearby Caskade computer below, or paste a pairing link.',
              style: TextStyle(color: CaskadeTokens.fgMuted, fontSize: 13),
            ),
          )
        else
          for (final device in paired) ...[
            _PairedDeviceCard(
              device: device,
              isActive: device.id == activeId,
              onSelect: () => controller.selectInstance(device.id),
              onSync: () => controller.syncNow(device.id),
              onWake: device.canWake && !device.link.isReachable
                  ? () => controller.wakeInstance(device.id)
                  : null,
              onForget: () => _confirmForget(context, device),
            ),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 16),
        const Text(
          'Nearby on your network',
          style: TextStyle(
            fontFamily: CaskadeTokens.fontDisplay,
            color: CaskadeTokens.fg,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Found automatically over local mDNS. Both devices show a 6-digit code to confirm.',
          style: TextStyle(color: CaskadeTokens.fgMuted, fontSize: 12),
        ),
        const SizedBox(height: 10),
        if (nearby.isEmpty)
          const HudPanel(
            child: Text(
              'Looking for nearby Caskade instances…',
              style: TextStyle(color: CaskadeTokens.fgMuted, fontSize: 13),
            ),
          )
        else
          for (final device in nearby) ...[
            HudPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    _iconForKind(device.kind),
                    color: CaskadeTokens.accentAlt,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          device.name,
                          style: const TextStyle(
                            color: CaskadeTokens.fg,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${device.kind.label} · ${device.os.label}',
                          style: const TextStyle(
                            color: CaskadeTokens.fgMuted,
                            fontSize: 12,
                          ),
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
                    child: const Text('Pair…'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 16),
        const Text(
          'About & legal',
          style: TextStyle(
            color: CaskadeTokens.fg,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        HudPanel(
          padding: EdgeInsets.zero,
          child: InkWell(
            onTap: () => _openAboutScreen(context),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: CaskadeTokens.accentAlt,
                    size: 22,
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About Caskade Companion',
                          style: TextStyle(
                            color: CaskadeTokens.fg,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Version, privacy policy, and open-source licences',
                          style: TextStyle(
                            color: CaskadeTokens.fgMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: CaskadeTokens.fgMuted,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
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
      builder: (context) => AlertDialog(
        title: Text('Forget ${device.name}?'),
        content: Text(
          'This ends the pairing with ${device.name}. Nothing on either device is deleted, and you can pair again later.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: CaskadeTokens.danger,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Forget'),
          ),
        ],
      ),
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
    required this.onSelect,
    required this.onSync,
    required this.onForget,
    this.onWake,
  });

  final PairedInstance device;
  final bool isActive;
  final VoidCallback onSelect;
  final VoidCallback onSync;
  final VoidCallback? onWake;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    return HudPanel(
      highlighted: isActive,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _iconForKind(device.kind),
                color: isActive
                    ? CaskadeTokens.accentAlt
                    : CaskadeTokens.fgMuted,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      device.name,
                      style: const TextStyle(
                        color: CaskadeTokens.fg,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${device.kind.label} · ${device.os.label} · ${device.activeAccount}',
                      style: const TextStyle(
                        color: CaskadeTokens.fgMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              LinkStatusBadge(link: device.link),
            ],
          ),
          if (device.isPlaying) ...[
            const SizedBox(height: 8),
            Text(
              'Playing ${device.runningGameTitle}',
              style: const TextStyle(
                color: CaskadeTokens.accentAlt,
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
                  child: const Text('Control'),
                )
              else
                Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: CaskadeTokens.accent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(
                      CaskadeTokens.radiusControl,
                    ),
                  ),
                  child: const Text(
                    'Active',
                    style: TextStyle(
                      fontFamily: CaskadeTokens.fontMono,
                      color: CaskadeTokens.accentAlt,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (onWake != null)
                OutlinedButton(
                  onPressed: onWake,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Wake'),
                )
              else if (device.link.isReachable)
                OutlinedButton(
                  onPressed: onSync,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('Sync now'),
                ),
              OutlinedButton(
                onPressed: onForget,
                style: OutlinedButton.styleFrom(
                  foregroundColor: CaskadeTokens.danger,
                  side: BorderSide(
                    color: CaskadeTokens.danger.withValues(alpha: 0.45),
                  ),
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: const Text('Forget…'),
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
