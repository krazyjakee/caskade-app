import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import '../bridge_generated/api.dart' as bridge_api;
import '../bridge_generated/frb_generated.dart';
import '../bridge_generated/game_details.dart' as bridge_details;
import '../bridge_generated/protocol.dart' as bridge_protocol;
import '../data/library_cache.dart';
import '../data/thumbnail_cache.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/game_detail.dart';
import '../models/install_request.dart';
import '../models/remote_command.dart';
import '../models/stream_handoff.dart';
import '../platform/secure_keystore.dart';
import 'companion_transport.dart';

/// Maps a Rust FFI [bridge_api.NearbyDeviceDto] into the UI [NearbyInstance].
NearbyInstance mapNearbyDeviceDto(bridge_api.NearbyDeviceDto dto) {
  return NearbyInstance(
    id: dto.endpointId,
    name: dto.name,
    kind: _mapDeviceKind(dto.kind),
    os: _mapDeviceOs(dto.os),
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

/// Maps a Rust FFI [bridge_protocol.CompanionGame] into the UI [GameSummary].
GameSummary mapCompanionGame(bridge_protocol.CompanionGame game) {
  final lastPlayedMs = game.lastPlayedAtMs;
  return GameSummary(
    id: game.id,
    title: game.title,
    platform: game.platform,
    source: game.source,
    status: _mapGameStatus(game.status),
    playtime: Duration(milliseconds: game.playtimeMs.toInt()),
    favourite: game.favorite,
    accentSeed: _accentSeedForId(game.id),
    lastPlayed: lastPlayedMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(lastPlayedMs.toInt()),
    releaseYear: _parseReleaseYear(game.releaseDate),
    genres: List<String>.unmodifiable(game.genres),
    summary: game.description,
    streamApp: game.streamApp,
  );
}

/// Maps a Rust FFI [bridge_protocol.InstanceState] push into an
/// [InstanceStatePush] for [CompanionController].
InstanceStatePush mapInstanceStatePush(
  String instanceId,
  bridge_protocol.InstanceState state,
) {
  return InstanceStatePush(
    instanceId: instanceId,
    deviceName: state.deviceName,
    activeAccount: state.activeAccount,
    consoleMode: state.consoleMode,
    runningGameId: state.runningGameId,
    runningGameTitle: state.runningGameTitle,
    runningSessionId: state.runningSessionId,
    wolMacs: WakeMacParser.normaliseList(state.wolMacs),
    powerCapabilities: _mapPowerCapabilities(state.powerCapabilities),
    canRequestInstall: state.canRequestInstall,
    streamHostId: state.streamHostId,
    canPairStream: state.canPairStream,
  );
}

/// Maps the host's reply to `CompanionCommand::RequestInstall` into an
/// [InstallRequestReceipt], or throws [InstallRequestRefusedException] with
/// the wire `code` when it was refused.
InstallRequestReceipt mapInstallRequestReply(
  bridge_protocol.CompanionEvent reply,
) {
  switch (reply) {
    case bridge_protocol.CompanionEvent_CommandResult(
      ok: true,
      :final requestId,
    ):
      return InstallRequestReceipt(requestId: requestId);
    case bridge_protocol.CompanionEvent_CommandResult(
      ok: false,
      :final message,
      :final code,
    ):
      throw InstallRequestRefusedException(
        (message != null && message.trim().isNotEmpty)
            ? message
            : 'Install request was refused.',
        code: InstallRefusalCode.tryParse(code),
      );
    default:
      throw StateError(
        'Received an unexpected reply from Caskade. Make sure both apps are up to date.',
      );
  }
}

/// Maps the host's reply to `CompanionCommand::PairStream`, throwing
/// [StreamPairingRefusedException] with the wire `code` when it was refused.
void mapStreamPairReply(bridge_protocol.CompanionEvent reply) {
  switch (reply) {
    case bridge_protocol.CompanionEvent_CommandResult(ok: true):
      return;
    case bridge_protocol.CompanionEvent_CommandResult(
      ok: false,
      :final message,
      :final code,
    ):
      throw StreamPairingRefusedException(
        (message != null && message.trim().isNotEmpty)
            ? message
            : 'The pairing code was refused.',
        code: StreamPairRefusalCode.tryParse(code),
      );
    default:
      throw StateError(
        'Received an unexpected reply from Caskade. Make sure both apps are up to date.',
      );
  }
}

/// Maps any Rust `ClientError`, FFI bridge exception, or dynamic-library load
/// failure into a calm, plain-English Caskade notice.
///
/// Raw Rust debug strings, `AnyhowException`, and stack traces are never
/// surfaced to users, and any accidental pairing link or ticket is redacted.
String mapBridgeError(Object error) {
  if (error is CommandRefusedException) {
    return PairingLinkParser.redact(error.message);
  }
  if (error is FormatException) {
    return PairingLinkParser.redact(error.message);
  }

  final raw = PairingLinkParser.redact(error.toString());
  final lower = raw.toLowerCase();

  if (lower.contains('failed to load dynamic library') ||
      lower.contains('dlopen') ||
      lower.contains('cannot open shared object') ||
      lower.contains('flutter_rust_bridge has not been initialized') ||
      lower.contains('native rust companion bridge is not linked') ||
      error is UnsupportedError) {
    return 'Could not start the Caskade network engine on this device.';
  }

  if (lower.contains('that pairing link has expired') ||
      lower.contains('linkexpired')) {
    return 'That pairing link has expired. Ask Caskade to make a new one.';
  }

  if (lower.contains('does not look like a caskade pairing link') ||
      lower.contains('invalidlink')) {
    return 'That link does not look like a Caskade pairing link. Check that you copied the whole link.';
  }

  if (lower.contains('not a valid caskade device id') ||
      lower.contains('invalid peer address')) {
    return 'That device identifier is not valid.';
  }

  if (lower.contains('no active code pairing session')) {
    return 'No active pairing session was found for that device.';
  }

  if (lower.contains('pairing was cancelled') ||
      lower.contains('clienterror::cancelled')) {
    return 'Pairing was cancelled.';
  }

  if (lower.contains('wake-on-lan timed out')) {
    return 'The device did not wake up in time. Check that Wake-on-LAN is enabled on the PC and that both devices are on the same network.';
  }

  if (lower.contains('no wake-on-lan mac')) {
    return 'No Wake-on-LAN address is saved for that device.';
  }

  if (lower.contains('refused the connection') ||
      lower.contains('clienterror::refused')) {
    return 'That Caskade instance refused the connection. You may need to pair again.';
  }

  if (lower.contains('timed out') ||
      lower.contains('clienterror::timedout') ||
      error is TimeoutException) {
    return 'The connection timed out. Check that your PC is awake and on the same network.';
  }

  if (lower.contains('unexpected message') ||
      lower.contains('malformed') ||
      lower.contains('clienterror::malformed')) {
    return 'Received an unexpected reply from Caskade. Make sure both apps are up to date.';
  }

  if (lower.contains('already been shut down')) {
    return 'The companion connection was closed. Try again.';
  }

  if (lower.contains('could not be read') ||
      lower.contains('local storage error') ||
      lower.contains('keystore') ||
      lower.contains('clienterror::storage')) {
    return 'Could not read local device credentials. Check your device security settings.';
  }

  if (lower.contains('connection interrupted') ||
      lower.contains('connection closed') ||
      lower.contains('stream closed') ||
      lower.contains('connection lost') ||
      lower.contains('no route') ||
      lower.contains('unreachable') ||
      lower.contains('clienterror::transport')) {
    return 'Could not reach that Caskade instance. Check that it is running and on your network.';
  }

  return 'Could not complete that request. Check that Caskade is running and try again.';
}

/// Production transport wired to `rust/` (`caskade-companion-bridge`) via
/// `flutter_rust_bridge`.
///
/// The Rust crate owns the `iroh` endpoint (`ALPN = "caskade/sync/1"`),
/// ed25519 identity in iOS Keychain / Android Keystore, mDNS discovery, and
/// live `Purpose::Control` sessions so grants and device keys never cross
/// into Dart.
class FfiCompanionTransport implements CompanionTransport {
  FfiCompanionTransport({
    bridge_api.CompanionClientHandle? client,
    Future<bridge_api.CompanionClientHandle> Function()? clientFactory,
    SecureKeystoreBridge? keystoreBridge,
    String deviceName = 'Caskade Companion',
    List<Duration> postPairRetryDelays = const <Duration>[
      Duration(milliseconds: 150),
      Duration(milliseconds: 350),
      Duration(milliseconds: 700),
    ],
  }) : _client = client,
       _ownsClient = client == null,
       _clientFactory = clientFactory,
       _keystoreBridge = keystoreBridge,
       _deviceName = deviceName,
       _postPairRetryDelays = postPairRetryDelays {
    if (client != null) {
      _attachClientStreams(client);
    }
  }

  static Future<void>? _bridgeInitFuture;

  bridge_api.CompanionClientHandle? _client;
  Future<bridge_api.CompanionClientHandle>? _clientInitFuture;
  final bool _ownsClient;
  final Future<bridge_api.CompanionClientHandle> Function()? _clientFactory;
  final SecureKeystoreBridge? _keystoreBridge;
  final String _deviceName;
  final List<Duration> _postPairRetryDelays;

  final Map<String, PairedInstance> _pairedById = <String, PairedInstance>{};
  final Map<String, NearbyInstance> _nearbyById = <String, NearbyInstance>{};
  final Map<String, GameSummary> _gamesById = <String, GameSummary>{};
  String? _activeId;
  bool _disposed = false;

  final StreamController<NearbyChange> _nearbyChanges =
      StreamController<NearbyChange>.broadcast();
  final StreamController<String> _forgottenInstanceIds =
      StreamController<String>.broadcast();
  final StreamController<InstanceStatePush> _stateUpdates =
      StreamController<InstanceStatePush>.broadcast();

  StreamSubscription<bridge_api.NearbyEventDto>? _nearbySub;
  StreamSubscription<String>? _forgottenSub;
  final Map<String, StreamSubscription<bridge_protocol.CompanionEvent>>
  _controlSubs = <String, StreamSubscription<bridge_protocol.CompanionEvent>>{};

  @override
  bool get isDemoMode => false;

  @override
  Stream<NearbyChange> get nearbyChanges => _nearbyChanges.stream;

  @override
  Stream<String> get forgottenInstanceIds => _forgottenInstanceIds.stream;

  @override
  Stream<InstanceStatePush> get stateUpdates => _stateUpdates.stream;

  Future<void> _ensureBridgeInitialized() async {
    if (CaskadeCompanionBridge.instance.initialized) {
      return;
    }
    _bridgeInitFuture ??= CaskadeCompanionBridge.init().catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      _bridgeInitFuture = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
    await _bridgeInitFuture;
  }

  Future<bridge_api.CompanionClientHandle> _ensureClient() async {
    if (_disposed) {
      throw StateError('The companion connection was closed. Try again.');
    }
    final existing = _client;
    if (existing != null) {
      return existing;
    }

    final inFlight = _clientInitFuture;
    if (inFlight != null) {
      return inFlight;
    }

    final future = _createClient();
    _clientInitFuture = future;
    try {
      final created = await future;
      if (_disposed) {
        if (_ownsClient) {
          unawaited(created.shutdown().catchError((Object _) {}));
        }
        throw StateError('The companion connection was closed. Try again.');
      }
      _client = created;
      _attachClientStreams(created);
      return created;
    } finally {
      if (identical(_clientInitFuture, future)) {
        _clientInitFuture = null;
      }
    }
  }

  Future<bridge_api.CompanionClientHandle> _createClient() async {
    await _ensureBridgeInitialized();
    final factory = _clientFactory;
    if (factory != null) {
      return factory();
    }

    final keystore = _keystoreBridge ?? createDefaultSecureKeystoreBridge();
    if (_keystoreBridge != null || isSecureKeystorePlatformSupported) {
      final bootstrap = await bootstrapKeystoreClient(
        keystore: keystore,
        me: bridge_protocol.DeviceInfo(
          name: _deviceName,
          kind: bridge_protocol.DeviceKind.handheld,
          os: _currentDeviceOs(),
        ),
        confirmRegenerate: ({required reason, required isMissing}) async =>
            false,
      );
      switch (bootstrap) {
        case KeystoreBootstrapReady(:final client):
          return client;
        case KeystoreBootstrapCancelled(:final reason):
          throw StateError(reason);
        case KeystoreBootstrapUnsupported():
          break;
      }
    }

    return bridge_api.CompanionClientHandle.bindEphemeral(
      deviceName: _deviceName,
    );
  }

  void _attachClientStreams(bridge_api.CompanionClientHandle client) {
    if (_disposed) return;

    _nearbySub ??= client.subscribeNearbyInstances().listen((event) {
      if (_disposed || _nearbyChanges.isClosed) return;
      final mapped = mapNearbyEventDto(event);
      switch (mapped) {
        case NearbyFound(:final instance):
          _nearbyById[instance.id] = instance;
        case NearbyLost(:final instanceId):
          _nearbyById.remove(instanceId);
      }
      _nearbyChanges.add(mapped);
    }, onError: (Object _) {});

    _forgottenSub ??= client.subscribeForgottenPeers().listen((endpointId) {
      if (_disposed || _forgottenInstanceIds.isClosed) return;
      final key = endpointId.trim().toLowerCase();
      _detachControlEventStream(key);
      _pairedById.remove(key);
      if (_activeId == key) {
        _activeId = _pairedById.isEmpty ? null : _pairedById.keys.first;
      }
      _forgottenInstanceIds.add(key);
    }, onError: (Object _) {});
  }

  void _attachControlEventStream(
    bridge_api.CompanionClientHandle client,
    String instanceId,
  ) {
    if (_disposed) return;
    final key = instanceId.trim().toLowerCase();
    if (_controlSubs.containsKey(key)) return;

    final sub = client.subscribeControlEvents(endpointId: key).listen((event) {
      if (_disposed || _stateUpdates.isClosed) return;
      if (event case bridge_protocol.CompanionEvent_State(:final field0)) {
        final existing = _pairedById[key];
        if (existing != null) {
          _pairedById[key] = _applyState(existing, field0);
        }
        _stateUpdates.add(mapInstanceStatePush(key, field0));
      }
    }, onError: (Object _) {});
    _controlSubs[key] = sub;
  }

  void _detachControlEventStream(String instanceId) {
    final key = instanceId.trim().toLowerCase();
    final sub = _controlSubs.remove(key);
    if (sub != null) {
      unawaited(sub.cancel());
    }
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on CommandRefusedException {
      rethrow;
    } on FormatException {
      rethrow;
    } catch (error) {
      throw StateError(mapBridgeError(error));
    }
  }

  @override
  Future<CompanionSnapshot> loadInitial() => _guard(() async {
    final client = await _ensureClient();
    final peerSummaries = await client.pairedPeers();
    final nearbyDtos = await client.nearbyInstances();

    _pairedById.clear();
    for (final summary in peerSummaries) {
      final instance = _instanceFromSummary(summary);
      _pairedById[instance.id] = instance;
    }

    _nearbyById.clear();
    for (final dto in nearbyDtos) {
      final nearby = mapNearbyDeviceDto(dto);
      _nearbyById[nearby.id] = nearby;
    }

    if (_activeId == null || !_pairedById.containsKey(_activeId)) {
      _activeId = _pairedById.isEmpty ? null : _pairedById.keys.first;
    }

    final initialActiveId = _activeId;
    if (initialActiveId != null) {
      _attachControlEventStream(client, initialActiveId);
      try {
        // Use the same bounded dial and initial state read as foreground
        // reconnects so an absent host still yields the saved device list.
        final state = await client.resumeControlSession(
          endpointId: initialActiveId,
        );
        final current = _pairedById[initialActiveId];
        if (current != null) {
          _pairedById[initialActiveId] = _applyState(
            current,
            state,
            lastSync: DateTime.now(),
          );
        }
      } catch (_) {
        // Leave paired instance marked offline if unreachable during startup.
      }
    }

    return CompanionSnapshot(
      pairedInstances: List<PairedInstance>.unmodifiable(_pairedById.values),
      nearbyInstances: List<NearbyInstance>.unmodifiable(_nearbyById.values),
      games: const <GameSummary>[],
      activeInstanceId: _activeId,
    );
  });

  @override
  Future<PairedInstance> selectInstance(String instanceId) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    final state = await client.connectControl(endpointId: key);
    final existing = await _resolveOrLoadInstance(client, key);
    final updated = _applyState(existing, state, lastSync: DateTime.now());
    _pairedById[key] = updated;
    _activeId = key;
    return updated;
  });

  @override
  Future<PairedInstance> syncNow(String instanceId) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    final reply = await client.sendControlCommand(
      endpointId: key,
      command: const bridge_protocol.CompanionCommand.syncNow(),
    );
    _assertCommandAccepted(reply, fallbackMessage: 'Sync was refused.');

    final existing = await _resolveOrLoadInstance(client, key);
    final stateReply = await client.sendControlCommand(
      endpointId: key,
      command: const bridge_protocol.CompanionCommand.getState(),
    );
    final updated = switch (stateReply) {
      bridge_protocol.CompanionEvent_State(:final field0) => _applyState(
        existing,
        field0,
        lastSync: DateTime.now(),
      ),
      _ => existing.copyWith(
        link: existing.link.isReachable ? existing.link : LinkQuality.lan,
        lastSync: DateTime.now(),
      ),
    };
    _pairedById[key] = updated;
    return updated;
  });

  @override
  Future<GamesPage> listGamesPage(
    String instanceId, {
    int offset = 0,
    int limit = GamesPage.maxPageSize,
  }) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    final clampedOffset = GamesPage.clampOffset(offset);
    final clampedLimit = GamesPage.clampLimit(limit);
    _attachControlEventStream(client, key);

    final reply = await client.sendControlCommand(
      endpointId: key,
      command: bridge_protocol.CompanionCommand.listGames(
        offset: clampedOffset,
        limit: clampedLimit,
      ),
    );

    return switch (reply) {
      bridge_protocol.CompanionEvent_Games(:final games, :final total) => () {
        final mapped = games.map(mapCompanionGame).toList(growable: false);
        for (final game in mapped) {
          _gamesById[game.id] = game;
        }
        return GamesPage(
          games: List<GameSummary>.unmodifiable(mapped),
          total: total.toInt(),
          offset: clampedOffset,
          limit: clampedLimit,
        );
      }(),
      bridge_protocol.CompanionEvent_CommandResult(ok: false, :final message) =>
        throw CommandRefusedException(
          message ?? 'Could not load the library from Caskade.',
        ),
      _ => throw StateError(
        'Received an unexpected reply from Caskade. Make sure both apps are up to date.',
      ),
    };
  });

  @override
  Future<PairedInstance> wakeInstance(String instanceId) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    final existing = await _resolveOrLoadInstance(client, key);
    final awake = await client.wakePeer(
      endpointId: key,
      macs: existing.wakeMacs,
    );
    if (!awake) {
      throw StateError('Cancelled waking ${existing.name}.');
    }
    return selectInstance(key);
  });

  @override
  Future<void> cancelWake(String instanceId) => _guard(() async {
    final client = _client;
    if (client == null) return;
    await client.cancelWakePeer(endpointId: instanceId.trim().toLowerCase());
  });

  @override
  Future<CodePairingSession> startCodePairing(String nearbyDeviceId) =>
      _guard(() async {
        final client = await _ensureClient();
        final nearby = _nearbyById[nearbyDeviceId];
        final info = await client.startCodePairing(
          endpointId: nearbyDeviceId,
          directAddrs: nearby?.addrs ?? const <String>[],
        );
        return CodePairingSession(
          deviceId: info.endpointId,
          deviceName: info.deviceName,
          kind: _mapDeviceKind(info.kind),
          os: _mapDeviceOs(info.os),
          code: info.code,
          expiresAt: DateTime.fromMillisecondsSinceEpoch(
            info.expiresAtMs.toInt(),
          ),
        );
      });

  @override
  Future<PairedInstance> confirmCodePairing(String deviceId) =>
      _guard(() async {
        final client = await _ensureClient();
        final summary = await client.confirmCodePairing(endpointId: deviceId);
        return _registerPairedSummary(client, summary);
      });

  @override
  Future<void> cancelCodePairing(String deviceId) => _guard(() async {
    final client = _client;
    if (client == null) return;
    await client.cancelCodePairing(endpointId: deviceId);
  });

  @override
  Future<PairedInstance> acceptPairingLink(String rawLink) => _guard(() async {
    final client = await _ensureClient();
    final summary = await client.pairWithLink(rawLink: rawLink);
    return _registerPairedSummary(client, summary);
  });

  @override
  Future<void> forgetInstance(String instanceId) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _detachControlEventStream(key);
    await client.forgetPeerAndNotify(endpointId: key);
    _pairedById.remove(key);
    if (_activeId == key) {
      _activeId = _pairedById.isEmpty ? null : _pairedById.keys.first;
    }
  });

  @override
  Future<GameDetails> getGameDetails(
    String instanceId,
    String gameId,
  ) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    final reply = await client.sendControlCommand(
      endpointId: key,
      command: bridge_protocol.CompanionCommand.getGameDetails(gameId: gameId),
    );
    return switch (reply) {
      bridge_protocol.CompanionEvent_GameDetails(:final field0) =>
        _mapGameDetailsPayload(field0),
      bridge_protocol.CompanionEvent_CommandResult(:final ok, :final message) =>
        () {
          if (!ok) {
            throw CommandRefusedException(
              (message != null && message.trim().isNotEmpty)
                  ? message.trim()
                  : 'Could not load game details.',
            );
          }
          final cached = _gamesById[gameId];
          return cached != null
              ? GameDetails.fallbackFromSummary(cached)
              : GameDetails(gameId: gameId, isFallback: true);
        }(),
      _ => () {
        final cached = _gamesById[gameId];
        return cached != null
            ? GameDetails.fallbackFromSummary(cached)
            : GameDetails(gameId: gameId, isFallback: true);
      }(),
    };
  });

  @override
  Future<PairedInstance> launchGame(
    String instanceId,
    String gameId, {
    String? releaseId,
  }) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    final reply = await client.sendControlCommand(
      endpointId: key,
      command: bridge_protocol.CompanionCommand.launchGame(
        gameId: gameId,
        releaseId: releaseId,
      ),
    );
    _assertCommandAccepted(reply, fallbackMessage: 'Could not launch game.');

    final existing = await _resolveOrLoadInstance(client, key);
    final stateReply = await client.sendControlCommand(
      endpointId: key,
      command: const bridge_protocol.CompanionCommand.getState(),
    );
    final updated = switch (stateReply) {
      bridge_protocol.CompanionEvent_State(:final field0) => _applyState(
        existing,
        field0,
      ),
      _ => existing.copyWith(
        runningGameId: gameId,
        runningGameTitle: _gamesById[gameId]?.title ?? gameId,
      ),
    };
    _pairedById[key] = updated;
    return updated;
  });

  @override
  Future<PairedInstance> stopGame(String instanceId) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    final existing = await _resolveOrLoadInstance(client, key);
    final reply = await client.sendControlCommand(
      endpointId: key,
      command: bridge_protocol.CompanionCommand.stopGame(
        gameId: existing.runningGameId,
      ),
    );
    _assertCommandAccepted(reply, fallbackMessage: 'Could not stop game.');

    final stateReply = await client.sendControlCommand(
      endpointId: key,
      command: const bridge_protocol.CompanionCommand.getState(),
    );
    final updated = switch (stateReply) {
      bridge_protocol.CompanionEvent_State(:final field0) => _applyState(
        existing,
        field0,
      ),
      _ => existing.copyWith(runningGameId: null, runningGameTitle: null),
    };
    _pairedById[key] = updated;
    return updated;
  });

  @override
  Future<GameSummary> toggleFavourite(String gameId) => _guard(() async {
    final client = await _ensureClient();
    final key =
        _activeId ?? (_pairedById.isEmpty ? null : _pairedById.keys.first);
    if (key == null) {
      throw StateError('No paired Caskade instance is selected.');
    }
    _attachControlEventStream(client, key);
    final reply = await client.sendControlCommand(
      endpointId: key,
      command: bridge_protocol.CompanionCommand.toggleFavourite(gameId: gameId),
    );
    _assertCommandAccepted(
      reply,
      fallbackMessage: 'Could not update favourite.',
    );

    final existing = _gamesById[gameId];
    final updated = existing != null
        ? existing.copyWith(favourite: !existing.favourite)
        : GameSummary(
            id: gameId,
            title: gameId,
            platform: 'PC',
            source: 'Caskade',
            status: GameStatus.installed,
            playtime: Duration.zero,
            favourite: true,
            accentSeed: _accentSeedForId(gameId),
          );
    _gamesById[gameId] = updated;
    return updated;
  });

  @override
  Future<PairedInstance> setConsoleMode(
    String instanceId, {
    required bool enabled,
  }) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    final reply = await client.sendControlCommand(
      endpointId: key,
      command: bridge_protocol.CompanionCommand.setConsoleMode(
        enabled: enabled,
      ),
    );
    _assertCommandAccepted(
      reply,
      fallbackMessage: 'Could not change console mode.',
    );

    final existing = await _resolveOrLoadInstance(client, key);
    final updated = existing.copyWith(
      consoleMode: enabled,
      link: existing.link.isReachable ? existing.link : LinkQuality.lan,
    );
    _pairedById[key] = updated;
    return updated;
  });

  @override
  Future<void> sendPadAction(String instanceId, PadAction action) =>
      _guard(() async {
        final client = await _ensureClient();
        final key = instanceId.trim().toLowerCase();
        _attachControlEventStream(client, key);
        final reply = await client.sendControlCommand(
          endpointId: key,
          command: bridge_protocol.CompanionCommand.padAction(
            action: action.wireName,
          ),
        );
        _assertCommandAccepted(reply, fallbackMessage: 'Action was refused.');
      });

  @override
  Future<void> sendTextEntry(
    String instanceId,
    String text, {
    bool submit = false,
  }) => _guard(() async {
    final payload = TextEntryPayload.sanitised(text, submit: submit);
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    final reply = await client.sendControlCommand(
      endpointId: key,
      command: bridge_protocol.CompanionCommand.typeText(
        text: payload.text,
        submit: payload.submit,
      ),
    );
    _assertCommandAccepted(reply, fallbackMessage: 'Text entry was refused.');
  });

  @override
  Future<void> openView(String instanceId, RemoteView view) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    final reply = await client.sendControlCommand(
      endpointId: key,
      command: bridge_protocol.CompanionCommand.openView(route: view.route),
    );
    _assertCommandAccepted(reply, fallbackMessage: 'Could not open view.');
  });

  @override
  Future<void> sendPowerAction(String instanceId, HostPowerAction action) =>
      _guard(() async {
        final client = await _ensureClient();
        final key = instanceId.trim().toLowerCase();
        _attachControlEventStream(client, key);
        final reply = await client.powerAction(
          endpointId: key,
          action: _toBridgePowerAction(action),
        );
        _assertCommandAccepted(
          reply,
          fallbackMessage: 'Power action was refused.',
        );
        final existing = _pairedById[key];
        if (existing != null) {
          _pairedById[key] = existing.copyWith(
            link: LinkQuality.offline,
            runningGameId: null,
            runningGameTitle: null,
          );
        }
      });

  @override
  Future<InstallRequestReceipt> requestInstall(
    String instanceId,
    InstallLink link,
  ) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    // The URL is validated again in Rust and never logged.
    final reply = await client.requestInstall(endpointId: key, url: link.url);
    return mapInstallRequestReply(reply);
  });

  @override
  Future<void> pairStream(String instanceId, String code) => _guard(() async {
    if (!isStreamPairingCode(code)) {
      throw const StreamPairingRefusedException(
        'The code is four digits.',
        code: StreamPairRefusalCode.invalidCode,
      );
    }
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    _attachControlEventStream(client, key);
    final reply = await client.pairStream(endpointId: key, code: code.trim());
    mapStreamPairReply(reply);
  });

  @override
  Future<PairedInstance?> setWakeMacOverride(
    String instanceId,
    List<String> wakeMacs,
  ) => _guard(() async {
    final client = await _ensureClient();
    final key = instanceId.trim().toLowerCase();
    final existing = await _resolveOrLoadInstance(client, key);
    final hasNonEmpty = wakeMacs.any((m) => m.trim().isNotEmpty);
    final normalised = WakeMacParser.normaliseList(wakeMacs);
    if (hasNonEmpty && normalised.isEmpty) {
      throw const FormatException(
        'Enter a valid MAC address such as aa:bb:cc:dd:ee:ff.',
      );
    }

    if (normalised.isEmpty) {
      final restored = existing.discoveredWolMacs;
      await client.setPeerWakeMacs(
        endpointId: key,
        wakeMacs: restored,
        userEdited: false,
      );
      final updated = existing.copyWith(
        canWake: restored.isNotEmpty,
        wakeMacs: restored,
        wakeMacsUserEdited: false,
        wakeMacsAutoDiscovered: restored.isNotEmpty,
      );
      _pairedById[key] = updated;
      return updated;
    }

    final persisted = await client.setPeerWakeMacs(
      endpointId: key,
      wakeMacs: normalised,
      userEdited: true,
    );
    final updated = existing.copyWith(
      canWake: persisted.isNotEmpty,
      wakeMacs: List<String>.unmodifiable(persisted),
      wakeMacsUserEdited: true,
      wakeMacsAutoDiscovered: false,
    );
    _pairedById[key] = updated;
    return updated;
  });

  @override
  Future<Uint8List?> fetchGameThumbnail(
    String instanceId,
    String gameId,
    ThumbnailKind kind,
  ) async {
    // Desktop Caskade serves library metadata on Purpose::Control; thumbnail
    // streams fall back gracefully to generated artwork when unavailable.
    return null;
  }

  @override
  Future<void> suspendConnections() async {
    if (_disposed) return;
    final subs = _controlSubs.values.toList(growable: false);
    _controlSubs.clear();
    for (final sub in subs) {
      unawaited(sub.cancel());
    }
    for (final entry in _pairedById.entries.toList()) {
      if (entry.value.link.isReachable ||
          entry.value.link == LinkQuality.reconnecting) {
        _pairedById[entry.key] = entry.value.copyWith(
          link: LinkQuality.offline,
        );
      }
    }
    final client = _client;
    if (client == null) return;
    try {
      await client.suspendControlSessions();
    } catch (_) {
      // Best-effort suspend while entering background or losing network.
    }
  }

  @override
  Future<PairedInstance?> resumeConnection(String instanceId) =>
      _guard(() async {
        final client = await _ensureClient();
        final key = instanceId.trim().toLowerCase();
        _attachControlEventStream(client, key);
        final state = await client.resumeControlSession(endpointId: key);
        final existing = await _resolveOrLoadInstance(client, key);
        final updated = _applyState(existing, state, lastSync: DateTime.now());
        _pairedById[key] = updated;
        _activeId = key;
        return updated;
      });

  @override
  Future<void> notifyNetworkChange() async {
    if (_disposed) return;
    final client = _client;
    if (client == null) return;
    try {
      await client.notifyNetworkChange();
    } catch (_) {
      // Best-effort path re-probe; resumeConnection surfaces real errors.
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final client = _client;
    _client = null;
    if (client != null && _ownsClient) {
      try {
        await client.shutdown();
      } catch (_) {
        // Best-effort cleanup during teardown.
      }
    }
    final nearbySub = _nearbySub;
    _nearbySub = null;
    if (nearbySub != null) {
      unawaited(nearbySub.cancel());
    }
    final forgottenSub = _forgottenSub;
    _forgottenSub = null;
    if (forgottenSub != null) {
      unawaited(forgottenSub.cancel());
    }
    final subs = _controlSubs.values.toList(growable: false);
    _controlSubs.clear();
    for (final sub in subs) {
      unawaited(sub.cancel());
    }
    await _nearbyChanges.close();
    await _forgottenInstanceIds.close();
    await _stateUpdates.close();
  }

  Future<PairedInstance> _registerPairedSummary(
    bridge_api.CompanionClientHandle client,
    bridge_api.PairedPeerSummary summary,
  ) async {
    final key = summary.endpointId.trim().toLowerCase();
    _nearbyById.remove(key);
    var instance = _instanceFromSummary(summary);
    _pairedById[key] = instance;
    _activeId = key;
    _attachControlEventStream(client, key);
    for (var attempt = 0; attempt <= _postPairRetryDelays.length; attempt++) {
      if (_disposed) break;
      try {
        final state = await client.connectControl(endpointId: key);
        instance = _applyState(instance, state, lastSync: DateTime.now());
        _pairedById[key] = instance;
        break;
      } catch (_) {
        if (attempt == _postPairRetryDelays.length) {
          // Pairing succeeded; control session can connect on selection or retry.
          break;
        }
        await Future<void>.delayed(_postPairRetryDelays[attempt]);
      }
    }
    return instance;
  }

  Future<PairedInstance> _resolveOrLoadInstance(
    bridge_api.CompanionClientHandle client,
    String key,
  ) async {
    final cached = _pairedById[key];
    if (cached != null) return cached;
    final summaries = await client.pairedPeers();
    for (final summary in summaries) {
      final mapped = _instanceFromSummary(summary);
      _pairedById.putIfAbsent(mapped.id, () => mapped);
    }
    final loaded = _pairedById[key];
    if (loaded != null) return loaded;
    throw StateError(
      'That Caskade instance is not paired. Pair with it from the Devices tab first.',
    );
  }

  PairedInstance _instanceFromSummary(bridge_api.PairedPeerSummary summary) {
    final key = summary.endpointId.trim().toLowerCase();
    final wakeMacs = WakeMacParser.normaliseList(summary.wakeMacs);
    final userEdited = summary.wakeMacsUserEdited && wakeMacs.isNotEmpty;
    final autoDiscovered = !userEdited && wakeMacs.isNotEmpty;
    return PairedInstance(
      id: key,
      name: summary.deviceName,
      kind: _mapDeviceKind(summary.kind),
      os: _mapDeviceOs(summary.os),
      link: LinkQuality.offline,
      activeAccount: 'Default',
      consoleMode:
          summary.kind == bridge_protocol.DeviceKind.tv ||
          summary.kind == bridge_protocol.DeviceKind.handheld,
      canWake: wakeMacs.isNotEmpty,
      wakeMacs: wakeMacs,
      wakeMacsAutoDiscovered: autoDiscovered,
      wakeMacsUserEdited: userEdited,
      discoveredWolMacs: autoDiscovered ? wakeMacs : const <String>[],
    );
  }

  PairedInstance _applyState(
    PairedInstance current,
    bridge_protocol.InstanceState state, {
    DateTime? lastSync,
  }) {
    final incomingMacs = WakeMacParser.normaliseList(state.wolMacs);
    final nextDiscovered = incomingMacs.isNotEmpty
        ? incomingMacs
        : current.discoveredWolMacs;
    final shouldAdoptMacs =
        !current.wakeMacsUserEdited && incomingMacs.isNotEmpty;
    return current.copyWith(
      name: state.deviceName.trim().isEmpty ? current.name : state.deviceName,
      activeAccount: state.activeAccount ?? current.activeAccount,
      consoleMode: state.consoleMode,
      wakeMacs: shouldAdoptMacs ? incomingMacs : current.wakeMacs,
      wakeMacsAutoDiscovered: shouldAdoptMacs
          ? true
          : current.wakeMacsAutoDiscovered,
      discoveredWolMacs: nextDiscovered,
      powerCapabilities: _mapPowerCapabilities(state.powerCapabilities),
      canRequestInstall: state.canRequestInstall,
      streamHostId: state.streamHostId,
      canPairStream: state.canPairStream,
      runningGameId: state.runningGameId,
      runningGameTitle: state.runningGameTitle,
      link: current.link.isReachable ? current.link : LinkQuality.lan,
      lastSync: lastSync,
    );
  }

  void _assertCommandAccepted(
    bridge_protocol.CompanionEvent reply, {
    required String fallbackMessage,
  }) {
    switch (reply) {
      case bridge_protocol.CompanionEvent_CommandResult(ok: true):
        return;
      case bridge_protocol.CompanionEvent_CommandResult(
        ok: false,
        :final message,
      ):
        throw CommandRefusedException(
          (message != null && message.trim().isNotEmpty)
              ? message
              : fallbackMessage,
        );
      default:
        throw StateError(
          'Received an unexpected reply from Caskade. Make sure both apps are up to date.',
        );
    }
  }
}

