import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/install_request.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';

/// Displays honest connection state (icon + label, never colour alone).
class LinkStatusBadge extends StatelessWidget {
  const LinkStatusBadge({required this.link, super.key});

  final LinkQuality link;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final (color, icon) = switch (link) {
      LinkQuality.lan => (palette.statusInstalled, Icons.wifi_rounded),
      LinkQuality.direct => (palette.accentAlt, Icons.bolt_rounded),
      LinkQuality.relay => (palette.warning, Icons.sync_alt_rounded),
      LinkQuality.reconnecting => (palette.warning, Icons.sync_rounded),
      LinkQuality.offline => (palette.statusMissing, Icons.link_off_rounded),
    };
    return _PillBadge(
      color: color,
      icon: icon,
      label: link.localizedLabel(l10n),
      liveRegion: link == LinkQuality.reconnecting,
    );
  }
}

/// Displays game install / emulation status (icon + label, never colour alone).
class GameStatusBadge extends StatelessWidget {
  const GameStatusBadge({required this.status, super.key});

  final GameStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final (color, icon) = switch (status) {
      GameStatus.installed => (
        palette.statusInstalled,
        Icons.check_circle_outline_rounded,
      ),
      GameStatus.available => (
        palette.statusAvailable,
        Icons.download_outlined,
      ),
      GameStatus.emulated => (
        palette.statusEmulated,
        Icons.sports_esports_outlined,
      ),
      GameStatus.missing => (palette.statusMissing, Icons.help_outline_rounded),
    };
    return _PillBadge(
      color: color,
      icon: icon,
      label: status.localizedLabel(l10n),
    );
  }
}

/// Displays an in-flight remote launch state (icon + label, never colour alone).
class StartingStatusBadge extends StatelessWidget {
  const StartingStatusBadge({this.awaitingConfirmation = false, super.key});

  final bool awaitingConfirmation;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final color = awaitingConfirmation ? palette.warning : palette.accentAlt;
    final icon = awaitingConfirmation
        ? Icons.desktop_windows_rounded
        : Icons.hourglass_top_rounded;
    return _PillBadge(
      color: color,
      icon: icon,
      label: l10n.statusStarting,
      liveRegion: true,
    );
  }
}

/// Displays an in-flight remote stop state (icon + label, never colour alone).
class StoppingStatusBadge extends StatelessWidget {
  const StoppingStatusBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return _PillBadge(
      color: palette.danger,
      icon: Icons.stop_circle_outlined,
      label: l10n.statusStopping,
      liveRegion: true,
    );
  }
}

/// Displays an in-flight Wake-on-LAN state (icon + label, never colour alone).
class WakingStatusBadge extends StatelessWidget {
  const WakingStatusBadge({required this.elapsed, super.key});

  final Duration elapsed;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final seconds = elapsed.inSeconds;
    final label = seconds > 0
        ? l10n.statusWakingElapsed(seconds)
        : l10n.statusWaking;
    return _PillBadge(
      color: palette.accentAlt,
      icon: Icons.power_settings_new_rounded,
      label: label,
      liveRegion: true,
    );
  }
}

/// Displays where a queued install request stands (icon + label, never
/// colour alone).
class InstallQueueStatusBadge extends StatelessWidget {
  const InstallQueueStatusBadge({required this.status, super.key});

  final InstallQueueStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final (color, icon) = switch (status) {
      InstallQueueStatus.queued => (palette.warning, Icons.schedule_rounded),
      InstallQueueStatus.sending => (palette.accentAlt, Icons.upload_rounded),
      InstallQueueStatus.sent => (
        palette.statusInstalled,
        Icons.check_circle_outline_rounded,
      ),
      InstallQueueStatus.failed => (
        palette.danger,
        Icons.error_outline_rounded,
      ),
    };
    return _PillBadge(
      color: color,
      icon: icon,
      label: status.localizedLabel(l10n),
      liveRegion: status == InstallQueueStatus.sending,
    );
  }
}

class _PillBadge extends StatelessWidget {
  const _PillBadge({
    required this.color,
    required this.icon,
    required this.label,
    this.liveRegion = false,
  });

  final Color color;
  final IconData icon;
  final String label;
  final bool liveRegion;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final semanticsLabel = label.replaceAll('…', '').trim();
    return Semantics(
      container: true,
      liveRegion: liveRegion,
      label: semanticsLabel,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: palette.isHighContrast
              ? palette.surfaceOverlay
              : color.withValues(alpha: palette.isDark ? 0.14 : 0.12),
          borderRadius: BorderRadius.circular(palette.radiusControl),
          border: Border.all(
            color: palette.isHighContrast
                ? color
                : color.withValues(alpha: palette.isDark ? 0.35 : 0.42),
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
