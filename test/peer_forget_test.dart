import 'dart:async';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/platform/active_session_controls.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingActiveSessionBridge extends ActiveSessionBridge {
  int clearCalls = 0;
  final List<ActiveSessionSnapshot> shown = [];
  final StreamController<ActiveSessionAction> _actions =
      StreamController<ActiveSessionAction>.broadcast();

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<void> showOrUpdate(ActiveSessionSnapshot session) async {
    shown.add(session);
  }

  @override
  Future<void> clear() async {
    clearCalls += 1;
  }

  @override
  Stream<ActiveSessionAction> get actions => _actions.stream;

  @override
  void dispose() {
    unawaited(_actions.close());
  }
}

void main() {
  group('CompanionController remote Purpose::Forget handling', () {
    test(
      'removes active paired instance, switches cleanly, shows notice, and preserves library',
      () async {
        final transport = DemoCompanionTransport();
        final sessionBridge = _RecordingActiveSessionBridge();
        final controller = CompanionController(
          transport: transport,
          activeSessionBridge: sessionBridge,
        );
        addTearDown(() {
          controller.dispose();
          sessionBridge.dispose();
        });

        await controller.initialize();
        final initialGames = List.of(controller.allGames);
        expect(initialGames, isNotEmpty);
        expect(controller.pairedInstances.length, 2);
        expect(controller.activeInstance?.id, 'demo-living-room-tv');
        expect(controller.publishedActiveSession, isNotNull);

        // Desktop instance initiates Purpose::Forget toward this companion.
        transport.simulateRemoteForget('demo-living-room-tv');
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.pairedInstances.map((d) => d.id),
          equals(['demo-den-pc']),
        );
        expect(controller.activeInstance?.id, 'demo-den-pc');
        expect(controller.statusMessage, 'Living room TV ended pairing');
        expect(controller.noticeMessage, 'Living room TV ended pairing');
        expect(controller.errorMessage, isNull);
        // Active session controls clear when the running instance is forgotten.
        expect(controller.publishedActiveSession, isNull);
        expect(sessionBridge.clearCalls, greaterThanOrEqualTo(1));
        // Library data is NOT deleted.
        expect(
          controller.allGames.map((g) => g.id).toList(),
          equals(initialGames.map((g) => g.id).toList()),
        );
      },
    );

    test(
      'removes non-active paired instance without disturbing active instance or library',
      () async {
        final transport = DemoCompanionTransport();
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);

        await controller.initialize();
        final initialGameCount = controller.allGames.length;
        expect(controller.activeInstance?.id, 'demo-living-room-tv');

        transport.simulateRemoteForget('demo-den-pc');
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.pairedInstances.map((d) => d.id),
          equals(['demo-living-room-tv']),
        );
        expect(controller.activeInstance?.id, 'demo-living-room-tv');
        expect(controller.statusMessage, 'Den PC ended pairing');
        expect(controller.noticeMessage, 'Den PC ended pairing');
        expect(controller.allGames.length, initialGameCount);
      },
    );

    test(
      'preserves library even after the last paired instance ends pairing',
      () async {
        final transport = DemoCompanionTransport();
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);

        await controller.initialize();
        final initialGameIds = controller.allGames.map((g) => g.id).toList();

        transport.simulateRemoteForget('demo-living-room-tv');
        transport.simulateRemoteForget('demo-den-pc');
        await Future<void>.delayed(Duration.zero);

        expect(controller.pairedInstances, isEmpty);
        expect(controller.activeInstance, isNull);
        expect(controller.noticeMessage, 'Den PC ended pairing');
        expect(
          controller.allGames.map((g) => g.id).toList(),
          equals(initialGameIds),
        );
      },
    );

    test(
      'local forgetInstance removes pairing cleanly without deleting library',
      () async {
        final transport = DemoCompanionTransport();
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);

        await controller.initialize();
        final initialGameIds = controller.allGames.map((g) => g.id).toList();

        await controller.forgetInstance('demo-living-room-tv');

        expect(
          controller.pairedInstances.map((d) => d.id),
          equals(['demo-den-pc']),
        );
        expect(controller.activeInstance?.id, 'demo-den-pc');
        expect(controller.statusMessage, 'Device forgotten');
        expect(
          controller.allGames.map((g) => g.id).toList(),
          equals(initialGameIds),
        );
      },
    );

    test('ignores unknown or duplicate remote forget notifications', () async {
      final transport = DemoCompanionTransport();
      final controller = CompanionController(transport: transport);
      addTearDown(controller.dispose);

      await controller.initialize();

      transport.simulateRemoteForget('unknown-peer-id');
      await Future<void>.delayed(Duration.zero);

      expect(controller.pairedInstances.length, 2);
      expect(controller.noticeMessage, isNull);
    });
  });

  group('CaskadeApp remote forget UI', () {
    testWidgets(
      'displays dismissible notice, removes device from Devices tab, and keeps Library intact',
      (tester) async {
        final transport = DemoCompanionTransport();

        await tester.pumpWidget(
          CaskadeApp(
            transport: transport,
            activeSessionBridge: const NoopActiveSessionBridge(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Living room TV'), findsWidgets);

        transport.simulateRemoteForget('demo-living-room-tv');
        await tester.pumpAndSettle();

        expect(find.text('Living room TV ended pairing'), findsOneWidget);
        // Active chip switched cleanly to Den PC.
        expect(find.text('Den PC'), findsWidgets);

        // Dismiss the notice banner cleanly.
        await tester.tap(find.byTooltip('Dismiss notice'));
        await tester.pumpAndSettle();
        expect(find.text('Living room TV ended pairing'), findsNothing);

        // Devices tab no longer lists Living room TV, but Den PC remains.
        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();
        expect(find.text('Living room TV'), findsNothing);
        expect(find.text('Den PC'), findsWidgets);

        // Library tab still contains all synced games.
        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();
        expect(find.text('Hades II'), findsOneWidget);
        expect(find.text('Celeste'), findsOneWidget);
      },
    );
  });
}
