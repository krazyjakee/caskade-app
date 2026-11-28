import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/remote_command.dart';
import '../state/companion_controller.dart';
import '../theme/caskade_tokens.dart';

/// Opens [KeyboardEntrySheet] as a modal bottom sheet sized above the system
/// soft keyboard.
Future<void> showKeyboardEntrySheet(
  BuildContext context, {
  required CompanionController controller,
  bool fromSearchAction = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => KeyboardEntrySheet(
      controller: controller,
      fromSearchAction: fromSearchAction,
    ),
  );
}

/// Bottom sheet forwarding native mobile keyboard input into the connected
/// Caskade instance's desktop search or console-mode text inputs.
class KeyboardEntrySheet extends StatefulWidget {
  const KeyboardEntrySheet({
    required this.controller,
    this.fromSearchAction = false,
    super.key,
  });

  /// Debounce window applied in instant-search mode before forwarding live
  /// text updates (`submit: false`).
  static const Duration instantSearchDebounce = Duration(milliseconds: 180);

  /// UTF-8 byte count at which the remaining-byte counter becomes visible.
  static const int counterWarningThreshold = 400;

  final CompanionController controller;
  final bool fromSearchAction;

  @override
  State<KeyboardEntrySheet> createState() => _KeyboardEntrySheetState();
}

