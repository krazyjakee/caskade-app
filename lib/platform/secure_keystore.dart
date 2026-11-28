import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../bridge_generated/api.dart';
import '../bridge_generated/protocol.dart' as bridge_protocol;

/// Method channel bridging Dart to iOS Keychain
/// (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) and Android Keystore
/// AES-256-GCM wrapping storage.
const String secureKeystoreChannelName = 'dev.caskade.app/secure_keystore';

/// Expected byte length of the OS-protected AES-256-GCM vault master key.
const int secureKeystoreMasterKeyBytes = 32;

/// Whether the current host runtime has a native secure keystore
/// implementation (Android Keystore or iOS Keychain).
bool get isSecureKeystorePlatformSupported =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Status returned by the native OS secure keystore channel.
enum VaultKeyStatus {
  /// Vault directory and 32-byte master key are ready for immediate hand-off to
  /// Rust.
  ready,

  /// No master key has been created yet and `createIfMissing` was `false`.
  missing,

  /// The OS Keychain / Keystore entry is unreadable, invalidated, or missing
  /// while an encrypted vault file already exists on disk.
  corrupted,

  /// Native Keychain / Keystore channel is unavailable on this host platform.
  unsupported,
}

/// Ephemeral vault material returned by the OS secure keystore channel.
///
/// Security contract:
/// - Never store this object or its master key bytes in Dart UI models, state
///   notifiers, logs, or backups.
/// - Hand [takeMasterKey] straight into Rust FFI (`inspectKeystoreIdentity` /
///   `CompanionClientHandle.bindWithKeystore`) and always call [clear] (handled
///   automatically by [SecureKeystoreBridge.withVaultConfig]).
class SecureVaultAccess {
  SecureVaultAccess({
    required this.vaultDir,
    required this.status,
    Uint8List? masterKey,
    this.errorMessage,
  }) : _masterKey = masterKey;

  /// Non-backed-up directory containing the encrypted Rust vault (`vault.enc`).
  final String vaultDir;

  /// Resolution status of the OS Keychain / Keystore master key.
  final VaultKeyStatus status;

  /// Non-secret diagnostic explanation when [status] is
  /// [VaultKeyStatus.corrupted] or [VaultKeyStatus.unsupported].
  final String? errorMessage;

  Uint8List? _masterKey;

  /// Whether a live 32-byte master key buffer is still held for hand-off.
  bool get hasMasterKey => _masterKey != null;

  /// Transfers a fresh buffer of the 32-byte master key for immediate FFI
  /// consumption and zeroes the local copy inside this object.
  Uint8List takeMasterKey() {
    final key = _masterKey;
    if (key == null) {
      throw StateError(
        'Secure vault master key is unavailable or has already been consumed.',
      );
    }
    final handoff = Uint8List.fromList(key);
    clear();
    return handoff;
  }

  /// Overwrites any buffered master key bytes with zeroes and releases the
  /// reference.
  void clear() {
    final key = _masterKey;
    if (key != null) {
      key.fillRange(0, key.length, 0);
      _masterKey = null;
    }
  }

  @override
  String toString() =>
      'SecureVaultAccess(status: ${status.name}, hasMasterKey: $hasMasterKey)';
}

/// Platform bridge abstraction for OS-backed secure keystore storage.
abstract class SecureKeystoreBridge {
  const SecureKeystoreBridge();

  /// Reads (or creates on first run when [createIfMissing] is `true`) the
  /// OS-protected vault configuration.
  Future<SecureVaultAccess> getVaultConfig({bool createIfMissing = true});

  /// Replaces a corrupted or lost OS Keychain / Keystore vault master key.
  ///
  /// Must ONLY be called after the user explicitly confirms identity
  /// regeneration via `IdentityRecoveryDialog`.
  Future<SecureVaultAccess> resetVaultKey();

  /// Checks whether an OS Keychain / Keystore master key entry currently exists
  /// without reading its secret bytes.
  Future<bool> hasMasterKey();

