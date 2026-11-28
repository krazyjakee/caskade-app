import 'dart:io';

import 'package:caskade_app/bridge_generated/api.dart';
import 'package:caskade_app/bridge_generated/frb_generated.dart';
import 'package:caskade_app/bridge_generated/protocol.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:flutter_test/flutter_test.dart';

/// Deterministic golden `caskade://pair` vectors matching `rust/src/api.rs`.
const _validPairingLink =
    'caskade://pair?t=caskadepairadveu3dd4kofecv66vihwezoyx4zkr3wv27l464siipou2iui3jcyaibab7qaaabqqqascijbeeqscijbeeqscijbeeqscijbeeqscijbeeqscijbeeqscmav2m2idy';
const _expectedEndpointId =
    'ea4a6c63e29c520abef5507b132ec5f9954776aebebe7b92421eea691446d22c';
const _expiredPairingLink =
    'caskade://pair?t=caskadepairadveu3dd4kofecv66vihwezoyx4zkr3wv27l464siipou2iui3jcyaibab7qaaabqqqascijbeeqscijbeeqscijbeeqscijbeeqscijbeeqscijbeeqscib';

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
  final libraryPath = _resolveHostBridgeLibrary();
  final runningInCi = Platform.environment['CI'] == 'true';

  if (libraryPath == null && runningInCi) {
    test('host Rust bridge library is built in CI', () {
      fail(
        'Host Rust bridge library was not found under rust/target/{debug,release}/. '
        'Run `cargo build --manifest-path rust/Cargo.toml` before `flutter test`.',
      );
    });
    return;
  }

  final skipReason = libraryPath == null
      ? 'Host Rust bridge library not built; run '
            '`cargo build --manifest-path rust/Cargo.toml` to enable FFI tests.'
      : null;

  group('Rust FFI bridge round-trip', skip: skipReason, () {
    setUpAll(() async {
      await CaskadeCompanionBridge.init(
        externalLibrary: ExternalLibrary.open(libraryPath!),
      );
    });

    tearDownAll(() {
      CaskadeCompanionBridge.dispose();
    });

    test(
      'inspectPairingLink decodes valid links and rejects invalid ones',
      () async {
        final endpointId = await inspectPairingLink(rawLink: _validPairingLink);
        expect(endpointId, equals(_expectedEndpointId));

        await expectLater(
          () => inspectPairingLink(rawLink: _expiredPairingLink),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains(
                'That pairing link has expired. Ask Caskade to make a new one.',
              ),
            ),
          ),
        );

        await expectLater(
          () => inspectPairingLink(rawLink: 'not-a-caskade-link'),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('That link does not look like a Caskade pairing link.'),
            ),
          ),
        );
      },
    );

    test(
      'encodeCommandJson round-trips sealed CompanionCommand variants',
      () async {
        final padJson = await encodeCommandJson(
          command: const CompanionCommand.padAction(action: 'guide'),
        );
        expect(padJson, equals('{"type":"padAction","action":"guide"}'));

        final listJson = await encodeCommandJson(
          command: const CompanionCommand.listGames(offset: 0, limit: 50),
        );
        expect(listJson, equals('{"type":"listGames","offset":0,"limit":50}'));

        final favJson = await encodeCommandJson(
          command: const CompanionCommand.toggleFavourite(gameId: 'hades-ii'),
        );
        expect(
          favJson,
          equals('{"type":"toggleFavourite","gameId":"hades-ii"}'),
        );

        final stopJson = await encodeCommandJson(
          command: const CompanionCommand.stopGame(),
        );
        expect(stopJson, equals('{"type":"stopGame"}'));
      },
    );

    test('emptyState returns an InstanceState DTO from Rust', () async {
      final state = await emptyState(deviceName: 'Living room TV');
      expect(state.deviceName, equals('Living room TV'));
      expect(state.consoleMode, isFalse);
      expect(state.activeAccount, isNull);
      expect(state.runningGameId, isNull);
      expect(state.runningGameTitle, isNull);
      expect(state.runningSessionId, isNull);
    });

    test(
      'CompanionClientHandle binds over loopback, exposes endpointId, and shuts down',
      () async {
        final client = await CompanionClientHandle.bindLoopback(
          deviceName: 'Test Phone',
        );

        final id = client.endpointId();
        expect(id, matches(RegExp(r'^[0-9a-f]{64}$')));

        await expectLater(
          () => client.pairWithLink(rawLink: 'invalid-link'),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('that link does not look like a Caskade pairing link'),
            ),
          ),
        );

        await client.shutdown();

        await expectLater(
          () => client.pairWithLink(rawLink: _validPairingLink),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('Companion client has already been shut down.'),
            ),
          ),
        );
      },
    );

    test(
      'CompanionClientHandle code pairing FFI methods validate inputs and handle shutdown',
      () async {
        final client = await CompanionClientHandle.bindLoopback(
          deviceName: 'Code Pairing Phone',
        );

        await expectLater(
          () => client.startCodePairing(
            endpointId: 'not-a-valid-endpoint-id',
            directAddrs: const <String>[],
          ),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('not a valid Caskade device ID'),
            ),
          ),
        );

        await expectLater(
          () => client.startCodePairing(
            endpointId: _expectedEndpointId,
            directAddrs: const <String>['not-an-ip-address'],
          ),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('Invalid peer address: not-an-ip-address'),
            ),
          ),
        );

        await expectLater(
          () => client.startCodePairing(
            endpointId: _expectedEndpointId,
            directAddrs: const <String>[],
          ),
          throwsA(isA<Object>()),
        );

        await expectLater(
          () => client.confirmCodePairing(endpointId: _expectedEndpointId),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('No active code pairing session for that device.'),
            ),
          ),
        );

        // Cancelling when no session is active is a safe no-op.
        await client.cancelCodePairing(endpointId: _expectedEndpointId);

        await client.shutdown();

        await expectLater(
          () => client.startCodePairing(
            endpointId: _expectedEndpointId,
            directAddrs: const <String>['127.0.0.1:4100'],
          ),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('Companion client has already been shut down.'),
            ),
          ),
        );

        await expectLater(
          () => client.confirmCodePairing(endpointId: _expectedEndpointId),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('Companion client has already been shut down.'),
            ),
          ),
        );

        await expectLater(
          () => client.cancelCodePairing(endpointId: _expectedEndpointId),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('Companion client has already been shut down.'),
            ),
          ),
        );
      },
    );
  });
}
