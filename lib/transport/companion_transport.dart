import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;

import '../data/library_cache.dart';
import '../data/thumbnail_cache.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/game_detail.dart';
import '../models/install_request.dart';
import '../models/remote_command.dart';
import '../models/stream_handoff.dart';

/// Exception thrown when a paired Caskade host explicitly refuses a remote
/// command via `CommandResult { ok: false, message: ... }` (for example an
/// age-limit admin PIN denial, cancelled launch choice, or save conflict).
///
/// [toString] returns [message] verbatim so the UI can display the host's exact
/// refusal reason without noisy Dart exception prefixes.
class CommandRefusedException implements Exception {
  const CommandRefusedException(this.message);

  /// Verbatim refusal reason from `CommandResult.message`.
  final String message;

  @override
  String toString() => message;
}

/// A host's refusal of `CompanionCommand::RequestInstall`, with the wire
/// `code` when it gave one.
class InstallRequestRefusedException extends CommandRefusedException {
  const InstallRequestRefusedException(super.message, {this.code});

  final InstallRefusalCode? code;
}

/// A host's refusal of a Moonlight pairing code relayed with
/// `CompanionCommand::PairStream`, with the wire `code` when it gave one.
class StreamPairingRefusedException extends CommandRefusedException {
  const StreamPairingRefusedException(super.message, {this.code});

  final StreamPairRefusalCode? code;
}

/// A host's acceptance of `CompanionCommand::RequestInstall`: the install now
/// waits for confirmation on the desktop.
@immutable
class InstallRequestReceipt {
  const InstallRequestReceipt({this.requestId});

  /// The host's install request id (`CommandResult.requestId`).
  final String? requestId;
}

/// Incremental mDNS LAN discovery update streamed by [CompanionTransport].
sealed class NearbyChange {
  const NearbyChange();
}

/// A Caskade instance was discovered or updated its `_caskade._udp` mDNS
/// announcement on the local network.
final class NearbyFound extends NearbyChange {
  const NearbyFound(this.instance);

  final NearbyInstance instance;
}

/// A previously discovered Caskade instance expired from the local network.
final class NearbyLost extends NearbyChange {
  const NearbyLost(this.instanceId);

  final String instanceId;
}

/// Live host state push received over an open `Purpose::Control` stream
/// (`CompanionEvent::State`).
class InstanceStatePush {
  const InstanceStatePush({
    required this.instanceId,
    required this.deviceName,
    required this.consoleMode,
    this.activeAccount,
    this.runningGameId,
    this.runningGameTitle,
    this.runningSessionId,
    this.wolMacs = const <String>[],
    this.powerCapabilities = HostPowerCapabilities.none,
    this.canRequestInstall = false,
    this.streamHostId,
    this.canPairStream = false,
    this.link = LinkQuality.lan,
  });

  final String instanceId;
  final String deviceName;
  final String? activeAccount;
  final bool consoleMode;
  final String? runningGameId;
  final String? runningGameTitle;
  final String? runningSessionId;
  final List<String> wolMacs;
  final HostPowerCapabilities powerCapabilities;
  final bool canRequestInstall;
  final String? streamHostId;
  final bool canPairStream;
  final LinkQuality link;
}

/// Snapshot of the companion transport's current state.
class CompanionSnapshot {
  const CompanionSnapshot({
    required this.pairedInstances,
    required this.nearbyInstances,
    required this.games,
    this.activeInstanceId,
  });

  final List<PairedInstance> pairedInstances;
  final List<NearbyInstance> nearbyInstances;
  final List<GameSummary> games;
  final String? activeInstanceId;
}

/// Abstract transport connecting the Flutter UI to a paired Caskade instance.
///
/// In production this is backed by [FfiCompanionTransport], which bridges via
/// `flutter_rust_bridge` into `caskade-companion-bridge` (`iroh` QUIC + TLS 1.3
/// over `caskade/sync/1` with mDNS LAN discovery and OS keychain identity).
/// During offline UI development and widget tests, [DemoCompanionTransport]
/// provides an in-memory fixture household with zero network I/O.
abstract class CompanionTransport {
  /// Whether this transport is using local demo fixtures rather than live peers.
  bool get isDemoMode;

  /// Emits endpoint IDs of paired instances that ended pairing remotely via
  /// an incoming `Purpose::Forget` session.
  Stream<String> get forgottenInstanceIds => const Stream<String>.empty();

  /// Stream of live `CompanionEvent::State` pushes received over open
  /// `Purpose::Control` sessions (game started/exited, account changed,
  /// console mode toggled on the desktop host).
  Stream<InstanceStatePush> get stateUpdates =>
      const Stream<InstanceStatePush>.empty();

  /// Loads initial paired devices, nearby mDNS announcements, and cached games.
  Future<CompanionSnapshot> loadInitial();

  /// Stream of live mDNS (`_caskade._udp`) nearby additions and removals.
  ///
  /// Defaults to an empty stream for transports and test fakes that only
  /// supply an initial snapshot.
  Stream<NearbyChange> get nearbyChanges => const Stream<NearbyChange>.empty();

  /// Selects a paired Caskade instance as the active control target.
  Future<PairedInstance> selectInstance(String instanceId);

  /// Requests an immediate library sync with `instanceId`.
  Future<PairedInstance> syncNow(String instanceId);

