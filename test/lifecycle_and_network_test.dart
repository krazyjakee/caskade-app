import 'dart:async';
import 'dart:io';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/bridge_generated/api.dart' as bridge_api;
import 'package:caskade_app/bridge_generated/frb_generated.dart';
import 'package:caskade_app/bridge_generated/protocol.dart' as bridge_protocol;
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/platform/multicast_lock.dart';
import 'package:caskade_app/platform/network_monitor.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/theme/caskade_tokens.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/transport/ffi_companion_transport.dart';
import 'package:caskade_app/widgets/status_badge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeNetworkMonitorBridge extends NetworkMonitorBridge {
  final StreamController<NetworkChangeEvent> _controller =
      StreamController<NetworkChangeEvent>.broadcast();
  NetworkInterfaceKind? current = NetworkInterfaceKind.wifi;
  bool disposed = false;

  @override
  Stream<NetworkChangeEvent> get changes => _controller.stream;

  @override
  Future<NetworkInterfaceKind?> currentInterface() async => current;

  void emit(NetworkInterfaceKind kind, {NetworkInterfaceKind? previousKind}) {
    final prev = previousKind ?? current;
    current = kind;
    if (!_controller.isClosed) {
      _controller.add(
        NetworkChangeEvent(
          kind: kind,
          previousKind: prev,
          timestamp: DateTime.now(),
        ),
      );
    }
  }

  @override
  void dispose() {
    disposed = true;
    unawaited(_controller.close());
  }
}

class _FakeMulticastLockBridge extends MulticastLockBridge {
  int acquireCount = 0;
  int releaseCount = 0;
  bool held = false;

  @override
  Future<bool> acquire() async {
    acquireCount++;
    held = true;
    return true;
  }

  @override
  Future<void> release() async {
    releaseCount++;
    held = false;
  }
}

class _ControllableLifecycleTransport extends DemoCompanionTransport {
  Completer<CompanionSnapshot>? nextStartup;
  Completer<PairedInstance?>? nextResumeCompleter;

  @override
  Future<CompanionSnapshot> loadInitial() {
    final pending = nextStartup;
    nextStartup = null;
    return pending?.future ?? super.loadInitial();
  }

  bool failResume = false;
  int failFirstNAttempts = 0;
  LinkQuality? overrideResumedLink;
  final List<String> callLog = <String>[];

  @override
  Future<void> suspendConnections() async {
    callLog.add('suspend');
    await super.suspendConnections();
  }

  @override
  Future<void> notifyNetworkChange() async {
    callLog.add('networkChange');
    await super.notifyNetworkChange();
  }

  @override
  Future<PairedInstance?> resumeConnection(String instanceId) async {
    callLog.add('resume:$instanceId');
    final completer = nextResumeCompleter;
    if (completer != null) {
      nextResumeCompleter = null;
      return completer.future;
    }
    if (failResume) {
      throw StateError('Host is currently unreachable.');
    }
    if (failFirstNAttempts > 0) {
      failFirstNAttempts--;
      throw StateError('Temporary network handoff failure.');
    }
    final resumed = await super.resumeConnection(instanceId);
    if (resumed != null && overrideResumedLink != null) {
      return resumed.copyWith(link: overrideResumedLink);
    }
    return resumed;
  }
}

String? _resolveHostBridgeLibrary() {
  final String fileName;
  if (Platform.isLinux) {
    fileName = 'libcaskade_companion_bridge.so';
  } else if (Platform.isMacOS) {
    fileName = 'libcaskade_companion_bridge.dylib';
  } else if (Platform.isWindows) {
    fileName = 'caskade_companion_bridge.dll';
  } else {
    return null;
  }

  for (final profile in const ['debug', 'release']) {
    final candidate = File('rust/target/$profile/$fileName');
    if (candidate.existsSync()) {
      return candidate.absolute.path;
    }
  }
  return null;
}

