import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/models/remote_command.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/transport/ffi_companion_transport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PairingLinkParser', () {
    test('accepts valid caskade://pair URLs and bare tickets', () {
      const bare = 'caskadepairabcdefghijklmnopqrstuvwxyz234567';
      expect(PairingLinkParser.looksValid('caskade://pair?t=$bare'), isTrue);
      expect(PairingLinkParser.looksValid('  $bare\n'), isTrue);
      expect(
        PairingLinkParser.looksValid('CASKADE://PAIR?T=${bare.toUpperCase()}'),
        isTrue,
      );
    });

    test('rejects invalid text and non-base32 payloads', () {
      for (final invalid in [
        '',
        'hello',
        'caskade://pair?t=',
        'caskade://pair?t=caskadepairshort',
        'caskade://pair?t=caskadepair0189invalidchars1234',
        'https://example.com',
      ]) {
        expect(PairingLinkParser.looksValid(invalid), isFalse, reason: invalid);
      }
    });
  });

  group('GameSummary.formattedPlaytime', () {
    GameSummary makeGame(Duration playtime) => GameSummary(
      id: 'g',
      title: 'Test',
      platform: 'PC',
      source: 'Steam',
      status: GameStatus.installed,
      playtime: playtime,
      favourite: false,
      accentSeed: 0,
    );

    test('formats durations cleanly', () {
      expect(makeGame(Duration.zero).formattedPlaytime, 'Never played');
      expect(makeGame(const Duration(minutes: 45)).formattedPlaytime, '45 min');
      expect(
        makeGame(const Duration(hours: 3, minutes: 20)).formattedPlaytime,
        '3h 20m',
      );
      expect(
        makeGame(const Duration(hours: 18, minutes: 40)).formattedPlaytime,
        '18h',
      );
    });
  });

  group('CompanionController', () {
    test(
      'loads demo household, launches and stops games, and toggles mode',
      () async {
        final controller = CompanionController(
          transport: DemoCompanionTransport(),
        );
        await controller.initialize();

        expect(controller.isLoading, isFalse);
        expect(controller.activeInstance?.name, 'Living room TV');
        expect(controller.runningGame?.id, 'hades-ii');

        await controller.stopRunningGame();
        expect(controller.runningGame, isNull);

        final launched = await controller.launchGame('celeste');
        expect(launched, isTrue);
        expect(controller.runningGame?.id, 'celeste');

        await controller.setConsoleMode(false);
        expect(controller.activeInstance?.consoleMode, isFalse);

        await controller.sendPadAction(PadAction.guide);
        expect(controller.lastRemoteAction, contains('Guide'));
      },
    );

    test('wakes offline instance and pairs via link', () async {
      final controller = CompanionController(
        transport: DemoCompanionTransport(),
      );
      await controller.initialize();

      await controller.selectInstance('demo-den-pc');
      expect(controller.activeInstance?.link, LinkQuality.offline);

      final offlineLaunch = await controller.launchGame('celeste');
      expect(offlineLaunch, isFalse);
      expect(controller.errorMessage, isNotNull);

      await controller.wakeInstance('demo-den-pc');
      expect(controller.activeInstance?.link, LinkQuality.lan);

      final err = await controller.acceptPairingLink(
        'caskade://pair?t=caskadepairabcdefghijklmnopqrstuvwxyz234567',
      );
      expect(err, isNull);
      expect(controller.activeInstance?.name, 'Studio Laptop');
    });

    test(
      'FfiCompanionTransport reports missing native bridge in plain English',
      () async {
        final ffi = FfiCompanionTransport(
          clientFactory: () => Future<Never>.error(
            ArgumentError('Failed to load dynamic library'),
          ),
        );
        addTearDown(ffi.dispose);
        expect(ffi.isDemoMode, isFalse);
        await expectLater(
          ffi.loadInitial,
          throwsA(
            isA<StateError>().having(
              (error) => error.message,
              'message',
              'Could not start the Caskade network engine on this device.',
            ),
          ),
        );
      },
    );
  });
}