DeviceKind _mapDeviceKind(bridge_protocol.DeviceKind kind) {
  return switch (kind) {
    bridge_protocol.DeviceKind.desktop => DeviceKind.desktop,
    bridge_protocol.DeviceKind.laptop => DeviceKind.laptop,
    bridge_protocol.DeviceKind.handheld => DeviceKind.handheld,
    bridge_protocol.DeviceKind.tv => DeviceKind.tv,
  };
}

DeviceOs _mapDeviceOs(bridge_protocol.DeviceOs os) {
  return switch (os) {
    bridge_protocol.DeviceOs.linux => DeviceOs.linux,
    bridge_protocol.DeviceOs.windows => DeviceOs.windows,
    bridge_protocol.DeviceOs.mac => DeviceOs.mac,
  };
}

HostPowerCapabilities _mapPowerCapabilities(
  bridge_protocol.PowerCapabilities caps,
) {
  return HostPowerCapabilities(
    sleep: caps.sleep,
    reboot: caps.reboot,
    shutdown: caps.shutdown,
  );
}

bridge_protocol.PowerAction _toBridgePowerAction(HostPowerAction action) {
  return switch (action) {
    HostPowerAction.sleep => bridge_protocol.PowerAction.sleep,
    HostPowerAction.reboot => bridge_protocol.PowerAction.reboot,
    HostPowerAction.shutdown => bridge_protocol.PowerAction.shutdown,
  };
}

