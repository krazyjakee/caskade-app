import 'dart:async';
import 'dart:io';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/bridge_generated/api.dart' as bridge_api;
import 'package:caskade_app/bridge_generated/frb_generated.dart';
import 'package:caskade_app/bridge_generated/protocol.dart' as bridge_protocol;
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/models/remote_command.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/transport/ffi_companion_transport.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  group('mapBridgeError plain-English mapping', () {
    test('maps every Rust ClientError category without leaking debug text', () {
      final cases = <Object, String>{
        Exception(
          'AnyhowException(that link does not look like a Caskade pairing link)',
        ): 'That link does not look like a Caskade pairing link. Check that you copied the whole link.',
        Exception('AnyhowException(that pairing link has expired)'):
            'That pairing link has expired. Ask Caskade to make a new one.',
        Exception(
          'AnyhowException(the Caskade instance refused the connection)',
        ): 'That Caskade instance refused the connection. You may need to pair again.',
        Exception('AnyhowException(pairing was cancelled)'):
            'Pairing was cancelled.',
        Exception(
          'AnyhowException(the connection timed out)',
        ): 'The connection timed out. Check that your PC is awake and on the same network.',
        Exception(
          'AnyhowException(the peer sent an unexpected message)',
        ): 'Received an unexpected reply from Caskade. Make sure both apps are up to date.',
        Exception(
          'AnyhowException(connection interrupted: stream closed)',
        ): 'Could not reach that Caskade instance. Check that it is running and on your network.',
        Exception(
          'AnyhowException(local storage error: vault unreadable)',
        ): 'Could not read local device credentials. Check your device security settings.',
        Exception(
          'AnyhowException(Wake-on-LAN timed out)',
        ): 'The device did not wake up in time. Check that Wake-on-LAN is enabled on the PC and that both devices are on the same network.',
        Exception(
          'AnyhowException(No Wake-on-LAN MAC address is saved for that device.)',
        ): 'No Wake-on-LAN address is saved for that device.',
        Exception(
          'AnyhowException(Companion client has already been shut down.)',
        ): 'The companion connection was closed. Try again.',
        ArgumentError(
          'Failed to load dynamic library libcaskade_companion_bridge.so',
        ): 'Could not start the Caskade network engine on this device.',
        Exception(
          'AnyhowException(some internal rust backtrace panic)',
        ): 'Could not complete that request. Check that Caskade is running and try again.',
      };

      for (final entry in cases.entries) {
        final mapped = mapBridgeError(entry.key);
        expect(mapped, equals(entry.value));
        expect(mapped, isNot(contains('AnyhowException')));
        expect(mapped, isNot(contains('ClientError')));
        expect(mapped, isNot(contains('backtrace')));
      }
    });

    test(
      'preserves CommandRefusedException verbatim while redacting tickets',
      () {
        const refusal = CommandRefusedException(
          'Admin PIN is required on Living room TV.',
        );
        expect(mapBridgeError(refusal), equals(refusal.message));

        const leaky = CommandRefusedException(
          'Refused caskade://pair?t=caskadepairsecret1234567890abcdef',
        );
        final redacted = mapBridgeError(leaky);
        expect(redacted, contains(PairingLinkParser.redactedPlaceholder));
        expect(redacted, isNot(contains('caskadepairsecret')));
      },
    );
  });

  group('CaskadeApp default transport and Demo preview gating', () {
    testWidgets(
      'CaskadeApp() defaults to FfiCompanionTransport with zero demo data and toggles Demo preview in debug mode',
      (tester) async {
        expect(kCaskadeDemoMode, isFalse);

        await tester.pumpWidget(const CaskadeApp());
        await tester.pumpAndSettle();

        // The widget harness has no bundled mobile bridge. A failed device
        // lookup should offer recovery without suggesting a new pairing.
        expect(find.text('Living room TV'), findsNothing);
        expect(find.text('Hades II'), findsNothing);
        expect(find.text('Couldn’t load your devices'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);

        // Open Appearance sheet and enable Demo preview mode.
        await tester.tap(find.byTooltip('Appearance…'));
        await tester.pumpAndSettle();

        final demoSwitch = find.widgetWithText(
          SwitchListTile,
          'Demo preview mode',
        );
        await tester.scrollUntilVisible(
          demoSwitch,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expect(demoSwitch, findsOneWidget);

        await tester.tap(demoSwitch);
        await tester.pumpAndSettle();

        // Close Appearance sheet and verify demo household fixtures appear.
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        expect(find.text('Living room TV'), findsWidgets);
        expect(find.text('NOW PLAYING'), findsOneWidget);
        expect(find.text('Hades II'), findsWidgets);
        expect(find.text('Demo'), findsOneWidget);

        // Switch Demo preview mode back off -> returns to live mode cleanly.
        await tester.tap(find.byTooltip('Appearance…'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          demoSwitch,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(demoSwitch);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        expect(find.text('Living room TV'), findsNothing);
        expect(find.text('Couldn’t load your devices'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
      },
    );

    testWidgets(
      'CaskadeApp(transport: DemoCompanionTransport()) uses demo mode and hides preview switch',
      (tester) async {
        await tester.pumpWidget(
          CaskadeApp(transport: DemoCompanionTransport()),
        );
        await tester.pumpAndSettle();

        expect(find.text('Living room TV'), findsWidgets);
        expect(find.text('NOW PLAYING'), findsOneWidget);

        await tester.tap(find.byTooltip('Appearance…'));
        await tester.pumpAndSettle();
        expect(find.text('Demo preview mode'), findsNothing);
      },
    );
  });

  group('CompanionController live CompanionEvent::State push stream', () {
    testWidgets(
      'updates activeInstance and Home Now Playing hero immediately when GameStarted, GameExited, AccountChanged, and consoleMode pushes arrive without polling',
      (tester) async {
        final transport = DemoCompanionTransport();
        addTearDown(transport.dispose);

        await tester.pumpWidget(CaskadeApp(transport: transport));
        await tester.pumpAndSettle();

        expect(find.text('NOW PLAYING'), findsOneWidget);
        expect(find.text('Hades II'), findsWidgets);
        expect(find.textContaining('Signed in as Alex'), findsOneWidget);

        // 1. Desktop switches to Celeste (GameStarted push) + switches account to Sam.
        transport.simulateStatePush(
          const InstanceStatePush(
            instanceId: 'demo-living-room-tv',
            deviceName: 'Living room TV',
            activeAccount: 'Sam',
            consoleMode: false,
            runningGameId: 'celeste',
            runningGameTitle: 'Celeste',
            runningSessionId: 'sess-celeste',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('NOW PLAYING'), findsOneWidget);
        expect(find.text('Celeste'), findsWidgets);
        expect(find.textContaining('Signed in as Sam'), findsOneWidget);
        expect(
          find.text('Desktop window layout active on Living room TV'),
          findsOneWidget,
        );

        // 2. Desktop launches an uncached game -> synthesized fallback hero renders immediately.
        transport.simulateStatePush(
          const InstanceStatePush(
            instanceId: 'demo-living-room-tv',
            deviceName: 'Living room TV',
            activeAccount: 'Sam',
            consoleMode: true,
            runningGameId: 'silksong',
            runningGameTitle: 'Hollow Knight: Silksong',
            runningSessionId: 'sess-silksong',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('NOW PLAYING'), findsOneWidget);
        expect(find.text('Hollow Knight: Silksong'), findsOneWidget);

        // 3. Desktop exits game (GameExited push) -> Now Playing clears to Continue Playing immediately.
        transport.simulateStatePush(
          const InstanceStatePush(
            instanceId: 'demo-living-room-tv',
            deviceName: 'Living room TV',
            activeAccount: 'Sam',
            consoleMode: true,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('NOW PLAYING'), findsNothing);
        expect(find.text('CONTINUE PLAYING'), findsOneWidget);
      },
    );
  });

  final libraryPath = _resolveHostBridgeLibrary();
  final runningInCi = Platform.environment['CI'] == 'true';

  if (libraryPath == null && runningInCi) {
    test('host Rust bridge library is built in CI for live FFI tests', () {
      fail(
        'Host Rust bridge library was not found under rust/target/{debug,release}/. '
        'Run `cargo build --manifest-path rust/Cargo.toml` before `flutter test`.',
      );
    });
    return;
  }

  final skipReason = libraryPath == null
      ? 'Host Rust bridge library not built; run '
            '`cargo build --manifest-path rust/Cargo.toml` to enable live FFI tests.'
      : null;

  group('Live FfiCompanionTransport end-to-end over loopback QUIC', skip: skipReason, () {
    setUpAll(() async {
      if (!CaskadeCompanionBridge.instance.initialized) {
        await CaskadeCompanionBridge.init(
          externalLibrary: ExternalLibrary.open(libraryPath!),
        );
      }
    });

    tearDownAll(() {
      if (CaskadeCompanionBridge.instance.initialized) {
        CaskadeCompanionBridge.dispose();
      }
    });

    test(
      'pairs, executes every remote command, maps refusals verbatim, and streams live State pushes into CompanionController in < 500ms with zero polling',
      () async {
        final host = await bridge_api.LoopbackMockHostHandle.spawn(
          initialState: const bridge_protocol.InstanceState(
            deviceName: 'Living room TV',
            activeAccount: 'Alex',
            consoleMode: true,
            wolMacs: <String>['A4-BB-6D-12-34-56'],
            powerCapabilities: bridge_protocol.PowerCapabilities(
              sleep: true,
              reboot: true,
              shutdown: false,
            ),
            canRequestInstall: false,
            canPairStream: false,
          ),
          games: <bridge_protocol.CompanionGame>[
            bridge_protocol.CompanionGame(
              id: 'hades-ii',
              title: 'Hades II',
              platform: 'PC',
              source: 'Steam',
              status: bridge_protocol.CompanionGameStatus.installed,
              playtimeMs: BigInt.from(3600000),
              favorite: false,
              releaseDate: '2025-05-06',
              genres: const <String>['Roguelike', 'Action'],
              description: 'Battle beyond the Underworld.',
            ),
            bridge_protocol.CompanionGame(
              id: 'celeste',
              title: 'Celeste',
              platform: 'PC',
              source: 'GOG',
              status: bridge_protocol.CompanionGameStatus.installed,
              playtimeMs: BigInt.from(1800000),
              favorite: true,
              releaseDate: '2018-01-25',
              genres: const <String>['Platformer'],
              description: 'Climb Celeste Mountain.',
            ),
          ],
        );
        final client = await bridge_api.CompanionClientHandle.bindLoopback(
          deviceName: 'Companion Phone',
        );
        final transport = FfiCompanionTransport(client: client);
        final controller = CompanionController(transport: transport);

        addTearDown(() async {
          controller.dispose();
          await transport.dispose();
          await client.shutdown();
          await host.shutdown();
        });

        // 1. Clean startup has zero demo data.
        await controller.initialize();
        expect(controller.isDemoMode, isFalse);
        expect(controller.pairedInstances, isEmpty);
        expect(controller.activeInstance, isNull);

        // 2. Pair via real caskade://pair link over loopback QUIC.
        final pairError = await controller.acceptPairingLink(
          host.pairingLink(),
        );
        expect(pairError, isNull);
        await controller.activeLibrarySync;

        final hostId = host.endpointId();
        expect(controller.pairedInstances, hasLength(1));
        expect(controller.activeInstance?.id, equals(hostId));
        expect(controller.activeInstance?.name, equals('Living room TV'));
        expect(controller.activeInstance?.activeAccount, equals('Alex'));
        expect(controller.activeInstance?.consoleMode, isTrue);
        expect(controller.activeInstance?.link, equals(LinkQuality.lan));
        expect(
          controller.activeInstance?.wakeMacs,
          equals(const <String>['a4:bb:6d:12:34:56']),
        );
        expect(controller.activeInstance?.wakeMacsAutoDiscovered, isTrue);
        expect(
          controller.activeInstance?.powerCapabilities,
          equals(const HostPowerCapabilities(sleep: true, reboot: true)),
        );
        expect(controller.totalCachedGames, equals(2));

        // 3. Exercise selectInstance, listGamesPage, launchGame, stopGame,
        //    toggleFavourite, setConsoleMode, sendPadAction, openView, syncNow.
        await controller.selectInstance(hostId);
        await controller.activeLibrarySync;

        final page = await transport.listGamesPage(hostId, offset: 0, limit: 1);
        expect(page.total, equals(2));
        expect(page.games, hasLength(1));
        expect(page.games.first.id, equals('hades-ii'));

        expect(await controller.launchGame('hades-ii'), isTrue);
        expect(controller.activeInstance?.runningGameId, equals('hades-ii'));
        expect(controller.activeInstance?.runningGameTitle, equals('Hades II'));

        expect(await controller.stopRunningGame(), isTrue);
        expect(controller.activeInstance?.runningGameId, isNull);

        await controller.toggleFavourite('hades-ii');
        expect(controller.gameById('hades-ii')?.favourite, isTrue);

        await controller.setConsoleMode(false);
        expect(controller.activeInstance?.consoleMode, isFalse);

        await controller.sendPadAction(PadAction.guide);
        await controller.openView(RemoteView.library);
        await controller.syncNow(hostId);
        await controller.activeLibrarySync;

        // 4. Verify host CommandResult refusal surfaces verbatim without Rust debug prefixes.
        const refusalMessage =
            'Admin PIN is required on Living room TV before starting Hades II.';
        await host.setNextRefusal(message: refusalMessage);
        final launchedRefused = await controller.launchGame('hades-ii');
        expect(launchedRefused, isFalse);
        expect(controller.errorMessage, equals(refusalMessage));
        controller.clearError();

        // 5. Issue #8 acceptance criterion: live unsolicited CompanionEvent::State push
        //    updates CompanionController.activeInstance in < 500 ms with ZERO polling!
        final startedCompleter = Completer<void>();
        void waitForCeleste() {
          if (controller.activeInstance?.runningGameId == 'celeste' &&
              !startedCompleter.isCompleted) {
            startedCompleter.complete();
          }
        }

        controller.addListener(waitForCeleste);
        final stopwatch = Stopwatch()..start();
        await host.pushState(
          state: const bridge_protocol.InstanceState(
            deviceName: 'Living room TV',
            activeAccount: 'Sam',
            consoleMode: true,
            runningGameId: 'celeste',
            runningGameTitle: 'Celeste',
            runningSessionId: 'sess-live-1',
            wolMacs: <String>['A4-BB-6D-12-34-56'],
            powerCapabilities: bridge_protocol.PowerCapabilities(
              sleep: true,
              reboot: true,
              shutdown: false,
            ),
            canRequestInstall: false,
            canPairStream: false,
          ),
        );
        await startedCompleter.future.timeout(
          const Duration(milliseconds: 500),
        );
        stopwatch.stop();
        controller.removeListener(waitForCeleste);

        expect(stopwatch.elapsedMilliseconds, lessThan(500));
        expect(controller.activeInstance?.runningGameId, equals('celeste'));
        expect(controller.activeInstance?.runningGameTitle, equals('Celeste'));
        expect(controller.activeInstance?.activeAccount, equals('Sam'));
        expect(controller.activeInstance?.consoleMode, isTrue);

        // Push GameExited -> clears Now Playing in < 500 ms.
        final exitedCompleter = Completer<void>();
        void waitForExit() {
          if (controller.activeInstance?.runningGameId == null &&
              !exitedCompleter.isCompleted) {
            exitedCompleter.complete();
          }
        }

        controller.addListener(waitForExit);
        final exitWatch = Stopwatch()..start();
        await host.pushState(
          state: const bridge_protocol.InstanceState(
            deviceName: 'Living room TV',
            activeAccount: 'Sam',
            consoleMode: true,
            wolMacs: <String>['A4-BB-6D-12-34-56'],
            powerCapabilities: bridge_protocol.PowerCapabilities(
              sleep: true,
              reboot: true,
              shutdown: false,
            ),
            canRequestInstall: false,
            canPairStream: false,
          ),
        );
        await exitedCompleter.future.timeout(const Duration(milliseconds: 500));
        exitWatch.stop();
        controller.removeListener(waitForExit);
        expect(exitWatch.elapsedMilliseconds, lessThan(500));
        expect(controller.activeInstance?.runningGameId, isNull);

        // Confirm wire commands were actually received by the Rust host.
        expect(
          await controller.sendPowerAction(hostId, HostPowerAction.sleep),
          isTrue,
        );
        expect(controller.activeInstance?.link, equals(LinkQuality.offline));

        final recorded = await host.recordedCommands();
        expect(recorded, contains('{"type":"padAction","action":"guide"}'));
        expect(recorded, contains('{"type":"openView","route":"/library"}'));
        expect(recorded, contains('{"type":"syncNow"}'));
        expect(recorded, contains('{"type":"setConsoleMode","enabled":false}'));
        expect(recorded, contains('{"type":"powerAction","action":"sleep"}'));

        // 6. Forget removes peer locally and notifies host over Purpose::Forget.
        await controller.forgetInstance(hostId);
        expect(controller.pairedInstances, isEmpty);
        expect(controller.activeInstance, isNull);
        expect(await client.pairedPeerIds(), isEmpty);
      },
    );
  });
}
