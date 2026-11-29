import 'dart:async';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/platform/active_session_controls.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeActiveSessionBridge extends ActiveSessionBridge {
  _FakeActiveSessionBridge({
    this.notificationsEnabled = true,
    this.permissionGrantResult = true,
    this.initialPendingAction,
  });

  bool notificationsEnabled;
  bool permissionGrantResult;
  ActiveSessionAction? initialPendingAction;

  int requestPermissionCalls = 0;
  int clearCalls = 0;
  final List<ActiveSessionSnapshot> shownSessions = [];
  final StreamController<ActiveSessionAction> _actions =
      StreamController<ActiveSessionAction>.broadcast();

  void emitAction(ActiveSessionAction action) {
    _actions.add(action);
  }

  @override
  Future<bool> requestPermission() async {
    requestPermissionCalls += 1;
    if (permissionGrantResult) {
      notificationsEnabled = true;
    }
    return permissionGrantResult;
  }

  @override
  Future<bool> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<void> showOrUpdate(ActiveSessionSnapshot session) async {
    shownSessions.add(session);
  }

  @override
  Future<void> clear() async {
    clearCalls += 1;
  }

  @override
  Future<ActiveSessionAction?> takePendingAction() async {
    final pending = initialPendingAction;
    initialPendingAction = null;
    return pending;
  }

  @override
  Stream<ActiveSessionAction> get actions => _actions.stream;

  @override
  void dispose() {
    unawaited(_actions.close());
  }
}

/// Demo transport subclass that can simulate an external game exit on sync.
class _ExternalExitDemoTransport extends DemoCompanionTransport {
  bool simulateGameExitedOnNextSync = false;

  @override
  Future<PairedInstance> syncNow(String instanceId) async {
    if (simulateGameExitedOnNextSync) {
      simulateGameExitedOnNextSync = false;
      return stopGame(instanceId);
    }
    return super.syncNow(instanceId);
  }
}