GameDetails _mapGameDetailsPayload(bridge_details.GameDetailsPayload dto) {
  return GameDetails(
    gameId: dto.gameId,
    releases: [
      for (final release in dto.releases)
        GameRelease(
          id: release.id,
          label: release.label,
          store: release.store,
          platform: release.platform,
          status: _mapGameStatus(release.status),
          playtime: Duration(milliseconds: release.playtimeMs.toInt()),
          installSizeBytes: release.installSizeBytes?.toInt(),
          isPreferred: release.isPreferred,
        ),
    ],
    playtimeSources: [
      for (final src in dto.playtimeSources)
        PlaytimeSource(
          source: src.source,
          playtime: Duration(milliseconds: src.playtimeMs.toInt()),
        ),
    ],
    tags: List<String>.unmodifiable(dto.tags),
    ageRating: dto.ageRating,
    recentSessions: [
      for (final session in dto.recentSessions)
        RecentPlaySession(
          startedAt: DateTime.fromMillisecondsSinceEpoch(
            session.startedAtMs.toInt(),
          ),
          duration: Duration(milliseconds: session.durationMs.toInt()),
          deviceName: session.deviceName,
        ),
    ],
    achievements: dto.achievements == null
        ? null
        : AchievementSummary(
            unlocked: dto.achievements!.unlocked,
            total: dto.achievements!.total,
            recentUnlocked: List<String>.unmodifiable(
              dto.achievements!.recentUnlocked,
            ),
          ),
    saves: dto.saves == null
        ? null
        : SaveSummary(
            slotCount: dto.saves!.slotCount,
            lastSyncedAt: dto.saves!.lastSyncedAtMs == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(
                    dto.saves!.lastSyncedAtMs!.toInt(),
                  ),
            locationLabel: dto.saves!.locationLabel,
            readOnlyNote:
                dto.saves!.readOnlyNote ?? SaveSummary.defaultReadOnlyNote,
          ),
  );
}

