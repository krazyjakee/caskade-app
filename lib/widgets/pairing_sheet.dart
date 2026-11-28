import 'package:material_ui/material_ui.dart';

import '../models/device.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';

/// Bottom sheet displaying the 6-digit commitment code for nearby pairing.
class CodePairingSheet extends StatelessWidget {
  const CodePairingSheet({
    required this.session,
    required this.onConfirm,
    required this.onCancel,
    super.key,
  });

  final CodePairingSession session;
  final Future<void> Function() onConfirm;
  final Future<void> Function() onCancel;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pair with ${session.deviceName}',
              style: TextStyle(
                fontFamily: CaskadeTokens.fontDisplay,
                color: palette.fg,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Check that ${session.deviceName} (${session.os.label}) shows the same 6-digit code before confirming.',
              style: TextStyle(color: palette.fgMuted, fontSize: 14),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: palette.surfaceBase,
                borderRadius: BorderRadius.circular(palette.radiusPanel),
                border: Border.all(
                  color: palette.accentAlt.withValues(alpha: 0.45),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                session.formattedCode,
                style: CaskadeTheme.pairingCodeStyle.copyWith(
                  color: palette.accentAlt,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onCancel,
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: onConfirm,
                    child: const Text('Codes match'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog for pasting a single-use `caskade://pair?t=…` pairing link.
class PairingLinkDialog extends StatefulWidget {
  const PairingLinkDialog({required this.onSubmit, super.key});

  final Future<String?> Function(String link) onSubmit;

  @override
  State<PairingLinkDialog> createState() => _PairingLinkDialogState();
}

class _PairingLinkDialogState extends State<PairingLinkDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final failure = await widget.onSubmit(_controller.text);
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitting = false;
        _error = failure;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return AlertDialog(
      title: const Text('Pair with link'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Paste a single-use pairing link from Settings → Devices in Caskade.',
            style: TextStyle(color: palette.fgMuted, fontSize: 13),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLines: 3,
            minLines: 1,
            style: CaskadeTheme.monoStyle.copyWith(color: palette.fg),
            decoration: InputDecoration(
              hintText: 'caskade://pair?t=caskadepair…',
              hintStyle: CaskadeTheme.monoStyle.copyWith(
                color: palette.fgSubtle,
              ),
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: const Text('Pair'),
        ),
      ],
    );
  }
}