  /// Acquires ephemeral vault material for [action] and unconditionally zeroes
  /// any buffered key bytes in a `finally` block.
  Future<T> withVaultConfig<T>(
    Future<T> Function(SecureVaultAccess access) action, {
    bool createIfMissing = true,
  }) async {
    final access = await getVaultConfig(createIfMissing: createIfMissing);
    try {
      return await action(access);
    } finally {
      access.clear();
    }
  }

  /// Resets the OS vault key after explicit user confirmation, passes the new
  /// ephemeral key to [action], and zeroes any local buffer in `finally`.
  Future<T> withResetVaultKey<T>(
    Future<T> Function(SecureVaultAccess access) action,
  ) async {
    final access = await resetVaultKey();
    try {
      return await action(access);
    } finally {
      access.clear();
    }
  }
}

/// No-op [SecureKeystoreBridge] used on unsupported platforms and headless
/// tests where no native Keychain / Keystore channel is attached.
class NoopSecureKeystoreBridge extends SecureKeystoreBridge {
  const NoopSecureKeystoreBridge();

  @override
  Future<SecureVaultAccess> getVaultConfig({
    bool createIfMissing = true,
  }) async => SecureVaultAccess(
    vaultDir: '',
    status: VaultKeyStatus.unsupported,
    errorMessage: 'Native secure keystore is unavailable on this platform.',
  );

  @override
  Future<SecureVaultAccess> resetVaultKey() async => SecureVaultAccess(
    vaultDir: '',
    status: VaultKeyStatus.unsupported,
    errorMessage: 'Native secure keystore is unavailable on this platform.',
  );

  @override
  Future<bool> hasMasterKey() async => false;
}

/// Returns a [MethodChannelSecureKeystoreBridge] on Android and iOS, or a
/// [NoopSecureKeystoreBridge] on unsupported platforms.
SecureKeystoreBridge createDefaultSecureKeystoreBridge() {
  if (isSecureKeystorePlatformSupported) {
    return const MethodChannelSecureKeystoreBridge();
  }
  return const NoopSecureKeystoreBridge();
}

/// Default [SecureKeystoreBridge] backed by Flutter's [MethodChannel].
class MethodChannelSecureKeystoreBridge extends SecureKeystoreBridge {
  const MethodChannelSecureKeystoreBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(secureKeystoreChannelName);

  final MethodChannel _channel;

  @override
  Future<SecureVaultAccess> getVaultConfig({
    bool createIfMissing = true,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>(
        'getVaultConfig',
        <String, Object>{'createIfMissing': createIfMissing},
      );
      return _parseVaultResponse(raw);
    } on MissingPluginException {
      return SecureVaultAccess(
        vaultDir: '',
        status: VaultKeyStatus.unsupported,
        errorMessage: 'Native secure keystore plugin is not registered.',
      );
    } on PlatformException catch (error) {
      return SecureVaultAccess(
        vaultDir: '',
        status: VaultKeyStatus.corrupted,
        errorMessage:
            error.message ?? 'OS secure keystore returned an unexpected error.',
      );
    }
  }

