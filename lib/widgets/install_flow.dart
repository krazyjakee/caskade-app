import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/device.dart';
import '../models/install_request.dart';
import '../platform/deep_link_handler.dart';
import '../platform/qr_scanner_bridge.dart';
import '../state/install_queue_controller.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import 'hud_panel.dart';
import 'pairing_sheet.dart';
import 'qr_scanner_sheet.dart';
import 'status_badge.dart';

/// What the user chose in [InstallConfirmSheet].
@immutable
class InstallConfirmChoice {
  const InstallConfirmChoice({required this.targetInstanceId, this.label});

  final String targetInstanceId;

  /// The user's name for the install, or `null` to use the inferred one.
  final String? label;
}

/// Opens [InstallConfirmSheet] for [link].
Future<InstallConfirmChoice?> showInstallConfirmSheet(
  BuildContext context, {
  required InstallLink link,
  required List<PairedInstance> devices,
  String? initialTargetId,
}) {
  return showModalBottomSheet<InstallConfirmChoice>(
    context: context,
    isScrollControlled: true,
    builder: (_) => InstallConfirmSheet(
      link: link,
      devices: devices,
      initialTargetId: initialTargetId,
    ),
  );
}

/// Confirms an install link before it is sent or queued: shows the link's
/// host or magnet name (never the URL), and which paired desktop gets it.
class InstallConfirmSheet extends StatefulWidget {
  const InstallConfirmSheet({
    required this.link,
    required this.devices,
    this.initialTargetId,
    super.key,
  });

  static const Key confirmButtonKey = ValueKey<String>('install-confirm');

  final InstallLink link;
  final List<PairedInstance> devices;
  final String? initialTargetId;

  @override
  State<InstallConfirmSheet> createState() => _InstallConfirmSheetState();
}

class _InstallConfirmSheetState extends State<InstallConfirmSheet> {
  final TextEditingController _label = TextEditingController();
  String? _targetId;

