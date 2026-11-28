import 'dart:async';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/bridge_generated/api.dart' as bridge_api;
import 'package:caskade_app/bridge_generated/protocol.dart' as bridge_protocol;
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/platform/active_session_controls.dart';
import 'package:caskade_app/platform/multicast_lock.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/transport/ffi_companion_transport.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _StreamableNearbyTransport extends DemoCompanionTransport {
  final StreamController<NearbyChange> _nearbyController =
      StreamController<NearbyChange>.broadcast();

  bool get hasNearbyListener => _nearbyController.hasListener;

  @override
  Stream<NearbyChange> get nearbyChanges => _nearbyController.stream;

  void emitNearby(NearbyChange change) {
    _nearbyController.add(change);
  }

  Future<void> close() => _nearbyController.close();
}

class _FakeMulticastLockBridge extends MulticastLockBridge {
  _FakeMulticastLockBridge({this.acquireGate});

  Completer<bool>? acquireGate;
  int acquireCount = 0;
  int releaseCount = 0;
  bool isHeld = false;

  @override
  Future<bool> acquire() async {
    acquireCount += 1;
    final gate = acquireGate;
    final granted = gate != null ? await gate.future : true;
    if (granted) {
      isHeld = true;
    }
    return granted;
  }

  @override
  Future<void> release() async {
    releaseCount += 1;
    isHeld = false;
  }
}

