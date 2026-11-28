import 'dart:async';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/status_badge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Demo transport wrapper allowing tests to pause, fail, or observe Wake-on-LAN
/// calls via a [Completer].
class _ControllableWakeTransport extends DemoCompanionTransport {
  Completer<PairedInstance>? pendingWakeCompleter;
  int wakeCalls = 0;
  final List<String> cancelledIds = [];

  Future<PairedInstance> resolveWake(String instanceId) {
    return super.wakeInstance(instanceId);
  }

  @override
  Future<PairedInstance> wakeInstance(String instanceId) {
    wakeCalls += 1;
    final completer = pendingWakeCompleter;
    if (completer != null) {
      pendingWakeCompleter = null;
      return completer.future;
    }
    return super.wakeInstance(instanceId);
  }

  @override
  Future<void> cancelWake(String instanceId) async {
    cancelledIds.add(instanceId);
  }
}

void main() {
  group('PairedInstance.wakeMacs', () {
    test(
      'stores wired and wireless MACs, derives canWake, and preserves on copyWith',
      () {
        const withMacs = PairedInstance(
          id: 'pc-1',
          name: 'Bedroom PC',
          kind: DeviceKind.desktop,
          os: DeviceOs.windows,
          link: LinkQuality.offline,
          activeAccount: 'Alex',
          consoleMode: false,
          canWake: false,
          wakeMacs: ['d8:bb:c1:42:10:aa', '7c:5a:1c:90:22:04'],
        );

        expect(withMacs.wakeMacs, ['d8:bb:c1:42:10:aa', '7c:5a:1c:90:22:04']);
        expect(withMacs.canWake, isTrue);

        final updatedLink = withMacs.copyWith(link: LinkQuality.lan);
        expect(updatedLink.wakeMacs, [
          'd8:bb:c1:42:10:aa',
          '7c:5a:1c:90:22:04',
        ]);
        expect(updatedLink.canWake, isTrue);

        final clearedMacs = withMacs.copyWith(wakeMacs: const []);
        expect(clearedMacs.wakeMacs, isEmpty);
        expect(clearedMacs.canWake, isFalse);

        const explicitCanWake = PairedInstance(
          id: 'pc-2',
          name: 'Lounge PC',
          kind: DeviceKind.desktop,
          os: DeviceOs.linux,
          link: LinkQuality.offline,
          activeAccount: 'Alex',
          consoleMode: true,
          canWake: true,
        );
        expect(explicitCanWake.wakeMacs, isEmpty);
        expect(explicitCanWake.canWake, isTrue);
      },
    );

    test(
      'DemoCompanionTransport offline PC includes wired and wireless MACs',
      () async {
        final transport = DemoCompanionTransport();
        final snapshot = await transport.loadInitial();
        final offlinePc = snapshot.pairedInstances.firstWhere(
          (instance) => instance.id == 'demo-den-pc',
        );

        expect(offlinePc.link, LinkQuality.offline);
        expect(offlinePc.canWake, isTrue);
        expect(offlinePc.wakeMacs.length, 2);
      },
    );
  });

  group('CompanionController Wake-on-LAN lifecycle', () {
    test(
      'tracks waking state, ignores duplicate calls, and transitions Offline to LAN',
      () async {
        final transport = _ControllableWakeTransport();
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);
        await controller.initialize();

        final completer = Completer<PairedInstance>();
        transport.pendingWakeCompleter = completer;

        final wakeFuture = controller.wakeInstance('demo-den-pc');
        expect(controller.isWaking('demo-den-pc'), isTrue);
        expect(controller.wakingInstanceId, 'demo-den-pc');
        expect(controller.wakingElapsed, Duration.zero);
        expect(
          controller.wakingInstance?.timeout,
          const Duration(seconds: 120),
        );

        // Concurrent tap on the same device is ignored cleanly.
        final duplicate = await controller.wakeInstance('demo-den-pc');
        expect(duplicate, isFalse);
        expect(transport.wakeCalls, 1);

        final awakeInstance = await transport.resolveWake('demo-den-pc');
        completer.complete(awakeInstance);

        final ok = await wakeFuture;
        expect(ok, isTrue);
        expect(controller.isWaking('demo-den-pc'), isFalse);
        expect(controller.wakingInstanceId, isNull);
        expect(controller.wakingElapsed, isNull);
        expect(controller.statusMessage, 'Den PC is awake');
        expect(controller.errorMessage, isNull);

        final updated = controller.pairedInstances.firstWhere(
          (d) => d.id == 'demo-den-pc',
        );
        expect(updated.link, LinkQuality.lan);
      },
    );

    test(
      'cancelWake restores Offline state, sets notice, and ignores late completion',
      () async {
        final transport = _ControllableWakeTransport();
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);
        await controller.initialize();

        final completer = Completer<PairedInstance>();
        transport.pendingWakeCompleter = completer;

        final wakeFuture = controller.wakeInstance('demo-den-pc');
        expect(controller.isWaking('demo-den-pc'), isTrue);

        await controller.cancelWake('demo-den-pc');
        expect(controller.isWaking('demo-den-pc'), isFalse);
        expect(controller.wakingInstanceId, isNull);
        expect(controller.statusMessage, 'Cancelled waking Den PC');
        expect(controller.errorMessage, isNull);
        expect(transport.cancelledIds, ['demo-den-pc']);

        // Late completion from the cancelled wake must not flip Offline -> LAN.
        completer.complete(await transport.resolveWake('demo-den-pc'));
        final ok = await wakeFuture;
        expect(ok, isFalse);

        final stillOffline = controller.pairedInstances.firstWhere(
          (d) => d.id == 'demo-den-pc',
        );
        expect(stillOffline.link, LinkQuality.offline);
      },
    );

    test(
      'timeout clears waking state, notifies transport, and surfaces plain-English error',
      () async {
        final transport = _ControllableWakeTransport();
        final controller = CompanionController(
          transport: transport,
          wakeTimeout: const Duration(milliseconds: 30),
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        final neverCompletes = Completer<PairedInstance>();
        transport.pendingWakeCompleter = neverCompletes;

        final ok = await controller.wakeInstance('demo-den-pc');
        expect(ok, isFalse);
        expect(controller.isWaking('demo-den-pc'), isFalse);
        expect(controller.wakingInstanceId, isNull);
        expect(transport.cancelledIds, ['demo-den-pc']);
        expect(controller.errorMessage, contains('Den PC did not wake up'));
      },
    );

    test(
      'transport error clears waking state and surfaces plain-English error',
      () async {
        final transport = _ControllableWakeTransport();
        final controller = CompanionController(transport: transport);
        addTearDown(controller.dispose);
        await controller.initialize();

        final failing = Completer<PairedInstance>();
        transport.pendingWakeCompleter = failing;

        final wakeFuture = controller.wakeInstance('demo-den-pc');
        failing.completeError(
          StateError('Could not send Wake-on-LAN packet on this network.'),
        );

        final ok = await wakeFuture;
        expect(ok, isFalse);
        expect(controller.isWaking('demo-den-pc'), isFalse);
        expect(
          controller.errorMessage,
          'Could not send Wake-on-LAN packet on this network.',
        );
      },
    );
  });

  group('Wake-on-LAN UI on Home and Devices screens', () {
    testWidgets(
      'Devices screen shows waking progress with elapsed timer and transitions Offline to LAN',
      (tester) async {
        final transport = _ControllableWakeTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();

        expect(find.text('Den PC'), findsOneWidget);
        expect(find.text('Offline'), findsOneWidget);
        expect(find.text('Wake'), findsOneWidget);

        final completer = Completer<PairedInstance>();
        transport.pendingWakeCompleter = completer;

        await tester.tap(find.text('Wake'));
        await tester.pump();

        expect(find.byType(WakingStatusBadge), findsOneWidget);
        expect(find.text('Waking…'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        // Advance 5 seconds and confirm elapsed progress updates cleanly.
        await tester.pump(const Duration(seconds: 5));
        expect(find.text('Waking… 5s'), findsOneWidget);

        completer.complete(await transport.resolveWake('demo-den-pc'));
        await tester.pumpAndSettle();

        expect(find.byType(WakingStatusBadge), findsNothing);
        expect(find.text('Offline'), findsNothing);
        expect(find.text('LAN'), findsNWidgets(2));
        expect(find.text('Cancel'), findsNothing);
      },
    );

    testWidgets(
      'Home screen shows waking progress & Cancel, then transitions Offline to LAN',
      (tester) async {
        final transport = _ControllableWakeTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        // Select the offline Den PC on the Devices tab, then return Home.
        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Control'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();

        expect(find.text('Offline'), findsOneWidget);
        expect(find.text('Wake'), findsOneWidget);

        final completer = Completer<PairedInstance>();
        transport.pendingWakeCompleter = completer;

        await tester.tap(find.text('Wake'));
        await tester.pump();

        expect(find.byType(WakingStatusBadge), findsOneWidget);
        expect(find.text('Waking…'), findsOneWidget);
        expect(find.text('Cancel'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        expect(find.text('Waking… 5s'), findsOneWidget);

        completer.complete(await transport.resolveWake('demo-den-pc'));
        await tester.pumpAndSettle();

        expect(find.byType(WakingStatusBadge), findsNothing);
        expect(find.text('Offline'), findsNothing);
        expect(find.text('LAN'), findsOneWidget);
        expect(find.text('Cancel'), findsNothing);
      },
    );

    testWidgets(
      'tapping Cancel cancels waking cleanly without dangling timers and keeps PC Offline',
      (tester) async {
        final transport = _ControllableWakeTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        // Test cancellation from Devices screen.
        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();

        final devicesCompleter = Completer<PairedInstance>();
        transport.pendingWakeCompleter = devicesCompleter;

        await tester.tap(find.text('Wake'));
        await tester.pump(const Duration(seconds: 3));
        expect(find.text('Waking… 3s'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(find.byType(WakingStatusBadge), findsNothing);
        expect(find.text('Offline'), findsOneWidget);
        expect(find.text('Wake'), findsOneWidget);
        expect(transport.cancelledIds, ['demo-den-pc']);

        // Also verify cancellation from Home screen.
        await tester.tap(find.text('Control'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();

        final homeCompleter = Completer<PairedInstance>();
        transport.pendingWakeCompleter = homeCompleter;

        await tester.tap(find.text('Wake'));
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('Waking… 2s'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        expect(find.byType(WakingStatusBadge), findsNothing);
        expect(find.text('Offline'), findsOneWidget);
        expect(find.text('Wake'), findsOneWidget);
        expect(transport.cancelledIds, ['demo-den-pc', 'demo-den-pc']);
      },
    );

    testWidgets(
      'wake error surfaces plain-English notice banner and clears waking state',
      (tester) async {
        final transport = _ControllableWakeTransport();
        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();

        final completer = Completer<PairedInstance>();
        transport.pendingWakeCompleter = completer;

        await tester.tap(find.text('Wake'));
        await tester.pump();
        expect(find.byType(WakingStatusBadge), findsOneWidget);

        completer.completeError(TimeoutException('Wake timed out'));
        await tester.pumpAndSettle();

        expect(find.byType(WakingStatusBadge), findsNothing);
        expect(find.text('Offline'), findsOneWidget);
        expect(
          find.textContaining('Den PC did not wake up in time.'),
          findsOneWidget,
        );
      },
    );
  });
}