void main() {
  group('LinkQuality & LinkStatusBadge reconnecting state', () {
    test('LinkQuality.isReachable excludes both offline and reconnecting', () {
      expect(LinkQuality.lan.isReachable, isTrue);
      expect(LinkQuality.direct.isReachable, isTrue);
      expect(LinkQuality.relay.isReachable, isTrue);
      expect(LinkQuality.reconnecting.isReachable, isFalse);
      expect(LinkQuality.offline.isReachable, isFalse);
      expect(LinkQuality.reconnecting.label, equals('Reconnecting'));
    });

    testWidgets(
      'LinkStatusBadge renders Reconnecting with both icon and label across themes',
      (tester) async {
        final themes = <CaskadePalette>[
          for (final preset in CaskadeThemePreset.values)
            CaskadePalette.forPreset(preset),
        ];

        for (final palette in themes) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey<CaskadeThemePreset>(palette.preset),
              theme: CaskadeTheme.fromPalette(palette),
              home: const Scaffold(
                body: Center(
                  child: LinkStatusBadge(link: LinkQuality.reconnecting),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Reconnecting'), findsOneWidget);
          expect(find.byIcon(Icons.sync_rounded), findsOneWidget);

          final icon = tester.widget<Icon>(find.byIcon(Icons.sync_rounded));
          expect(icon.color, equals(palette.warning));

          final label = tester.widget<Text>(find.text('Reconnecting'));
          expect(label.style?.color, equals(palette.warning));
        }
      },
    );
  });

  group('CompanionController lifecycle suspend & resume', () {
    test(
      'paused suspends streams and releases multicast lock; resumed transitions Reconnecting -> LAN',
      () async {
        final transport = _ControllableLifecycleTransport();
        final networkMonitor = _FakeNetworkMonitorBridge();
        final multicastLock = _FakeMulticastLockBridge();
        final controller = CompanionController(
          transport: transport,
          networkMonitorBridge: networkMonitor,
          multicastLockBridge: multicastLock,
        );
        addTearDown(() {
          controller.dispose();
          networkMonitor.dispose();
          unawaited(transport.dispose());
        });

        await controller.initialize();
        await controller.activeLibrarySync;
        await controller.setDevicesTabActive(true);
        expect(multicastLock.held, isTrue);
        expect(controller.activeInstance?.link, equals(LinkQuality.lan));
        final cachedCountBeforeSuspend = controller.totalCachedGames;
        expect(cachedCountBeforeSuspend, greaterThan(0));

        // Transient inactive state must not tear down the live session.
        await controller.handleAppLifecycleState(AppLifecycleState.inactive);
        expect(transport.suspendCount, equals(0));
        expect(controller.activeInstance?.link, equals(LinkQuality.lan));
        expect(multicastLock.held, isTrue);

        // Backgrounding suspends active streams, releases multicast lock, and
        // keeps cached library intact.
        await controller.handleAppLifecycleState(AppLifecycleState.paused);
        expect(transport.suspendCount, equals(1));
        expect(controller.isBackgrounded, isTrue);
        expect(controller.connectionsSuspended, isTrue);
        expect(controller.activeInstance?.link, equals(LinkQuality.offline));
        expect(multicastLock.held, isFalse);
        expect(controller.totalCachedGames, equals(cachedCountBeforeSuspend));

        // Hold resume in flight so we can verify the honest Reconnecting state.
        final resumeCompleter = Completer<PairedInstance?>();
        transport.nextResumeCompleter = resumeCompleter;
        final resumeFuture = controller.handleAppLifecycleState(
          AppLifecycleState.resumed,
        );

        expect(controller.isBackgrounded, isFalse);
        expect(
          controller.activeInstance?.link,
          equals(LinkQuality.reconnecting),
        );
        expect(controller.activeInstance?.link.isReachable, isFalse);

        // Complete reconnect and verify LAN link + multicast lock restored.
        final recovered = controller.activeInstance!.copyWith(
          link: LinkQuality.lan,
          lastSync: DateTime.now(),
        );
        resumeCompleter.complete(recovered);
        await resumeFuture;

        expect(transport.networkChangeCount, greaterThanOrEqualTo(1));
        expect(controller.activeInstance?.link, equals(LinkQuality.lan));
        expect(multicastLock.held, isTrue);
      },
    );

    test(
      'resume transitions honestly to Offline when host stays unreachable',
      () async {
        final transport = _ControllableLifecycleTransport();
        final networkMonitor = _FakeNetworkMonitorBridge();
        final controller = CompanionController(
          transport: transport,
          networkMonitorBridge: networkMonitor,
          reconnectRetryDelay: const Duration(milliseconds: 10),
        );
        addTearDown(() {
          controller.dispose();
          networkMonitor.dispose();
          unawaited(transport.dispose());
        });

        await controller.initialize();
        await controller.handleAppLifecycleState(AppLifecycleState.paused);

        transport.failResume = true;
        await controller.handleAppLifecycleState(AppLifecycleState.resumed);

        expect(controller.activeInstance?.link, equals(LinkQuality.offline));
        expect(transport.networkChangeCount, greaterThanOrEqualTo(1));
      },
    );

    test('resume retries quickly after a transient first failure', () async {
      final transport = _ControllableLifecycleTransport();
      final networkMonitor = _FakeNetworkMonitorBridge();
      final controller = CompanionController(
        transport: transport,
        networkMonitorBridge: networkMonitor,
        reconnectRetryDelay: const Duration(milliseconds: 10),
      );
      addTearDown(() {
        controller.dispose();
        networkMonitor.dispose();
        unawaited(transport.dispose());
      });

      await controller.initialize();
      await controller.handleAppLifecycleState(AppLifecycleState.paused);

      transport.failFirstNAttempts = 1;
      await controller.handleAppLifecycleState(AppLifecycleState.resumed);

      expect(controller.activeInstance?.link, equals(LinkQuality.lan));
      expect(transport.networkChangeCount, greaterThanOrEqualTo(2));
    });

    testWidgets(
      'CaskadeApp WidgetsBindingObserver forwards paused/resumed and displays honest Reconnecting badge',
      (tester) async {
        final transport = _ControllableLifecycleTransport();
        final networkMonitor = _FakeNetworkMonitorBridge();
        addTearDown(() {
          networkMonitor.dispose();
          unawaited(transport.dispose());
        });

        await tester.pumpWidget(
          CaskadeApp(
            transport: transport,
            networkMonitorBridge: networkMonitor,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('LAN'), findsOneWidget);

        // Background the app via Flutter's real OS lifecycle state sequence:
        // resumed -> inactive -> hidden -> paused.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(transport.suspendCount, equals(1));
        expect(transport.connectionsSuspended, isTrue);

        // Resume with an in-flight reconnect to inspect the Reconnecting badge:
        // paused -> hidden -> inactive -> resumed.
        final resumeCompleter = Completer<PairedInstance?>();
        transport.nextResumeCompleter = resumeCompleter;
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();

        final badgeFinder = find.byType(LinkStatusBadge);
        expect(
          find.descendant(of: badgeFinder, matching: find.text('Reconnecting')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: badgeFinder,
            matching: find.byIcon(Icons.sync_rounded),
          ),
          findsOneWidget,
        );

        final snapshot = await transport.loadInitial();
        resumeCompleter.complete(
          snapshot.pairedInstances.first.copyWith(link: LinkQuality.lan),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(of: badgeFinder, matching: find.text('LAN')),
          findsOneWidget,
        );
        expect(find.text('Reconnecting'), findsNothing);

        // Dropping network while foregrounded surfaces honest Offline badge.
        networkMonitor.emit(
          NetworkInterfaceKind.none,
          previousKind: NetworkInterfaceKind.wifi,
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(of: badgeFinder, matching: find.text('Offline')),
          findsOneWidget,
        );
      },
    );
  });

  testWidgets('stalled startup offers retry and ignores a late snapshot', (
    tester,
  ) async {
    final startup = Completer<CompanionSnapshot>();
    final transport = _ControllableLifecycleTransport()..nextStartup = startup;
    addTearDown(transport.dispose);
    await tester.pumpWidget(CaskadeApp(transport: transport));
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Couldn’t load your devices'), findsOneWidget);
    expect(find.text('Pair with your Caskade PC'), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('LAN'), findsOneWidget);
    startup.complete(
      const CompanionSnapshot(
        pairedInstances: [],
        nearbyInstances: [],
        games: [],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('LAN'), findsOneWidget);
  });

  testWidgets('failed startup can retry into first-time pairing', (
    tester,
  ) async {
    final startup = Completer<CompanionSnapshot>();
    final transport = _ControllableLifecycleTransport()..nextStartup = startup;
    addTearDown(transport.dispose);
    await tester.pumpWidget(CaskadeApp(transport: transport));
    startup.completeError(StateError('bridge details'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t load your devices'), findsOneWidget);
    expect(find.textContaining('bridge details'), findsNothing);
    transport.nextStartup = Completer<CompanionSnapshot>()
      ..complete(
        const CompanionSnapshot(
          pairedInstances: [],
          nearbyInstances: [],
          games: [],
        ),
      );
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Pair with your Caskade PC'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('a stalled reconnect returns to Offline and can be retried', (
    tester,
  ) async {
    final transport = _ControllableLifecycleTransport();
    final monitor = _FakeNetworkMonitorBridge();
    addTearDown(transport.dispose);
    addTearDown(monitor.dispose);
    await tester.pumpWidget(
      CaskadeApp(transport: transport, networkMonitorBridge: monitor),
    );
    await tester.pumpAndSettle();
    monitor.emit(NetworkInterfaceKind.none);
    await tester.pumpAndSettle();
    expect(find.textContaining('Connect to a network'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);

    final pending = Completer<PairedInstance?>();
    transport.nextResumeCompleter = pending;
    monitor.emit(NetworkInterfaceKind.wifi);
    await tester.pumpAndSettle();
    expect(find.text('Reconnecting'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Check that Living room TV is awake'),
      findsOneWidget,
    );
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('LAN'), findsOneWidget);
    pending.complete(
      (await transport.loadInitial()).pairedInstances.first.copyWith(
        link: LinkQuality.offline,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('LAN'), findsOneWidget);
  });

  group('Network interface transitions', () {
    test(
      'wifi -> none marks Offline and suspends; none -> wifi -> cellular triggers Reconnecting + notifyNetworkChange',
      () async {
        final transport = _ControllableLifecycleTransport();
        final networkMonitor = _FakeNetworkMonitorBridge();
        final controller = CompanionController(
          transport: transport,
          networkMonitorBridge: networkMonitor,
        );
        addTearDown(() {
          controller.dispose();
          networkMonitor.dispose();
          unawaited(transport.dispose());
        });

        await controller.initialize();
        expect(controller.activeInstance?.link, equals(LinkQuality.lan));

        // Network drops completely: wifi -> none.
        networkMonitor.emit(
          NetworkInterfaceKind.none,
          previousKind: NetworkInterfaceKind.wifi,
        );
        await Future<void>.delayed(Duration.zero);

        expect(controller.activeInstance?.link, equals(LinkQuality.offline));
        expect(controller.connectionsSuspended, isTrue);
        expect(transport.suspendCount, equals(1));

        // Wi-Fi returns: none -> wifi transitions through Reconnecting -> LAN.
        final wifiCompleter = Completer<PairedInstance?>();
        transport.nextResumeCompleter = wifiCompleter;
        networkMonitor.emit(
          NetworkInterfaceKind.wifi,
          previousKind: NetworkInterfaceKind.none,
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.activeInstance?.link,
          equals(LinkQuality.reconnecting),
        );
        wifiCompleter.complete(
          controller.activeInstance!.copyWith(link: LinkQuality.lan),
        );
        await controller.activeReconnect;

        expect(controller.activeInstance?.link, equals(LinkQuality.lan));
        expect(transport.networkChangeCount, equals(1));

        // Handoff to cellular: wifi -> cellular transitions through Reconnecting -> Relay.
        final cellularCompleter = Completer<PairedInstance?>();
        transport.nextResumeCompleter = cellularCompleter;
        networkMonitor.emit(
          NetworkInterfaceKind.cellular,
          previousKind: NetworkInterfaceKind.wifi,
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          controller.activeInstance?.link,
          equals(LinkQuality.reconnecting),
        );
        cellularCompleter.complete(
          controller.activeInstance!.copyWith(link: LinkQuality.relay),
        );
        await controller.activeReconnect;

        expect(controller.activeInstance?.link, equals(LinkQuality.relay));
        expect(transport.networkChangeCount, equals(2));
      },
    );

    test(
      'MethodChannelNetworkMonitorBridge decodes native transitions cleanly',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const channel = MethodChannel(networkMonitorChannelName);
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

        final invokedMethods = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          invokedMethods.add(call.method);
          if (call.method == 'start' || call.method == 'currentInterface') {
            return 'wifi';
          }
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(channel, null);
        });

        final bridge = MethodChannelNetworkMonitorBridge(channel: channel);
        final received = <NetworkChangeEvent>[];
        final sub = bridge.changes.listen(received.add);
        addTearDown(() async {
          await sub.cancel();
          bridge.dispose();
        });

        expect(await bridge.currentInterface(), NetworkInterfaceKind.wifi);

        // Simulate native Android/iOS method callback into Dart.
        Future<void> dispatchNative(Object args) async {
          final encoded = const StandardMethodCodec().encodeMethodCall(
            MethodCall('onNetworkChanged', args),
          );
          await messenger.handlePlatformMessage(
            networkMonitorChannelName,
            encoded,
            (_) {},
          );
        }

        await dispatchNative(<String, String>{
          'kind': 'cellular',
          'previousKind': 'wifi',
        });
        await dispatchNative(<String, String>{
          'kind': 'none',
          'previousKind': 'cellular',
        });
        await dispatchNative('wiredEthernet');

        expect(received, hasLength(3));
        expect(received[0].kind, equals(NetworkInterfaceKind.cellular));
        expect(received[0].previousKind, equals(NetworkInterfaceKind.wifi));
        expect(received[1].kind, equals(NetworkInterfaceKind.none));
        expect(received[1].isConnected, isFalse);
        expect(received[2].kind, equals(NetworkInterfaceKind.ethernet));
        expect(received[2].previousKind, equals(NetworkInterfaceKind.none));
        expect(invokedMethods, contains('start'));
      },
    );
  });

  group('Live host-FFI suspend, network change, and resume over QUIC', () {
    final hostLibPath = _resolveHostBridgeLibrary();
    final runLiveFfi =
        hostLibPath != null || Platform.environment['CI'] != null;

    test(
      'suspend + notifyNetworkChange + resume restores live Purpose::Control and pushes within 3s',
      () async {
        expect(
          hostLibPath,
          isNotNull,
          reason:
              'Run `cargo +1.100.0 build --manifest-path rust/Cargo.toml` before CI=true flutter test.',
        );

        if (!CaskadeCompanionBridge.instance.initialized) {
          await CaskadeCompanionBridge.init(
            externalLibrary: ExternalLibrary.open(hostLibPath!),
          );
        }

        final host = await bridge_api.LoopbackMockHostHandle.spawn(
          initialState: const bridge_protocol.InstanceState(
            deviceName: 'Living room TV',
            activeAccount: 'Alex',
            consoleMode: true,
            runningGameId: null,
            runningGameTitle: null,
            runningSessionId: null,
            wolMacs: <String>[],
            powerCapabilities: bridge_protocol.PowerCapabilities(
              sleep: false,
              reboot: false,
              shutdown: false,
            ),
            canRequestInstall: false,
            canPairStream: false,
          ),
          games: const <bridge_protocol.CompanionGame>[],
        );

        final client = await bridge_api.CompanionClientHandle.bindLoopback(
          deviceName: 'Phone',
        );
        final networkMonitor = _FakeNetworkMonitorBridge();
        final transport = FfiCompanionTransport(client: client);
        final controller = CompanionController(
          transport: transport,
          networkMonitorBridge: networkMonitor,
        );

        try {
          await controller.initialize();
          final pairError = await controller.acceptPairingLink(
            host.pairingLink(),
          );
          expect(pairError, isNull);
          expect(controller.activeInstance?.link, equals(LinkQuality.lan));

          // Simulate locking the phone: suspend active control stream cleanly.
          await controller.handleAppLifecycleState(AppLifecycleState.paused);
          expect(controller.connectionsSuspended, isTrue);
          expect(controller.activeInstance?.link, equals(LinkQuality.offline));

          // Desktop host starts a game while the companion is locked.
          await host.pushState(
            state: const bridge_protocol.InstanceState(
              deviceName: 'Living room TV',
              activeAccount: 'Alex',
              consoleMode: true,
              runningGameId: 'hades-ii',
              runningGameTitle: 'Hades II',
              runningSessionId: 'sess-locked',
              wolMacs: <String>[],
              powerCapabilities: bridge_protocol.PowerCapabilities(
                sleep: false,
                reboot: false,
                shutdown: false,
              ),
              canRequestInstall: false,
              canPairStream: false,
            ),
          );

          // Unlock phone: must automatically restore live Purpose::Control within 3 seconds.
          final stopwatch = Stopwatch()..start();
          await controller.handleAppLifecycleState(AppLifecycleState.resumed);
          stopwatch.stop();

          expect(
            stopwatch.elapsed,
            lessThan(const Duration(seconds: 3)),
            reason:
                'Resuming Purpose::Control over LAN must recover within 3 seconds',
          );
          expect(controller.activeInstance?.link, equals(LinkQuality.lan));
          expect(controller.activeInstance?.runningGameId, equals('hades-ii'));

          // Verify unsolicited live pushes flow immediately after resume.
          final resumedPush = Completer<void>();
          void onPostResumeChange() {
            if (controller.activeInstance?.runningGameId == 'celeste' &&
                !resumedPush.isCompleted) {
              resumedPush.complete();
            }
          }

          controller.addListener(onPostResumeChange);
          await host.pushState(
            state: const bridge_protocol.InstanceState(
              deviceName: 'Living room TV',
              activeAccount: 'Sam',
              consoleMode: false,
              runningGameId: 'celeste',
              runningGameTitle: 'Celeste',
              runningSessionId: 'sess-resumed',
              wolMacs: <String>[],
              powerCapabilities: bridge_protocol.PowerCapabilities(
                sleep: false,
                reboot: false,
                shutdown: false,
              ),
              canRequestInstall: false,
              canPairStream: false,
            ),
          );
          await resumedPush.future.timeout(const Duration(seconds: 2));
          controller.removeListener(onPostResumeChange);

          expect(controller.activeInstance?.activeAccount, equals('Sam'));
          expect(controller.activeInstance?.consoleMode, isFalse);

          // Simulate network interface transition (Wi-Fi -> cellular) and
          // verify automatic reconnect + live push continuity.
          networkMonitor.emit(
            NetworkInterfaceKind.cellular,
            previousKind: NetworkInterfaceKind.wifi,
          );
          await Future<void>.delayed(Duration.zero);
          await controller.activeReconnect;
          expect(controller.activeInstance?.link, equals(LinkQuality.lan));

          final postHandoffPush = Completer<void>();
          void onPostHandoffChange() {
            if (controller.activeInstance?.runningGameId == null &&
                !postHandoffPush.isCompleted) {
              postHandoffPush.complete();
            }
          }

          controller.addListener(onPostHandoffChange);
          await host.pushState(
            state: const bridge_protocol.InstanceState(
              deviceName: 'Living room TV',
              activeAccount: 'Sam',
              consoleMode: false,
              runningGameId: null,
              runningGameTitle: null,
              runningSessionId: null,
              wolMacs: <String>[],
              powerCapabilities: bridge_protocol.PowerCapabilities(
                sleep: false,
                reboot: false,
                shutdown: false,
              ),
              canRequestInstall: false,
              canPairStream: false,
            ),
          );
          await postHandoffPush.future.timeout(const Duration(seconds: 2));
          controller.removeListener(onPostHandoffChange);
          expect(controller.activeInstance?.isPlaying, isFalse);

          // On the next startup the paired host may already be switched off.
          // Its saved identity must survive the bounded control dial.
          final pairedId = controller.activeInstance!.id;
          await host.shutdown();
          await controller.initialize();
          expect(controller.startupFailed, isFalse);
          expect(controller.activeInstance?.id, pairedId);
          expect(controller.activeInstance?.link, LinkQuality.offline);
        } finally {
          controller.dispose();
          networkMonitor.dispose();
          await transport.dispose();
          await client.shutdown();
          await host.shutdown();
        }
      },
      skip: !runLiveFfi
          ? 'Build host cdylib with `cargo +1.100.0 build --manifest-path rust/Cargo.toml` to run live QUIC FFI lifecycle test'
          : false,
    );
  });
}
