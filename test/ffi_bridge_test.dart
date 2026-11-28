import 'dart:io';

import 'package:caskade_app/bridge_generated/api.dart';
import 'package:caskade_app/bridge_generated/frb_generated.dart';
import 'package:caskade_app/bridge_generated/protocol.dart';
import 'package:caskade_app/platform/secure_keystore.dart';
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

        final sleepJson = await encodeCommandJson(
          command: const CompanionCommand.powerAction(
            action: PowerAction.sleep,
          ),
        );
        expect(sleepJson, equals('{"type":"powerAction","action":"sleep"}'));

        final rebootJson = await encodeCommandJson(
          command: const CompanionCommand.powerAction(
            action: PowerAction.reboot,
          ),
        );
        expect(rebootJson, equals('{"type":"powerAction","action":"reboot"}'));

        final shutdownJson = await encodeCommandJson(
          command: const CompanionCommand.powerAction(
            action: PowerAction.shutdown,
          ),
        );
        expect(
          shutdownJson,
          equals('{"type":"powerAction","action":"shutdown"}'),
        );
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
      expect(state.wolMacs, isEmpty);
      expect(state.powerCapabilities.sleep, isFalse);
      expect(state.powerCapabilities.reboot, isFalse);
      expect(state.powerCapabilities.shutdown, isFalse);
    });

    test(
      'CompanionClientHandle binds over loopback, exposes endpointId, and shuts down',
      () async {
        final client = await CompanionClientHandle.bindLoopback(
          deviceName: 'Test Phone',
        );

        final id = client.endpointId();
        expect(id, matches(RegExp(r'^[0-9a-f]{64}$')));
        expect(await client.nearbyInstances(), isEmpty);
        expect(await client.subscribeNearbyInstances().toList(), isEmpty);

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

    test(
      'CompanionClientHandle persists identical EndpointId across restart and refuses silent regeneration on corruption',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'caskade_ffi_keystore_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final masterKey = Uint8List.fromList(List<int>.filled(32, 0x4b));
        const deviceInfo = DeviceInfo(
          name: 'Restart Phone',
          kind: DeviceKind.handheld,
          os: DeviceOs.linux,
        );

        // Clean vault reports Missing.
        final initialStatus = await inspectKeystoreIdentity(
          vaultDir: tempDir.path,
          masterKeyBytes: Uint8List.fromList(masterKey),
        );
        expect(initialStatus, const IdentityStatus.missing());

        // First bind creates and persists ed25519 identity.
        final first = await CompanionClientHandle.bindLoopbackWithKeystore(
          vaultDir: tempDir.path,
          masterKeyBytes: Uint8List.fromList(masterKey),
          me: deviceInfo,
          createIfMissing: true,
          allowRegenerateIfCorrupted: false,
        );
        final originalId = first.endpointId();
        expect(originalId, matches(RegExp(r'^[0-9a-f]{64}$')));
        expect(await first.pairedPeerIds(), isEmpty);
        expect(await first.pairedPeers(), isEmpty);
        await first.shutdown();

        // Inspect reports Ready with exact same EndpointId.
        final readyStatus = await inspectKeystoreIdentity(
          vaultDir: tempDir.path,
          masterKeyBytes: Uint8List.fromList(masterKey),
        );
        expect(readyStatus, IdentityStatus.ready(endpointId: originalId));

        // Second bind (simulated app restart) preserves identical EndpointId.
        final restarted = await CompanionClientHandle.bindLoopbackWithKeystore(
          vaultDir: tempDir.path,
          masterKeyBytes: Uint8List.fromList(masterKey),
          me: deviceInfo,
          createIfMissing: false,
          allowRegenerateIfCorrupted: false,
        );
        expect(restarted.endpointId(), equals(originalId));
        await restarted.shutdown();

        // Corrupt vault.enc on disk and confirm refusal to silently regenerate.
        final vaultFile = File('${tempDir.path}/vault.enc');
        expect(vaultFile.existsSync(), isTrue);
        vaultFile.writeAsBytesSync(const <int>[1, 2, 3, 4, 5]);

        final corruptedStatus = await inspectKeystoreIdentity(
          vaultDir: tempDir.path,
          masterKeyBytes: Uint8List.fromList(masterKey),
        );
        expect(corruptedStatus, isA<IdentityStatus_Corrupted>());

        await expectLater(
          () => CompanionClientHandle.bindLoopbackWithKeystore(
            vaultDir: tempDir.path,
            masterKeyBytes: Uint8List.fromList(masterKey),
            me: deviceInfo,
            createIfMissing: true,
            allowRegenerateIfCorrupted: false,
          ),
          throwsA(
            isA<Object>().having(
              (error) => error.toString(),
              'message',
              contains('could not be read'),
            ),
          ),
        );

        // Explicit regeneration succeeds with a fresh EndpointId.
        final regenerated =
            await CompanionClientHandle.bindLoopbackWithKeystore(
              vaultDir: tempDir.path,
              masterKeyBytes: Uint8List.fromList(masterKey),
              me: deviceInfo,
              createIfMissing: true,
              allowRegenerateIfCorrupted: true,
            );
        expect(regenerated.endpointId(), isNot(equals(originalId)));
        await regenerated.shutdown();
      },
    );

    test(
      'bootstrapKeystoreClient prompts before regenerating corrupted keystore',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'caskade_ffi_bootstrap_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final keystore = _TestFileKeystoreBridge(
          vaultDir: tempDir.path,
          masterKey: Uint8List.fromList(List<int>.filled(32, 0x2a)),
        );
        const deviceInfo = DeviceInfo(
          name: 'Bootstrap Phone',
          kind: DeviceKind.handheld,
          os: DeviceOs.linux,
        );

        var promptCalls = 0;
        final firstResult = await bootstrapKeystoreClient(
          keystore: keystore,
          me: deviceInfo,
          loopback: true,
          confirmRegenerate: ({required reason, required isMissing}) async {
            promptCalls += 1;
            return false;
          },
        );
        expect(promptCalls, equals(0));
        expect(firstResult, isA<KeystoreBootstrapReady>());
        final firstClient = (firstResult as KeystoreBootstrapReady).client;
        final originalId = firstClient.endpointId();
        await firstClient.shutdown();

        // Corrupt vault.enc on disk.
        File('${tempDir.path}/vault.enc').writeAsBytesSync(const <int>[9, 9]);

        // Declining recovery must cancel without overwriting vault.
        final declined = await bootstrapKeystoreClient(
          keystore: keystore,
          me: deviceInfo,
          loopback: true,
          expectExistingIdentity: true,
          confirmRegenerate: ({required reason, required isMissing}) async {
            promptCalls += 1;
            expect(isMissing, isFalse);
            expect(reason, isNotEmpty);
            return false;
          },
        );
        expect(promptCalls, equals(1));
        expect(declined, isA<KeystoreBootstrapCancelled>());

        // Confirming recovery regenerates a new identity cleanly.
        final accepted = await bootstrapKeystoreClient(
          keystore: keystore,
          me: deviceInfo,
          loopback: true,
          expectExistingIdentity: true,
          confirmRegenerate: ({required reason, required isMissing}) async {
            promptCalls += 1;
            return true;
          },
        );
        expect(promptCalls, equals(2));
        expect(accepted, isA<KeystoreBootstrapReady>());
        final recovered = accepted as KeystoreBootstrapReady;
        expect(recovered.regenerated, isTrue);
        expect(recovered.client.endpointId(), isNot(equals(originalId)));
        await recovered.client.shutdown();
      },
    );
  });
}

class _TestFileKeystoreBridge extends SecureKeystoreBridge {
  _TestFileKeystoreBridge({required this.vaultDir, required this.masterKey});

  final String vaultDir;
  Uint8List masterKey;

  @override
  Future<SecureVaultAccess> getVaultConfig({
    bool createIfMissing = true,
  }) async {
    return SecureVaultAccess(
      vaultDir: vaultDir,
      status: VaultKeyStatus.ready,
      masterKey: Uint8List.fromList(masterKey),
    );
  }

  @override
  Future<SecureVaultAccess> resetVaultKey() async {
    masterKey = Uint8List.fromList(List<int>.filled(32, 0x77));
    return SecureVaultAccess(
      vaultDir: vaultDir,
      status: VaultKeyStatus.ready,
      masterKey: Uint8List.fromList(masterKey),
    );
  }

  @override
  Future<bool> hasMasterKey() async => true;
}