GameStatus _mapGameStatus(bridge_protocol.CompanionGameStatus status) {
  return switch (status) {
    bridge_protocol.CompanionGameStatus.installed => GameStatus.installed,
    bridge_protocol.CompanionGameStatus.available => GameStatus.available,
    bridge_protocol.CompanionGameStatus.emulated => GameStatus.emulated,
    bridge_protocol.CompanionGameStatus.missing => GameStatus.missing,
  };
}

bridge_protocol.DeviceOs _currentDeviceOs() {
  if (Platform.isMacOS || Platform.isIOS) {
    return bridge_protocol.DeviceOs.mac;
  }
  if (Platform.isWindows) {
    return bridge_protocol.DeviceOs.windows;
  }
  return bridge_protocol.DeviceOs.linux;
}

int _accentSeedForId(String id) {
  var hash = 0;
  for (final codeUnit in id.codeUnits) {
    hash = ((hash * 31) + codeUnit) & 0x7fffffff;
  }
  return hash % 8;
}

int? _parseReleaseYear(String? releaseDate) {
  if (releaseDate == null || releaseDate.length < 4) return null;
  final match = RegExp(r'\b(19|20)\d{2}\b').firstMatch(releaseDate);
  if (match == null) return null;
  return int.tryParse(match.group(0)!);
}
