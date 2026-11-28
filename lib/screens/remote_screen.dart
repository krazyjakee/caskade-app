import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/remote_command.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/hud_panel.dart';

/// Couch remote for driving a connected Caskade instance's UI and console mode.
///
/// Button meanings follow Caskade's Design Guidelines §5 verbatim:
/// A selects, B goes back, X opens quick look, Y searches, Start opens the
/// context menu, LB/RB switch tabs, and Guide raises Caskade over a game.
class RemoteScreen extends StatelessWidget {
  const RemoteScreen({required this.controller, super.key});

  final CompanionController controller;

  Future<void> _send(PadAction action) async {
    unawaited(HapticFeedback.selectionClick());
    await controller.sendPadAction(action);
  }

  @override
  Widget build(BuildContext context) {
    final instance = controller.activeInstance;
    final reachable = instance != null && instance.link.isReachable;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        HudPanel(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(
                reachable
                    ? Icons.wifi_tethering_rounded
                    : Icons.link_off_rounded,
                size: 18,
                color: reachable
                    ? CaskadeTokens.accentAlt
                    : CaskadeTokens.statusMissing,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  instance == null
                      ? 'No connected instance'
                      : reachable
                      ? (controller.lastRemoteAction ??
                            'Controlling ${instance.name}')
                      : '${instance.name} is offline',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: CaskadeTokens.fg,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Quick view navigation bar
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: RemoteView.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final view = RemoteView.values[index];
              final active = controller.lastRemoteView == view;
              return ChoiceChip(
                label: Text(view.label),
                selected: active,
                showCheckmark: false,
                onSelected: reachable ? (_) => controller.openView(view) : null,
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        // Bumpers + Guide row
        Row(
          children: [
            Expanded(
              child: _BumperButton(
                label: 'LB',
                semanticsLabel: 'Previous tab',
                enabled: reachable,
                onPressed: () => _send(PadAction.tabPrev),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: reachable ? () => _send(PadAction.guide) : null,
                style: FilledButton.styleFrom(
                  backgroundColor: CaskadeTokens.surfaceOverlay,
                  foregroundColor: CaskadeTokens.accentAlt,
                  side: BorderSide(
                    color: CaskadeTokens.accentAlt.withValues(alpha: 0.5),
                  ),
                ),
                icon: const Icon(Icons.layers_rounded, size: 18),
                label: const Text('Guide'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _BumperButton(
                label: 'RB',
                semanticsLabel: 'Next tab',
                enabled: reachable,
                onPressed: () => _send(PadAction.tabNext),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        // D-Pad panel
        HudPanel(
          showCorners: true,
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            children: [
              _DpadButton(
                icon: Icons.keyboard_arrow_up_rounded,
                semanticsLabel: 'Navigate up',
                enabled: reachable,
                onPressed: () => _send(PadAction.navUp),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _DpadButton(
                    icon: Icons.keyboard_arrow_left_rounded,
                    semanticsLabel: 'Navigate left',
                    enabled: reachable,
                    onPressed: () => _send(PadAction.navLeft),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 78,
                    height: 78,
                    child: FilledButton(
                      onPressed: reachable
                          ? () => _send(PadAction.confirm)
                          : null,
                      style: FilledButton.styleFrom(
                        shape: const CircleBorder(),
                        padding: EdgeInsets.zero,
                      ),
                      child: const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'A',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text('Select', style: TextStyle(fontSize: 10)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  _DpadButton(
                    icon: Icons.keyboard_arrow_right_rounded,
                    semanticsLabel: 'Navigate right',
                    enabled: reachable,
                    onPressed: () => _send(PadAction.navRight),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _DpadButton(
                icon: Icons.keyboard_arrow_down_rounded,
                semanticsLabel: 'Navigate down',
                enabled: reachable,
                onPressed: () => _send(PadAction.navDown),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Secondary pad actions (B, X, Y, Start)
        Row(
          children: [
            Expanded(
              child: _ActionTile(
                glyph: 'B',
                label: 'Back',
                enabled: reachable,
                onPressed: () => _send(PadAction.back),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ActionTile(
                glyph: 'X',
                label: 'Quick look',
                enabled: reachable,
                onPressed: () => _send(PadAction.quickLook),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ActionTile(
                glyph: 'Y',
                label: 'Search',
                enabled: reachable,
                onPressed: () => _send(PadAction.search),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ActionTile(
                glyph: '≡',
                label: 'Menu',
                enabled: reachable,
                onPressed: () => _send(PadAction.menu),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BumperButton extends StatelessWidget {
  const _BumperButton({
    required this.label,
    required this.semanticsLabel,
    required this.enabled,
    required this.onPressed,
  });

  final String label;
  final String semanticsLabel;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      button: true,
      child: OutlinedButton(
        onPressed: enabled ? onPressed : null,
        child: Text(label),
      ),
    );
  }
}

class _DpadButton extends StatelessWidget {
  const _DpadButton({
    required this.icon,
    required this.semanticsLabel,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final String semanticsLabel;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      button: true,
      child: SizedBox(
        width: 66,
        height: 58,
        child: OutlinedButton(
          onPressed: enabled ? onPressed : null,
          style: OutlinedButton.styleFrom(
            backgroundColor: CaskadeTokens.surfaceOverlay,
            padding: EdgeInsets.zero,
          ),
          child: Icon(icon, size: 30),
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.glyph,
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final String glyph;
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: enabled ? onPressed : null,
      style: OutlinedButton.styleFrom(
        backgroundColor: CaskadeTokens.surfaceRaised,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: CaskadeTokens.surfaceOverlay,
              shape: BoxShape.circle,
              border: Border.all(color: CaskadeTokens.borderStrong),
            ),
            child: Text(
              glyph,
              style: const TextStyle(
                color: CaskadeTokens.accentAlt,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
  }
}
