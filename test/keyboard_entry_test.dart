import 'package:caskade_app/models/remote_command.dart';
import 'package:caskade_app/screens/remote_screen.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/transport/ffi_companion_transport.dart';
import 'package:caskade_app/widgets/keyboard_entry_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingKeyboardTransport extends DemoCompanionTransport {
  final List<PadAction> sentActions = <PadAction>[];

  @override
  Future<void> sendPadAction(String instanceId, PadAction action) async {
    await super.sendPadAction(instanceId, action);
    sentActions.add(action);
  }
}

Future<
  ({CompanionController controller, _RecordingKeyboardTransport transport})
>
_pumpRemote(
  WidgetTester tester, {
  required Size size,
  bool offline = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final transport = _RecordingKeyboardTransport();
  final controller = CompanionController(transport: transport);
  await controller.initialize();
  if (offline) {
    await controller.selectInstance('demo-den-pc');
  }
  addTearDown(controller.dispose);

  await tester.pumpWidget(
    MaterialApp(
      theme: CaskadeTheme.nexus(),
      home: Scaffold(
        body: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => RemoteScreen(controller: controller),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (controller: controller, transport: transport);
}

void main() {
  group('TextEntryPayload and CompanionController.sendTextEntry', () {
    test('sanitises control characters and enforces 512-byte UTF-8 cap', () {
      final sanitised = TextEntryPayload.sanitised(
        'Hades\tII\r\n\x00\x1b\x7f\u{0085}\u{2028}\u{2029} — 日本語',
        submit: true,
      );
      expect(sanitised.text, 'HadesII — 日本語');
      expect(sanitised.submit, isTrue);
      expect(sanitised.toWireJson(), <String, Object>{
        'type': 'typeText',
        'text': 'HadesII — 日本語',
        'submit': true,
      });

      final oversizedAscii = 'a' * (maxTypeTextLength + 50);
      final clampedAscii = TextEntryPayload.sanitised(oversizedAscii);
      expect(
        TextEntryPayload.utf8ByteLength(clampedAscii.text),
        maxTypeTextLength,
      );

      // 'あ' is 3 UTF-8 bytes: 170 * 3 = 510 bytes <= 512, 171 * 3 = 513 > 512.
      final oversizedMultiByte = 'あ' * 180;
      final clampedMultiByte = TextEntryPayload.sanitised(oversizedMultiByte);
      expect(clampedMultiByte.text.length, 170);
      expect(TextEntryPayload.utf8ByteLength(clampedMultiByte.text), 510);
    });

    test(
      'controller updates lastRemoteAction for type, submit, and clear',
      () async {
        final transport = DemoCompanionTransport();
        final controller = CompanionController(transport: transport);
        await controller.initialize();
        addTearDown(controller.dispose);

        await controller.sendTextEntry('Hades II');
        expect(
          controller.lastRemoteAction,
          'Typed "Hades II" → Living room TV',
        );
        expect(transport.sentTextEntries, const [
          TextEntryPayload(text: 'Hades II', submit: false),
        ]);

        await controller.sendTextEntry('Hades II', submit: true);
        expect(
          controller.lastRemoteAction,
          'Submitted "Hades II" → Living room TV',
        );
        expect(
          transport.sentTextEntries.last,
          const TextEntryPayload(text: 'Hades II', submit: true),
        );

        await controller.sendTextEntry('');
        expect(controller.lastRemoteAction, 'Cleared input → Living room TV');
        expect(
          transport.sentTextEntries.last,
          const TextEntryPayload(text: '', submit: false),
        );

        const ffi = FfiCompanionTransport();
        expect(
          () => ffi.sendTextEntry('peer', 'Hades'),
          throwsA(isA<StateError>()),
        );
      },
    );
  });

  group('RemoteScreen KeyboardEntrySheet integration', () {
    testWidgets(
      'tapping Keyboard… opens KeyboardEntrySheet with autofocused TextField in portrait and landscape',
      (tester) async {
        for (final size in const [Size(390, 844), Size(844, 390)]) {
          await _pumpRemote(tester, size: size);

          final keyboardButton = find.text('Keyboard…');
          expect(keyboardButton, findsOneWidget);

          await tester.tap(keyboardButton);
          await tester.pumpAndSettle();

          expect(find.byType(KeyboardEntrySheet), findsOneWidget);
          final field = tester.widget<TextField>(find.byType(TextField));
          expect(field.autofocus, isTrue);
          expect(field.focusNode?.hasFocus, isTrue);
          expect(tester.takeException(), isNull);

          await tester.tap(find.byTooltip('Close'));
          await tester.pumpAndSettle();
          expect(find.byType(KeyboardEntrySheet), findsNothing);
        }
      },
    );

    testWidgets(
      'typing in instant mode debounces and forwards submit: false; Send and keyboard submit forward submit: true',
      (tester) async {
        final env = await _pumpRemote(tester, size: const Size(390, 844));

        await tester.tap(find.text('Keyboard…'));
        await tester.pumpAndSettle();

        // Rapid typing should coalesce via debounce.
        await tester.enterText(find.byType(TextField), 'Had');
        await tester.pump(const Duration(milliseconds: 100));
        expect(env.transport.sentTextEntries, isEmpty);

        await tester.enterText(find.byType(TextField), 'Hades');
        await tester.pump(const Duration(milliseconds: 170));
        expect(env.transport.sentTextEntries, isEmpty);

        // Crossing 180 ms fires a single debounced instant search update.
        await tester.pump(const Duration(milliseconds: 20));
        expect(env.transport.sentTextEntries, const [
          TextEntryPayload(text: 'Hades', submit: false),
        ]);
        expect(
          env.controller.lastRemoteAction,
          'Typed "Hades" → Living room TV',
        );

        // Tapping Send forwards submit: true immediately.
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        expect(env.transport.sentTextEntries, const [
          TextEntryPayload(text: 'Hades', submit: false),
          TextEntryPayload(text: 'Hades', submit: true),
        ]);
        expect(
          env.controller.lastRemoteAction,
          'Submitted "Hades" → Living room TV',
        );

        // Submitting via keyboard action cancels pending debounce and sends submit: true.
        await tester.enterText(find.byType(TextField), 'Hades II');
        await tester.pump(const Duration(milliseconds: 50));
        await tester.testTextInput.receiveAction(TextInputAction.search);
        await tester.pump(const Duration(milliseconds: 300));
        expect(env.transport.sentTextEntries, const [
          TextEntryPayload(text: 'Hades', submit: false),
          TextEntryPayload(text: 'Hades', submit: true),
          TextEntryPayload(text: 'Hades II', submit: true),
        ]);

        // Toggling Instant search off stops live debounced sends.
        await tester.tap(find.text('Instant search'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Celeste');
        await tester.pump(const Duration(milliseconds: 300));
        expect(env.transport.sentTextEntries.length, 3);

        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        expect(
          env.transport.sentTextEntries.last,
          const TextEntryPayload(text: 'Celeste', submit: true),
        );
      },
    );

    testWidgets(
      'pressing Y (Search) sends PadAction.search and opens KeyboardEntrySheet for immediate typing',
      (tester) async {
        for (final size in const [Size(390, 844), Size(844, 390)]) {
          final env = await _pumpRemote(tester, size: size);

          await tester.tap(find.bySemanticsLabel('Search'));
          await tester.pumpAndSettle();

          expect(env.transport.sentActions, [PadAction.search]);
          expect(find.byType(KeyboardEntrySheet), findsOneWidget);
          expect(find.text('Search Living room TV'), findsOneWidget);

          final field = tester.widget<TextField>(find.byType(TextField));
          expect(field.autofocus, isTrue);
          expect(field.focusNode?.hasFocus, isTrue);

          // Typing immediately filters the desktop library via instant search.
          await tester.enterText(find.byType(TextField), 'Chrono');
          await tester.pump(KeyboardEntrySheet.instantSearchDebounce);
          expect(env.transport.sentTextEntries, const [
            TextEntryPayload(text: 'Chrono', submit: false),
          ]);

          await tester.tap(find.byTooltip('Close'));
          await tester.pumpAndSettle();
          expect(find.byType(KeyboardEntrySheet), findsNothing);
        }
      },
    );

    testWidgets(
      'clearing text resets desktop search, approaching 512 bytes shows counter, and closing leaves zero dangling timers',
      (tester) async {
        final env = await _pumpRemote(tester, size: const Size(390, 844));

        await tester.tap(find.text('Keyboard…'));
        await tester.pumpAndSettle();

        // Enter text near the 512-byte limit and verify remaining counter appears.
        final nearLimit = 'a' * 480;
        await tester.enterText(find.byType(TextField), nearLimit);
        await tester.pump();
        expect(find.text('32 bytes remaining'), findsOneWidget);

        await tester.pump(KeyboardEntrySheet.instantSearchDebounce);
        expect(env.transport.sentTextEntries, [
          TextEntryPayload(text: nearLimit, submit: false),
        ]);

        // Clearing resets desktop search immediately with empty string.
        await tester.tap(find.text('Clear'));
        await tester.pumpAndSettle();
        expect(
          env.transport.sentTextEntries.last,
          const TextEntryPayload(text: '', submit: false),
        );
        expect(find.text('32 bytes remaining'), findsNothing);

        // Start typing and close sheet BEFORE debounce fires: no send & no dangling timer.
        final countBeforeClose = env.transport.sentTextEntries.length;
        await tester.enterText(find.byType(TextField), 'Outer Wilds');
        await tester.pump(const Duration(milliseconds: 50));

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.byType(KeyboardEntrySheet), findsNothing);

        await tester.pump(const Duration(milliseconds: 500));
        expect(env.transport.sentTextEntries.length, countBeforeClose);
      },
    );

    testWidgets(
      'Keyboard… button is disabled when the active instance is offline (portrait & landscape)',
      (tester) async {
        for (final size in const [Size(390, 844), Size(844, 390)]) {
          final env = await _pumpRemote(tester, size: size, offline: true);

          if (size.width < size.height) {
            await tester.scrollUntilVisible(
              find.text('Keyboard…'),
              150,
              scrollable: find.byType(Scrollable).last,
            );
          }

          expect(find.text('Keyboard…'), findsOneWidget);
          await tester.tap(find.text('Keyboard…'));
          await tester.pumpAndSettle();
          expect(find.byType(KeyboardEntrySheet), findsNothing);

          await tester.tap(find.bySemanticsLabel('Search'));
          await tester.pumpAndSettle();
          expect(find.byType(KeyboardEntrySheet), findsNothing);
          expect(env.transport.sentActions, isEmpty);
          expect(env.transport.sentTextEntries, isEmpty);
        }
      },
    );
  });
}
