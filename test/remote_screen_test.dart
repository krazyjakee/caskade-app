import 'package:caskade_app/app.dart';
import 'package:caskade_app/models/remote_command.dart';
import 'package:caskade_app/screens/remote_screen.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingTransport extends DemoCompanionTransport {
  final List<PadAction> sentActions = [];
  final List<RemoteView> openedViews = [];

  @override
  Future<void> sendPadAction(String instanceId, PadAction action) async {
    await super.sendPadAction(instanceId, action);
    sentActions.add(action);
  }

  @override
  Future<void> openView(String instanceId, RemoteView view) async {
    await super.openView(instanceId, view);
    openedViews.add(view);
  }
}

Future<({CompanionController controller, _RecordingTransport transport})>
_pumpRemote(
  WidgetTester tester, {
  required Size size,
  bool offline = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final transport = _RecordingTransport();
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
  group('RemoteScreen hold-to-repeat D-pad', () {
    testWidgets(
      'fires immediately on press, waits 350 ms, repeats every 110 ms, and stops on release',
      (tester) async {
        final env = await _pumpRemote(tester, size: const Size(390, 844));
        final downCenter = tester.getCenter(
          find.bySemanticsLabel('Navigate down'),
        );

        final gesture = await tester.startGesture(downCenter);
        await tester.pump();
        expect(env.transport.sentActions, [PadAction.navDown]);

        // Still inside the initial 350 ms delay: no repeat yet.
        await tester.pump(const Duration(milliseconds: 340));
        expect(env.transport.sentActions, [PadAction.navDown]);

        // Crossing 350 ms fires the first repeat.
        await tester.pump(const Duration(milliseconds: 10));
        expect(env.transport.sentActions, [
          PadAction.navDown,
          PadAction.navDown,
        ]);

        // Two subsequent 110 ms intervals add two more repeats.
        await tester.pump(const Duration(milliseconds: 110));
        expect(env.transport.sentActions.length, 3);

        await tester.pump(const Duration(milliseconds: 110));
        expect(env.transport.sentActions.length, 4);

        // Releasing cancels all repeat timers cleanly.
        await gesture.up();
        await tester.pump(const Duration(milliseconds: 500));
        expect(env.transport.sentActions.length, 4);
      },
    );

    testWidgets('stops repeating cleanly on pointer cancel', (tester) async {
      final env = await _pumpRemote(tester, size: const Size(390, 844));
      final rightCenter = tester.getCenter(
        find.bySemanticsLabel('Navigate right'),
      );

      final gesture = await tester.startGesture(rightCenter);
      await tester.pump();
      await tester.pump(RemoteScreen.dpadRepeatInitialDelay);
      expect(env.transport.sentActions, [
        PadAction.navRight,
        PadAction.navRight,
      ]);

      await gesture.cancel();
      await tester.pump(const Duration(milliseconds: 400));
      expect(env.transport.sentActions.length, 2);
    });

    testWidgets('stops repeating cleanly if instance goes offline mid-hold', (
      tester,
    ) async {
      final env = await _pumpRemote(tester, size: const Size(390, 844));
      final upCenter = tester.getCenter(find.bySemanticsLabel('Navigate up'));

      final gesture = await tester.startGesture(upCenter);
      await tester.pump();
      expect(env.transport.sentActions, [PadAction.navUp]);

      // Switch to offline instance while still holding.
      await env.controller.selectInstance('demo-den-pc');
      await tester.pump();

      await tester.pump(const Duration(milliseconds: 600));
      expect(env.transport.sentActions, [PadAction.navUp]);

      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('cancels timers cleanly if disposed mid-hold', (tester) async {
      final env = await _pumpRemote(tester, size: const Size(390, 844));
      final leftCenter = tester.getCenter(
        find.bySemanticsLabel('Navigate left'),
      );

      final gesture = await tester.startGesture(leftCenter);
      await tester.pump();
      expect(env.transport.sentActions, [PadAction.navLeft]);

      // Remove RemoteScreen while the D-pad is held down.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump(const Duration(milliseconds: 600));
      expect(env.transport.sentActions, [PadAction.navLeft]);

      await gesture.up();
    });

    testWidgets('a quick tap dispatches exactly one action', (tester) async {
      final env = await _pumpRemote(tester, size: const Size(390, 844));

      await tester.tap(find.bySemanticsLabel('Navigate up'));
      await tester.pumpAndSettle();
      expect(env.transport.sentActions, [PadAction.navUp]);
    });

    testWidgets('dragging away cancels hold-to-repeat cleanly', (tester) async {
      final env = await _pumpRemote(tester, size: const Size(390, 844));
      final downCenter = tester.getCenter(
        find.bySemanticsLabel('Navigate down'),
      );

      final gesture = await tester.startGesture(downCenter);
      await tester.pump();
      expect(env.transport.sentActions, [PadAction.navDown]);

      // Drag far enough to exceed touch slop; repeat must be cancelled.
      await gesture.moveBy(const Offset(0, 60));
      await tester.pump(const Duration(milliseconds: 600));
      expect(env.transport.sentActions, [PadAction.navDown]);

      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('accessibility semantic tap dispatches D-pad action', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      try {
        final env = await _pumpRemote(tester, size: const Size(390, 844));
        tester.semantics.tap(find.semantics.byLabel('Navigate left'));
        await tester.pumpAndSettle();
        expect(env.transport.sentActions, [PadAction.navLeft]);
      } finally {
        semanticsHandle.dispose();
      }
    });
  });

  group('RemoteScreen triggers, View, and haptics', () {
    testWidgets('LT, RT, and View dispatch pagePrev, pageNext, and view', (
      tester,
    ) async {
      final env = await _pumpRemote(tester, size: const Size(390, 844));

      await tester.tap(find.bySemanticsLabel('Page up'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Page down'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.bySemanticsLabel('View'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.bySemanticsLabel('View'));
      await tester.pumpAndSettle();

      expect(env.transport.sentActions, [
        PadAction.pagePrev,
        PadAction.pageNext,
        PadAction.view,
      ]);
      expect(find.text('LT'), findsOneWidget);
      expect(find.text('RT'), findsOneWidget);
      expect(find.text('View'), findsOneWidget);
    });

    testWidgets(
      'fires subtle selectionClick for D-pad/triggers and lightImpact for A/Guide',
      (tester) async {
        final haptics = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              haptics.add(call.arguments as String);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        await _pumpRemote(tester, size: const Size(390, 844));

        await tester.tap(find.bySemanticsLabel('Page up'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Navigate down'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guide'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Select'));
        await tester.pumpAndSettle();

        expect(haptics, [
          'HapticFeedbackType.selectionClick',
          'HapticFeedbackType.selectionClick',
          'HapticFeedbackType.lightImpact',
          'HapticFeedbackType.lightImpact',
        ]);
      },
    );
  });

  group('RemoteScreen responsive portrait and landscape layouts', () {
    testWidgets(
      'landscape layout places D-pad left, View/Menu centre, face diamond right without overflow',
      (tester) async {
        final env = await _pumpRemote(tester, size: const Size(844, 390));

        // Verify spatial ergonomics: D-pad left thumb, View/Menu centre,
        // face buttons diamond (Y top, X left, B right, A bottom) right thumb.
        final dpadLeft = tester.getCenter(
          find.bySemanticsLabel('Navigate left'),
        );
        final viewPos = tester.getCenter(find.bySemanticsLabel('View'));
        final yPos = tester.getCenter(find.bySemanticsLabel('Search'));
        final xPos = tester.getCenter(find.bySemanticsLabel('Quick look'));
        final bPos = tester.getCenter(find.bySemanticsLabel('Back'));
        final aPos = tester.getCenter(find.bySemanticsLabel('Select'));

        expect(dpadLeft.dx, lessThan(viewPos.dx));
        expect(viewPos.dx, lessThan(xPos.dx));
        expect(yPos.dy, lessThan(aPos.dy));
        expect(xPos.dx, lessThan(bPos.dx));

        // Verify shoulder/trigger bar, D-pad hold-to-repeat, View/Menu, and face buttons.
        await tester.tap(find.text('LT'));
        await tester.tap(find.text('LB'));
        await tester.tap(find.text('Guide'));
        await tester.tap(find.text('RB'));
        await tester.tap(find.text('RT'));
        await tester.tap(find.bySemanticsLabel('View'));
        await tester.tap(find.bySemanticsLabel('Menu'));
        await tester.tap(find.bySemanticsLabel('Search'));
        await tester.pumpAndSettle();
        // Pressing Y (Search) opens the mobile keyboard sheet immediately;
        // close it before testing the remaining face buttons.
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Quick look'));
        await tester.tap(find.bySemanticsLabel('Back'));
        await tester.tap(find.bySemanticsLabel('Select'));
        await tester.pumpAndSettle();

        expect(env.transport.sentActions, [
          PadAction.pagePrev,
          PadAction.tabPrev,
          PadAction.guide,
          PadAction.tabNext,
          PadAction.pageNext,
          PadAction.view,
          PadAction.menu,
          PadAction.search,
          PadAction.quickLook,
          PadAction.back,
          PadAction.confirm,
        ]);

        // Hold-to-repeat D-pad works in landscape too.
        final downGesture = await tester.startGesture(
          tester.getCenter(find.bySemanticsLabel('Navigate down')),
        );
        await tester.pump();
        await tester.pump(RemoteScreen.dpadRepeatInitialDelay);
        await tester.pump(RemoteScreen.dpadRepeatInterval);
        await downGesture.up();
        await tester.pumpAndSettle();

        expect(
          env.transport.sentActions.where((a) => a == PadAction.navDown).length,
          3,
        );
      },
    );

    for (final size in [
      const Size(360, 640),
      const Size(390, 844),
      const Size(640, 360),
      const Size(844, 390),
    ]) {
      testWidgets(
        'renders inside CaskadeApp without overflow at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            CaskadeApp(transport: DemoCompanionTransport()),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Remote'));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.bySemanticsLabel('Navigate up'), findsOneWidget);
          expect(find.text('Guide'), findsOneWidget);
        },
      );
    }
  });

  group('RemoteScreen offline disabled state', () {
    testWidgets(
      'disables all controls when active instance is offline (portrait & landscape)',
      (tester) async {
        for (final size in [const Size(390, 844), const Size(844, 390)]) {
          final env = await _pumpRemote(tester, size: size, offline: true);

          expect(find.text('Den PC is offline'), findsOneWidget);

          // Hold D-pad while offline: must fire nothing and leave no timers.
          final gesture = await tester.startGesture(
            tester.getCenter(find.bySemanticsLabel('Navigate down')),
          );
          await tester.pump(const Duration(milliseconds: 600));
          await gesture.up();

          await tester.tap(find.bySemanticsLabel('Page up'));
          await tester.tap(find.bySemanticsLabel('Page down'));
          await tester.tap(find.bySemanticsLabel('Previous tab'));
          await tester.tap(find.bySemanticsLabel('Next tab'));
          await tester.tap(find.text('Guide'));
          await tester.tap(find.bySemanticsLabel('Select'));
          if (size.width < size.height) {
            await tester.scrollUntilVisible(
              find.bySemanticsLabel('View'),
              150,
              scrollable: find.byType(Scrollable).last,
            );
          }
          await tester.tap(find.bySemanticsLabel('View'));
          await tester.tap(find.bySemanticsLabel('Menu'));
          await tester.pumpAndSettle();

          expect(env.transport.sentActions, isEmpty);
        }
      },
    );
  });
}
