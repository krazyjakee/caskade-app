import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/models/remote_command.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/transport/ffi_companion_transport.dart';
import 'package:flutter_test/flutter_test.dart';

class _OfflineThenOnlinePairingTransport extends DemoCompanionTransport {
  int resumeCalls = 0;

  @override
  Future<PairedInstance> acceptPairingLink(String rawLink) async {
    final paired = await super.acceptPairingLink(rawLink);
    return paired.copyWith(link: LinkQuality.offline);
  }

  @override
  Future<PairedInstance> confirmCodePairing(String deviceId) async {
    final paired = await super.confirmCodePairing(deviceId);
    return paired.copyWith(link: LinkQuality.offline);
  }

  @override
  Future<PairedInstance?> resumeConnection(String instanceId) async {
    resumeCalls++;
    final resumed = await super.resumeConnection(instanceId);
    return resumed?.copyWith(link: LinkQuality.lan);
  }
}

class _RePairSameIdTransport extends _OfflineThenOnlinePairingTransport {
  PairedInstance? _lastPaired;

  @override
  Future<PairedInstance> acceptPairingLink(String rawLink) async {
    final existing = _lastPaired;
    if (existing != null) {
      return existing.copyWith(link: LinkQuality.offline);
    }
    final paired = await super.acceptPairingLink(rawLink);
    _lastPaired = paired;
    return paired;
  }
}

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
      'automatically reconnects and syncs when a newly paired device starts offline',
      () async {
        final transport = _RePairSameIdTransport();
        final controller = CompanionController(
          transport: transport,
          reconnectRetryDelay: const Duration(milliseconds: 5),
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        final err = await controller.acceptPairingLink(
          'caskade://pair?t=caskadepairabcdefghijklmnopqrstuvwxyz234567',
        );
        expect(err, isNull);
        await controller.activeReconnect;
        await controller.activeLibrarySync;

        expect(transport.resumeCalls, greaterThanOrEqualTo(1));
        expect(controller.activeInstance?.name, 'Studio Laptop');
        expect(controller.activeInstance?.link, LinkQuality.lan);
        expect(controller.totalCachedGames, greaterThan(0));

        // Re-pairing the same instance updates it in place without duplicating.
        final countBefore = controller.pairedInstances.length;
        final secondErr = await controller.acceptPairingLink(
          'caskade://pair?t=caskadepairabcdefghijklmnopqrstuvwxyz234567',
        );
        expect(secondErr, isNull);
        await controller.activeReconnect;
        expect(controller.pairedInstances.length, equals(countBefore));
        expect(controller.activeInstance?.link, LinkQuality.lan);
      },
    );

    test(
      'automatically reconnects when nearby code pairing starts offline',
      () async {
        final transport = _RePairSameIdTransport();
        final controller = CompanionController(
          transport: transport,
          reconnectRetryDelay: const Duration(milliseconds: 5),
        );
        addTearDown(controller.dispose);
        await controller.initialize();

        final session = await controller.startCodePairing('demo-steam-deck');
        expect(session, isNotNull);
        final ok = await controller.confirmCodePairing();
        expect(ok, isTrue);
        await controller.activeReconnect;
        await controller.activeLibrarySync;

        expect(controller.activeInstance?.id, 'demo-steam-deck');
        expect(controller.activeInstance?.link, LinkQuality.lan);
      },
    );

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
