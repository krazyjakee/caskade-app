import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/stream_handoff.dart';
import '../platform/moonlight_bridge.dart';
import '../theme/caskade_tokens.dart';
import '../transport/companion_transport.dart';

/// Relays a Moonlight pairing code to an instance; see
/// `CompanionController.pairStream`.
typedef StreamPairer = Future<void> Function(String instanceId, String code);

/// Starts [game] in this phone's Moonlight, streamed from [instance], or
/// tells the user why it couldn't. Returns whether Moonlight opened.
Future<bool> startStream(
  BuildContext context, {
  required MoonlightBridge moonlight,
  required PairedInstance instance,
  required GameSummary game,
}) async {
  final hostId = instance.streamHostId;
  final appName = game.streamApp;
  if (hostId == null || appName == null) return false;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = l10nOf(context);
  final opened = await moonlight.startGame(hostId: hostId, appName: appName);
  if (!opened) {
    messenger?.showSnackBar(SnackBar(content: Text(l10n.streamCouldNotOpen)));
  }
  return opened;
}

/// Opens the steps that set up this phone's Moonlight for [instance] and
/// stream [game] from it: get Moonlight, choose the computer in it, relay
/// the code it shows, then play.
Future<void> showStreamSheet(
  BuildContext context, {
  required MoonlightBridge moonlight,
  required PairedInstance instance,
  required GameSummary game,
  required StreamPairer pairStream,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: StreamSheet(
        moonlight: moonlight,
        instance: instance,
        game: game,
        pairStream: pairStream,
        onClose: () => Navigator.of(sheetContext).pop(),
      ),
    ),
  );
}

/// The steps for streaming [game] from [instance] to this phone.
class StreamSheet extends StatefulWidget {
  const StreamSheet({
    required this.moonlight,
    required this.instance,
    required this.game,
    required this.pairStream,
    this.onClose,
    super.key,
  });

  final MoonlightBridge moonlight;
  final PairedInstance instance;
  final GameSummary game;
  final StreamPairer pairStream;
  final VoidCallback? onClose;

  @override
  State<StreamSheet> createState() => _StreamSheetState();
}

