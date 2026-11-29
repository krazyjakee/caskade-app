import 'dart:async';
import 'dart:typed_data';

import '../data/library_cache.dart';
import '../data/thumbnail_cache.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/game_detail.dart';
import '../models/install_request.dart';
import '../models/remote_command.dart';
import '../models/stream_handoff.dart';
import 'companion_transport.dart';

/// Offline fixture transport for UI development, previews, and widget tests.
///
/// Mirrors Caskade's `CASKADE_FIXTURES=1` philosophy: realistic household
/// devices, pairing flows, and library games with zero network access.
/// The demo living-room TV's streaming host id, as its Moonlight knows it.
const String demoStreamHostId = '5d1c6a2e-8f43-4b7a-9c0e-2a6b3f4d5e71';

class DemoCompanionTransport implements CompanionTransport {
  DemoCompanionTransport()
    : _paired = [
        PairedInstance(
          id: 'demo-living-room-tv',
          name: 'Living room TV',
          kind: DeviceKind.tv,
          os: DeviceOs.linux,
          link: LinkQuality.lan,
          activeAccount: 'Alex',
          consoleMode: true,
          canWake: true,
          wakeMacs: const ['a4:bb:6d:12:34:56'],
          wakeMacsAutoDiscovered: true,
          discoveredWolMacs: const ['a4:bb:6d:12:34:56'],
          powerCapabilities: const HostPowerCapabilities(
            sleep: true,
            reboot: true,
            shutdown: true,
          ),
          canRequestInstall: true,
          streamHostId: demoStreamHostId,
          canPairStream: true,
          runningGameId: 'hades-ii',
          runningGameTitle: 'Hades II',
          lastSync: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
        PairedInstance(
          id: 'demo-den-pc',
          name: 'Den PC',
          kind: DeviceKind.desktop,
          os: DeviceOs.windows,
          link: LinkQuality.offline,
          activeAccount: 'Alex',
          consoleMode: false,
          canWake: true,
          wakeMacs: const ['d8:bb:c1:42:10:aa', '7c:5a:1c:90:22:04'],
          wakeMacsAutoDiscovered: true,
          discoveredWolMacs: const ['d8:bb:c1:42:10:aa', '7c:5a:1c:90:22:04'],
          powerCapabilities: const HostPowerCapabilities(
            sleep: true,
            reboot: true,
            shutdown: true,
          ),
          canRequestInstall: true,
          lastSync: DateTime.now().subtract(const Duration(hours: 3)),
        ),
      ],
      _nearby = [
        const NearbyInstance(
          id: 'demo-steam-deck',
          name: 'Handheld Deck',
          kind: DeviceKind.handheld,
          os: DeviceOs.linux,
        ),
      ],
      _games = [
        GameSummary(
          id: 'hades-ii',
          title: 'Hades II',
          platform: 'PC',
          source: 'Steam',
          status: GameStatus.installed,
          playtime: const Duration(hours: 42, minutes: 15),
          favourite: true,
          accentSeed: 0,
          lastPlayed: DateTime.now().subtract(const Duration(minutes: 12)),
          releaseYear: 2025,
          genres: const ['Roguelike', 'Action'],
          summary:
              'Battle beyond the Underworld using dark sorcery to take on the Titan of Time.',
          streamApp: 'Hades II',
        ),
        GameSummary(
          id: 'celeste',
          title: 'Celeste',
          platform: 'PC',
          source: 'GOG',
          status: GameStatus.installed,
          playtime: const Duration(hours: 18, minutes: 40),
          favourite: true,
          accentSeed: 1,
          lastPlayed: DateTime.now().subtract(const Duration(days: 1)),
          releaseYear: 2018,
          genres: const ['Platformer', 'Indie'],
          summary:
              'Help Madeline survive her inner demons on her journey to the top of Celeste Mountain.',
          streamApp: 'Celeste',
        ),
        GameSummary(
          id: 'metroid-prime',
          title: 'Metroid Prime',
          platform: 'GameCube',
          source: 'Dolphin',
          status: GameStatus.emulated,
          playtime: const Duration(hours: 9, minutes: 20),
          favourite: true,
          accentSeed: 2,
          lastPlayed: DateTime.now().subtract(const Duration(days: 3)),
          releaseYear: 2002,
          genres: const ['Action', 'Adventure'],
          summary:
              'Explore Tallon IV from Samus Aran’s visor in this atmospheric sci-fi classic.',
          streamApp: 'Metroid Prime',
        ),
        GameSummary(
          id: 'hollow-knight',
          title: 'Hollow Knight',
          platform: 'PC',
          source: 'Steam',
          status: GameStatus.installed,
          playtime: const Duration(hours: 61),
          favourite: false,
          accentSeed: 3,
          lastPlayed: DateTime.now().subtract(const Duration(days: 6)),
          releaseYear: 2017,
          genres: const ['Metroidvania', 'Adventure'],
          summary:
              'Forge your own path through Hallownest, a vast ruined kingdom of insects and heroes.',
          streamApp: 'Hollow Knight',
        ),
        GameSummary(
          id: 'chrono-trigger',
          title: 'Chrono Trigger',
          platform: 'Super Nintendo',
          source: 'Mesen',
          status: GameStatus.emulated,
          playtime: const Duration(hours: 24, minutes: 5),
          favourite: false,
          accentSeed: 4,
          lastPlayed: DateTime.now().subtract(const Duration(days: 14)),
          releaseYear: 1995,
          genres: const ['RPG'],
          summary:
              'Journey across eras to repair the timeline and prevent a global catastrophe.',
        ),
        GameSummary(
          id: 'disco-elysium',
          title: 'Disco Elysium',
          platform: 'PC',
          source: 'GOG',
          status: GameStatus.available,
          playtime: const Duration(hours: 4, minutes: 10),
          favourite: false,
          accentSeed: 5,
          lastPlayed: DateTime.now().subtract(const Duration(days: 32)),
          releaseYear: 2019,
          genres: const ['RPG', 'Narrative'],
          summary:
              'A detective RPG with an unprecedented freedom of choice in the district of Martinaise.',
        ),
        GameSummary(
          id: 'outer-wilds',
          title: 'Outer Wilds',
          platform: 'PC',
          source: 'Epic',
          status: GameStatus.installed,
          playtime: const Duration(hours: 22, minutes: 50),
          favourite: true,
          accentSeed: 6,
          lastPlayed: DateTime.now().subtract(const Duration(days: 9)),
          releaseYear: 2019,
          genres: const ['Exploration', 'Mystery'],
          summary:
              'Unravel the mysteries of a handcrafted solar system trapped in an endless time loop.',
          streamApp: 'Outer Wilds',
        ),
      ];

  final List<PairedInstance> _paired;
  final List<NearbyInstance> _nearby;
  final List<GameSummary> _games;
  final List<TextEntryPayload> _sentTextEntries = <TextEntryPayload>[];
  final List<(String instanceId, HostPowerAction action)> _sentPowerActions =
      <(String, HostPowerAction)>[];
  final List<(String instanceId, String url)> _sentInstallRequests =
      <(String, String)>[];
  final StreamController<String> _forgottenInstances =
      StreamController<String>.broadcast();
  final StreamController<InstanceStatePush> _stateUpdates =
      StreamController<InstanceStatePush>.broadcast();
  final Map<String, LinkQuality> _preSuspendLinks = <String, LinkQuality>{};
  String? _activeId = 'demo-living-room-tv';
  CodePairingSession? _pendingPairing;
  String? nextPowerRefusal;

  /// Makes the next [requestInstall] fail as the host would: refused with
  /// this code (`null` keeps it accepted).
  InstallRefusalCode? nextInstallRefusal;
  int _suspendCount = 0;
  int _networkChangeCount = 0;
  int _resumeCount = 0;
  bool _connectionsSuspended = false;

  /// Recorded mobile keyboard text entries sent during this demo session.
  List<TextEntryPayload> get sentTextEntries =>
      List<TextEntryPayload>.unmodifiable(_sentTextEntries);

  /// Recorded host power actions dispatched during this demo session.
  List<(String instanceId, HostPowerAction action)> get sentPowerActions =>
      List<(String, HostPowerAction)>.unmodifiable(_sentPowerActions);

  /// Install requests the demo hosts accepted, as `(instanceId, url)`.
  List<(String instanceId, String url)> get sentInstallRequests =>
      List<(String, String)>.unmodifiable(_sentInstallRequests);

  /// Number of times [suspendConnections] has been called.
  int get suspendCount => _suspendCount;

  /// Number of times [notifyNetworkChange] has been called.
  int get networkChangeCount => _networkChangeCount;

  /// Number of times [resumeConnection] has been called.
  int get resumeCount => _resumeCount;

  /// Whether demo control connections are currently suspended.
  bool get connectionsSuspended => _connectionsSuspended;

  @override
  bool get isDemoMode => true;

  @override
  Stream<NearbyChange> get nearbyChanges => const Stream<NearbyChange>.empty();

  @override
  Stream<String> get forgottenInstanceIds => _forgottenInstances.stream;

  @override
  Stream<InstanceStatePush> get stateUpdates => _stateUpdates.stream;

  /// Simulates an unsolicited `CompanionEvent::State` push from a connected
  /// Caskade host (for example `GameStarted`, `GameExited`, `AccountChanged`,
  /// or `core.console` changes) without polling.
  void simulateStatePush(InstanceStatePush push) {
    final index = _indexOfPaired(push.instanceId);
    if (index != -1) {
      final current = _paired[index];
      final incomingMacs = WakeMacParser.normaliseList(push.wolMacs);
      final nextDiscovered = incomingMacs.isNotEmpty
          ? incomingMacs
          : current.discoveredWolMacs;
      final shouldAdoptMacs =
          !current.wakeMacsUserEdited && incomingMacs.isNotEmpty;
      _paired[index] = current.copyWith(
        name: push.deviceName.trim().isEmpty ? current.name : push.deviceName,
        activeAccount: push.activeAccount ?? current.activeAccount,
        consoleMode: push.consoleMode,
        wakeMacs: shouldAdoptMacs ? incomingMacs : current.wakeMacs,
        wakeMacsAutoDiscovered: shouldAdoptMacs
            ? true
            : current.wakeMacsAutoDiscovered,
        discoveredWolMacs: nextDiscovered,
        powerCapabilities: push.powerCapabilities,
        canRequestInstall: push.canRequestInstall,
        streamHostId: push.streamHostId,
        canPairStream: push.canPairStream,
        runningGameId: push.runningGameId,
        runningGameTitle: push.runningGameTitle,
        link: current.link.isReachable ? current.link : push.link,
      );
    }
    if (!_stateUpdates.isClosed) {
      _stateUpdates.add(push);
    }
  }

  /// Simulates an incoming `Purpose::Forget` session from a paired desktop
  /// instance, removing the pairing cleanly without deleting library data.
  void simulateRemoteForget(String instanceId) {
    final existed = _paired.any((d) => d.id == instanceId);
    if (!existed) return;
    _paired.removeWhere((d) => d.id == instanceId);
    if (_activeId == instanceId) {
      _activeId = _paired.isEmpty ? null : _paired.first.id;
    }
    _forgottenInstances.add(instanceId);
  }

  @override
  Future<CompanionSnapshot> loadInitial() async {
    return CompanionSnapshot(
      pairedInstances: List.unmodifiable(_paired),
      nearbyInstances: List.unmodifiable(_nearby),
      games: List.unmodifiable(_games),
      activeInstanceId: _activeId,
    );
  }

  @override
  Future<PairedInstance> selectInstance(String instanceId) async {
    final instance = _findPaired(instanceId);
    _activeId = instance.id;
    return instance;
  }

  @override
  Future<PairedInstance> syncNow(String instanceId) async {
    final index = _indexOfPaired(instanceId);
    final updated = _paired[index].copyWith(lastSync: DateTime.now());
    _paired[index] = updated;
    return updated;
  }

  @override
  Future<GamesPage> listGamesPage(
    String instanceId, {
    int offset = 0,
    int limit = GamesPage.maxPageSize,
  }) async {
    final instance = _findPaired(instanceId);
    if (!instance.link.isReachable) {
      throw StateError(
        '${instance.name} is offline. Showing the last cached library.',
      );
    }
    final clampedOffset = GamesPage.clampOffset(offset);
    final clampedLimit = GamesPage.clampLimit(limit);
    final total = _games.length;
    if (clampedOffset >= total) {
      return GamesPage(
        games: const [],
        total: total,
        offset: clampedOffset,
        limit: clampedLimit,
      );
    }
    final end = (clampedOffset + clampedLimit) > total
        ? total
        : clampedOffset + clampedLimit;
    return GamesPage(
      games: List.unmodifiable(_games.sublist(clampedOffset, end)),
      total: total,
      offset: clampedOffset,
      limit: clampedLimit,
    );
  }

  @override
  Future<PairedInstance> wakeInstance(String instanceId) async {
    final index = _indexOfPaired(instanceId);
    final updated = _paired[index].copyWith(
      link: LinkQuality.lan,
      lastSync: DateTime.now(),
    );
    _paired[index] = updated;
    return updated;
  }

  @override
  Future<void> cancelWake(String instanceId) async {}

  @override
  Future<CodePairingSession> startCodePairing(String nearbyDeviceId) async {
    final nearby = _nearby.firstWhere((d) => d.id == nearbyDeviceId);
    final session = CodePairingSession(
      deviceId: nearby.id,
      deviceName: nearby.name,
      kind: nearby.kind,
      os: nearby.os,
      code: '482917',
      expiresAt: DateTime.now().add(const Duration(minutes: 2)),
    );
    _pendingPairing = session;
    return session;
  }

  @override
  Future<PairedInstance> confirmCodePairing(String deviceId) async {
    final pending = _pendingPairing;
    if (pending == null || pending.deviceId != deviceId) {
      throw StateError('No active pairing session for that device.');
    }
    _pendingPairing = null;
    _nearby.removeWhere((d) => d.id == deviceId);
    final paired = PairedInstance(
      id: pending.deviceId,
      name: pending.deviceName,
      kind: pending.kind,
      os: pending.os,
      link: LinkQuality.lan,
      activeAccount: 'Alex',
      consoleMode:
          pending.kind == DeviceKind.handheld || pending.kind == DeviceKind.tv,
      canWake: false,
      lastSync: DateTime.now(),
    );
    _paired.add(paired);
    _activeId ??= paired.id;
    return paired;
  }

  @override
  Future<void> cancelCodePairing(String deviceId) async {
    if (_pendingPairing?.deviceId == deviceId) {
      _pendingPairing = null;
    }
  }

  @override
  Future<PairedInstance> acceptPairingLink(String rawLink) async {
    if (!PairingLinkParser.looksValid(rawLink)) {
      throw const FormatException(
        'That link does not look like a Caskade pairing link. Check that you copied the whole link.',
      );
    }
    final id = 'demo-link-${_paired.length + 1}';
    final hintedName = PairingLinkParser.extractDisplayNameHint(rawLink);
    final paired = PairedInstance(
      id: id,
      name: hintedName ?? 'Studio Laptop',
      kind: DeviceKind.laptop,
      os: DeviceOs.mac,
      link: LinkQuality.direct,
      activeAccount: 'Alex',
      consoleMode: false,
      canWake: false,
      lastSync: DateTime.now(),
    );
    _paired.add(paired);
    _activeId = paired.id;
    return paired;
  }

  @override
  Future<void> forgetInstance(String instanceId) async {
    _paired.removeWhere((d) => d.id == instanceId);
    if (_activeId == instanceId) {
      _activeId = _paired.isEmpty ? null : _paired.first.id;
    }
  }

  @override
  Future<GameDetails> getGameDetails(String instanceId, String gameId) async {
    final instance = _findPaired(instanceId);
    if (!instance.link.isReachable) {
      throw StateError(
        '${instance.name} is offline. Showing cached game details.',
      );
    }
    final gameIndex = _games.indexWhere((g) => g.id == gameId);
    if (gameIndex == -1) {
      throw StateError('Game "$gameId" was not found on ${instance.name}.');
    }
    return _buildDemoDetails(_games[gameIndex]);
  }

  @override
  Future<PairedInstance> launchGame(
    String instanceId,
    String gameId, {
    String? releaseId,
  }) async {
    final index = _indexOfPaired(instanceId);
    final instance = _paired[index];
    if (!instance.link.isReachable) {
      throw StateError(
        '${instance.name} is offline. Wake it first or check your network.',
      );
    }
    final gameIndex = _games.indexWhere((g) => g.id == gameId);
    final game = _games[gameIndex];
    if (releaseId != null) {
      final details = _buildDemoDetails(game);
      final release = details.releaseById(releaseId);
      if (release != null && !release.canPlay) {
        throw CommandRefusedException(
          '${release.label} is not installed on ${instance.name}.',
        );
      }
    }
    _games[gameIndex] = game.copyWith(lastPlayed: DateTime.now());
    final updated = instance.copyWith(
      runningGameId: game.id,
      runningGameTitle: game.title,
    );
    _paired[index] = updated;
    return updated;
  }

  @override
  Future<PairedInstance> stopGame(String instanceId) async {
    final index = _indexOfPaired(instanceId);
    final updated = _paired[index].copyWith(
      runningGameId: null,
      runningGameTitle: null,
    );
    _paired[index] = updated;
    return updated;
  }

  @override
  Future<GameSummary> toggleFavourite(String gameId) async {
    final index = _games.indexWhere((g) => g.id == gameId);
    final updated = _games[index].copyWith(favourite: !_games[index].favourite);
    _games[index] = updated;
    return updated;
  }

  @override
  Future<PairedInstance> setConsoleMode(
    String instanceId, {
    required bool enabled,
  }) async {
    final index = _indexOfPaired(instanceId);
    final updated = _paired[index].copyWith(consoleMode: enabled);
    _paired[index] = updated;
    return updated;
  }

  @override
  Future<void> sendPadAction(String instanceId, PadAction action) async {
    final instance = _findPaired(instanceId);
    if (!instance.link.isReachable) {
      throw StateError('${instance.name} is out of reach.');
    }
  }

  @override
  Future<void> sendTextEntry(
    String instanceId,
    String text, {
    bool submit = false,
  }) async {
    final instance = _findPaired(instanceId);
    if (!instance.link.isReachable) {
      throw StateError('${instance.name} is out of reach.');
    }
    _sentTextEntries.add(TextEntryPayload.sanitised(text, submit: submit));
  }

  @override
  Future<void> openView(String instanceId, RemoteView view) async {
    final instance = _findPaired(instanceId);
    if (!instance.link.isReachable) {
      throw StateError('${instance.name} is out of reach.');
    }
  }

  @override
  Future<void> sendPowerAction(
    String instanceId,
    HostPowerAction action,
  ) async {
    final index = _indexOfPaired(instanceId);
    final instance = _paired[index];
    if (!instance.link.isReachable) {
      throw StateError('${instance.name} is out of reach.');
    }
    final refusal = nextPowerRefusal;
    if (refusal != null) {
      nextPowerRefusal = null;
      throw CommandRefusedException(refusal);
    }
    if (!instance.powerCapabilities.supports(action)) {
      throw CommandRefusedException(
        '${action.label} is not enabled on ${instance.name}.',
      );
    }
    _sentPowerActions.add((instanceId, action));
    _paired[index] = instance.copyWith(
      link: LinkQuality.offline,
      runningGameId: null,
      runningGameTitle: null,
    );
  }

  @override
  Future<InstallRequestReceipt> requestInstall(
    String instanceId,
    InstallLink link,
  ) async {
    final index = _indexOfPaired(instanceId);
    if (index == -1) {
      throw StateError('That device is no longer paired.');
    }
    final instance = _paired[index];
    if (!instance.link.isReachable) {
      throw StateError('${instance.name} is out of reach.');
    }
    final refusal = nextInstallRefusal;
    if (refusal != null) {
      nextInstallRefusal = null;
      throw InstallRequestRefusedException(
        'The demo host refused the install request.',
        code: refusal,
      );
    }
    if (!instance.canRequestInstall) {
      throw const InstallRequestRefusedException(
        'Install requests are turned off on this host.',
        code: InstallRefusalCode.disabled,
      );
    }
    if (InstallLink.tryParse(link.url) == null) {
      throw const InstallRequestRefusedException(
        'This host can\'t install from that link.',
        code: InstallRefusalCode.invalidUrl,
      );
    }
    _sentInstallRequests.add((instanceId, link.url));
    return InstallRequestReceipt(
      requestId: 'demo-install-${_sentInstallRequests.length}',
    );
  }

  final List<(String instanceId, String code)> _sentStreamCodes =
      <(String, String)>[];

  /// Moonlight pairing codes relayed to each instance, in order.
  List<(String instanceId, String code)> get sentStreamCodes =>
      List<(String, String)>.unmodifiable(_sentStreamCodes);

  /// Makes the next [pairStream] fail with this code (tests).
  StreamPairRefusalCode? nextStreamPairRefusal;

  @override
  Future<void> pairStream(String instanceId, String code) async {
    final index = _indexOfPaired(instanceId);
    if (index == -1) {
      throw StateError('That device isn\'t paired.');
    }
    final instance = _paired[index];
    if (!instance.link.isReachable) {
      throw StateError('${instance.name} is out of reach.');
    }
    if (!isStreamPairingCode(code)) {
      throw const StreamPairingRefusedException(
        'The code is four digits.',
        code: StreamPairRefusalCode.invalidCode,
      );
    }
    if (!instance.hostsStreams) {
      throw StreamPairingRefusedException(
        '${instance.name} isn\'t hosting streams.',
        code: StreamPairRefusalCode.notHosting,
      );
    }
    final refusal = nextStreamPairRefusal;
    if (refusal != null) {
      nextStreamPairRefusal = null;
      throw StreamPairingRefusedException(
        'The demo host refused the code.',
        code: refusal,
      );
    }
    _sentStreamCodes.add((instanceId, code.trim()));
  }

  @override
  Future<PairedInstance?> setWakeMacOverride(
    String instanceId,
    List<String> wakeMacs,
  ) async {
    final index = _indexOfPaired(instanceId);
    if (index == -1) return null;
    final hasNonEmpty = wakeMacs.any((m) => m.trim().isNotEmpty);
    final normalised = WakeMacParser.normaliseList(wakeMacs);
    if (hasNonEmpty && normalised.isEmpty) {
      throw const FormatException(
        'Enter a valid MAC address such as aa:bb:cc:dd:ee:ff.',
      );
    }
    final current = _paired[index];
    final updated = normalised.isEmpty
        ? current.copyWith(
            canWake: current.discoveredWolMacs.isNotEmpty,
            wakeMacs: current.discoveredWolMacs,
            wakeMacsUserEdited: false,
            wakeMacsAutoDiscovered: current.discoveredWolMacs.isNotEmpty,
          )
        : current.copyWith(
            canWake: true,
            wakeMacs: normalised,
            wakeMacsUserEdited: true,
            wakeMacsAutoDiscovered: false,
          );
    _paired[index] = updated;
    return updated;
  }

  @override
  Future<Uint8List?> fetchGameThumbnail(
    String instanceId,
    String gameId,
    ThumbnailKind kind,
  ) async => null;

  @override
  Future<void> suspendConnections() async {
    _suspendCount++;
    _connectionsSuspended = true;
    for (var i = 0; i < _paired.length; i++) {
      final instance = _paired[i];
      if (instance.link.isReachable) {
        _preSuspendLinks[instance.id] = instance.link;
        _paired[i] = instance.copyWith(link: LinkQuality.offline);
      }
    }
  }

  @override
  Future<PairedInstance?> resumeConnection(String instanceId) async {
    _resumeCount++;
    _connectionsSuspended = false;
    final index = _indexOfPaired(instanceId);
    if (index == -1) return null;
    final current = _paired[index];
    final restoredLink =
        _preSuspendLinks.remove(instanceId) ??
        (current.link.isReachable ? current.link : LinkQuality.lan);
    final updated = current.copyWith(
      link: restoredLink,
      lastSync: DateTime.now(),
    );
    _paired[index] = updated;
    return updated;
  }

  @override
  Future<void> notifyNetworkChange() async {
    _networkChangeCount++;
  }

  @override
  Future<void> dispose() async {
    await _forgottenInstances.close();
    await _stateUpdates.close();
  }

  PairedInstance _findPaired(String id) =>
      _paired.firstWhere((d) => d.id == id);

  int _indexOfPaired(String id) => _paired.indexWhere((d) => d.id == id);

  GameDetails _buildDemoDetails(GameSummary game) {
    final now = DateTime.now();
    switch (game.id) {
      case 'hades-ii':
        return GameDetails(
          gameId: game.id,
          releases: const <GameRelease>[
            GameRelease(
              id: 'hades-ii:steam',
              label: 'Steam (PC)',
              store: 'Steam',
              platform: 'PC',
              status: GameStatus.installed,
              playtime: Duration(hours: 42, minutes: 15),
              installSizeBytes: 15891378995, // ~14.8 GB
              isPreferred: true,
            ),
          ],
          playtimeSources: const <PlaytimeSource>[
            PlaytimeSource(
              source: 'Steam',
              playtime: Duration(hours: 38, minutes: 40),
            ),
            PlaytimeSource(
              source: 'Local',
              playtime: Duration(hours: 3, minutes: 35),
            ),
          ],
          tags: const <String>[
            'Roguelike',
            'Action',
            'Mythology',
            'Controller friendly',
            'Single-player',
          ],
          ageRating: 'PEGI 12',
          recentSessions: <RecentPlaySession>[
            RecentPlaySession(
              startedAt: now.subtract(const Duration(hours: 2)),
              duration: const Duration(hours: 1, minutes: 35),
              deviceName: 'Living room TV',
            ),
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 1, hours: 3)),
              duration: const Duration(minutes: 52),
              deviceName: 'Living room TV',
            ),
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 3)),
              duration: const Duration(hours: 2, minutes: 10),
              deviceName: 'Den PC',
            ),
          ],
          achievements: const AchievementSummary(
            unlocked: 28,
            total: 45,
            recentUnlocked: <String>[
              'Boon of the Moon',
              'Keeper of the Crossroads',
              'Bane of Chronos',
            ],
          ),
          saves: SaveSummary(
            slotCount: 3,
            lastSyncedAt: now.subtract(const Duration(minutes: 12)),
            locationLabel: 'Local + Caskade sync',
          ),
        );
      case 'celeste':
        return GameDetails(
          gameId: game.id,
          releases: const <GameRelease>[
            GameRelease(
              id: 'celeste:gog',
              label: 'GOG (PC)',
              store: 'GOG',
              platform: 'PC',
              status: GameStatus.installed,
              playtime: Duration(hours: 15, minutes: 10),
              installSizeBytes: 1288490188, // ~1.2 GB
              isPreferred: true,
            ),
            GameRelease(
              id: 'celeste:steam',
              label: 'Steam (PC)',
              store: 'Steam',
              platform: 'PC',
              status: GameStatus.installed,
              playtime: Duration(hours: 2, minutes: 40),
              installSizeBytes: 1395864371, // ~1.3 GB
            ),
            GameRelease(
              id: 'celeste:pico8',
              label: 'PICO-8 Classic (Emulated)',
              store: 'Fake-08',
              platform: 'PICO-8',
              status: GameStatus.emulated,
              playtime: Duration(minutes: 50),
              installSizeBytes: 4194304, // 4 MB
            ),
          ],
          playtimeSources: const <PlaytimeSource>[
            PlaytimeSource(
              source: 'GOG',
              playtime: Duration(hours: 15, minutes: 10),
            ),
            PlaytimeSource(
              source: 'Steam',
              playtime: Duration(hours: 2, minutes: 40),
            ),
            PlaytimeSource(source: 'Emulated', playtime: Duration(minutes: 50)),
          ],
          tags: const <String>[
            'Platformer',
            'Indie',
            'Precision',
            'Pixel art',
            'Controller friendly',
          ],
          ageRating: 'PEGI 7',
          recentSessions: <RecentPlaySession>[
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 1)),
              duration: const Duration(minutes: 45),
              deviceName: 'Living room TV',
            ),
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 4)),
              duration: const Duration(hours: 1, minutes: 15),
              deviceName: 'Den PC',
            ),
          ],
          achievements: const AchievementSummary(
            unlocked: 22,
            total: 32,
            recentUnlocked: <String>[
              'Thanks for Playing',
              'Pointless Machines',
              'Sever the Skyline',
            ],
          ),
          saves: SaveSummary(
            slotCount: 3,
            lastSyncedAt: now.subtract(const Duration(days: 1)),
            locationLabel: 'Local + Caskade sync',
          ),
        );
      case 'chrono-trigger':
        return GameDetails(
          gameId: game.id,
          releases: const <GameRelease>[
            GameRelease(
              id: 'chrono-trigger:mesen',
              label: 'Super Nintendo (Mesen)',
              store: 'Mesen',
              platform: 'Super Nintendo',
              status: GameStatus.emulated,
              playtime: Duration(hours: 18, minutes: 20),
              installSizeBytes: 4194304, // 4 MB
              isPreferred: true,
            ),
            GameRelease(
              id: 'chrono-trigger:steam',
              label: 'PC Edition (Steam)',
              store: 'Steam',
              platform: 'PC',
              status: GameStatus.installed,
              playtime: Duration(hours: 5, minutes: 45),
              installSizeBytes: 2040109465, // ~1.9 GB
            ),
          ],
          playtimeSources: const <PlaytimeSource>[
            PlaytimeSource(
              source: 'Emulated',
              playtime: Duration(hours: 18, minutes: 20),
            ),
            PlaytimeSource(
              source: 'Steam',
              playtime: Duration(hours: 5, minutes: 45),
            ),
          ],
          tags: const <String>[
            'RPG',
            'JRPG',
            'Time travel',
            'Turn-based',
            'Classic',
          ],
          ageRating: 'PEGI 12',
          recentSessions: <RecentPlaySession>[
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 14)),
              duration: const Duration(hours: 1, minutes: 50),
              deviceName: 'Living room TV',
            ),
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 19)),
              duration: const Duration(hours: 2, minutes: 25),
              deviceName: 'Den PC',
            ),
          ],
          achievements: const AchievementSummary(
            unlocked: 14,
            total: 24,
            recentUnlocked: <String>['Beyond Time', 'The Millennial Fair'],
          ),
          saves: SaveSummary(
            slotCount: 4,
            lastSyncedAt: now.subtract(const Duration(days: 14)),
            locationLabel: 'Emulator SRAM + Caskade sync',
          ),
        );
      case 'metroid-prime':
        return GameDetails(
          gameId: game.id,
          releases: const <GameRelease>[
            GameRelease(
              id: 'metroid-prime:dolphin',
              label: 'GameCube (Dolphin)',
              store: 'Dolphin',
              platform: 'GameCube',
              status: GameStatus.emulated,
              playtime: Duration(hours: 9, minutes: 20),
              installSizeBytes: 1459978240, // ~1.4 GB
              isPreferred: true,
            ),
          ],
          playtimeSources: const <PlaytimeSource>[
            PlaytimeSource(
              source: 'Emulated',
              playtime: Duration(hours: 9, minutes: 20),
            ),
          ],
          tags: const <String>['Action', 'Adventure', 'Sci-fi', 'Exploration'],
          ageRating: 'PEGI 12',
          recentSessions: <RecentPlaySession>[
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 3)),
              duration: const Duration(hours: 1, minutes: 10),
              deviceName: 'Living room TV',
            ),
          ],
          achievements: const AchievementSummary(
            unlocked: 11,
            total: 40,
            recentUnlocked: <String>[
              'Chozo Lore Seeker',
              'Flaahgra Vanquished',
            ],
          ),
          saves: SaveSummary(
            slotCount: 2,
            lastSyncedAt: now.subtract(const Duration(days: 3)),
            locationLabel: 'Dolphin Memory Card + Caskade sync',
          ),
        );
      case 'hollow-knight':
        return GameDetails(
          gameId: game.id,
          releases: const <GameRelease>[
            GameRelease(
              id: 'hollow-knight:steam',
              label: 'Steam (PC)',
              store: 'Steam',
              platform: 'PC',
              status: GameStatus.installed,
              playtime: Duration(hours: 61),
              installSizeBytes: 8053063680, // ~7.5 GB
              isPreferred: true,
            ),
          ],
          playtimeSources: const <PlaytimeSource>[
            PlaytimeSource(source: 'Steam', playtime: Duration(hours: 57)),
            PlaytimeSource(source: 'Local', playtime: Duration(hours: 4)),
          ],
          tags: const <String>[
            'Metroidvania',
            'Adventure',
            'Atmospheric',
            'Hand-drawn',
          ],
          ageRating: 'PEGI 7',
          recentSessions: <RecentPlaySession>[
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 6)),
              duration: const Duration(hours: 1, minutes: 40),
              deviceName: 'Den PC',
            ),
          ],
          achievements: const AchievementSummary(
            unlocked: 51,
            total: 63,
            recentUnlocked: <String>['Pure Completion', 'Embrace the Void'],
          ),
          saves: SaveSummary(
            slotCount: 4,
            lastSyncedAt: now.subtract(const Duration(days: 6)),
            locationLabel: 'Local + Steam Cloud',
          ),
        );
      case 'disco-elysium':
        return GameDetails(
          gameId: game.id,
          releases: const <GameRelease>[
            GameRelease(
              id: 'disco-elysium:gog',
              label: 'The Final Cut (GOG)',
              store: 'GOG',
              platform: 'PC',
              status: GameStatus.available,
              playtime: Duration(hours: 4, minutes: 10),
              installSizeBytes: 21474836480, // 20 GB
              isPreferred: true,
            ),
          ],
          playtimeSources: const <PlaytimeSource>[
            PlaytimeSource(
              source: 'GOG',
              playtime: Duration(hours: 4, minutes: 10),
            ),
          ],
          tags: const <String>['RPG', 'Narrative', 'Detective', 'Story rich'],
          ageRating: 'PEGI 18',
          recentSessions: <RecentPlaySession>[
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 32)),
              duration: const Duration(hours: 2, minutes: 5),
              deviceName: 'Den PC',
            ),
          ],
          achievements: const AchievementSummary(
            unlocked: 6,
            total: 45,
            recentUnlocked: <String>['The World’s Most Laughable Centrist'],
          ),
          saves: SaveSummary(
            slotCount: 6,
            lastSyncedAt: now.subtract(const Duration(days: 32)),
            locationLabel: 'Caskade save archive',
          ),
        );
      case 'outer-wilds':
        return GameDetails(
          gameId: game.id,
          releases: const <GameRelease>[
            GameRelease(
              id: 'outer-wilds:epic',
              label: 'Epic Games (PC)',
              store: 'Epic',
              platform: 'PC',
              status: GameStatus.installed,
              playtime: Duration(hours: 22, minutes: 50),
              installSizeBytes: 8589934592, // 8.0 GB
              isPreferred: true,
            ),
          ],
          playtimeSources: const <PlaytimeSource>[
            PlaytimeSource(
              source: 'Epic',
              playtime: Duration(hours: 22, minutes: 50),
            ),
          ],
          tags: const <String>['Exploration', 'Mystery', 'Space', 'Time loop'],
          ageRating: 'PEGI 7',
          recentSessions: <RecentPlaySession>[
            RecentPlaySession(
              startedAt: now.subtract(const Duration(days: 9)),
              duration: const Duration(minutes: 44),
              deviceName: 'Living room TV',
            ),
          ],
          achievements: const AchievementSummary(
            unlocked: 19,
            total: 31,
            recentUnlocked: <String>['Beginner’s Luck', 'It Was Worth a Shot'],
          ),
          saves: SaveSummary(
            slotCount: 1,
            lastSyncedAt: now.subtract(const Duration(days: 9)),
            locationLabel: 'Local + Caskade sync',
          ),
        );
      default:
        return GameDetails.fallbackFromSummary(game);
    }
  }
}
