import 'dart:io';

import 'package:caskade_app/bridge_generated/protocol.dart' as bridge_protocol;
import 'package:caskade_app/data/library_cache.dart';
import 'package:caskade_app/l10n/l10n.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/models/stream_handoff.dart';
import 'package:caskade_app/platform/moonlight_bridge.dart';
import 'package:caskade_app/screens/game_detail_screen.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/transport/ffi_companion_transport.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';

/// A Moonlight that records what it was asked to do.
class _FakeMoonlight extends MoonlightBridge {
  _FakeMoonlight({required this.canOpenMoonlight, this.installed});

  @override
  final bool canOpenMoonlight;
  final bool? installed;
  final List<(String hostId, String appName)> started = [];
  int storeOpens = 0;
  int appOpens = 0;
  bool opens = true;

  @override
  Future<bool?> isInstalled() async => installed;

  @override
  Future<bool> startGame({
    required String hostId,
    required String appName,
  }) async {
    started.add((hostId, appName));
    return opens;
  }

  @override
  Future<bool> openApp() async {
    appOpens += 1;
    return opens;
  }

  @override
  Future<bool> openStore() async {
    storeOpens += 1;
    return opens;
  }
}

Future<(CompanionController, DemoCompanionTransport)> _controller(
  WidgetTester tester,
) async {
  final transport = DemoCompanionTransport();
  final controller = CompanionController(transport: transport);
  await controller.initialize();
  addTearDown(controller.dispose);
  return (controller, transport);
}

