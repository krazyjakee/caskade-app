import 'dart:typed_data';

import '../bridge_generated/api.dart' as bridge_api;
import '../bridge_generated/protocol.dart' as bridge_protocol;
import '../data/library_cache.dart';
import '../data/thumbnail_cache.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/remote_command.dart';
import 'companion_transport.dart';

/// Maps a Rust FFI [bridge_api.NearbyDeviceDto] into the UI [NearbyInstance].
NearbyInstance mapNearbyDeviceDto(bridge_api.NearbyDeviceDto dto) {
  return NearbyInstance(
    id: dto.endpointId,
    name: dto.name,
    kind: switch (dto.kind) {
      bridge_protocol.DeviceKind.desktop => DeviceKind.desktop,
      bridge_protocol.DeviceKind.laptop => DeviceKind.laptop,
      bridge_protocol.DeviceKind.handheld => DeviceKind.handheld,
      bridge_protocol.DeviceKind.tv => DeviceKind.tv,
    },
    os: switch (dto.os) {
      bridge_protocol.DeviceOs.linux => DeviceOs.linux,
      bridge_protocol.DeviceOs.windows => DeviceOs.windows,
      bridge_protocol.DeviceOs.mac => DeviceOs.mac,
    },
    addrs: List<String>.unmodifiable(dto.addrs),
  );
}

/// Maps a Rust FFI [bridge_api.NearbyEventDto] into a transport [NearbyChange].
NearbyChange mapNearbyEventDto(bridge_api.NearbyEventDto event) {
  return switch (event) {
    bridge_api.NearbyEventDto_Found(:final field0) => NearbyFound(
      mapNearbyDeviceDto(field0),
    ),
    bridge_api.NearbyEventDto_Lost(:final endpointId) => NearbyLost(endpointId),
  };
}

/// Production transport wired to `rust/` (`caskade-companion-bridge`) via
/// `flutter_rust_bridge`.
///
/// The Rust crate owns the `iroh` endpoint (`ALPN = "caskade/sync/1"`),
/// ed25519 identity in iOS Keychain / Android Keystore, mDNS discovery, and
/// line-framed JSON control sessions so grants and device keys never cross
/// into Dart.
///
/// When constructed without a bound [bridge_api.CompanionClientHandle], methods
/// fail cleanly with [StateError] explaining that the Rust bridge library is
/// not yet loaded.
class FfiCompanionTransport implements CompanionTransport {
  const FfiCompanionTransport({bridge_api.CompanionClientHandle? client})
    : _client = client;

  final bridge_api.CompanionClientHandle? _client;

  @override
  bool get isDemoMode => false;

  @override
  Stream<NearbyChange> get nearbyChanges {
    final client = _client;
    if (client == null) {
      return const Stream<NearbyChange>.empty();
    }
    return client.subscribeNearbyInstances().map(mapNearbyEventDto);
  }

  @override
  Stream<String> get forgottenInstanceIds => const Stream<String>.empty();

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
  Future<GamesPage> listGamesPage(
    String instanceId, {
    int offset = 0,
    int limit = GamesPage.maxPageSize,
  }) => _unlinked('listGamesPage');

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