  @override
  void initState() {
    super.initState();
    final devices = widget.devices;
    final initial = widget.initialTargetId;
    if (initial != null && devices.any((device) => device.id == initial)) {
      _targetId = initial;
    } else if (devices.isNotEmpty) {
      _targetId = devices
          .firstWhere(
            (device) => device.canSendInstallRequests,
            orElse: () => devices.first,
          )
          .id;
    }
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  PairedInstance? get _target {
    for (final device in widget.devices) {
      if (device.id == _targetId) return device;
    }
    return null;
  }

  void _confirm() {
    final target = _target;
    if (target == null) return;
    Navigator.of(context).pop(
      InstallConfirmChoice(
        targetInstanceId: target.id,
        label: _label.text.trim().isEmpty ? null : _label.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final link = widget.link;
    final target = _target;
    final title = link.inferredLabel ?? l10n.installConfirmMagnetSource;
    final source = link.kind == InstallLinkKind.web
        ? l10n.installConfirmWebSource(link.host)
        : l10n.installConfirmMagnetSource;
    final String? note;
    if (target == null) {
      note = null;
    } else if (!target.link.isReachable) {
      note = l10n.installConfirmOfflineNote(target.name);
    } else if (!target.canRequestInstall) {
      note = l10n.installConfirmNotAcceptingNote(target.name);
    } else {
      note = null;
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.installConfirmTitle,
                        style: TextStyle(
                          fontFamily: CaskadeTokens.fontDisplay,
                          color: palette.fg,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.actionClose,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: palette.fgMuted),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                l10n.installConfirmBody,
                style: TextStyle(color: palette.fgMuted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              HudPanel(
                child: Semantics(
                  container: true,
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          link.kind == InstallLinkKind.web
                              ? Icons.download_rounded
                              : Icons.hub_outlined,
                          color: palette.accentAlt,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: palette.fg,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (source != title) ...[
                              const SizedBox(height: 2),
                              Text(
                                source,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.fgMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _label,
                maxLength: InstallLink.maxLabelLength,
                decoration: InputDecoration(
                  labelText: l10n.installConfirmNameLabel,
                  hintText: link.inferredLabel,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                header: true,
                child: Text(
                  l10n.installConfirmTargetHeading,
                  style: TextStyle(
                    color: palette.fg,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (widget.devices.isEmpty)
                Text(
                  l10n.installConfirmNoDevices,
                  style: TextStyle(color: palette.fgMuted, fontSize: 13),
                )
              else
                for (final device in widget.devices)
                  InstallTargetTile(
                    device: device,
                    selected: device.id == _targetId,
                    onTap: () => setState(() => _targetId = device.id),
                  ),
              if (note != null) ...[
                const SizedBox(height: 8),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    note,
                    style: TextStyle(color: palette.fgMuted, fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.actionCancel),
                  ),
                  if (target != null)
                    FilledButton(
                      key: InstallConfirmSheet.confirmButtonKey,
                      onPressed: _confirm,
                      child: Text(
                        target.canSendInstallRequests
                            ? l10n.installConfirmSend(target.name)
                            : l10n.installConfirmQueue,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A selectable paired desktop for an install request, showing its name and
/// connection state.
class InstallTargetTile extends StatelessWidget {
  const InstallTargetTile({
    required this.device,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final PairedInstance device;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        selected: selected,
        onTap: onTap,
        leading: ExcludeSemantics(
          child: Icon(
            selected
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_unchecked_rounded,
            color: selected ? palette.accentAlt : palette.fgMuted,
          ),
        ),
        title: Text(
          device.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: palette.fg),
        ),
        subtitle: Align(
          alignment: AlignmentDirectional.centerStart,
          child: LinkStatusBadge(link: device.link),
        ),
      ),
    );
  }
}

/// Lets the user pick another paired desktop for a queued request.
Future<String?> showInstallTargetDialog(
  BuildContext context, {
  required List<PairedInstance> devices,
  String? currentTargetId,
}) {
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      final l10n = l10nOf(dialogContext);
      return AlertDialog(
        title: Text(l10n.installQueueDeviceSelectTitle),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (devices.isEmpty) Text(l10n.installConfirmNoDevices),
              for (final device in devices)
                InstallTargetTile(
                  device: device,
                  selected: device.id == currentTargetId,
                  onTap: () => Navigator.of(dialogContext).pop(device.id),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.actionCancel),
          ),
        ],
      );
    },
  );
}

/// Dialog for typing or pasting an install link by hand; returns the
/// validated link.
class InstallUrlDialog extends StatefulWidget {
  const InstallUrlDialog({super.key});

  @override
  State<InstallUrlDialog> createState() => _InstallUrlDialogState();
}

class _InstallUrlDialogState extends State<InstallUrlDialog> {
  final TextEditingController _controller = TextEditingController();
  InstallLinkError? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final error = InstallLink.validate(_controller.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(InstallLink.parse(_controller.text));
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return AlertDialog(
      title: Text(l10n.installUrlDialogTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.installUrlDialogBody,
              style: TextStyle(color: palette.fgMuted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              autofocus: true,
              maxLines: 3,
              minLines: 1,
              keyboardType: TextInputType.url,
              autocorrect: false,
              style: CaskadeTheme.monoStyle.copyWith(color: palette.fg),
              decoration: InputDecoration(
                labelText: l10n.installUrlFieldLabel,
                hintText: l10n.installUrlFieldHint,
                errorText: _error?.localizedMessage(l10n),
                errorMaxLines: 3,
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.installUrlContinue)),
      ],
    );
  }
}

/// Explains why an install link (from a deep link) can't be used.
Future<void> showInstallLinkErrorDialog(
  BuildContext context,
  InstallLinkError error,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final l10n = l10nOf(dialogContext);
      return AlertDialog(
        title: Text(l10n.installLinkInvalidTitle),
        content: Text(error.localizedMessage(l10n)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.actionClose),
          ),
        ],
      );
    },
  );
}

/// Confirms [link] with the user, then sends or queues it and reports what
/// happened in a snack bar.
Future<InstallSubmission?> startInstallFlow(
  BuildContext context, {
  required InstallQueueController queue,
  required InstallLink link,
  VoidCallback? onOpenQueue,
}) async {
  final companion = queue.companion;
  final choice = await showInstallConfirmSheet(
    context,
    link: link,
    devices: companion.pairedInstances,
    initialTargetId: companion.activeInstance?.id,
  );
  if (choice == null || !context.mounted) return null;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = l10nOf(context);
  final submission = await queue.submit(
    link,
    targetInstanceId: choice.targetInstanceId,
    label: choice.label,
  );
  final name =
      companion.pairedInstanceById(choice.targetInstanceId)?.name ??
      l10n.installQueueUnknownDevice;
  final message = switch (submission.result) {
    InstallSubmitResult.sent => l10n.installResultSent(name),
    InstallSubmitResult.queued
        when submission.item.lastError == InstallQueueError.notAccepting =>
      l10n.installResultQueuedNotAccepting(name),
    InstallSubmitResult.queued => l10n.installResultQueuedOffline(name),
    InstallSubmitResult.refused => l10n.installResultRefused(
      name,
      localizedInstallQueueError(submission.item.lastError ?? '', l10n),
    ),
    InstallSubmitResult.duplicate => l10n.installResultDuplicate,
  };
  messenger?.showSnackBar(
    SnackBar(
      content: Text(message),
      action: onOpenQueue == null
          ? null
          : SnackBarAction(
              label: l10n.installResultViewQueue,
              onPressed: onOpenQueue,
            ),
    ),
  );
  return submission;
}

/// Asks for an install link by hand, then runs [startInstallFlow].
Future<void> addInstallUrl(
  BuildContext context, {
  required InstallQueueController queue,
  VoidCallback? onOpenQueue,
}) async {
  final link = await showDialog<InstallLink>(
    context: context,
    builder: (_) => const InstallUrlDialog(),
  );
  if (link == null || !context.mounted) return;
  await startInstallFlow(
    context,
    queue: queue,
    link: link,
    onOpenQueue: onOpenQueue,
  );
}

/// Opens the unified scanner: pairing codes go to pairing, install links to
/// [startInstallFlow], and "Add URL instead…" to [addInstallUrl].
Future<void> scanInstallOrPairingCode(
  BuildContext context, {
  required InstallQueueController queue,
  QrScannerBridge? qrScannerBridge,
  PairingLinkInspectorCallback? linkInspector,
  VoidCallback? onOpenQueue,
}) async {
  final ownsBridge = qrScannerBridge == null;
  final bridge = qrScannerBridge ?? createDefaultQrScannerBridge();
  QrScanSheetResult? result;
  try {
    result = await showQrScannerSheet(
      context,
      bridge: bridge,
      mode: QrScanMode.any,
    );
  } finally {
    if (ownsBridge) bridge.dispose();
  }
  if (result == null || !context.mounted) return;
  if (result.pasteInstead) {
    await addInstallUrl(context, queue: queue, onOpenQueue: onOpenQueue);
    return;
  }
  final install = result.installLink;
  if (install != null) {
    await startInstallFlow(
      context,
      queue: queue,
      link: install,
      onOpenQueue: onOpenQueue,
    );
    return;
  }
  final rawLink = result.scannedLink;
  if (rawLink == null) return;
  final inspector = linkInspector ?? PairingLinkInspector.inspect;
  final preview = await inspector(rawLink);
  if (!context.mounted) return;
  await showPairingLinkConfirmDialog(
    context,
    preview: preview,
    source: PairingLinkSource.qrCode,
    onConfirm: () => queue.companion.acceptPairingLink(rawLink),
  );
}

/// Shows the result of sending every queued request to one desktop.
void showInstallSendAllResult(BuildContext context, int sent) {
  final l10n = l10nOf(context);
  ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(l10n.installQueueSentCount(sent))));
}

/// Sends every waiting request for [instanceId] and reports the count.
Future<void> sendAllInstalls(
  BuildContext context,
  InstallQueueController queue,
  String instanceId,
) async {
  final sent = await queue.sendAll(instanceId);
  if (context.mounted) showInstallSendAllResult(context, sent);
}