Future<void> _pumpGame(
  WidgetTester tester,
  CompanionController controller,
  MoonlightBridge moonlight,
  String gameId,
) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: caskadeLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: CaskadeTheme.nexus(),
      home: GameDetailScreen(
        controller: controller,
        gameId: gameId,
        moonlight: moonlight,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Streaming to this phone', () {
    testWidgets(
      'Stream opens the game in an installed Moonlight by the host id and app name',
      (tester) async {
        final (controller, _) = await _controller(tester);
        final moonlight = _FakeMoonlight(
          canOpenMoonlight: true,
          installed: true,
        );
        await _pumpGame(tester, controller, moonlight, 'celeste');

        expect(find.text('Set up streaming…'), findsOneWidget);
        await tester.tap(find.text('Stream to this phone'));
        await tester.pumpAndSettle();

        expect(moonlight.started, [(demoStreamHostId, 'Celeste')]);
        expect(find.byType(BottomSheet), findsNothing);
      },
    );

    testWidgets('a Moonlight that won\'t open says so', (tester) async {
      final (controller, _) = await _controller(tester);
      final moonlight = _FakeMoonlight(canOpenMoonlight: true, installed: true)
        ..opens = false;
      await _pumpGame(tester, controller, moonlight, 'celeste');

      await tester.tap(find.text('Stream to this phone'));
      await tester.pumpAndSettle();
      expect(find.text('Couldn\'t open Moonlight. Is it installed?'), findsOne);
    });

    testWidgets(
      'without Moonlight, Stream shows the steps, starting with getting it',
      (tester) async {
        final (controller, _) = await _controller(tester);
        final moonlight = _FakeMoonlight(
          canOpenMoonlight: true,
          installed: false,
        );
        await _pumpGame(tester, controller, moonlight, 'celeste');

        await tester.tap(find.text('Stream to this phone'));
        await tester.pumpAndSettle();

        expect(moonlight.started, isEmpty);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.text('Get Moonlight, the free streaming app.'), findsOne);
        await tester.tap(find.text('Get Moonlight'));
        await tester.pumpAndSettle();
        expect(moonlight.storeOpens, 1);

        await tester.tap(find.text('Open Moonlight'));
        await tester.pumpAndSettle();
        expect(moonlight.appOpens, 1);
        expect(find.text('Then press Stream to play.'), findsOne);
      },
    );

    testWidgets(
      'on iOS the steps say to choose the game in Moonlight, with no shortcut',
      (tester) async {
        final (controller, _) = await _controller(tester);
        final moonlight = _FakeMoonlight(canOpenMoonlight: false);
        await _pumpGame(tester, controller, moonlight, 'hollow-knight');

        expect(find.text('Set up streaming…'), findsNothing);
        await tester.tap(find.text('Stream to this phone'));
        await tester.pumpAndSettle();

        expect(
          find.text(
            'On iPhone and iPad, Caskade can\'t open Moonlight for you yet.',
          ),
          findsOne,
        );
        expect(find.text('Open Moonlight'), findsNothing);
        expect(find.text('Then choose Hollow Knight in Moonlight.'), findsOne);
        expect(find.widgetWithText(FilledButton, 'Stream'), findsNothing);
      },
    );

    testWidgets(
      'the code Moonlight shows is relayed to the host, and refusals are explained',
      (tester) async {
        final (controller, transport) = await _controller(tester);
        final moonlight = _FakeMoonlight(
          canOpenMoonlight: true,
          installed: true,
        );
        await _pumpGame(tester, controller, moonlight, 'celeste');
        await tester.tap(find.text('Set up streaming…'));
        await tester.pumpAndSettle();
        expect(find.text('Moonlight is installed.'), findsOne);

        final field = find.widgetWithText(TextField, 'Code from Moonlight');
        final pair = find.widgetWithText(FilledButton, 'Pair');

        await tester.enterText(field, '12');
        await tester.tap(pair);
        await tester.pumpAndSettle();
        expect(find.text('The code is four digits.'), findsOne);

        transport.nextStreamPairRefusal = StreamPairRefusalCode.noPairRequest;
        await tester.enterText(field, '4821');
        await tester.tap(pair);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Living room TV isn\'t waiting for a code. Choose Living room TV in Moonlight first.',
          ),
          findsOne,
        );

        await tester.tap(pair);
        await tester.pumpAndSettle();
        expect(transport.sentStreamCodes, [('demo-living-room-tv', '4821')]);
        expect(find.text('Moonlight is paired with Living room TV.'), findsOne);

        await tester.tap(find.widgetWithText(FilledButton, 'Stream'));
        await tester.pumpAndSettle();
        expect(moonlight.started, [(demoStreamHostId, 'Celeste')]);
      },
    );

    testWidgets(
      'an account that can\'t pair is told to enter the code on the computer',
      (tester) async {
        final (controller, transport) = await _controller(tester);
        final tv = controller.activeInstance!;
        transport.simulateStatePush(
          InstanceStatePush(
            instanceId: tv.id,
            deviceName: tv.name,
            consoleMode: tv.consoleMode,
            activeAccount: tv.activeAccount,
            runningGameId: tv.runningGameId,
            runningGameTitle: tv.runningGameTitle,
            wolMacs: tv.wakeMacs,
            powerCapabilities: tv.powerCapabilities,
            canRequestInstall: tv.canRequestInstall,
            streamHostId: tv.streamHostId,
          ),
        );
        final moonlight = _FakeMoonlight(
          canOpenMoonlight: true,
          installed: true,
        );
        await _pumpGame(tester, controller, moonlight, 'celeste');
        expect(controller.activeInstance!.canPairStream, isFalse);

        await tester.tap(find.text('Set up streaming…'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Moonlight shows a four-digit code. Enter it on Living room TV in Settings → Streaming.',
          ),
          findsOne,
        );
        expect(find.byType(TextField), findsNothing);
      },
    );

    testWidgets(
      'games the host doesn\'t offer, and hosts that don\'t stream, show no Stream button',
      (tester) async {
        final (controller, transport) = await _controller(tester);
        final moonlight = _FakeMoonlight(
          canOpenMoonlight: true,
          installed: true,
        );
        await _pumpGame(tester, controller, moonlight, 'disco-elysium');
        expect(find.text('Stream to this phone'), findsNothing);

        final tv = controller.activeInstance!;
        transport.simulateStatePush(
          InstanceStatePush(
            instanceId: tv.id,
            deviceName: tv.name,
            consoleMode: tv.consoleMode,
            activeAccount: tv.activeAccount,
            runningGameId: tv.runningGameId,
            runningGameTitle: tv.runningGameTitle,
            wolMacs: tv.wakeMacs,
            powerCapabilities: tv.powerCapabilities,
            canRequestInstall: tv.canRequestInstall,
          ),
        );
        await _pumpGame(tester, controller, moonlight, 'celeste');
        expect(controller.activeInstance!.hostsStreams, isFalse);
        expect(find.text('Stream to this phone'), findsNothing);
      },
    );

    testWidgets('the steps read in Swedish', (tester) async {
      final (controller, _) = await _controller(tester);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('sv'),
          localizationsDelegates: caskadeLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: CaskadeTheme.nexus(),
          home: GameDetailScreen(
            controller: controller,
            gameId: 'celeste',
            moonlight: _FakeMoonlight(canOpenMoonlight: true, installed: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfigurera streaming…'));
      await tester.pumpAndSettle();
      expect(find.text('Öppna Moonlight och välj Living room TV.'), findsOne);
    });
  });

  group('PairStream replies from the Rust bridge', () {
    test('map refusal codes', () {
      mapStreamPairReply(
        const bridge_protocol.CompanionEvent.commandResult(ok: true),
      );
      for (final code in StreamPairRefusalCode.values) {
        expect(
          () => mapStreamPairReply(
            bridge_protocol.CompanionEvent.commandResult(
              ok: false,
              message: 'No.',
              code: code.wireName,
            ),
          ),
          throwsA(
            isA<StreamPairingRefusedException>()
                .having((e) => e.code, 'code', code)
                .having((e) => e.message, 'message', 'No.'),
          ),
        );
      }
    });

    test('pairing codes are four digits', () {
      for (final good in ['0000', '4821', ' 1234 ']) {
        expect(isStreamPairingCode(good), isTrue, reason: good);
      }
      for (final bad in ['', '123', '12345', '12a4', '１２３４']) {
        expect(isStreamPairingCode(bad), isFalse, reason: bad);
      }
    });
  });

  group('The Moonlight method channel', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel(moonlightChannelName);

    test(
      'passes the host id and app name, and reads failures as false',
      () async {
        final calls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calls.add(call);
              if (call.method == 'openStore') {
                throw PlatformException(code: 'nope');
              }
              return true;
            });
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null),
        );
        const bridge = MethodChannelMoonlightBridge(canOpenMoonlight: true);
        expect(
          await bridge.startGame(hostId: demoStreamHostId, appName: 'Celeste'),
          isTrue,
        );
        expect(calls.single.method, 'startGame');
        expect(calls.single.arguments, {
          'hostId': demoStreamHostId,
          'appName': 'Celeste',
        });
        expect(await bridge.openStore(), isFalse);
        expect(await bridge.isInstalled(), isTrue);
      },
    );

    test('a platform without the channel reads as not opened', () async {
      const bridge = MethodChannelMoonlightBridge(canOpenMoonlight: false);
      expect(await bridge.openApp(), isFalse);
      expect(await bridge.isInstalled(), isNull);
    });
  });

  group('The library cache', () {
    test('keeps each game\'s stream app, and adds it to older caches', () {
      final dir = Directory.systemTemp.createTempSync('stream_app_cache');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/library_cache.sqlite3';

      // A cache from before stream apps.
      final old = sqlite3.open(path);
      old.execute('''
        CREATE TABLE games (
          instance_id TEXT NOT NULL,
          id TEXT NOT NULL,
          title TEXT NOT NULL,
          platform TEXT NOT NULL,
          source TEXT NOT NULL,
          status TEXT NOT NULL,
          playtime_ms INTEGER NOT NULL,
          favourite INTEGER NOT NULL,
          accent_seed INTEGER NOT NULL,
          last_played_ms INTEGER,
          release_year INTEGER,
          genres_json TEXT NOT NULL,
          genres_text TEXT NOT NULL,
          summary TEXT NOT NULL,
          sync_generation INTEGER NOT NULL,
          PRIMARY KEY (instance_id, id)
        );
      ''');
      old.execute(
        "INSERT INTO games VALUES ('tv', 'old', 'Old Game', 'PC', 'Steam', "
        "'installed', 0, 0, 0, NULL, NULL, '[]', '', '', 1);",
      );
      old.close();

      final cache = LibraryCache.openFile(path);
      addTearDown(cache.close);
      expect(cache.getGameById('tv', 'old')?.streamApp, isNull);

      const streamed = GameSummary(
        id: 'celeste',
        title: 'Celeste',
        platform: 'PC',
        source: 'GOG',
        status: GameStatus.installed,
        playtime: Duration.zero,
        favourite: false,
        accentSeed: 1,
        streamApp: 'Celeste',
      );
      cache.upsertPagesInTransaction(
        instanceId: 'tv',
        pages: [
          [streamed],
        ],
        generation: cache.nextSyncGeneration('tv'),
      );
      expect(cache.getGameById('tv', 'celeste')?.streamApp, 'Celeste');
    });
  });
}
