import 'dart:io';

import 'package:caskade_app/bridge_generated/api.dart';
import 'package:caskade_app/bridge_generated/frb_generated.dart';
import 'package:caskade_app/bridge_generated/protocol.dart';
import 'package:caskade_app/platform/secure_keystore.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/widgets/identity_recovery_dialog.dart';
import 'package:flutter/services.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SecureVaultAccess redaction & zeroing', () {
    test('redacts key bytes and vault path in toString and zeroes on take', () {
      final rawKey = Uint8List.fromList(List<int>.generate(32, (i) => i + 1));
      final access = SecureVaultAccess(
        vaultDir: '/private/no-backup/caskade_vault',
        status: VaultKeyStatus.ready,
        masterKey: rawKey,
      );

      final debugText = access.toString();
      expect(debugText, contains('ready'));
      expect(debugText, isNot(contains('no-backup')));
      expect(debugText, isNot(contains('1, 2, 3')));

      final taken = access.takeMasterKey();
      expect(taken.length, equals(32));
      expect(taken.first, equals(1));
      // Backing buffer is overwritten with zeroes after hand-off.
      expect(rawKey.every((b) => b == 0), isTrue);
      expect(access.hasMasterKey, isFalse);
      expect(() => access.takeMasterKey(), throwsStateError);
    });

    test('clear zeroes buffered key bytes even without takeMasterKey', () {
      final rawKey = Uint8List.fromList(List<int>.filled(32, 0xcd));
      final access = SecureVaultAccess(
        vaultDir: '/vault',
        status: VaultKeyStatus.ready,
        masterKey: rawKey,
      );

      access.clear();
      expect(rawKey.every((b) => b == 0), isTrue);
      expect(access.hasMasterKey, isFalse);
    });
  });

  group('MethodChannelSecureKeystoreBridge', () {
    const channel = MethodChannel(secureKeystoreChannelName);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
    });

    test(
      'parses ready, missing, corrupted, and resetVaultKey responses',
      () async {
        final calls = <MethodCall>[];
        final keyBytes = Uint8List.fromList(List<int>.filled(32, 0x33));
        var responseMode = 'ready';

        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'hasMasterKey') {
            return responseMode == 'ready';
          }
          if (call.method == 'resetVaultKey') {
            return <String, Object?>{
              'vaultDir': '/data/no_backup/caskade_vault',
              'masterKey': Uint8List.fromList(List<int>.filled(32, 0x77)),
              'keyStatus': 'ready',
              'error': null,
            };
          }
          if (call.method == 'getVaultConfig') {
            return switch (responseMode) {
              'ready' => <String, Object?>{
                'vaultDir': '/data/no_backup/caskade_vault',
                'masterKey': keyBytes,
                'keyStatus': 'ready',
                'error': null,
              },
              'missing' => <String, Object?>{
                'vaultDir': '/data/no_backup/caskade_vault',
                'masterKey': null,
                'keyStatus': 'missing',
                'error': null,
              },
              'shortKey' => <String, Object?>{
                'vaultDir': '/data/no_backup/caskade_vault',
                'masterKey': Uint8List.fromList(const <int>[1, 2, 3]),
                'keyStatus': 'ready',
                'error': null,
              },
              _ => <String, Object?>{
                'vaultDir': '/data/no_backup/caskade_vault',
                'masterKey': null,
                'keyStatus': 'corrupted',
                'error': 'Keystore entry invalidated.',
              },
            };
          }
          return null;
        });

        const bridge = MethodChannelSecureKeystoreBridge(channel: channel);

        expect(await bridge.hasMasterKey(), isTrue);
        await bridge.withVaultConfig((access) async {
          expect(access.status, VaultKeyStatus.ready);
          expect(access.vaultDir, '/data/no_backup/caskade_vault');
          final key = access.takeMasterKey();
          expect(key.length, 32);
        });

        responseMode = 'missing';
        expect(await bridge.hasMasterKey(), isFalse);
        final missing = await bridge.getVaultConfig(createIfMissing: false);
        expect(missing.status, VaultKeyStatus.missing);
        expect(missing.hasMasterKey, isFalse);

        responseMode = 'shortKey';
        final malformed = await bridge.getVaultConfig();
        expect(malformed.status, VaultKeyStatus.corrupted);
        expect(malformed.hasMasterKey, isFalse);

        responseMode = 'corrupted';
        final corrupted = await bridge.getVaultConfig();
        expect(corrupted.status, VaultKeyStatus.corrupted);
        expect(corrupted.errorMessage, 'Keystore entry invalidated.');

        await bridge.withResetVaultKey((reset) async {
          expect(reset.status, VaultKeyStatus.ready);
          expect(reset.takeMasterKey().first, equals(0x77));
        });

        expect(calls.map((c) => c.method), contains('resetVaultKey'));
      },
    );

    test(
      'handles MissingPluginException and PlatformException safely',
      () async {
        const bridge = MethodChannelSecureKeystoreBridge(channel: channel);

        // No mock handler attached -> MissingPluginException -> unsupported.
        final unsupported = await bridge.getVaultConfig();
        expect(unsupported.status, VaultKeyStatus.unsupported);
        expect(await bridge.hasMasterKey(), isFalse);

        messenger.setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(
            code: 'KEYSTORE_ERROR',
            message: 'Keychain locked.',
          );
        });

        final failed = await bridge.getVaultConfig();
        expect(failed.status, VaultKeyStatus.corrupted);
        expect(failed.errorMessage, 'Keychain locked.');
      },
    );
  });

  group('IdentityRecoveryDialog', () {
    testWidgets(
      'displays warning badge, recovery copy, and returns user confirmation choice',
      (tester) async {
        bool? dialogResult;

        await tester.pumpWidget(
          MaterialApp(
            theme: CaskadeTheme.nexus(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      dialogResult = await showIdentityRecoveryDialog(
                        context,
                        reason: 'Encrypted vault authentication failed.',
                      );
                    },
                    child: const Text('Trigger recovery'),
                  ),
                ),
              ),
            ),
          ),
        );

        // Open dialog and cancel -> returns false.
        await tester.tap(find.text('Trigger recovery'));
        await tester.pumpAndSettle();

        expect(find.text('Device identity unavailable'), findsOneWidget);
        expect(find.text('Re-pairing required'), findsOneWidget);
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
        expect(
          find.text(
            'Your device identity could not be read. Regenerating it creates a '
            'new identity and requires re-pairing your Caskade PCs.',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Encrypted vault authentication failed.'),
          findsOneWidget,
        );

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(dialogResult, isFalse);

        // Open dialog again and confirm -> returns true.
        await tester.tap(find.text('Trigger recovery'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Regenerate identity'));
        await tester.pumpAndSettle();
        expect(dialogResult, isTrue);
      },
    );
  });

  final libraryPath = _resolveHostBridgeLibrary();
  final runningInCi = Platform.environment['CI'] == 'true';

  if (libraryPath == null && runningInCi) {
    test('host Rust bridge library is built in CI for keystore UI flow', () {
      fail(
        'Host Rust bridge library was not found under rust/target/{debug,release}/. '
        'Run `cargo build --manifest-path rust/Cargo.toml` before `flutter test`.',
      );
    });
    return;
  }

  group(
    'Corrupted keystore triggers IdentityRecoveryDialog end-to-end',
    skip: libraryPath == null
        ? 'Host Rust bridge library not built; run `cargo build --manifest-path rust/Cargo.toml`.'
        : null,
    () {
      setUpAll(() async {
        await CaskadeCompanionBridge.init(
          externalLibrary: ExternalLibrary.open(libraryPath!),
        );
      });

      tearDownAll(() {
        CaskadeCompanionBridge.dispose();
      });

      testWidgets(
        'corrupted vault prompts IdentityRecoveryDialog and only regenerates on confirmation',
        (tester) async {
          final tempDir = Directory.systemTemp.createTempSync(
            'caskade_widget_keystore_',
          );
          addTearDown(() {
            if (tempDir.existsSync()) {
              tempDir.deleteSync(recursive: true);
            }
          });

          final masterKey = Uint8List.fromList(List<int>.filled(32, 0x51));
          const me = DeviceInfo(
            name: 'Widget Test Phone',
            kind: DeviceKind.handheld,
            os: DeviceOs.linux,
          );

          // Real Rust FFI calls run inside `tester.runAsync` so FakeAsync
          // never blocks native async completion.
          final originalId = await tester.runAsync(() async {
            final initial =
                await CompanionClientHandle.bindLoopbackWithKeystore(
                  vaultDir: tempDir.path,
                  masterKeyBytes: Uint8List.fromList(masterKey),
                  me: me,
                  createIfMissing: true,
                  allowRegenerateIfCorrupted: false,
                );
            final id = initial.endpointId();
            await initial.shutdown();
            return id;
          });
          expect(originalId, isNotNull);

          File(
            '${tempDir.path}/vault.enc',
          ).writeAsBytesSync(const <int>[0xde, 0xad, 0xbe, 0xef]);

          final status = await tester.runAsync(
            () => inspectKeystoreIdentity(
              vaultDir: tempDir.path,
              masterKeyBytes: Uint8List.fromList(masterKey),
            ),
          );
          expect(status, isA<IdentityStatus_Corrupted>());
          final corruptedMessage =
              (status! as IdentityStatus_Corrupted).message;

          late BuildContext hostContext;
          await tester.pumpWidget(
            MaterialApp(
              theme: CaskadeTheme.nexus(),
              home: Builder(
                builder: (context) {
                  hostContext = context;
                  return const Scaffold(body: SizedBox.shrink());
                },
              ),
            ),
          );

          // First attempt: user taps Cancel -> must not regenerate.
          final cancelChoiceFuture = showIdentityRecoveryDialog(
            hostContext,
            reason: corruptedMessage,
          );
          await tester.pumpAndSettle();
          expect(find.byType(IdentityRecoveryDialog), findsOneWidget);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(await cancelChoiceFuture, isFalse);

          // Vault remains corrupted and refuses silent regeneration.
          final stillCorrupted = await tester.runAsync(
            () => inspectKeystoreIdentity(
              vaultDir: tempDir.path,
              masterKeyBytes: Uint8List.fromList(masterKey),
            ),
          );
          expect(stillCorrupted, isA<IdentityStatus_Corrupted>());

          // Second attempt: user taps Regenerate identity -> regenerates cleanly.
          final confirmChoiceFuture = showIdentityRecoveryDialog(
            hostContext,
            reason: corruptedMessage,
          );
          await tester.pumpAndSettle();
          expect(find.byType(IdentityRecoveryDialog), findsOneWidget);
          await tester.tap(find.text('Regenerate identity'));
          await tester.pumpAndSettle();
          expect(await confirmChoiceFuture, isTrue);

          final regeneratedId = await tester.runAsync(() async {
            final recovered =
                await CompanionClientHandle.bindLoopbackWithKeystore(
                  vaultDir: tempDir.path,
                  masterKeyBytes: Uint8List.fromList(masterKey),
                  me: me,
                  createIfMissing: true,
                  allowRegenerateIfCorrupted: true,
                );
            final id = recovered.endpointId();
            await recovered.shutdown();
            return id;
          });
          expect(regeneratedId, isNotNull);
          expect(regeneratedId, isNot(equals(originalId)));
        },
      );
    },
  );
}