  /// Fetches a bounded page (`1..=200`) of library summaries from `instanceId`
  /// via `CompanionCommand::ListGames { offset, limit }`.
  Future<GamesPage> listGamesPage(
    String instanceId, {
    int offset = 0,
    int limit = GamesPage.maxPageSize,
  });

  /// Sends a Wake-on-LAN packet to an offline paired instance and waits until
  /// it responds over LAN.
  Future<PairedInstance> wakeInstance(String instanceId);

  /// Cancels an in-flight Wake-on-LAN attempt for `instanceId`, if any.
  Future<void> cancelWake(String instanceId) async {}

  /// Begins 6-digit code pairing (`caskade_sync::CodePairing`) with a nearby
  /// device announced over mDNS.
  Future<CodePairingSession> startCodePairing(String nearbyDeviceId);

  /// Confirms the 6-digit code matches what the desktop Caskade instance shows.
  Future<PairedInstance> confirmCodePairing(String deviceId);

  /// Cancels an active code pairing session.
  Future<void> cancelCodePairing(String deviceId);

  /// Pairs using a pasted or deep-linked `caskade://pair?t=…` single-use link.
  Future<PairedInstance> acceptPairingLink(String rawLink);

  /// Ends the pairing with `instanceId` without deleting anything on either side.
  Future<void> forgetInstance(String instanceId);

  /// Fetches full game details (releases, playtime sources, tags, age rating,
  /// recent sessions, read-only saves & achievements) for `gameId` from
  /// `instanceId` via `GetGameDetails`.
  Future<GameDetails> getGameDetails(String instanceId, String gameId);

  /// Starts `gameId` on `instanceId` (`Purpose::Play` / `Purpose::Control`),
  /// optionally targeting a specific [releaseId] when a game has multiple
  /// installs or releases.
  Future<PairedInstance> launchGame(
    String instanceId,
    String gameId, {
    String? releaseId,
  });

  /// Stops the currently running game on `instanceId`.
  Future<PairedInstance> stopGame(String instanceId);

  /// Toggles favourite state for `gameId` and queues it for sync.
  Future<GameSummary> toggleFavourite(String gameId);

  /// Switches the connected instance between desktop mode and console mode.
  Future<PairedInstance> setConsoleMode(
    String instanceId, {
    required bool enabled,
  });

  /// Sends a normalised gamepad/navigation action to the connected instance.
  Future<void> sendPadAction(String instanceId, PadAction action);

  /// Forwards mobile keyboard text input into the connected instance's active
  /// search field or console-mode text input (`CompanionCommand::TypeText`).
  Future<void> sendTextEntry(
    String instanceId,
    String text, {
    bool submit = false,
  }) async {}

  /// Navigates the connected Caskade window to a top-level view.
  Future<void> openView(String instanceId, RemoteView view);

  /// Requests a host OS power action (`sleep`, `reboot`, `shutdown`) on
  /// `instanceId` via `CompanionCommand::PowerAction`.
  Future<void> sendPowerAction(
    String instanceId,
    HostPowerAction action,
  ) async {}

  /// Asks `instanceId` to queue an install from [link] for its user to
  /// confirm (`CompanionCommand::RequestInstall`).
  ///
  /// Throws [InstallRequestRefusedException] when the host refuses, and
  /// [StateError] when it can't be reached.
  Future<InstallRequestReceipt> requestInstall(
    String instanceId,
    InstallLink link,
  );

  /// Relays the four-digit [code] the phone's Moonlight shows while it pairs
  /// with `instanceId`'s streaming host (`CompanionCommand::PairStream`).
  ///
  /// Throws [StreamPairingRefusedException] when the host refuses, and
  /// [StateError] when it can't be reached.
  Future<void> pairStream(String instanceId, String code) async {
    throw const StreamPairingRefusedException(
      'This connection can\'t pair Moonlight.',
      code: StreamPairRefusalCode.unavailable,
    );
  }

  /// Persists a manual Wake-on-LAN MAC override for `instanceId`, or clears it
  /// when [wakeMacs] is empty so future host-advertised `wolMacs` can be
  /// learned automatically.
  Future<PairedInstance?> setWakeMacOverride(
    String instanceId,
    List<String> wakeMacs,
  ) async => null;

  /// Fetches a bounded pre-generated thumbnail (`320 px` cover or `960 px`
  /// hero) for `gameId` from `instanceId`, or returns `null` when unavailable.
  Future<Uint8List?> fetchGameThumbnail(
    String instanceId,
    String gameId,
    ThumbnailKind kind,
  ) async => null;

  /// Suspends active `Purpose::Control` streams while backgrounded or offline
  /// so idle QUIC keep-alive / reader tasks do not drain battery.
  ///
  /// Preserves paired credentials and cached library metadata for fast resume.
  Future<void> suspendConnections() async {}

  /// Re-establishes the live `Purpose::Control` stream for `instanceId` after
  /// resuming or switching networks, returning the refreshed [PairedInstance]
  /// state (or `null` when unsupported).
  Future<PairedInstance?> resumeConnection(String instanceId) async => null;

  /// Notifies the underlying `iroh` endpoint of an OS network interface
  /// transition (for example Wi-Fi <-> cellular handoff) so it re-probes paths.
  Future<void> notifyNetworkChange() async {}

  /// Releases any open sessions, stream subscriptions, or native handles owned
  /// by this transport.
  Future<void> dispose() async {}
}