class _KeyboardEntrySheetState extends State<KeyboardEntrySheet> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  Timer? _debounceTimer;
  bool _instantSearch = true;
  int _byteCount = 0;
  String _lastSentText = '';

  @override
  void deactivate() {
    _cancelDebounce();
    super.deactivate();
  }

  @override
  void dispose() {
    _cancelDebounce();
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _cancelDebounce() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
  }

  void _close() {
    _cancelDebounce();
    Navigator.of(context).pop();
  }

  bool get _isReachable {
    final instance = widget.controller.activeInstance;
    return instance != null && instance.link.isReachable;
  }

  void _handleChanged(String value) {
    final sanitised = TextEntryPayload.clampToMaxBytes(value);
    final bytes = TextEntryPayload.utf8ByteLength(sanitised);
    if (bytes != _byteCount) {
      setState(() => _byteCount = bytes);
    } else {
      // Refresh Clear button enabled state when transitioning empty/non-empty.
      setState(() {});
    }

    _cancelDebounce();
    if (!_instantSearch || !_isReachable) return;

    _debounceTimer = Timer(KeyboardEntrySheet.instantSearchDebounce, () {
      _debounceTimer = null;
      if (!mounted || !_instantSearch || !_isReachable) return;
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      final current = TextEntryPayload.clampToMaxBytes(_textController.text);
      if (current == _lastSentText) return;
      _lastSentText = current;
      unawaited(widget.controller.sendTextEntry(current, submit: false));
    });
  }

  Future<void> _submit() async {
    _cancelDebounce();
    if (!_isReachable) return;
    final sanitised = TextEntryPayload.clampToMaxBytes(_textController.text);
    _lastSentText = sanitised;
    await widget.controller.sendTextEntry(sanitised, submit: true);
  }

  Future<void> _clear() async {
    _cancelDebounce();
    final hadSent = _lastSentText.isNotEmpty;
    if (_textController.text.isNotEmpty) {
      _textController.clear();
    }
    if (mounted) {
      setState(() {
        _byteCount = 0;
        _lastSentText = '';
      });
    } else {
      _byteCount = 0;
      _lastSentText = '';
    }
    if (_isReachable && (_instantSearch || hadSent)) {
      await widget.controller.sendTextEntry('', submit: false);
    }
  }

  void _toggleInstantSearch(bool enabled) {
    if (_instantSearch == enabled) return;
    if (!enabled) {
      _cancelDebounce();
    }
    setState(() => _instantSearch = enabled);
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final l10n = l10nOf(context);
        final instance = widget.controller.activeInstance;
        final reachable = instance != null && instance.link.isReachable;
        if (!reachable) {
          _cancelDebounce();
        }
        final targetName = instance?.name ?? l10n.appTitle;
        final title = widget.fromSearchAction
            ? l10n.keyboardSearchTitle(targetName)
            : l10n.keyboardForTitle(targetName);
        final remainingBytes = maxTypeTextLength - _byteCount;
        final canClear =
            reachable &&
            (_textController.text.isNotEmpty || _lastSentText.isNotEmpty);

        final disableAnimations =
            palette.reduceEffects || MediaQuery.disableAnimationsOf(context);

        return AnimatedPadding(
          duration: disableAnimations
              ? Duration.zero
              : CaskadeTokens.motionFast,
          curve: CaskadeTokens.easeOut,
          padding: EdgeInsets.only(bottom: bottomInset),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          widget.fromSearchAction
                              ? Icons.search_rounded
                              : Icons.keyboard_rounded,
                          size: 20,
                          color: palette.accentAlt,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: CaskadeTokens.fontDisplay,
                              color: palette.fg,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.actionClose,
                        onPressed: _close,
                        icon: Icon(Icons.close_rounded, color: palette.fgMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (!reachable)
                    Semantics(
                      liveRegion: true,
                      container: true,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            ExcludeSemantics(
                              child: Icon(
                                Icons.link_off_rounded,
                                size: 16,
                                color: palette.statusMissing,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                instance == null
                                    ? l10n.remoteNoConnectedInstance
                                    : l10n.remoteInstanceOffline(instance.name),
                                style: TextStyle(
                                  color: palette.statusMissing,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        _instantSearch
                            ? l10n.keyboardInstantSearchHint
                            : l10n.keyboardSendHint(targetName),
                        style: TextStyle(
                          fontFamily: CaskadeTokens.fontSans,
                          color: palette.fgMuted,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  TextField(
                    controller: _textController,
                    focusNode: _focusNode,
                    autofocus: true,
                    enabled: reachable,
                    textInputAction: TextInputAction.search,
                    maxLength: maxTypeTextLength,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    inputFormatters: const <TextInputFormatter>[
                      _Utf8TypeTextFormatter(),
                    ],
                    style: TextStyle(
                      fontFamily: CaskadeTokens.fontSans,
                      color: palette.fg,
                      fontSize: 15,
                    ),
                    decoration: InputDecoration(
                      hintText: widget.fromSearchAction
                          ? l10n.keyboardSearchFieldHint
                          : l10n.keyboardTextFieldHint(targetName),
                      hintStyle: TextStyle(
                        fontFamily: CaskadeTokens.fontSans,
                        color: palette.fgSubtle,
                      ),
                      prefixIcon: ExcludeSemantics(
                        child: Icon(
                          widget.fromSearchAction
                              ? Icons.search_rounded
                              : Icons.keyboard_alt_outlined,
                          color: reachable
                              ? palette.accentAlt
                              : palette.fgSubtle,
                        ),
                      ),
                    ),
                    buildCounter:
                        (
                          context, {
                          required currentLength,
                          required isFocused,
                          required maxLength,
                        }) {
                          if (_byteCount <
                              KeyboardEntrySheet.counterWarningThreshold) {
                            return null;
                          }
                          final counterColor = remainingBytes <= 0
                              ? palette.danger
                              : remainingBytes <= 48
                              ? palette.warning
                              : palette.fgMuted;
                          return Semantics(
                            liveRegion: true,
                            child: Text(
                              l10n.keyboardBytesRemaining(remainingBytes),
                              style: TextStyle(
                                fontFamily: CaskadeTokens.fontSans,
                                color: counterColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          );
                        },
                    onChanged: _handleChanged,
                    onSubmitted: (_) => unawaited(_submit()),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilterChip(
                        avatar: ExcludeSemantics(
                          child: Icon(
                            Icons.bolt_rounded,
                            size: 16,
                            color: _instantSearch && reachable
                                ? (palette.isHighContrast
                                      ? palette.accentFg
                                      : palette.accentAlt)
                                : palette.fgMuted,
                          ),
                        ),
                        label: Text(l10n.keyboardInstantSearchLabel),
                        selected: _instantSearch,
                        showCheckmark: false,
                        onSelected: reachable ? _toggleInstantSearch : null,
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: canClear
                                ? () => unawaited(_clear())
                                : null,
                            child: Text(l10n.actionClear),
                          ),
                          FilledButton.icon(
                            onPressed: reachable
                                ? () => unawaited(_submit())
                                : null,
                            icon: const ExcludeSemantics(
                              child: Icon(Icons.send_rounded, size: 17),
                            ),
                            label: Text(l10n.actionSend),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Utf8TypeTextFormatter extends TextInputFormatter {
  const _Utf8TypeTextFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final sanitised = TextEntryPayload.clampToMaxBytes(newValue.text);
    if (sanitised == newValue.text) {
      return newValue;
    }
    final base = newValue.selection.baseOffset.clamp(0, sanitised.length);
    final extent = newValue.selection.extentOffset.clamp(0, sanitised.length);
    return TextEditingValue(
      text: sanitised,
      selection: TextSelection(baseOffset: base, extentOffset: extent),
      composing: TextRange.empty,
    );
  }
}
