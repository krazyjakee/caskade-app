import 'package:material_ui/material_ui.dart';

import '../state/companion_controller.dart';
import '../theme/caskade_tokens.dart';

/// Non-blocking status strip shown while a remote `LaunchGame` command is
/// awaiting desktop Caskade (`RemotePlay::request_local`).
///
/// Explains clearly that the host may be waiting for on-screen confirmation
/// such as an age-limit admin PIN, ask-at-launch action choice, or save
/// conflict dialog.
class LaunchWaitBanner extends StatelessWidget {
  const LaunchWaitBanner({required this.pendingLaunch, super.key});

  final PendingLaunch pendingLaunch;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final awaiting = pendingLaunch.awaitingHostConfirmation;
    final tone = awaiting ? palette.warning : palette.accentAlt;
    final headline = awaiting
        ? 'Waiting for ${pendingLaunch.instanceName}'
        : 'Starting ${pendingLaunch.gameTitle}…';
    final detail = awaiting
        ? 'Check the screen on ${pendingLaunch.instanceName} — Caskade may be '
              'asking for an admin PIN, launch choice, or save conflict '
              'confirmation.'
        : 'Waiting for ${pendingLaunch.instanceName} — check the screen if '
              'Caskade is asking for an admin PIN, launch choice, or save '
              'conflict.';

    return Material(
      color: tone.withValues(alpha: palette.isDark ? 0.14 : 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(palette.radiusPanel),
        side: BorderSide(color: tone.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: tone),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        awaiting
                            ? Icons.desktop_windows_rounded
                            : Icons.hourglass_top_rounded,
                        size: 15,
                        color: tone,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          headline,
                          style: TextStyle(
                            color: tone,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    detail,
                    style: TextStyle(
                      color: palette.fg,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
