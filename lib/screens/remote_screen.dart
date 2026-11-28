import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/remote_command.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_tokens.dart';
import '../widgets/hud_panel.dart';
import '../widgets/keyboard_entry_sheet.dart';
import '../widgets/responsive_layout.dart';

/// Couch remote for driving a connected Caskade instance's UI and console mode.
///
/// Button meanings follow Caskade's Design Guidelines §5 verbatim:
/// A selects, B goes back, X opens quick look, Y searches, Menu (Start) opens
/// the context menu, View (Select) switches view chrome, LB/RB switch tabs,
/// LT/RT page lists, and Guide raises Caskade over a game.
///
/// Directional D-pad buttons support hold-to-repeat matching `caskade-input`'s
/// `Timing` cadence, and the deck adapts between portrait and an ergonomic
/// two-thumb landscape controller layout.
class RemoteScreen extends StatefulWidget {
  const RemoteScreen({required this.controller, super.key});

  /// Delay before a held D-pad direction begins repeating.
  static const Duration dpadRepeatInitialDelay = Duration(milliseconds: 350);

  /// Interval between repeated D-pad actions while held.
  static const Duration dpadRepeatInterval = Duration(milliseconds: 110);

  /// Minimum width required to activate the two-thumb landscape controller
  /// deck when the viewport is wider than tall.
  static const double landscapeMinWidth = 560;

  final CompanionController controller;

  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  bool _keyboardSheetOpen = false;

  CompanionController get _controller => widget.controller;

  Future<void> _send(PadAction action) async {
    switch (action) {
      case PadAction.confirm:
      case PadAction.guide:
        unawaited(HapticFeedback.lightImpact());
      case PadAction.navUp:
      case PadAction.navDown:
      case PadAction.navLeft:
      case PadAction.navRight:
      case PadAction.back:
      case PadAction.quickLook:
      case PadAction.search:
      case PadAction.menu:
      case PadAction.view:
      case PadAction.tabPrev:
      case PadAction.tabNext:
      case PadAction.pagePrev:
      case PadAction.pageNext:
        unawaited(HapticFeedback.selectionClick());
    }
    await _controller.sendPadAction(action);
  }

  Future<void> _sendSearch() async {
    await _send(PadAction.search);
    if (!mounted || _controller.errorMessage != null) return;
    await _openKeyboardSheet(fromSearchAction: true);
  }

  Future<void> _openKeyboardSheet({bool fromSearchAction = false}) async {
    if (_keyboardSheetOpen || !mounted) return;
    final instance = _controller.activeInstance;
    if (instance == null || !instance.link.isReachable) return;
    unawaited(HapticFeedback.selectionClick());
    _keyboardSheetOpen = true;
    try {
      await showKeyboardEntrySheet(
        context,
        controller: _controller,
        fromSearchAction: fromSearchAction,
      );
    } finally {
      _keyboardSheetOpen = false;
    }
  }

  String? _localizedLastAction(AppLocalizations l10n) {
    final feedback = _controller.lastRemoteActionFeedback;
    if (feedback == null) return _controller.lastRemoteAction;
    return switch (feedback) {
      PadRemoteActionFeedback(:final action, :final instanceName) =>
        l10n.remoteActionOnInstance(action.localizedLabel(l10n), instanceName),
      ViewRemoteActionFeedback(:final view, :final instanceName) =>
        l10n.remoteOpenedViewOnInstance(
          view.localizedLabel(l10n),
          instanceName,
        ),
      ConsoleModeRemoteActionFeedback(:final enabled) =>
        enabled
            ? l10n.remoteSwitchedConsoleMode
            : l10n.remoteSwitchedDesktopMode,
      TextEntryRemoteActionFeedback(
        :final instanceName,
        :final submit,
        :final preview,
      ) =>
        preview == null
            ? (submit
                  ? l10n.remoteSubmittedOnInstance(instanceName)
                  : l10n.remoteClearedInputOnInstance(instanceName))
            : (submit
                  ? l10n.remoteSubmittedPreviewOnInstance(preview, instanceName)
                  : l10n.remoteTypedPreviewOnInstance(preview, instanceName)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    final instance = _controller.activeInstance;
    final reachable = instance != null && instance.link.isReachable;
    final statusText = instance == null
        ? l10n.remoteNoConnectedInstance
        : reachable
        ? (_localizedLastAction(l10n) ??
              l10n.remoteControllingInstance(instance.name))
        : l10n.remoteInstanceOffline(instance.name);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isLandscape =
            constraints.maxWidth > constraints.maxHeight &&
            constraints.maxWidth >= RemoteScreen.landscapeMinWidth;
        if (isLandscape) {
          return _buildLandscapeLayout(
            constraints: constraints,
            reachable: reachable,
            statusText: statusText,
            l10n: l10n,
          );
        }
        return _buildPortraitLayout(
          constraints: constraints,
          reachable: reachable,
          statusText: statusText,
          l10n: l10n,
        );
      },
    );
  }

