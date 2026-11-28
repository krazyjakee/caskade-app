import 'dart:async';
import 'dart:typed_data';

import '../data/library_cache.dart';
import '../data/thumbnail_cache.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/remote_command.dart';
import 'companion_transport.dart';

/// Offline fixture transport for UI development, previews, and widget tests.
///
/// Mirrors Caskade's `CASKADE_FIXTURES=1` philosophy: realistic household
/// devices, pairing flows, and library games with zero network access.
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
        ),
      ];

  final List<PairedInstance> _paired;
  final List<NearbyInstance> _nearby;
  final List<GameSummary> _games;
  final List<TextEntryPayload> _sentTextEntries = <TextEntryPayload>[];
  final StreamController<String> _forgottenInstances =
      StreamController<String>.broadcast();
  final StreamController<InstanceStatePush> _stateUpdates =
      StreamController<InstanceStatePush>.broadcast();
  String? _activeId = 'demo-living-room-tv';
  CodePairingSession? _pendingPairing;

  /// Recorded mobile keyboard text entries sent during this demo session.
  List<TextEntryPayload> get sentTextEntries =>
      List<TextEntryPayload>.unmodifiable(_sentTextEntries);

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
      _paired[index] = current.copyWith(
        name: push.deviceName.trim().isEmpty ? current.name : push.deviceName,
        activeAccount: push.activeAccount ?? current.activeAccount,
        consoleMode: push.consoleMode,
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
  Future<PairedInstance> launchGame(String instanceId, String gameId) async {
    final index = _indexOfPaired(instanceId);
    final instance = _paired[index];
    if (!instance.link.isReachable) {
      throw StateError(
        '${instance.name} is offline. Wake it first or check your network.',
      );
    }
    final gameIndex = _games.indexWhere((g) => g.id == gameId);
    final game = _games[gameIndex];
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
  Future<Uint8List?> fetchGameThumbnail(
    String instanceId,
    String gameId,
    ThumbnailKind kind,
  ) async => null;

  @override
  Future<void> dispose() async {
    await _forgottenInstances.close();
    await _stateUpdates.close();
  }

  PairedInstance _findPaired(String id) =>
      _paired.firstWhere((d) => d.id == id);

  int _indexOfPaired(String id) => _paired.indexWhere((d) => d.id == id);
}
