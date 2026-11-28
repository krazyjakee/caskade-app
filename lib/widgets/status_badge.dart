import 'package:material_ui/material_ui.dart';

import '../models/device.dart';
import '../models/game.dart';
import '../theme/caskade_tokens.dart';

/// Displays honest connection state (icon + label, never colour alone).
class LinkStatusBadge extends StatelessWidget {
  const LinkStatusBadge({required this.link, super.key});

  final LinkQuality link;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (link) {
      LinkQuality.lan => (CaskadeTokens.statusInstalled, Icons.wifi_rounded),
      LinkQuality.direct => (CaskadeTokens.accentAlt, Icons.bolt_rounded),
      LinkQuality.relay => (CaskadeTokens.warning, Icons.sync_alt_rounded),
      LinkQuality.offline => (
        CaskadeTokens.statusMissing,
        Icons.link_off_rounded,
      ),
    };
    return _PillBadge(color: color, icon: icon, label: link.label);
  }
}

/// Displays game install / emulation status (icon + label, never colour alone).
class GameStatusBadge extends StatelessWidget {
  const GameStatusBadge({required this.status, super.key});

  final GameStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (status) {
      GameStatus.installed => (
        CaskadeTokens.statusInstalled,
        Icons.check_circle_outline_rounded,
      ),
      GameStatus.available => (
        CaskadeTokens.statusAvailable,
        Icons.download_outlined,
      ),
      GameStatus.emulated => (
        CaskadeTokens.statusEmulated,
        Icons.sports_esports_outlined,
      ),
      GameStatus.missing => (
        CaskadeTokens.statusMissing,
        Icons.help_outline_rounded,
      ),
    };
    return _PillBadge(color: color, icon: icon, label: status.label);
  }
}

/// Displays an in-flight remote launch state (icon + label, never colour alone).
class StartingStatusBadge extends StatelessWidget {
  const StartingStatusBadge({this.awaitingConfirmation = false, super.key});

  final bool awaitingConfirmation;

  @override
  Widget build(BuildContext context) {
    final color = awaitingConfirmation
        ? CaskadeTokens.warning
        : CaskadeTokens.accentAlt;
    final icon = awaitingConfirmation
        ? Icons.desktop_windows_rounded
        : Icons.hourglass_top_rounded;
    return _PillBadge(color: color, icon: icon, label: 'Starting…');
  }
}

/// Displays an in-flight remote stop state (icon + label, never colour alone).
class StoppingStatusBadge extends StatelessWidget {
  const StoppingStatusBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return const _PillBadge(
      color: CaskadeTokens.danger,
      icon: Icons.stop_circle_outlined,
      label: 'Stopping…',
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({
    required this.color,
    required this.icon,
    required this.label,
  });

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(CaskadeTokens.radiusControl),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