  Widget _buildPortraitLayout({
    required BoxConstraints constraints,
    required bool reachable,
    required String statusText,
    required AppLocalizations l10n,
  }) {
    final horizontalPad = CaskadeBreakpoints.centeredHorizontalPadding(
      availableWidth: constraints.maxWidth,
      maxWidth: CaskadeBreakpoints.maxRemotePortraitWidth,
      minPadding: 16,
    );
    final isTabletPortrait = constraints.maxWidth >= 580;

    return ListView(
      key: CaskadeScrollKeys.remotePortraitList,
      padding: EdgeInsets.fromLTRB(horizontalPad, 8, horizontalPad, 28),
      children: [
        _StatusBanner(reachable: reachable, text: statusText),
        const SizedBox(height: 12),
        _QuickViewBar(
          controller: _controller,
          reachable: reachable,
          height: 38,
        ),
        const SizedBox(height: 14),
        // Triggers row (LT / RT)
        Row(
          children: [
            Expanded(
              child: _ShoulderButton(
                label: 'LT',
                caption: l10n.remotePageUp,
                semanticsLabel: l10n.remotePageUp,
                enabled: reachable,
                onPressed: () => unawaited(_send(PadAction.pagePrev)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ShoulderButton(
                label: 'RT',
                caption: l10n.remotePageDown,
                semanticsLabel: l10n.remotePageDown,
                enabled: reachable,
                onPressed: () => unawaited(_send(PadAction.pageNext)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Bumpers + Guide row
        Row(
          children: [
            Expanded(
              flex: 2,
              child: _ShoulderButton(
                label: 'LB',
                semanticsLabel: l10n.remotePreviousTab,
                enabled: reachable,
                onPressed: () => unawaited(_send(PadAction.tabPrev)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 3,
              child: _GuideButton(
                enabled: reachable,
                onPressed: () => unawaited(_send(PadAction.guide)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: _ShoulderButton(
                label: 'RB',
                semanticsLabel: l10n.remoteNextTab,
                enabled: reachable,
                onPressed: () => unawaited(_send(PadAction.tabNext)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        // D-Pad + primary A panel
        HudPanel(
          showCorners: true,
          padding: EdgeInsets.symmetric(
            vertical: isTabletPortrait ? 22 : 18,
            horizontal: isTabletPortrait ? 24 : 16,
          ),
          child: Column(
            children: [
              _DpadButton(
                icon: Icons.keyboard_arrow_up_rounded,
                semanticsLabel: l10n.remoteNavigateUp,
                enabled: reachable,
                onTrigger: () => unawaited(_send(PadAction.navUp)),
              ),
              SizedBox(height: isTabletPortrait ? 14 : 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _DpadButton(
                    icon: Icons.keyboard_arrow_left_rounded,
                    semanticsLabel: l10n.remoteNavigateLeft,
                    enabled: reachable,
                    onTrigger: () => unawaited(_send(PadAction.navLeft)),
                  ),
                  SizedBox(width: isTabletPortrait ? 16 : 12),
                  _FaceCircleButton(
                    glyph: 'A',
                    caption: l10n.remoteSelect,
                    semanticsLabel: l10n.remoteSelect,
                    size: isTabletPortrait ? 84 : 78,
                    primary: true,
                    enabled: reachable,
                    onPressed: () => unawaited(_send(PadAction.confirm)),
                  ),
                  SizedBox(width: isTabletPortrait ? 16 : 12),
                  _DpadButton(
                    icon: Icons.keyboard_arrow_right_rounded,
                    semanticsLabel: l10n.remoteNavigateRight,
                    enabled: reachable,
                    onTrigger: () => unawaited(_send(PadAction.navRight)),
                  ),
                ],
              ),
              SizedBox(height: isTabletPortrait ? 14 : 10),
              _DpadButton(
                icon: Icons.keyboard_arrow_down_rounded,
                semanticsLabel: l10n.remoteNavigateDown,
                enabled: reachable,
                onTrigger: () => unawaited(_send(PadAction.navDown)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Face actions (B, X, Y)
        Row(
          children: [
            Expanded(
              child: _CompactActionTile(
                glyph: 'B',
                label: l10n.remoteBack,
                semanticsLabel: l10n.remoteBack,
                enabled: reachable,
                onPressed: () => unawaited(_send(PadAction.back)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactActionTile(
                glyph: 'X',
                label: l10n.remoteQuickLook,
                semanticsLabel: l10n.remoteQuickLook,
                enabled: reachable,
                onPressed: () => unawaited(_send(PadAction.quickLook)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _CompactActionTile(
                glyph: 'Y',
                label: l10n.remoteSearch,
                semanticsLabel: l10n.remoteSearch,
                enabled: reachable,
                onPressed: () => unawaited(_sendSearch()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // System actions (View, Menu)
        Row(
          children: [
            Expanded(
              child: _SystemActionButton(
                icon: Icons.filter_none_rounded,
                label: l10n.remoteView,
                semanticsLabel: l10n.remoteView,
                enabled: reachable,
                onPressed: () => unawaited(_send(PadAction.view)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SystemActionButton(
                icon: Icons.menu_rounded,
                label: l10n.remoteMenu,
                semanticsLabel: l10n.remoteMenu,
                enabled: reachable,
                onPressed: () => unawaited(_send(PadAction.menu)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Mobile keyboard forwarding into desktop search and console-mode inputs
        _SystemActionButton(
          icon: Icons.keyboard_rounded,
          label: l10n.remoteKeyboardButton,
          semanticsLabel: l10n.remoteKeyboardSemantics,
          enabled: reachable,
          onPressed: () => unawaited(_openKeyboardSheet()),
        ),
      ],
    );
  }

  Widget _buildLandscapeLayout({
    required BoxConstraints constraints,
    required bool reachable,
    required String statusText,
    required AppLocalizations l10n,
  }) {
    final compact = constraints.maxHeight < 300;
    final outerPadding = compact
        ? const EdgeInsets.fromLTRB(12, 6, 12, 8)
        : const EdgeInsets.fromLTRB(16, 8, 16, 12);
    final rowGap = compact ? 6.0 : 8.0;
    final effectiveWidth = math.min(
      constraints.maxWidth,
      CaskadeBreakpoints.maxRemoteLandscapeWidth,
    );

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: CaskadeBreakpoints.maxRemoteLandscapeWidth,
          maxHeight: CaskadeBreakpoints.maxRemoteLandscapeHeight,
        ),
        child: Padding(
          padding: outerPadding,
          child: Column(
            children: [
              // Top row: compact connection status + quick view chips
              Row(
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: math.min(240, effectiveWidth * 0.36),
                    ),
                    child: _StatusBanner(
                      reachable: reachable,
                      text: statusText,
                      compact: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _QuickViewBar(
                      controller: _controller,
                      reachable: reachable,
                      height: compact ? 32 : 36,
                      compact: compact,
                    ),
                  ),
                ],
              ),
              SizedBox(height: rowGap),
              // Shoulder & trigger bar: LT, LB, Guide, RB, RT
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: _ShoulderButton(
                      label: 'LT',
                      semanticsLabel: l10n.remotePageUp,
                      enabled: reachable,
                      compact: true,
                      onPressed: () => unawaited(_send(PadAction.pagePrev)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: _ShoulderButton(
                      label: 'LB',
                      semanticsLabel: l10n.remotePreviousTab,
                      enabled: reachable,
                      compact: true,
                      onPressed: () => unawaited(_send(PadAction.tabPrev)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: _GuideButton(
                      enabled: reachable,
                      compact: true,
                      onPressed: () => unawaited(_send(PadAction.guide)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: _ShoulderButton(
                      label: 'RB',
                      semanticsLabel: l10n.remoteNextTab,
                      enabled: reachable,
                      compact: true,
                      onPressed: () => unawaited(_send(PadAction.tabNext)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: _ShoulderButton(
                      label: 'RT',
                      semanticsLabel: l10n.remotePageDown,
                      enabled: reachable,
                      compact: true,
                      onPressed: () => unawaited(_send(PadAction.pageNext)),
                    ),
                  ),
                ],
              ),
              SizedBox(height: rowGap),
              // Main two-thumb controller deck
              Expanded(
                child: LayoutBuilder(
                  builder: (context, deckConstraints) {
                    final isTabletDeck =
                        !compact &&
                        deckConstraints.maxHeight >= 340 &&
                        deckConstraints.maxWidth >= 680;
                    final panelPadding = compact
                        ? 6.0
                        : isTabletDeck
                        ? 16.0
                        : 12.0;
                    final innerHeight = math.max(
                      0.0,
                      deckConstraints.maxHeight - panelPadding * 2,
                    );
                    final sidePanelWidth = math.max(
                      0.0,
                      (deckConstraints.maxWidth - 20) * 0.4 - panelPadding * 2,
                    );
                    final gap = compact
                        ? 4.0
                        : isTabletDeck
                        ? 8.0
                        : 6.0;
                    final maxCellSize = isTabletDeck ? 74.0 : 62.0;
                    final cellSize = math
                        .min(
                          (innerHeight - gap * 2) / 3,
                          (sidePanelWidth - gap * 2) / 3,
                        )
                        .clamp(34.0, maxCellSize);
                    final showFaceCaption = cellSize >= 52;

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Left thumb: hold-to-repeat D-pad
                        Expanded(
                          flex: 4,
                          child: HudPanel(
                            showCorners: true,
                            padding: EdgeInsets.all(panelPadding),
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _DpadButton(
                                      icon: Icons.keyboard_arrow_up_rounded,
                                      semanticsLabel: l10n.remoteNavigateUp,
                                      enabled: reachable,
                                      width: cellSize,
                                      height: cellSize,
                                      iconSize: cellSize * 0.54,
                                      onTrigger: () =>
                                          unawaited(_send(PadAction.navUp)),
                                    ),
                                    SizedBox(height: gap),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _DpadButton(
                                          icon:
                                              Icons.keyboard_arrow_left_rounded,
                                          semanticsLabel:
                                              l10n.remoteNavigateLeft,
                                          enabled: reachable,
                                          width: cellSize,
                                          height: cellSize,
                                          iconSize: cellSize * 0.54,
                                          onTrigger: () => unawaited(
                                            _send(PadAction.navLeft),
                                          ),
                                        ),
                                        SizedBox(width: gap),
                                        _DpadPivot(size: cellSize),
                                        SizedBox(width: gap),
                                        _DpadButton(
                                          icon: Icons
                                              .keyboard_arrow_right_rounded,
                                          semanticsLabel:
                                              l10n.remoteNavigateRight,
                                          enabled: reachable,
                                          width: cellSize,
                                          height: cellSize,
                                          iconSize: cellSize * 0.54,
                                          onTrigger: () => unawaited(
                                            _send(PadAction.navRight),
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: gap),
                                    _DpadButton(
                                      icon: Icons.keyboard_arrow_down_rounded,
                                      semanticsLabel: l10n.remoteNavigateDown,
                                      enabled: reachable,
                                      width: cellSize,
                                      height: cellSize,
                                      iconSize: cellSize * 0.54,
                                      onTrigger: () =>
                                          unawaited(_send(PadAction.navDown)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Center column: View, Menu, and Keyboard
                        Expanded(
                          flex: 2,
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                width: math.max(
                                  112,
                                  (deckConstraints.maxWidth - 20) * 0.2,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _SystemActionButton(
                                      icon: Icons.filter_none_rounded,
                                      label: l10n.remoteView,
                                      semanticsLabel: l10n.remoteView,
                                      enabled: reachable,
                                      compact: true,
                                      onPressed: () =>
                                          unawaited(_send(PadAction.view)),
                                    ),
                                    SizedBox(height: compact ? 6 : 8),
                                    _SystemActionButton(
                                      icon: Icons.menu_rounded,
                                      label: l10n.remoteMenu,
                                      semanticsLabel: l10n.remoteMenu,
                                      enabled: reachable,
                                      compact: true,
                                      onPressed: () =>
                                          unawaited(_send(PadAction.menu)),
                                    ),
                                    SizedBox(height: compact ? 6 : 8),
                                    _SystemActionButton(
                                      icon: Icons.keyboard_rounded,
                                      label: l10n.remoteKeyboardButton,
                                      semanticsLabel:
                                          l10n.remoteKeyboardSemantics,
                                      enabled: reachable,
                                      compact: true,
                                      onPressed: () =>
                                          unawaited(_openKeyboardSheet()),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Right thumb: face button diamond (Y top, X left, B right, A bottom)
                        Expanded(
                          flex: 4,
                          child: HudPanel(
                            showCorners: true,
                            padding: EdgeInsets.all(panelPadding),
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _FaceCircleButton(
                                      glyph: 'Y',
                                      caption: showFaceCaption
                                          ? l10n.remoteSearch
                                          : null,
                                      semanticsLabel: l10n.remoteSearch,
                                      size: cellSize,
                                      enabled: reachable,
                                      onPressed: () => unawaited(_sendSearch()),
                                    ),
                                    SizedBox(height: gap),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _FaceCircleButton(
                                          glyph: 'X',
                                          caption: showFaceCaption
                                              ? l10n.remoteQuickLook
                                              : null,
                                          semanticsLabel: l10n.remoteQuickLook,
                                          size: cellSize,
                                          enabled: reachable,
                                          onPressed: () => unawaited(
                                            _send(PadAction.quickLook),
                                          ),
                                        ),
                                        SizedBox(width: cellSize * 0.72),
                                        _FaceCircleButton(
                                          glyph: 'B',
                                          caption: showFaceCaption
                                              ? l10n.remoteBack
                                              : null,
                                          semanticsLabel: l10n.remoteBack,
                                          size: cellSize,
                                          enabled: reachable,
                                          onPressed: () =>
                                              unawaited(_send(PadAction.back)),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: gap),
                                    _FaceCircleButton(
                                      glyph: 'A',
                                      caption: showFaceCaption
                                          ? l10n.remoteSelect
                                          : null,
                                      semanticsLabel: l10n.remoteSelect,
                                      size: cellSize,
                                      primary: true,
                                      enabled: reachable,
                                      onPressed: () =>
                                          unawaited(_send(PadAction.confirm)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.reachable,
    required this.text,
    this.compact = false,
  });

  final bool reachable;
  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return HudPanel(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Icon(
            reachable ? Icons.wifi_tethering_rounded : Icons.link_off_rounded,
            size: compact ? 16 : 18,
            color: reachable ? palette.accentAlt : palette.statusMissing,
          ),
          SizedBox(width: compact ? 6 : 10),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: palette.fg,
                fontSize: compact ? 12 : 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickViewBar extends StatelessWidget {
  const _QuickViewBar({
    required this.controller,
    required this.reachable,
    required this.height,
    this.compact = false,
  });

  final CompanionController controller;
  final bool reachable;
  final double height;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = l10nOf(context);
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: RemoteView.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final view = RemoteView.values[index];
          final active = controller.lastRemoteView == view;
          return ChoiceChip(
            label: Text(view.localizedLabel(l10n)),
            selected: active,
            showCheckmark: false,
            visualDensity: compact
                ? VisualDensity.compact
                : VisualDensity.standard,
            materialTapTargetSize: compact
                ? MaterialTapTargetSize.shrinkWrap
                : MaterialTapTargetSize.padded,
            onSelected: reachable ? (_) => controller.openView(view) : null,
          );
        },
      ),
    );
  }
}

class _GuideButton extends StatelessWidget {
  const _GuideButton({
    required this.enabled,
    required this.onPressed,
    this.compact = false,
  });

  final bool enabled;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    return FilledButton.icon(
      onPressed: enabled ? onPressed : null,
      style: FilledButton.styleFrom(
        backgroundColor: palette.surfaceOverlay,
        foregroundColor: palette.accentAlt,
        minimumSize: compact ? const Size(0, 36) : const Size(48, 44),
        padding: compact
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        side: BorderSide(
          color: enabled
              ? palette.accentAlt.withValues(alpha: 0.5)
              : palette.border,
        ),
      ),
      icon: Icon(Icons.layers_rounded, size: compact ? 16 : 18),
      label: Text(
        l10n.remoteGuide,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _ShoulderButton extends StatelessWidget {
  const _ShoulderButton({
    required this.label,
    required this.semanticsLabel,
    required this.enabled,
    required this.onPressed,
    this.caption,
    this.compact = false,
  });

  final String label;
  final String? caption;
  final String semanticsLabel;
  final bool enabled;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Semantics(
      label: semanticsLabel,
      button: true,
      enabled: enabled,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: enabled ? onPressed : null,
        style: OutlinedButton.styleFrom(
          backgroundColor: palette.surfaceOverlay,
          minimumSize: compact ? const Size(0, 36) : const Size(48, 44),
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)
              : const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        child: caption == null
            ? Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: CaskadeTokens.fontDisplay,
                  fontWeight: FontWeight.w600,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontFamily: CaskadeTokens.fontDisplay,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      caption!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: enabled ? palette.fgMuted : palette.fgSubtle,
                        fontSize: 12,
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

class _DpadPivot extends StatelessWidget {
  const _DpadPivot({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final dotSize = (size * 0.28).clamp(8.0, 14.0);
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Container(
          width: dotSize,
          height: dotSize,
          decoration: BoxDecoration(
            color: palette.surfaceOverlay,
            shape: BoxShape.circle,
            border: Border.all(color: palette.borderStrong),
          ),
        ),
      ),
    );
  }
}

/// Directional D-pad control with immediate press firing and hold-to-repeat.
class _DpadButton extends StatefulWidget {
  const _DpadButton({
    required this.icon,
    required this.semanticsLabel,
    required this.enabled,
    required this.onTrigger,
    this.width = 66,
    this.height = 58,
    this.iconSize = 30,
  });

  final IconData icon;
  final String semanticsLabel;
  final bool enabled;
  final VoidCallback onTrigger;
  final double width;
  final double height;
  final double iconSize;

  @override
  State<_DpadButton> createState() => _DpadButtonState();
}

class _DpadButtonState extends State<_DpadButton> {
  Timer? _initialDelayTimer;
  Timer? _repeatTimer;
  int? _activePointer;
  Offset? _pointerDownPosition;
  bool _pressed = false;

  bool get _isHolding =>
      _pressed || _initialDelayTimer != null || _repeatTimer != null;

  @override
  void didUpdateWidget(covariant _DpadButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _isHolding) {
      _stopHold();
    }
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  void _cancelTimers() {
    _initialDelayTimer?.cancel();
    _initialDelayTimer = null;
    _repeatTimer?.cancel();
    _repeatTimer = null;
  }

  void _stopHold({bool updateState = true}) {
    _cancelTimers();
    _activePointer = null;
    _pointerDownPosition = null;
    if (updateState && _pressed && mounted) {
      setState(() => _pressed = false);
    } else {
      _pressed = false;
    }
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (!widget.enabled || _activePointer != null) return;
    _cancelTimers();
    _activePointer = event.pointer;
    _pointerDownPosition = event.position;
    setState(() => _pressed = true);

    widget.onTrigger();

    _initialDelayTimer = Timer(RemoteScreen.dpadRepeatInitialDelay, () {
      _initialDelayTimer = null;
      if (!mounted || !widget.enabled || _activePointer == null) {
        _stopHold();
        return;
      }
      widget.onTrigger();
      _repeatTimer = Timer.periodic(RemoteScreen.dpadRepeatInterval, (_) {
        if (!mounted || !widget.enabled || _activePointer == null) {
          _stopHold();
          return;
        }
        widget.onTrigger();
      });
    });
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    final downPosition = _pointerDownPosition;
    if (downPosition != null &&
        (event.position - downPosition).distance > kTouchSlop) {
      _stopHold();
      return;
    }
    final local = event.localPosition;
    const margin = 8.0;
    if (local.dx < -margin ||
        local.dy < -margin ||
        local.dx > widget.width + margin ||
        local.dy > widget.height + margin) {
      _stopHold();
    }
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _stopHold();
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    _stopHold();
  }

  void _handleSemanticTap() {
    if (!widget.enabled) return;
    widget.onTrigger();
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final backgroundColor = !widget.enabled
        ? palette.surfaceRaised
        : _pressed
        ? palette.accent.withValues(alpha: palette.isDark ? 0.24 : 0.16)
        : palette.surfaceOverlay;
    final borderColor = !widget.enabled
        ? palette.border
        : _pressed
        ? palette.accentAlt
        : palette.borderStrong;
    final iconColor = !widget.enabled
        ? palette.fgSubtle
        : _pressed
        ? palette.accentAlt
        : palette.fg;

    return Semantics(
      label: widget.semanticsLabel,
      button: true,
      enabled: widget.enabled,
      onTap: widget.enabled ? _handleSemanticTap : null,
      excludeSemantics: true,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _handlePointerDown,
          onPointerMove: _handlePointerMove,
          onPointerUp: _handlePointerUp,
          onPointerCancel: _handlePointerCancel,
          child: AnimatedContainer(
            duration: palette.reduceEffects
                ? Duration.zero
                : CaskadeTokens.motionFast,
            curve: CaskadeTokens.easeOut,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(palette.radiusInput),
              border: Border.all(color: borderColor, width: _pressed ? 1.5 : 1),
            ),
            child: Icon(widget.icon, size: widget.iconSize, color: iconColor),
          ),
        ),
      ),
    );
  }
}

class _FaceCircleButton extends StatelessWidget {
  const _FaceCircleButton({
    required this.glyph,
    required this.semanticsLabel,
    required this.size,
    required this.enabled,
    required this.onPressed,
    this.caption,
    this.primary = false,
  });

  final String glyph;
  final String? caption;
  final String semanticsLabel;
  final double size;
  final bool primary;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final glyphFontSize = (size * 0.28).clamp(13.0, 20.0);
    final child = caption == null
        ? Text(
            glyph,
            style: TextStyle(
              fontFamily: CaskadeTokens.fontDisplay,
              fontSize: glyphFontSize,
              fontWeight: FontWeight.w700,
            ),
          )
        : Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                glyph,
                style: TextStyle(
                  fontFamily: CaskadeTokens.fontDisplay,
                  fontSize: glyphFontSize,
                  fontWeight: FontWeight.w700,
                  height: 1.05,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  caption!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: size >= 68 ? 10 : 8.5,
                    height: 1.1,
                    color: primary ? palette.accentFg : palette.fgMuted,
                  ),
                ),
              ),
            ],
          );

    return Semantics(
      label: semanticsLabel,
      button: true,
      enabled: enabled,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: primary
            ? FilledButton(
                onPressed: enabled ? onPressed : null,
                style: FilledButton.styleFrom(
                  shape: const CircleBorder(),
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.all(2),
                ),
                child: child,
              )
            : OutlinedButton(
                onPressed: enabled ? onPressed : null,
                style: OutlinedButton.styleFrom(
                  shape: const CircleBorder(),
                  backgroundColor: palette.surfaceOverlay,
                  foregroundColor: palette.accentAlt,
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.all(2),
                ),
                child: child,
              ),
      ),
    );
  }
}

class _CompactActionTile extends StatelessWidget {
  const _CompactActionTile({
    required this.glyph,
    required this.label,
    required this.semanticsLabel,
    required this.enabled,
    required this.onPressed,
  });

  final String glyph;
  final String label;
  final String semanticsLabel;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Semantics(
      label: semanticsLabel,
      button: true,
      enabled: enabled,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: enabled ? onPressed : null,
        style: OutlinedButton.styleFrom(
          backgroundColor: palette.surfaceRaised,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: palette.surfaceOverlay,
                shape: BoxShape.circle,
                border: Border.all(
                  color: enabled ? palette.borderStrong : palette.border,
                ),
              ),
              child: Text(
                glyph,
                style: TextStyle(
                  fontFamily: CaskadeTokens.fontDisplay,
                  color: enabled ? palette.accentAlt : palette.fgSubtle,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _SystemActionButton extends StatelessWidget {
  const _SystemActionButton({
    required this.icon,
    required this.label,
    required this.semanticsLabel,
    required this.enabled,
    required this.onPressed,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final String semanticsLabel;
  final bool enabled;
  final VoidCallback onPressed;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Semantics(
      label: semanticsLabel,
      button: true,
      enabled: enabled,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: enabled ? onPressed : null,
        style: OutlinedButton.styleFrom(
          backgroundColor: palette.surfaceRaised,
          minimumSize: compact ? const Size(0, 36) : const Size(48, 44),
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
              : const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: compact ? 15 : 17,
              color: enabled ? palette.accentAlt : palette.fgSubtle,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 12 : 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
