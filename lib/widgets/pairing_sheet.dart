import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/device.dart';
import '../platform/deep_link_handler.dart';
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
    final l10n = l10nOf(context);
    final stackActions = MediaQuery.textScalerOf(context).scale(14) >= 19;
    final spacedDigits = session.formattedCode
        .replaceAll(RegExp(r'\s+'), '')
        .split('')
        .join(' ');
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l10n.pairingCodeTitle(session.deviceName),
                style: TextStyle(
                  fontFamily: CaskadeTokens.fontDisplay,
                  color: palette.fg,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.pairingCodeInstructions(
                session.deviceName,
                session.os.label,
              ),
              style: TextStyle(color: palette.fgMuted, fontSize: 14),
            ),
            const SizedBox(height: 20),
            Semantics(
              liveRegion: true,
              container: true,
              label: l10n.pairingCodeValueSemantics(spacedDigits),
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 20,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: palette.surfaceBase,
                  borderRadius: BorderRadius.circular(palette.radiusPanel),
                  border: Border.all(
                    color: palette.isHighContrast
                        ? palette.accentAlt
                        : palette.accentAlt.withValues(alpha: 0.45),
                    width: palette.isHighContrast ? 1.5 : 1.0,
                  ),
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    session.formattedCode,
                    style: CaskadeTheme.pairingCodeStyle.copyWith(
                      color: palette.accentAlt,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (stackActions)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    onPressed: onConfirm,
                    child: Text(l10n.pairingCodesMatch),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: onCancel,
                    child: Text(l10n.actionCancel),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onCancel,
                      child: Text(l10n.actionCancel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: onConfirm,
                      child: Text(l10n.pairingCodesMatch),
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
    final l10n = l10nOf(context);
    return AlertDialog(
      title: Text(l10n.pairingLinkDialogTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.pairingLinkDialogDescription,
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
                hintText: l10n.pairingLinkFieldHint,
                hintStyle: CaskadeTheme.monoStyle.copyWith(
                  color: palette.fgSubtle,
                ),
                errorText: _error,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(l10n.actionPair),
        ),
      ],
    );
  }
}

/// How the pairing link reached the confirmation dialog.
enum PairingLinkSource { deepLink, qrCode }

/// Displays [PairingLinkConfirmDialog] so incoming `caskade://pair` deep links
/// and scanned QR codes always require one explicit confirmation tap before
/// pairing.
Future<bool> showPairingLinkConfirmDialog(
  BuildContext context, {
  required PairingLinkPreview preview,
  required Future<String?> Function() onConfirm,
  PairingLinkSource source = PairingLinkSource.deepLink,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PairingLinkConfirmDialog(
      preview: preview,
      onConfirm: onConfirm,
      source: source,
    ),
  );
  return result ?? false;
}

/// Explicit confirmation dialog shown before acting on an OS `caskade://pair`
/// deep link or a scanned desktop pairing QR code.
///
/// Never receives, logs, or displays the raw pairing URI or ticket token.
class PairingLinkConfirmDialog extends StatefulWidget {
  const PairingLinkConfirmDialog({
    required this.preview,
    required this.onConfirm,
    this.source = PairingLinkSource.deepLink,
    super.key,
  });

  final PairingLinkPreview preview;
  final Future<String?> Function() onConfirm;
  final PairingLinkSource source;

  @override
  State<PairingLinkConfirmDialog> createState() =>
      _PairingLinkConfirmDialogState();
}

class _PairingLinkConfirmDialogState extends State<PairingLinkConfirmDialog> {
  bool _submitting = false;
  String? _error;

  Future<void> _confirm() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    final failure = await widget.onConfirm();
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitting = false;
        _error = PairingLinkParser.redact(failure);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final preview = widget.preview;

    if (!preview.isValid) {
      final rawMessage = preview.errorMessage;
      final safeMessage =
          rawMessage == null ||
              rawMessage == PairingLinkInspector.invalidLinkMessage
          ? l10n.pairingInvalidLinkDefaultMessage
          : PairingLinkParser.redact(rawMessage);
      return AlertDialog(
        title: Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                Icons.error_outline_rounded,
                color: palette.danger,
                size: 22,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(l10n.pairingInvalidLinkTitle)),
          ],
        ),
        content: SingleChildScrollView(
          child: Text(
            safeMessage,
            style: TextStyle(color: palette.fgMuted, fontSize: 14),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionClose),
          ),
        ],
      );
    }

    final shortId = preview.shortEndpointId;
    final trimmedName = preview.deviceName?.trim();
    final target = trimmedName != null && trimmedName.isNotEmpty
        ? trimmedName
        : shortId ?? l10n.pairingFallbackTarget;
    final introCopy = switch (widget.source) {
      PairingLinkSource.deepLink => l10n.pairingConfirmDeepLinkBody(target),
      PairingLinkSource.qrCode => l10n.pairingConfirmQrBody(target),
    };

    return AlertDialog(
      title: Text(l10n.pairingConfirmTitle(target)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              introCopy,
              style: TextStyle(color: palette.fgMuted, fontSize: 13),
            ),
            if (shortId != null) ...[
              const SizedBox(height: 12),
              MergeSemantics(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surfaceBase,
                    borderRadius: BorderRadius.circular(palette.radiusControl),
                    border: Border.all(
                      color: palette.borderStrong,
                      width: palette.isHighContrast ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.verified_user_outlined,
                          size: 16,
                          color: palette.accentAlt,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.pairingPeerIdLabel,
                              style: CaskadeTheme.hudLabelStyle.copyWith(
                                color: palette.fgSubtle,
                                fontSize: 10,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              shortId,
                              style: CaskadeTheme.monoStyle.copyWith(
                                color: palette.fg,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                container: true,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: palette.isHighContrast
                        ? palette.surfaceOverlay
                        : palette.danger.withValues(
                            alpha: palette.isDark ? 0.16 : 0.12,
                          ),
                    borderRadius: BorderRadius.circular(palette.radiusInput),
                    border: Border.all(
                      color: palette.isHighContrast
                          ? palette.danger
                          : palette.danger.withValues(alpha: 0.5),
                      width: palette.isHighContrast ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          Icons.error_outline_rounded,
                          size: 16,
                          color: palette.danger,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: TextStyle(color: palette.fg, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting
              ? null
              : () => Navigator.of(context).pop(false),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: _submitting ? null : _confirm,
          child: _submitting
              ? SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: palette.accentFg,
                    semanticsLabel: l10n.semanticsPairingInProgress,
                  ),
                )
              : Text(l10n.actionPair),
        ),
      ],
    );
  }
}