void main() {
  group('LAN mDNS discovery in CompanionController', () {
    test(
      'streams NearbyFound and NearbyLost into nearbyInstances and filters paired IDs',
      () async {
        final transport = _StreamableNearbyTransport();
        addTearDown(transport.close);
        final lockBridge = _FakeMulticastLockBridge();
        final controller = CompanionController(
          transport: transport,
          activeSessionBridge: const NoopActiveSessionBridge(),
          multicastLockBridge: lockBridge,
        );

        await controller.initialize();
        expect(transport.hasNearbyListener, isTrue);
        expect(
          controller.nearbyInstances.map((d) => d.id),
          equals(['demo-steam-deck']),
        );

        // Already-paired device announced over mDNS must be filtered out.
        const pairedDuplicate = NearbyInstance(
          id: 'demo-living-room-tv',
          name: 'Living room TV',
          kind: DeviceKind.tv,
          os: DeviceOs.linux,
          addrs: ['192.168.1.10:4100'],
        );
        transport.emitNearby(const NearbyFound(pairedDuplicate));
        await Future<void>.delayed(Duration.zero);
        expect(
          controller.nearbyInstances.map((d) => d.id),
          equals(['demo-steam-deck']),
        );

        // Unpaired desktop discovered on LAN appears live in nearbyInstances.
        const studyMac = NearbyInstance(
          id: 'lan-study-mac',
          name: 'Study Mac',
          kind: DeviceKind.laptop,
          os: DeviceOs.mac,
          addrs: ['192.168.1.44:4100'],
        );
        transport.emitNearby(const NearbyFound(studyMac));
        await Future<void>.delayed(Duration.zero);
        expect(
          controller.nearbyInstances.map((d) => d.id),
          equals(['demo-steam-deck', 'lan-study-mac']),
        );
        expect(controller.nearbyInstances.last.name, 'Study Mac');
        expect(controller.nearbyInstances.last.addrs, ['192.168.1.44:4100']);

        // Renamed / updated announcement replaces in-place without duplicating.
        const renamedMac = NearbyInstance(
          id: 'lan-study-mac',
          name: 'Office MacBook',
          kind: DeviceKind.laptop,
          os: DeviceOs.mac,
          addrs: ['192.168.1.45:4100'],
        );
        transport.emitNearby(const NearbyFound(renamedMac));
        await Future<void>.delayed(Duration.zero);
        expect(controller.nearbyInstances.length, 2);
        expect(controller.nearbyInstances.last.name, 'Office MacBook');
        expect(controller.nearbyInstances.last.addrs, ['192.168.1.45:4100']);

        // Expiring a nearby device removes it immediately.
        transport.emitNearby(const NearbyLost('lan-study-mac'));
        await Future<void>.delayed(Duration.zero);
        expect(
          controller.nearbyInstances.map((d) => d.id),
          equals(['demo-steam-deck']),
        );

        // Forgetting a paired peer that is still announcing over mDNS makes it
        // visible again in nearbyInstances for easy re-pairing.
        await controller.forgetInstance('demo-living-room-tv');
        expect(
          controller.nearbyInstances.map((d) => d.id),
          contains('demo-living-room-tv'),
        );

        // Disposing cancels the nearby stream subscription cleanly.
        controller.dispose();
        await Future<void>.delayed(Duration.zero);
        expect(transport.hasNearbyListener, isFalse);
      },
    );

    test(
      'acquires MulticastLock while Devices tab is active and releases on exit or dispose',
      () async {
        final transport = _StreamableNearbyTransport();
        addTearDown(transport.close);
        final lockBridge = _FakeMulticastLockBridge();
        final controller = CompanionController(
          transport: transport,
          activeSessionBridge: const NoopActiveSessionBridge(),
          multicastLockBridge: lockBridge,
        );

        expect(lockBridge.acquireCount, 0);
        expect(lockBridge.releaseCount, 0);
        expect(lockBridge.isHeld, isFalse);

        // Entering Devices acquires once; repeated true calls are no-ops.
        await controller.setDevicesTabActive(true);
        await controller.setDevicesTabActive(true);
        expect(lockBridge.acquireCount, 1);
        expect(lockBridge.releaseCount, 0);
        expect(lockBridge.isHeld, isTrue);

        // Leaving Devices releases immediately; repeated false calls are no-ops.
        await controller.setDevicesTabActive(false);
        await controller.setDevicesTabActive(false);
        expect(lockBridge.acquireCount, 1);
        expect(lockBridge.releaseCount, 1);
        expect(lockBridge.isHeld, isFalse);

        // Re-entering acquires again, and disposing while active releases it.
        await controller.setDevicesTabActive(true);
        expect(lockBridge.acquireCount, 2);
        expect(lockBridge.isHeld, isTrue);

        controller.dispose();
        await Future<void>.delayed(Duration.zero);
        expect(lockBridge.releaseCount, 2);
        expect(lockBridge.isHeld, isFalse);
      },
    );

    test(
      'releases MulticastLock if Devices tab closes while acquire is still in flight',
      () async {
        final transport = _StreamableNearbyTransport();
        addTearDown(transport.close);
        final gate = Completer<bool>();
        final lockBridge = _FakeMulticastLockBridge(acquireGate: gate);
        final controller = CompanionController(
          transport: transport,
          activeSessionBridge: const NoopActiveSessionBridge(),
          multicastLockBridge: lockBridge,
        );

        final enterFuture = controller.setDevicesTabActive(true);
        // Let the acquire() microtask start so the call is genuinely in flight.
        await Future<void>.delayed(Duration.zero);
        expect(lockBridge.acquireCount, 1);
        final leaveFuture = controller.setDevicesTabActive(false);
        gate.complete(true);
        await Future.wait([enterFuture, leaveFuture]);

        expect(lockBridge.acquireCount, 1);
        expect(lockBridge.releaseCount, 1);
        expect(lockBridge.isHeld, isFalse);

        controller.dispose();
      },
    );
  });

  group('CaskadeApp Devices tab MulticastLock and live nearby UI', () {
    testWidgets(
      'holds MulticastLock only while Devices tab is visible and updates nearby list live',
      (tester) async {
        final transport = _StreamableNearbyTransport();
        addTearDown(transport.close);
        final lockBridge = _FakeMulticastLockBridge();

        await tester.pumpWidget(
          CaskadeApp(
            transport: transport,
            activeSessionBridge: const NoopActiveSessionBridge(),
            multicastLockBridge: lockBridge,
          ),
        );
        await tester.pumpAndSettle();

        // Starting on Home must not hold the multicast lock.
        expect(lockBridge.acquireCount, 0);
        expect(lockBridge.isHeld, isFalse);

        // Navigate to Devices tab -> acquires lock.
        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();
        expect(lockBridge.acquireCount, 1);
        expect(lockBridge.releaseCount, 0);
        expect(lockBridge.isHeld, isTrue);

        // Stream a newly discovered desktop instance -> appears live on screen.
        transport.emitNearby(
          const NearbyFound(
            NearbyInstance(
              id: 'lan-couch-pc',
              name: 'Couch PC',
              kind: DeviceKind.desktop,
              os: DeviceOs.windows,
              addrs: ['192.168.1.99:4100'],
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Couch PC'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(find.text('Couch PC'), findsOneWidget);
        expect(find.text('Desktop · Windows'), findsOneWidget);

        // Stream expiry -> disappears live from screen.
        transport.emitNearby(const NearbyLost('lan-couch-pc'));
        await tester.pumpAndSettle();
        expect(find.text('Couch PC'), findsNothing);

        // Switch away to Library tab -> releases multicast lock.
        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();
        expect(lockBridge.acquireCount, 1);
        expect(lockBridge.releaseCount, 1);
        expect(lockBridge.isHeld, isFalse);

        // Return to Devices, then unmount app -> releases multicast lock.
        await tester.tap(find.text('Devices'));
        await tester.pumpAndSettle();
        expect(lockBridge.acquireCount, 2);
        expect(lockBridge.isHeld, isTrue);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        expect(lockBridge.releaseCount, 2);
        expect(lockBridge.isHeld, isFalse);
      },
    );
  });

  group('MethodChannelMulticastLockBridge & DTO mapping', () {
    setUp(TestWidgetsFlutterBinding.ensureInitialized);

    test(
      'invokes acquire/release over dev.caskade.app/multicast_lock',
      () async {
        const channel = MethodChannel(multicastLockChannelName);
        final calls = <String>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calls.add(call.method);
              if (call.method == 'acquire') return true;
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        const bridge = MethodChannelMulticastLockBridge();
        expect(await bridge.acquire(), isTrue);
        await bridge.release();
        expect(calls, equals(['acquire', 'release']));
      },
    );

    test('catches MissingPluginException cleanly', () async {
      const channel = MethodChannel('dev.caskade.app/multicast_lock_unmounted');
      const bridge = MethodChannelMulticastLockBridge(channel: channel);
      expect(await bridge.acquire(), isFalse);
      await bridge.release();
    });

    test('mapNearbyEventDto converts Found and Lost DTOs cleanly', () {
      final peerId = 'ab' * 32;
      final dto = bridge_api.NearbyDeviceDto(
        endpointId: peerId,
        name: 'Living room TV',
        kind: bridge_protocol.DeviceKind.tv,
        os: bridge_protocol.DeviceOs.linux,
        addrs: const ['192.168.1.25:4100'],
      );

      final found = mapNearbyEventDto(bridge_api.NearbyEventDto.found(dto));
      expect(found, isA<NearbyFound>());
      final instance = (found as NearbyFound).instance;
      expect(instance.id, peerId);
      expect(instance.name, 'Living room TV');
      expect(instance.kind, DeviceKind.tv);
      expect(instance.os, DeviceOs.linux);
      expect(instance.addrs, ['192.168.1.25:4100']);

      final lost = mapNearbyEventDto(
        bridge_api.NearbyEventDto.lost(endpointId: peerId),
      );
      expect(lost, isA<NearbyLost>());
      expect((lost as NearbyLost).instanceId, peerId);
    });
  });
}
