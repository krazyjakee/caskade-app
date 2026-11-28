import 'dart:typed_data';

import '../data/thumbnail_cache.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/remote_command.dart';
import 'companion_transport.dart';

/// Production transport wired to `rust/` (`caskade-companion-bridge`) via
/// `flutter_rust_bridge`.
///
/// The Rust crate owns the `iroh` endpoint (`ALPN = "caskade/sync/1"`),
/// ed25519 identity in iOS Keychain / Android Keystore, mDNS discovery, and
/// line-framed JSON control sessions so grants and device keys never cross
/// into Dart.
///
/// Until native mobile binaries are built and generated bindings are linked in
/// `lib/bridge_generated/`, methods fail cleanly with [StateError] explaining
/// that the Rust bridge library is not yet loaded.
class FfiCompanionTransport implements CompanionTransport {
  const FfiCompanionTransport();

  @override
  bool get isDemoMode => false;

  Never _unlinked(String method) {
    throw StateError(
      'Native Rust companion bridge is not linked for "$method". '
      'Build rust/ with flutter_rust_bridge_codegen or run in demo mode.',
    );
  }

  @override
  Future<CompanionSnapshot> loadInitial() => _unlinked('loadInitial');

  @override
  Future<PairedInstance> selectInstance(String instanceId) =>
      _unlinked('selectInstance');

  @override
  Future<PairedInstance> syncNow(String instanceId) => _unlinked('syncNow');

  @override
  Future<PairedInstance> wakeInstance(String instanceId) =>
      _unlinked('wakeInstance');

  @override
  Future<void> cancelWake(String instanceId) => _unlinked('cancelWake');

  @override
  Future<CodePairingSession> startCodePairing(String nearbyDeviceId) =>
      _unlinked('startCodePairing');

  @override
  Future<PairedInstance> confirmCodePairing(String deviceId) =>
      _unlinked('confirmCodePairing');

  @override
  Future<void> cancelCodePairing(String deviceId) =>
      _unlinked('cancelCodePairing');

  @override
  Future<PairedInstance> acceptPairingLink(String rawLink) =>
      _unlinked('acceptPairingLink');

  @override
  Future<void> forgetInstance(String instanceId) => _unlinked('forgetInstance');

  @override
  Future<PairedInstance> launchGame(String instanceId, String gameId) =>
      _unlinked('launchGame');

  @override
  Future<PairedInstance> stopGame(String instanceId) => _unlinked('stopGame');

  @override
  Future<GameSummary> toggleFavourite(String gameId) =>
      _unlinked('toggleFavourite');

  @override
  Future<PairedInstance> setConsoleMode(
    String instanceId, {
    required bool enabled,
  }) => _unlinked('setConsoleMode');

  @override
  Future<void> sendPadAction(String instanceId, PadAction action) =>
      _unlinked('sendPadAction');

  @override
  Future<void> openView(String instanceId, RemoteView view) =>
      _unlinked('openView');

  @override
  Future<Uint8List?> fetchGameThumbnail(
    String instanceId,
    String gameId,
    ThumbnailKind kind,
  ) => _unlinked('fetchGameThumbnail');
}
