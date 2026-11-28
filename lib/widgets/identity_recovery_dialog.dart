import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/caskade_tokens.dart';

/// Confirmation dialog shown when the companion app's ed25519 device identity
/// cannot be read from OS secure storage (missing after first run or
/// corrupted).
///
/// Mirrors desktop Caskade's explicit confirmation before `Devices::create_identity`:
/// the app never silently regenerates a device identity because doing so
/// creates a new `EndpointId` and invalidates existing desktop pairings.
class IdentityRecoveryDialog extends StatelessWidget {
  const IdentityRecoveryDialog({
    this.reason,
    this.isMissing = false,
    super.key,
  });

  /// Optional non-secret diagnostic message explaining why the identity could
  /// not be read. Must never contain key material or grant bytes.
  final String? reason;

  /// Whether the identity entry is missing rather than corrupted.
  final bool isMissing;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final trimmedReason = reason?.trim();
    return AlertDialog(
      title: Text(
        isMissing
            ? l10n.identityRecoveryMissingTitle
            : l10n.identityRecoveryUnavailableTitle,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              container: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: palette.isHighContrast
                      ? palette.surfaceOverlay
                      : palette.warning.withValues(
                          alpha: palette.isDark ? 0.14 : 0.12,
                        ),
                  borderRadius: BorderRadius.circular(palette.radiusControl),
                  border: Border.all(
                    color: palette.isHighContrast
                        ? palette.warning
                        : palette.warning.withValues(alpha: 0.45),
                    width: palette.isHighContrast ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: palette.warning,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        l10n.identityRecoveryRepairingBadge,
                        style: TextStyle(
                          color: palette.warning,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.identityRecoveryBody,
              style: TextStyle(color: palette.fg, fontSize: 14),
            ),
            if (trimmedReason != null && trimmedReason.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                trimmedReason,
                style: TextStyle(color: palette.fgMuted, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: palette.danger,
            foregroundColor: accessibleForegroundFor(palette.danger),
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.identityRecoveryConfirmButton),
        ),
      ],
    );
  }
}

/// Prompts the user before regenerating a missing or corrupted device identity.
///
/// Returns `true` only when the user explicitly confirms regenerating the
/// identity; returns `false` when cancelled or dismissed.
Future<bool> showIdentityRecoveryDialog(
  BuildContext context, {
  String? reason,
  bool isMissing = false,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        IdentityRecoveryDialog(reason: reason, isMissing: isMissing),
  );
  return confirmed ?? false;
}