class _StreamSheetState extends State<StreamSheet> {
  final TextEditingController _code = TextEditingController();
  bool? _installed;
  bool _pairing = false;
  bool _paired = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_checkInstalled());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _checkInstalled() async {
    final installed = await widget.moonlight.isInstalled();
    if (!mounted) return;
    setState(() => _installed = installed);
  }

  Future<void> _openStore() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = l10nOf(context);
    if (!await widget.moonlight.openStore()) {
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.streamCouldNotOpenStore)),
      );
    }
  }

  Future<void> _openMoonlight() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final l10n = l10nOf(context);
    if (!await widget.moonlight.openApp()) {
      messenger?.showSnackBar(SnackBar(content: Text(l10n.streamCouldNotOpen)));
    }
  }

  Future<void> _pair() async {
    final l10n = l10nOf(context);
    final code = _code.text.trim();
    if (!isStreamPairingCode(code)) {
      setState(() => _error = l10n.streamPairErrorInvalidCode);
      return;
    }
    setState(() {
      _pairing = true;
      _error = null;
    });
    String? error;
    try {
      await widget.pairStream(widget.instance.id, code);
    } on StreamPairingRefusedException catch (refusal) {
      error = _refusalText(l10n, refusal);
    } on StateError catch (failure) {
      error = failure.message;
    } catch (_) {
      error = l10n.streamPairErrorGeneric;
    }
    if (!mounted) return;
    setState(() {
      _pairing = false;
      _paired = error == null;
      _error = error;
    });
  }

  String _refusalText(
    AppLocalizations l10n,
    StreamPairingRefusedException refusal,
  ) {
    final name = widget.instance.name;
    return switch (refusal.code) {
      StreamPairRefusalCode.invalidCode => l10n.streamPairErrorInvalidCode,
      StreamPairRefusalCode.noPairRequest => l10n.streamPairErrorNoRequest(
        name,
      ),
      StreamPairRefusalCode.severalPairRequests => l10n.streamPairErrorSeveral(
        name,
      ),
      StreamPairRefusalCode.notHosting => l10n.streamPairErrorNotHosting(name),
      StreamPairRefusalCode.forbidden => l10n.streamPairErrorForbidden(name),
      StreamPairRefusalCode.disabled => l10n.streamPairErrorDisabled(name),
      StreamPairRefusalCode.unavailable || null =>
        refusal.message.trim().isNotEmpty
            ? refusal.message
            : l10n.streamPairErrorGeneric,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    final l10n = l10nOf(context);
    final instance = widget.instance;
    final game = widget.game;
    final canOpen = widget.moonlight.canOpenMoonlight;
    final appName = game.streamApp ?? game.title;
    final pad = palette.isCompact ? 16.0 : 20.0;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(pad, 14, pad, 20),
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
                      l10n.streamToPhone,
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
                  onPressed:
                      widget.onClose ?? () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.close_rounded, color: palette.fgMuted),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              l10n.streamSheetIntro(game.title, instance.name),
              style: TextStyle(color: palette.fgMuted, fontSize: 14),
            ),
            if (!canOpen) ...[
              const SizedBox(height: 8),
              Text(
                l10n.streamIosNote,
                style: TextStyle(color: palette.fgMuted, fontSize: 13),
              ),
            ],
            const SizedBox(height: 16),
            _Step(
              number: 1,
              text: _installed == true
                  ? l10n.streamMoonlightInstalled
                  : l10n.streamStepGetMoonlight,
              action: _installed == true
                  ? null
                  : OutlinedButton(
                      onPressed: _openStore,
                      child: Text(l10n.streamActionGetMoonlight),
                    ),
            ),
            _Step(
              number: 2,
              text: l10n.streamStepChoosePc(instance.name),
              action: canOpen
                  ? OutlinedButton(
                      onPressed: _openMoonlight,
                      child: Text(l10n.streamActionOpenMoonlight),
                    )
                  : null,
            ),
            _Step(
              number: 3,
              text: instance.canPairStream
                  ? l10n.streamStepEnterCode
                  : l10n.streamStepEnterCodeOnHost(instance.name),
              action: instance.canPairStream ? _codeEntry(palette, l10n) : null,
            ),
            _Step(
              number: 4,
              text: canOpen
                  ? l10n.streamStepStart
                  : l10n.streamStepChooseGame(appName),
              action: canOpen
                  ? FilledButton.icon(
                      onPressed: () => unawaited(
                        startStream(
                          context,
                          moonlight: widget.moonlight,
                          instance: instance,
                          game: game,
                        ),
                      ),
                      icon: const ExcludeSemantics(
                        child: Icon(Icons.cast_rounded, size: 18),
                      ),
                      label: Text(l10n.streamActionStream),
                    )
                  : null,
              last: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _codeEntry(CaskadePalette palette, AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _code,
                enabled: !_pairing,
                keyboardType: TextInputType.number,
                maxLength: 4,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => unawaited(_pair()),
                decoration: InputDecoration(
                  labelText: l10n.streamCodeLabel,
                  counterText: '',
                  errorText: _error,
                  errorMaxLines: 4,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: FilledButton(
                onPressed: _pairing ? null : () => unawaited(_pair()),
                child: Text(l10n.actionPair),
              ),
            ),
          ],
        ),
        if (_paired) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.streamPaired(widget.instance.name),
              style: TextStyle(color: palette.statusInstalled, fontSize: 13),
            ),
          ),
        ],
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.text,
    this.action,
    this.last = false,
  });

  final int number;
  final String text;
  final Widget? action;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final palette = CaskadePalette.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: palette.isHighContrast
                      ? palette.borderStrong
                      : palette.border,
                  width: palette.isHighContrast ? 1.5 : 1.0,
                ),
              ),
              child: Text(
                '$number',
                style: TextStyle(
                  color: palette.fgMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    text,
                    style: TextStyle(color: palette.fg, fontSize: 14),
                  ),
                ),
                if (action != null) ...[const SizedBox(height: 8), action!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
