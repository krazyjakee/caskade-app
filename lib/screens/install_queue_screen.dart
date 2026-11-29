import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/device.dart';
import '../models/install_request.dart';
import '../platform/deep_link_handler.dart';
import '../platform/qr_scanner_bridge.dart';
import '../state/install_queue_controller.dart';
import '../theme/caskade_theme.dart';
import '../theme/caskade_tokens.dart';
import '../theme/nexus_backdrop.dart';
import '../widgets/hud_panel.dart';
import '../widgets/install_flow.dart';
import '../widgets/status_badge.dart';

/// Install requests saved on this phone, grouped by target desktop (#34).
class InstallQueueScreen extends StatelessWidget {
  const InstallQueueScreen({
    required this.queue,
    this.qrScannerBridge,
    this.linkInspector,
    super.key,
  });

  final InstallQueueController queue;
  final QrScannerBridge? qrScannerBridge;
  final PairingLinkInspectorCallback? linkInspector;

  Future<void> _scan(BuildContext context) => scanInstallOrPairingCode(
    context,
    queue: queue,
    qrScannerBridge: qrScannerBridge,
    linkInspector: linkInspector,
  );

  Future<void> _addUrl(BuildContext context) =>
      addInstallUrl(context, queue: queue);

  Future<void> _confirmClearAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final palette = CaskadePalette.of(dialogContext);
        final l10n = l10nOf(dialogContext);
        return AlertDialog(
          title: Text(l10n.installQueueClearAllTitle),
          content: SingleChildScrollView(
            child: Text(l10n.installQueueClearAllBody),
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
              child: Text(l10n.installQueueClearAllConfirm),
            ),
          ],
        );
      },
    );
    if (confirmed ?? false) queue.clearAll();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    return NexusBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(l10n.installQueueTitle),
          actions: [
            IconButton(
              tooltip: _withoutEllipsis(l10n.installQueueScanButton),
              onPressed: () => unawaited(_scan(context)),
              icon: const Icon(Icons.qr_code_scanner_rounded),
            ),
            IconButton(
              tooltip: _withoutEllipsis(l10n.installQueueAddUrlButton),
              onPressed: () => unawaited(_addUrl(context)),
              icon: const Icon(Icons.add_link_rounded),
            ),
            ListenableBuilder(
              listenable: queue,
              builder: (context, _) => PopupMenuButton<_QueueMenuAction>(
                tooltip: l10n.installQueueMoreActions,
                onSelected: (action) {
                  switch (action) {
                    case _QueueMenuAction.clearCompleted:
                      queue.clearCompleted();
                    case _QueueMenuAction.clearAll:
                      unawaited(_confirmClearAll(context));
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: _QueueMenuAction.clearCompleted,
                    enabled: queue.hasCompleted,
                    child: Text(l10n.installQueueClearCompleted),
                  ),
                  PopupMenuItem(
                    value: _QueueMenuAction.clearAll,
                    enabled: queue.items.isNotEmpty,
                    child: Text(l10n.installQueueClearAll),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: ListenableBuilder(
          listenable: Listenable.merge([queue, queue.companion]),
          builder: (context, _) => _buildBody(context),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final items = queue.items;
    final groups = <String, List<InstallQueueItem>>{};
    for (final item in items) {
      groups.putIfAbsent(item.targetInstanceId, () => []).add(item);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        InstallReconnectBanners(queue: queue),
        if (items.isEmpty)
          HudPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.installQueueEmptyTitle,
                    style: TextStyle(
                      fontFamily: CaskadeTokens.fontDisplay,
                      color: palette.fg,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.installQueueEmptyBody,
                  style: TextStyle(color: palette.fgMuted, fontSize: 13),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _EllipsisButton(
                      label: l10n.installQueueScanButton,
                      icon: Icons.qr_code_scanner_rounded,
                      filled: true,
                      onPressed: () => unawaited(_scan(context)),
                    ),
                    _EllipsisButton(
                      label: l10n.installQueueAddUrlButton,
                      icon: Icons.add_link_rounded,
                      onPressed: () => unawaited(_addUrl(context)),
                    ),
                  ],
                ),
              ],
            ),
          )
        else
          for (final MapEntry(key: targetId, value: groupItems)
              in groups.entries) ...[
            _DeviceGroupHeader(
              queue: queue,
              device: queue.companion.pairedInstanceById(targetId),
              targetId: targetId,
              items: groupItems,
            ),
            for (final item in groupItems)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _QueueItemCard(queue: queue, item: item),
              ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }
}

enum _QueueMenuAction { clearCompleted, clearAll }

enum _ItemMenuAction { sendNow, changeDevice, moveToTop, remove }

String _withoutEllipsis(String label) => label.replaceAll('…', '').trim();

class _EllipsisButton extends StatelessWidget {
  const _EllipsisButton({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.filled = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final iconWidget = ExcludeSemantics(child: Icon(icon, size: 18));
    return Semantics(
      container: true,
      button: true,
      label: _withoutEllipsis(label),
      excludeSemantics: true,
      onTap: onPressed,
      child: filled
          ? FilledButton.icon(
              onPressed: onPressed,
              icon: iconWidget,
              label: Text(label),
            )
          : OutlinedButton.icon(
              onPressed: onPressed,
              icon: iconWidget,
              label: Text(label),
            ),
    );
  }
}

class _DeviceGroupHeader extends StatelessWidget {
  const _DeviceGroupHeader({
    required this.queue,
    required this.device,
    required this.targetId,
    required this.items,
  });

  final InstallQueueController queue;
  final PairedInstance? device;
  final String targetId;
  final List<InstallQueueItem> items;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final device = this.device;
    final canSend =
        device != null &&
        device.canSendInstallRequests &&
        items.any((item) => item.isSendable);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 0, 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 6,
        children: [
          Semantics(
            header: true,
            child: Text(
              device?.name ?? l10n.installQueueUnknownDevice,
              style: TextStyle(
                fontFamily: CaskadeTokens.fontDisplay,
                color: palette.fg,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (device != null) LinkStatusBadge(link: device.link),
          if (canSend)
            TextButton.icon(
              onPressed: () =>
                  unawaited(sendAllInstalls(context, queue, targetId)),
              icon: const ExcludeSemantics(
                child: Icon(Icons.send_rounded, size: 18),
              ),
              label: Text(l10n.installQueueSendAll),
            ),
        ],
      ),
    );
  }
}

class _QueueItemCard extends StatelessWidget {
  const _QueueItemCard({required this.queue, required this.item});

  final InstallQueueController queue;
  final InstallQueueItem item;

  Future<void> _onAction(BuildContext context, _ItemMenuAction action) async {
    switch (action) {
      case _ItemMenuAction.sendNow:
        await queue.sendNow(item.id);
      case _ItemMenuAction.changeDevice:
        final next = await showInstallTargetDialog(
          context,
          devices: queue.companion.pairedInstances,
          currentTargetId: item.targetInstanceId,
        );
        if (next != null) queue.changeTarget(item.id, next);
      case _ItemMenuAction.moveToTop:
        queue.moveToTop(item.id);
      case _ItemMenuAction.remove:
        queue.remove(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final target = queue.companion.pairedInstanceById(item.targetInstanceId);
    final canSendNow =
        item.isSendable && (target?.canSendInstallRequests ?? false);
    final sending = item.status == InstallQueueStatus.sending;
    final host = item.safeHost;
    final error = item.lastError;
    final kindIcon = item.link?.kind == InstallLinkKind.magnet
        ? Icons.hub_outlined
        : Icons.download_rounded;

    return HudPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: ExcludeSemantics(
              child: Icon(kindIcon, color: palette.accentAlt, size: 20),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              container: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.displayLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.fg,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (host != item.displayLabel) ...[
                    const SizedBox(height: 2),
                    Text(
                      host,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CaskadeTheme.monoStyle.copyWith(
                        color: palette.fgMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      InstallQueueStatusBadge(status: item.status),
                      Text(
                        l10n.installQueueAddedAt(
                          formatLocalizedRelativeTime(item.createdAt, l10n),
                        ),
                        style: TextStyle(color: palette.fgSubtle, fontSize: 12),
                      ),
                    ],
                  ),
                  if (error != null &&
                      item.status != InstallQueueStatus.sent) ...[
                    const SizedBox(height: 6),
                    Text(
                      localizedInstallQueueError(error, l10n),
                      style: TextStyle(
                        color: item.status == InstallQueueStatus.failed
                            ? palette.danger
                            : palette.fgMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          PopupMenuButton<_ItemMenuAction>(
            tooltip: l10n.installQueueItemActions(item.displayLabel),
            onSelected: (action) => unawaited(_onAction(context, action)),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _ItemMenuAction.sendNow,
                enabled: canSendNow,
                child: Text(l10n.installQueueSendNow),
              ),
              PopupMenuItem(
                value: _ItemMenuAction.changeDevice,
                enabled: !sending,
                child: Text(l10n.installQueueChangeDevice),
              ),
              PopupMenuItem(
                value: _ItemMenuAction.moveToTop,
                enabled: queue.items.first.id != item.id,
                child: Text(l10n.installQueueMoveToTop),
              ),
              PopupMenuItem(
                value: _ItemMenuAction.remove,
                child: Text(l10n.installQueueRemove),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Offers to send waiting requests to each desktop that came back online.
class InstallReconnectBanners extends StatelessWidget {
  const InstallReconnectBanners({
    required this.queue,
    this.padding = const EdgeInsets.only(bottom: 8),
    super.key,
  });

  final InstallQueueController queue;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: queue,
      builder: (context, _) {
        final prompts = queue.reconnectPrompts;
        if (prompts.isEmpty) return const SizedBox.shrink();
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final instanceId in prompts)
              if (queue.companion.pairedInstanceById(instanceId)
                  case final device?)
                Padding(
                  padding: padding,
                  child: _ReconnectBanner(queue: queue, device: device),
                ),
          ],
        );
      },
    );
  }
}

class _ReconnectBanner extends StatelessWidget {
  const _ReconnectBanner({required this.queue, required this.device});

  final InstallQueueController queue;
  final PairedInstance device;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final count = queue.pendingCountFor(device.id);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: palette.isHighContrast
            ? palette.surfaceOverlay
            : palette.accent.withValues(alpha: palette.isDark ? 0.16 : 0.12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(palette.radiusInput),
          side: BorderSide(
            color: palette.isHighContrast
                ? palette.accent
                : palette.accent.withValues(alpha: 0.45),
            width: palette.isHighContrast ? 1.5 : 1.0,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.cloud_upload_outlined,
                      size: 18,
                      color: palette.accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.installQueueReconnectPrompt(count, device.name),
                      style: TextStyle(color: palette.fg, fontSize: 12),
                    ),
                  ),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () => queue.dismissReconnectPrompt(device.id),
                      child: Text(l10n.installQueueReconnectDismiss),
                    ),
                    TextButton(
                      onPressed: () =>
                          unawaited(sendAllInstalls(context, queue, device.id)),
                      child: Text(l10n.actionSend),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
