import 'package:material_ui/material_ui.dart';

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
      return AlertDialog(
        title: Text('Stop $gameTitle?'),
        content: Text(
          'This ends $gameTitle on $instanceName. Unsaved progress may be lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: palette.danger,
              foregroundColor: accessibleForegroundFor(palette.danger),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Stop'),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}