void main() {
  group('ActiveSessionSnapshot & ActiveSessionAction', () {
    test('serialises snapshot fields and parses native action wire values', () {
      final startedAt = DateTime.utc(2026, 11, 28, 18, 30);
      final snapshot = ActiveSessionSnapshot(
        gameId: 'hades-ii',
        gameTitle: 'Hades II',
        instanceId: 'demo-living-room-tv',
        instanceName: 'Living room TV',
        startedAt: startedAt,
      );

      expect(snapshot.toMap(), {
        'gameId': 'hades-ii',
        'gameTitle': 'Hades II',
        'instanceId': 'demo-living-room-tv',
        'instanceName': 'Living room TV',
        'startedAtMillis': startedAt.millisecondsSinceEpoch,
      });

      expect(
        ActiveSessionAction.tryParse('openRemote'),
        ActiveSessionAction.openRemote,
      );
      expect(
        ActiveSessionAction.tryParse('stopGame'),
        ActiveSessionAction.stopGame,
      );
      expect(
        ActiveSessionAction.tryParse({'action': 'open_remote'}),
        ActiveSessionAction.openRemote,
      );
      expect(
        ActiveSessionAction.tryParse({'action': 'stop'}),
        ActiveSessionAction.stopGame,
      );
      expect(ActiveSessionAction.tryParse('unknown'), isNull);
    });
  });

  group('CompanionController active-session quick controls', () {
    test(
      'starting a game calls showOrUpdate with title, host name, and start time',
      () async {
        var clock = DateTime.utc(2026, 11, 28, 19, 0, 0);
        final bridge = _FakeActiveSessionBridge();
        final controller = CompanionController(
          transport: DemoCompanionTransport(),
          activeSessionBridge: bridge,
          now: () => clock,
        );
        addTearDown(() {
          controller.dispose();
          bridge.dispose();
        });

        await controller.initialize();

        // Demo fixture initializes with Hades II running on Living room TV.
        expect(bridge.shownSessions, hasLength(1));
        expect(bridge.shownSessions.last.gameId, 'hades-ii');
        expect(bridge.shownSessions.last.gameTitle, 'Hades II');
        expect(bridge.shownSessions.last.instanceName, 'Living room TV');
        expect(bridge.shownSessions.last.startedAt, clock);

        // Syncing while the same game keeps running does not reset startedAt or
        // spam duplicate showOrUpdate calls.
        clock = clock.add(const Duration(minutes: 3));
        await controller.syncNow('demo-living-room-tv');
        expect(bridge.shownSessions, hasLength(1));

        // Launching a different game publishes the new session with a new start time.
        clock = clock.add(const Duration(minutes: 2));
        final launched = await controller.launchGame('celeste');
        expect(launched, isTrue);
        expect(bridge.shownSessions, hasLength(2));
        expect(bridge.shownSessions.last.gameId, 'celeste');
        expect(bridge.shownSessions.last.gameTitle, 'Celeste');
        expect(bridge.shownSessions.last.instanceId, 'demo-living-room-tv');
        expect(bridge.shownSessions.last.instanceName, 'Living room TV');
        expect(bridge.shownSessions.last.startedAt, clock);
      },
    );

    test(
      'stopping or exiting a game or switching to an offline instance calls clear()',
      () async {
        final transport = _ExternalExitDemoTransport();
        final bridge = _FakeActiveSessionBridge();
        final controller = CompanionController(
          transport: transport,
          activeSessionBridge: bridge,
        );
        addTearDown(() {
          controller.dispose();
          bridge.dispose();
        });

        await controller.initialize();
        expect(bridge.shownSessions, hasLength(1));
        expect(bridge.clearCalls, 0);

        // Stopping explicitly clears the active session.
        final stopped = await controller.stopRunningGame();
        expect(stopped, isTrue);
        expect(bridge.clearCalls, 1);
        expect(controller.publishedActiveSession, isNull);

        // Starting another game re-publishes; external exit on sync clears automatically.
        await controller.launchGame('celeste');
        expect(bridge.shownSessions, hasLength(2));
        expect(bridge.shownSessions.last.gameTitle, 'Celeste');

        transport.simulateGameExitedOnNextSync = true;
        await controller.syncNow('demo-living-room-tv');
        expect(bridge.clearCalls, 2);
        expect(controller.publishedActiveSession, isNull);

        // Switching to an offline instance while a game is running also clears.
        await controller.launchGame('outer-wilds');
        expect(bridge.shownSessions, hasLength(3));
        await controller.selectInstance('demo-den-pc');
        expect(bridge.clearCalls, 3);
      },
    );

    test(
      'opting out immediately clears and suppresses updates; re-enabling republishes',
      () async {
        final bridge = _FakeActiveSessionBridge();
        final controller = CompanionController(
          transport: DemoCompanionTransport(),
          activeSessionBridge: bridge,
        );
        addTearDown(() {
          controller.dispose();
          bridge.dispose();
        });

        await controller.initialize();
        expect(controller.activeSessionControlsEnabled, isTrue);
        expect(bridge.shownSessions, hasLength(1));

        // Opting out immediately clears.
        await controller.setActiveSessionControlsEnabled(false);
        expect(controller.activeSessionControlsEnabled, isFalse);
        expect(bridge.clearCalls, 1);
        expect(controller.publishedActiveSession, isNull);

        // Launching a new game while opted out does not publish.
        await controller.launchGame('celeste');
        expect(bridge.shownSessions, hasLength(1));

        // Re-enabling while Celeste is running re-publishes the active session.
        await controller.setActiveSessionControlsEnabled(true);
        expect(controller.activeSessionControlsEnabled, isTrue);
        expect(bridge.shownSessions, hasLength(2));
        expect(bridge.shownSessions.last.gameId, 'celeste');
        expect(bridge.shownSessions.last.gameTitle, 'Celeste');
      },
    );

    test('respects OS notification permissions when disabled and denied', () async {
      final bridge = _FakeActiveSessionBridge(
        notificationsEnabled: false,
        permissionGrantResult: false,
      );
      final controller = CompanionController(
        transport: DemoCompanionTransport(),
        activeSessionBridge: bridge,
      );
      addTearDown(() {
        controller.dispose();
        bridge.dispose();
      });

      await controller.initialize();
      expect(bridge.requestPermissionCalls, 1);
      expect(bridge.shownSessions, isEmpty);
      expect(controller.activeSessionPermissionDenied, isTrue);

      // Subsequent game launches do not spam OS permission prompts once denied.
      await controller.launchGame('celeste');
      expect(bridge.requestPermissionCalls, 1);
      expect(bridge.shownSessions, isEmpty);

      // Once the user grants permission, explicitly requesting publishes cleanly.
      bridge.permissionGrantResult = true;
      final granted = await controller.requestActiveSessionPermission();
      expect(granted, isTrue);
      expect(controller.activeSessionPermissionDenied, isFalse);
      expect(bridge.shownSessions, hasLength(1));
      expect(bridge.shownSessions.last.gameTitle, 'Celeste');
    });

    test(
      'receiving ActiveSessionAction.stopGame stops the running game and clears',
      () async {
        final bridge = _FakeActiveSessionBridge();
        final controller = CompanionController(
          transport: DemoCompanionTransport(),
          activeSessionBridge: bridge,
        );
        addTearDown(() {
          controller.dispose();
          bridge.dispose();
        });

        await controller.initialize();
        expect(controller.runningGame?.id, 'hades-ii');
        expect(bridge.shownSessions, hasLength(1));

        bridge.emitAction(ActiveSessionAction.stopGame);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);

        expect(controller.runningGame, isNull);
        expect(bridge.clearCalls, 1);
      },
    );
  });

  group('CaskadeApp active-session integration', () {
    testWidgets(
      'ActiveSessionAction.openRemote switches CaskadeApp to the Remote tab',
      (tester) async {
        final bridge = _FakeActiveSessionBridge();
        addTearDown(bridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(
            transport: DemoCompanionTransport(),
            activeSessionBridge: bridge,
          ),
        );
        await tester.pumpAndSettle();

        // Starts on Home tab.
        expect(find.widgetWithText(AppBar, 'Caskade'), findsOneWidget);

        bridge.emitAction(ActiveSessionAction.openRemote);
        await tester.pumpAndSettle();

        // Switched to Remote tab.
        expect(find.widgetWithText(AppBar, 'Remote'), findsOneWidget);
        expect(find.text('Guide'), findsOneWidget);
      },
    );

    testWidgets(
      'cold-start pending openRemote action lands directly on the Remote tab',
      (tester) async {
        final bridge = _FakeActiveSessionBridge(
          initialPendingAction: ActiveSessionAction.openRemote,
        );
        addTearDown(bridge.dispose);

        await tester.pumpWidget(
          CaskadeApp(
            transport: DemoCompanionTransport(),
            activeSessionBridge: bridge,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(AppBar, 'Remote'), findsOneWidget);
        expect(find.text('Guide'), findsOneWidget);
      },
    );

    testWidgets(
      'Home hides the opt-out switch where quick controls are unavailable',
      (tester) async {
        await tester.pumpWidget(
          CaskadeApp(
            transport: DemoCompanionTransport(),
            activeSessionBridge: const NoopActiveSessionBridge(
              available: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.widgetWithText(SwitchListTile, 'Active session controls'),
          findsNothing,
        );
      },
    );

    testWidgets('Home opt-out switch toggles active session controls', (
      tester,
    ) async {
      final bridge = _FakeActiveSessionBridge();
      addTearDown(bridge.dispose);

      await tester.pumpWidget(
        CaskadeApp(
          transport: DemoCompanionTransport(),
          activeSessionBridge: bridge,
        ),
      );
      await tester.pumpAndSettle();

      expect(bridge.shownSessions, hasLength(1));
      expect(bridge.clearCalls, 0);

      final switchFinder = find.widgetWithText(
        SwitchListTile,
        'Active session controls',
      );
      await tester.ensureVisible(switchFinder);
      await tester.pumpAndSettle();
      expect(switchFinder, findsOneWidget);

      // Toggle off -> immediately clears.
      await tester.tap(switchFinder);
      await tester.pumpAndSettle();
      expect(bridge.clearCalls, 1);

      // Toggle back on -> re-publishes Hades II.
      await tester.tap(switchFinder);
      await tester.pumpAndSettle();
      expect(bridge.shownSessions, hasLength(2));
      expect(bridge.shownSessions.last.gameTitle, 'Hades II');
    });

    testWidgets(
      'MethodChannelActiveSessionBridge handles MissingPluginException cleanly',
      (tester) async {
        const channel = MethodChannel('dev.caskade.app/active_session_missing');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          channel,
          (_) => throw MissingPluginException('No implementation found'),
        );
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final bridge = MethodChannelActiveSessionBridge(channel: channel);
        addTearDown(bridge.dispose);

        expect(await bridge.areNotificationsEnabled(), isFalse);
        expect(await bridge.requestPermission(), isFalse);
        expect(await bridge.takePendingAction(), isNull);
        await expectLater(
          bridge.showOrUpdate(
            ActiveSessionSnapshot(
              gameId: 'hades-ii',
              gameTitle: 'Hades II',
              instanceId: 'demo-living-room-tv',
              instanceName: 'Living room TV',
              startedAt: DateTime.utc(2026, 11, 28, 19, 0),
            ),
          ),
          completes,
        );
        await expectLater(bridge.clear(), completes);
      },
    );

    testWidgets(
      'MethodChannelActiveSessionBridge serialises calls and receives native actions',
      (tester) async {
        const channel = MethodChannel('dev.caskade.app/active_session_test');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final recordedCalls = <MethodCall>[];

        messenger.setMockMethodCallHandler(channel, (call) async {
          recordedCalls.add(call);
          return switch (call.method) {
            'areNotificationsEnabled' => true,
            'requestPermission' => true,
            'takePendingAction' => 'openRemote',
            _ => null,
          };
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        final bridge = MethodChannelActiveSessionBridge(channel: channel);
        addTearDown(bridge.dispose);

        final receivedActions = <ActiveSessionAction>[];
        final sub = bridge.actions.listen(receivedActions.add);
        addTearDown(sub.cancel);

        expect(await bridge.areNotificationsEnabled(), isTrue);
        expect(await bridge.requestPermission(), isTrue);
        expect(
          await bridge.takePendingAction(),
          ActiveSessionAction.openRemote,
        );

        final snapshot = ActiveSessionSnapshot(
          gameId: 'celeste',
          gameTitle: 'Celeste',
          instanceId: 'demo-living-room-tv',
          instanceName: 'Living room TV',
          startedAt: DateTime.utc(2026, 11, 28, 20, 0),
        );
        await bridge.showOrUpdate(snapshot);
        await bridge.clear();

        expect(recordedCalls.map((c) => c.method).toList(), [
          'areNotificationsEnabled',
          'requestPermission',
          'takePendingAction',
          'showOrUpdate',
          'clear',
        ]);
        expect(recordedCalls[3].arguments, snapshot.toMap());

        // Simulate native -> Dart action callbacks over the MethodChannel.
        const codec = StandardMethodCodec();
        await messenger.handlePlatformMessage(
          channel.name,
          codec.encodeMethodCall(const MethodCall('onAction', 'openRemote')),
          (_) {},
        );
        await messenger.handlePlatformMessage(
          channel.name,
          codec.encodeMethodCall(const MethodCall('onAction', 'stopGame')),
          (_) {},
        );

        expect(receivedActions, [
          ActiveSessionAction.openRemote,
          ActiveSessionAction.stopGame,
        ]);
      },
    );
  });
}
