import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/device.dart';
import '../theme/caskade_tokens.dart';

/// Prompts the user to confirm before dispatching a destructive host power
/// action ([HostPowerAction.reboot] or [HostPowerAction.shutdown]).
///
/// When a game is currently running on [instance], clearly warns that unsaved
/// progress may be lost.
Future<bool> confirmPowerActionDialog(
  BuildContext context, {
  required PairedInstance instance,
  required HostPowerAction action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final palette = CaskadePalette.of(dialogContext);
      final l10n = l10nOf(dialogContext);
      final isShutdown = action == HostPowerAction.shutdown;
      final title = isShutdown
          ? l10n.powerConfirmShutdownTitle(instance.name)
          : l10n.powerConfirmRestartTitle(instance.name);
      final body = isShutdown
          ? l10n.powerConfirmShutdownBody(instance.name)
          : l10n.powerConfirmRestartBody(instance.name);
      final confirmLabel = isShutdown
          ? l10n.powerActionShutdown
          : l10n.powerActionRestart;
      final runningTitle = instance.runningGameTitle;

      return AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(body),
              if (instance.isPlaying &&
                  runningTitle != null &&
                  runningTitle.isNotEmpty) ...[
                const SizedBox(height: 12),
                _RunningGameWarningBanner(gameTitle: runningTitle),
              ],
            ],
          ),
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
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

/// Opens a modal bottom sheet listing the remote host power actions advertised
/// by [instance] (`powerCapabilities`), confirming destructive actions before
/// invoking [onSelectAction].
///
/// Returns `true` when an action was dispatched and accepted by the host.
Future<bool> showPowerActionSheet(
  BuildContext context, {
  required PairedInstance instance,
  required Future<bool> Function(HostPowerAction action) onSelectAction,
}) async {
  final chosen = await showModalBottomSheet<HostPowerAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => PowerActionSheet(
      instance: instance,
      onClose: () => Navigator.of(sheetContext).pop(),
      onSelectAction: (action) async {
        if (sheetContext.mounted) {
          Navigator.of(sheetContext).pop(action);
        }
        return true;
      },
    ),
  );
  if (chosen == null) return false;
  return onSelectAction(chosen);
}

/// Reusable, accessible sheet presenting available host power actions
/// (**Sleep**, **Restart…**, **Shut down…**) for a connected Caskade host.
class PowerActionSheet extends StatelessWidget {
  const PowerActionSheet({
    required this.instance,
    required this.onSelectAction,
    this.onClose,
    super.key,
  });

  final PairedInstance instance;
  final Future<bool> Function(HostPowerAction action) onSelectAction;
  final VoidCallback? onClose;

  Future<void> _handleAction(
    BuildContext context,
    HostPowerAction action,
  ) async {
    if (action.isDestructive) {
      final confirmed = await confirmPowerActionDialog(
        context,
        instance: instance,
        action: action,
      );
      if (!confirmed || !context.mounted) return;
    }
    await onSelectAction(action);
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final caps = instance.powerCapabilities;
    final runningTitle = instance.runningGameTitle;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          palette.isCompact ? 16 : 20,
          14,
          palette.isCompact ? 16 : 20,
          20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.powerSheetTitle,
                          style: TextStyle(
                            fontFamily: CaskadeTokens.fontDisplay,
                            color: palette.fg,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        instance.name,
                        style: TextStyle(color: palette.fgMuted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.actionClose,
                  onPressed: onClose ?? () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.close_rounded, color: palette.fgMuted),
                ),
              ],
            ),
            if (instance.isPlaying &&
                runningTitle != null &&
                runningTitle.isNotEmpty) ...[
              const SizedBox(height: 12),
              _RunningGameWarningBanner(gameTitle: runningTitle),
            ],
            const SizedBox(height: 14),
            if (caps.sleep) ...[
              _PowerActionTile(
                icon: Icons.bedtime_outlined,
                title: l10n.powerActionSleep,
                subtitle: l10n.powerActionSleepSubtitle(instance.name),
                semanticLabel: l10n.powerActionSleepSemantics(instance.name),
                accentColor: palette.accentAlt,
                onTap: () => _handleAction(context, HostPowerAction.sleep),
              ),
              const SizedBox(height: 10),
            ],
            if (caps.reboot) ...[
              _PowerActionTile(
                icon: Icons.restart_alt_rounded,
                title: l10n.powerActionRestartPrompt,
                subtitle: l10n.powerActionRestartSubtitle(instance.name),
                semanticLabel: l10n.powerActionRestartSemantics(instance.name),
                accentColor: palette.warning,
                onTap: () => _handleAction(context, HostPowerAction.reboot),
              ),
              const SizedBox(height: 10),
            ],
            if (caps.shutdown)
              _PowerActionTile(
                icon: Icons.power_settings_new_rounded,
                title: l10n.powerActionShutdownPrompt,
                subtitle: l10n.powerActionShutdownSubtitle(instance.name),
                semanticLabel: l10n.powerActionShutdownSemantics(instance.name),
                accentColor: palette.danger,
                destructive: true,
                onTap: () => _handleAction(context, HostPowerAction.shutdown),
              ),
          ],
        ),
      ),
    );
  }
}

class _RunningGameWarningBanner extends StatelessWidget {
  const _RunningGameWarningBanner({required this.gameTitle});

  final String gameTitle;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: palette.isHighContrast
              ? palette.surfaceOverlay
              : palette.warning.withValues(alpha: palette.isDark ? 0.14 : 0.12),
          borderRadius: BorderRadius.circular(palette.radiusInput),
          border: Border.all(
            color: palette.isHighContrast
                ? palette.warning
                : palette.warning.withValues(alpha: 0.45),
            width: palette.isHighContrast ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 18,
                  color: palette.warning,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.powerRunningGameWarning(gameTitle),
                style: TextStyle(
                  color: palette.fg,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PowerActionTile extends StatelessWidget {
  const _PowerActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.semanticLabel,
    required this.accentColor,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String semanticLabel;
  final Color accentColor;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final borderColor = palette.isHighContrast
        ? (destructive ? palette.danger : palette.borderStrong)
        : (destructive
              ? palette.danger.withValues(alpha: 0.45)
              : palette.borderStrong);

    return Semantics(
      container: true,
      button: true,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: palette.surfaceOverlay,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(palette.radiusInput),
          side: BorderSide(
            color: borderColor,
            width: palette.isHighContrast ? 1.5 : 1.0,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(icon, size: 22, color: accentColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: destructive ? palette.danger : palette.fg,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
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
                      size: 20,
                      color: palette.fgMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
