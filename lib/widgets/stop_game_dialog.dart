import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../theme/caskade_tokens.dart';

/// Prompts the user to confirm before sending a remote `StopGame` command to
/// the active Caskade instance.
///
/// Returns `true` when the user confirms stopping the game, or `false` when
/// cancelled or dismissed.
Future<bool> confirmStopGameDialog(
  BuildContext context, {
  required String gameTitle,
  required String instanceName,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final palette = CaskadePalette.of(dialogContext);
      final l10n = l10nOf(dialogContext);
      return AlertDialog(
        title: Text(l10n.stopGameDialogTitle(gameTitle)),
        content: SingleChildScrollView(
          child: Text(l10n.stopGameDialogBody(gameTitle, instanceName)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.stopGameKeepPlaying),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.danger,
              foregroundColor: accessibleForegroundFor(palette.danger),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.actionStop),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}