  @override
  Future<SecureVaultAccess> resetVaultKey() async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>(
        'resetVaultKey',
      );
      return _parseVaultResponse(raw);
    } on MissingPluginException {
      return SecureVaultAccess(
        vaultDir: '',
        status: VaultKeyStatus.unsupported,
        errorMessage: 'Native secure keystore plugin is not registered.',
      );
    } on PlatformException catch (error) {
      return SecureVaultAccess(
        vaultDir: '',
        status: VaultKeyStatus.corrupted,
        errorMessage:
            error.message ??
            'OS secure keystore could not regenerate the vault key.',
      );
    }
  }

  @override
  Future<bool> hasMasterKey() async {
    try {
      final exists = await _channel.invokeMethod<bool>('hasMasterKey');
      return exists ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  SecureVaultAccess _parseVaultResponse(Map<String, Object?>? raw) {
    if (raw == null) {
      return SecureVaultAccess(
        vaultDir: '',
        status: VaultKeyStatus.corrupted,
        errorMessage: 'OS secure keystore returned an empty response.',
      );
    }

    final vaultDir = raw['vaultDir'] is String
        ? raw['vaultDir']! as String
        : '';
    final statusName = raw['keyStatus'] is String
        ? raw['keyStatus']! as String
        : '';
    final errorMessage = raw['error'] is String
        ? raw['error']! as String
        : null;
    final rawKey = raw['masterKey'];

    if (statusName == 'ready') {
      if (rawKey is Uint8List &&
          rawKey.length == secureKeystoreMasterKeyBytes &&
          vaultDir.isNotEmpty) {
        return SecureVaultAccess(
          vaultDir: vaultDir,
          status: VaultKeyStatus.ready,
          masterKey: Uint8List.fromList(rawKey),
        );
      }
      return SecureVaultAccess(
        vaultDir: vaultDir,
        status: VaultKeyStatus.corrupted,
        errorMessage:
            'OS secure keystore returned malformed vault key material.',
      );
    }

    if (statusName == 'missing') {
      return SecureVaultAccess(
        vaultDir: vaultDir,
        status: VaultKeyStatus.missing,
        errorMessage: errorMessage,
      );
    }

    return SecureVaultAccess(
      vaultDir: vaultDir,
      status: VaultKeyStatus.corrupted,
      errorMessage:
          errorMessage ?? 'OS secure keystore entry could not be read.',
    );
  }
}

/// Callback invoked when the companion identity is missing (after first run) or
/// corrupted and requires explicit user confirmation before regenerating.
typedef IdentityRecoveryPrompt =
    Future<bool> Function({required String reason, required bool isMissing});

/// Result of attempting to open a keystore-backed [CompanionClientHandle].
sealed class KeystoreBootstrapResult {
  const KeystoreBootstrapResult();
}

/// A keystore-backed [CompanionClientHandle] was bound successfully.
final class KeystoreBootstrapReady extends KeystoreBootstrapResult {
  const KeystoreBootstrapReady({
    required this.client,
    required this.regenerated,
  });

  final CompanionClientHandle client;

  /// `true` when the user confirmed regenerating a missing or corrupted
  /// identity (requiring desktop PCs to be re-paired).
  final bool regenerated;
}

/// The user declined regenerating a missing or corrupted device identity.
final class KeystoreBootstrapCancelled extends KeystoreBootstrapResult {
  const KeystoreBootstrapCancelled({required this.reason});

  final String reason;
}

/// Native secure keystore storage is unavailable on this host platform.
final class KeystoreBootstrapUnsupported extends KeystoreBootstrapResult {
  const KeystoreBootstrapUnsupported({required this.reason});

  final String reason;
}

/// Inspects the encrypted keystore and binds a persistent
/// [CompanionClientHandle], prompting via [confirmRegenerate] before
/// regenerating any missing (when [expectExistingIdentity] is `true`) or
/// corrupted identity.
///
/// All ephemeral master key byte buffers in Dart are overwritten with zeroes
/// immediately after FFI hand-off.
Future<KeystoreBootstrapResult> bootstrapKeystoreClient({
  required SecureKeystoreBridge keystore,
  required bridge_protocol.DeviceInfo me,
  required IdentityRecoveryPrompt confirmRegenerate,
  bool expectExistingIdentity = false,
  bool loopback = false,
}) async {
  Future<CompanionClientHandle> bind({
    required String vaultDir,
    required Uint8List keyBytes,
    required bool createIfMissing,
    required bool allowRegenerateIfCorrupted,
  }) async {
    try {
      if (loopback) {
        return await CompanionClientHandle.bindLoopbackWithKeystore(
          vaultDir: vaultDir,
          masterKeyBytes: keyBytes,
          me: me,
          createIfMissing: createIfMissing,
          allowRegenerateIfCorrupted: allowRegenerateIfCorrupted,
        );
      }
      return await CompanionClientHandle.bindWithKeystore(
        vaultDir: vaultDir,
        masterKeyBytes: keyBytes,
        me: me,
        createIfMissing: createIfMissing,
        allowRegenerateIfCorrupted: allowRegenerateIfCorrupted,
      );
    } finally {
      keyBytes.fillRange(0, keyBytes.length, 0);
    }
  }

  Future<KeystoreBootstrapResult> resetAndBind() {
    return keystore.withResetVaultKey((resetAccess) async {
      if (resetAccess.status != VaultKeyStatus.ready ||
          !resetAccess.hasMasterKey) {
        return KeystoreBootstrapCancelled(
          reason:
              resetAccess.errorMessage ??
              'OS secure keystore could not regenerate the vault key.',
        );
      }
      final client = await bind(
        vaultDir: resetAccess.vaultDir,
        keyBytes: resetAccess.takeMasterKey(),
        createIfMissing: true,
        allowRegenerateIfCorrupted: true,
      );
      return KeystoreBootstrapReady(client: client, regenerated: true);
    });
  }

  return keystore.withVaultConfig(createIfMissing: !expectExistingIdentity, (
    access,
  ) async {
    switch (access.status) {
      case VaultKeyStatus.unsupported:
        return KeystoreBootstrapUnsupported(
          reason:
              access.errorMessage ??
              'OS secure keystore is unavailable on this platform.',
        );
      case VaultKeyStatus.missing:
        final reason =
            access.errorMessage ??
            'No device identity key was found in OS secure storage.';
        final confirmed = await confirmRegenerate(
          reason: reason,
          isMissing: true,
        );
        if (!confirmed) {
          return KeystoreBootstrapCancelled(reason: reason);
        }
        return resetAndBind();
      case VaultKeyStatus.corrupted:
        final reason =
            access.errorMessage ??
            'The device vault key could not be read from OS secure storage.';
        final confirmed = await confirmRegenerate(
          reason: reason,
          isMissing: false,
        );
        if (!confirmed) {
          return KeystoreBootstrapCancelled(reason: reason);
        }
        return resetAndBind();
      case VaultKeyStatus.ready:
        final keyForInspect = access.takeMasterKey();
        final keyForBind = Uint8List.fromList(keyForInspect);
        final IdentityStatus identityStatus;
        try {
          identityStatus = await inspectKeystoreIdentity(
            vaultDir: access.vaultDir,
            masterKeyBytes: keyForInspect,
          );
        } finally {
          keyForInspect.fillRange(0, keyForInspect.length, 0);
        }

        try {
          switch (identityStatus) {
            case IdentityStatus_Ready():
              final client = await bind(
                vaultDir: access.vaultDir,
                keyBytes: keyForBind,
                createIfMissing: false,
                allowRegenerateIfCorrupted: false,
              );
              return KeystoreBootstrapReady(client: client, regenerated: false);
            case IdentityStatus_Missing():
              if (!expectExistingIdentity) {
                final client = await bind(
                  vaultDir: access.vaultDir,
                  keyBytes: keyForBind,
                  createIfMissing: true,
                  allowRegenerateIfCorrupted: false,
                );
                return KeystoreBootstrapReady(
                  client: client,
                  regenerated: false,
                );
              }
              const reason =
                  'No stored device identity was found in the encrypted vault.';
              final confirmed = await confirmRegenerate(
                reason: reason,
                isMissing: true,
              );
              if (!confirmed) {
                return const KeystoreBootstrapCancelled(reason: reason);
              }
              final client = await bind(
                vaultDir: access.vaultDir,
                keyBytes: keyForBind,
                createIfMissing: true,
                allowRegenerateIfCorrupted: false,
              );
              return KeystoreBootstrapReady(client: client, regenerated: true);
            case IdentityStatus_Corrupted(:final message):
              final confirmed = await confirmRegenerate(
                reason: message,
                isMissing: false,
              );
              if (!confirmed) {
                return KeystoreBootstrapCancelled(reason: message);
              }
              final client = await bind(
                vaultDir: access.vaultDir,
                keyBytes: keyForBind,
                createIfMissing: true,
                allowRegenerateIfCorrupted: true,
              );
              return KeystoreBootstrapReady(client: client, regenerated: true);
          }
        } finally {
          keyForBind.fillRange(0, keyForBind.length, 0);
        }
    }
  });
}
