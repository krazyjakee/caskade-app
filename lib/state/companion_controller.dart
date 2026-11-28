import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/device.dart';
import '../models/game.dart';
import '../models/remote_command.dart';
import '../transport/companion_transport.dart';

/// Tracks an in-flight remote `LaunchGame` request while awaiting desktop
/// Caskade (`RemotePlay::request_local`).
class PendingLaunch {
  const PendingLaunch({
    required this.gameId,
    required this.gameTitle,
    required this.instanceId,
    required this.instanceName,
    required this.startedAt,
    this.awaitingHostConfirmation = false,
  });

  final String gameId;
  final String gameTitle;
  final String instanceId;
  final String instanceName;
  final DateTime startedAt;

  /// Whether the launch has waited past the initial threshold, meaning desktop
  /// Caskade may be showing an admin PIN, launch choice, or save conflict
  /// dialog on screen.
  final bool awaitingHostConfirmation;

  PendingLaunch copyWith({bool? awaitingHostConfirmation}) {
    return PendingLaunch(
      gameId: gameId,
      gameTitle: gameTitle,
      instanceId: instanceId,
      instanceName: instanceName,
      startedAt: startedAt,
      awaitingHostConfirmation:
          awaitingHostConfirmation ?? this.awaitingHostConfirmation,
    );
  }
}

/// Application state controller coordinating the active Caskade instance,
/// synced library summaries, pairing sessions, and remote control actions.
class CompanionController extends ChangeNotifier {
  CompanionController({
    required CompanionTransport transport,
    Duration launchGuidanceDelay = const Duration(milliseconds: 1200),
  }) : _transport = transport,
       _launchGuidanceDelay = launchGuidanceDelay;

  final CompanionTransport _transport;
  final Duration _launchGuidanceDelay;

  bool _loading = true;
  bool _disposed = false;
  String? _statusMessage;
  String? _errorMessage;
  List<PairedInstance> _pairedInstances = const [];
  List<NearbyInstance> _nearbyInstances = const [];
  List<GameSummary> _games = const [];
  String? _activeInstanceId;
  CodePairingSession? _activePairing;

  PendingLaunch? _pendingLaunch;
  Timer? _launchWaitTimer;
  int _launchSequence = 0;

  bool _isStoppingGame = false;
  String? _stoppingGameId;
  String? _stoppingGameTitle;
  String? _stoppingInstanceId;

  LibraryFilter _filter = LibraryFilter.all;
  LibrarySort _sort = LibrarySort.recentlyPlayed;
  String _searchQuery = '';
  String? _lastRemoteAction;
  RemoteView _lastRemoteView = RemoteView.home;

  bool get isDemoMode => _transport.isDemoMode;
  bool get isLoading => _loading;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  List<PairedInstance> get pairedInstances => _pairedInstances;
  List<NearbyInstance> get nearbyInstances => _nearbyInstances;
  List<GameSummary> get allGames => _games;
  CodePairingSession? get activePairing => _activePairing;
  PendingLaunch? get pendingLaunch => _pendingLaunch;
  String? get launchingGameId => _pendingLaunch?.gameId;
  String? get launchingGameTitle => _pendingLaunch?.gameTitle;
  bool get isLaunching => _pendingLaunch != null;
  bool get isStoppingGame => _isStoppingGame;
  String? get stoppingGameId => _stoppingGameId;
  String? get stoppingGameTitle => _stoppingGameTitle;
  LibraryFilter get filter => _filter;
  LibrarySort get sort => _sort;
  String get searchQuery => _searchQuery;
  String? get lastRemoteAction => _lastRemoteAction;
  RemoteView get lastRemoteView => _lastRemoteView;

  /// Active launch scoped to the currently selected instance, if any.
  PendingLaunch? get activePendingLaunch {
    final pending = _pendingLaunch;
    if (pending == null || pending.instanceId != activeInstance?.id) {
      return null;
    }
    return pending;
  }

  /// Whether a `StopGame` request is currently in flight for [activeInstance].
  bool get isStoppingOnActiveInstance =>
      _isStoppingGame && _stoppingInstanceId == activeInstance?.id;

  bool isLaunchingGame(String gameId) {
    final pending = activePendingLaunch;
    return pending != null && pending.gameId == gameId;
  }

  bool isStoppingGameById(String gameId) {
    return isStoppingOnActiveInstance && _stoppingGameId == gameId;
  }

  GameSummary? get launchingGame {
    final gameId = activePendingLaunch?.gameId;
    if (gameId == null) return null;
    return _findGame(gameId);
  }

  PairedInstance? get activeInstance {
    if (_pairedInstances.isEmpty) return null;
    if (_activeInstanceId == null) return _pairedInstances.first;
    for (final instance in _pairedInstances) {
      if (instance.id == _activeInstanceId) return instance;
    }
    return _pairedInstances.first;
  }

  GameSummary? get runningGame {
    final runningId = activeInstance?.runningGameId;
    if (runningId == null) return null;
    return _findGame(runningId);
  }

  @override
  void dispose() {
    _disposed = true;
    _launchWaitTimer?.cancel();
    _launchWaitTimer = null;
    super.dispose();
  }

  /// Most recently played games for the Now Playing shelf.
  List<GameSummary> get recentlyPlayed {
    final played = _games.where((g) => g.lastPlayed != null).toList()
      ..sort((a, b) => b.lastPlayed!.compareTo(a.lastPlayed!));
    return played;
  }

  /// Filtered and sorted games for the Library view.
  List<GameSummary> get visibleGames {
    final query = _searchQuery.trim().toLowerCase();
    final filtered = _games.where((game) {
      final matchesFilter = switch (_filter) {
        LibraryFilter.all => true,
        LibraryFilter.installed => game.status == GameStatus.installed,
        LibraryFilter.recentlyPlayed => game.lastPlayed != null,
        LibraryFilter.emulated => game.status == GameStatus.emulated,
        LibraryFilter.favourites => game.favourite,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return game.title.toLowerCase().contains(query) ||
          game.platform.toLowerCase().contains(query) ||
          game.source.toLowerCase().contains(query) ||
          game.genres.any((g) => g.toLowerCase().contains(query));
    }).toList();

    filtered.sort((a, b) {
      return switch (_sort) {
        LibrarySort.title => a.title.toLowerCase().compareTo(
          b.title.toLowerCase(),
        ),
        LibrarySort.playtime => b.playtime.compareTo(a.playtime),
        LibrarySort.recentlyPlayed => () {
          final aPlayed = a.lastPlayed;
          final bPlayed = b.lastPlayed;
          if (aPlayed == null && bPlayed == null) {
            return a.title.compareTo(b.title);
          }
          if (aPlayed == null) return 1;
          if (bPlayed == null) return -1;
          return bPlayed.compareTo(aPlayed);
        }(),
      };
    });
    return filtered;
  }

  Future<void> initialize() async {
    _loading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final snapshot = await _transport.loadInitial();
      if (_disposed) return;
      _pairedInstances = List.of(snapshot.pairedInstances);
      _nearbyInstances = List.of(snapshot.nearbyInstances);
      _games = List.of(snapshot.games);
      _activeInstanceId = snapshot.activeInstanceId;
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
    } finally {
      if (!_disposed) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  void setFilter(LibraryFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    notifyListeners();
  }

  void setSort(LibrarySort sort) {
    if (_sort == sort) return;
    _sort = sort;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  Future<void> selectInstance(String instanceId) async {
    _errorMessage = null;
    try {
      final selected = await _transport.selectInstance(instanceId);
      if (_disposed) return;
      _activeInstanceId = selected.id;
      _replaceInstance(selected);
      _statusMessage = 'Connected to ${selected.name}';
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  Future<void> syncNow(String instanceId) async {
    _errorMessage = null;
    try {
      final updated = await _transport.syncNow(instanceId);
      if (_disposed) return;
      _replaceInstance(updated);
      _statusMessage = 'Synced with ${updated.name}';
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  Future<void> wakeInstance(String instanceId) async {
    _errorMessage = null;
    try {
      final updated = await _transport.wakeInstance(instanceId);
      if (_disposed) return;
      _replaceInstance(updated);
      _statusMessage = '${updated.name} is awake';
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  Future<CodePairingSession?> startCodePairing(String nearbyDeviceId) async {
    _errorMessage = null;
    try {
      final session = await _transport.startCodePairing(nearbyDeviceId);
      if (_disposed) return null;
      _activePairing = session;
      notifyListeners();
      return session;
    } catch (error) {
      if (_disposed) return null;
      _errorMessage = _formatError(error);
      notifyListeners();
      return null;
    }
  }

  Future<bool> confirmCodePairing() async {
    final session = _activePairing;
    if (session == null) return false;
    _errorMessage = null;
    try {
      final paired = await _transport.confirmCodePairing(session.deviceId);
      if (_disposed) return false;
      _activePairing = null;
      _nearbyInstances = _nearbyInstances
          .where((d) => d.id != session.deviceId)
          .toList();
      _pairedInstances = [..._pairedInstances, paired];
      _activeInstanceId = paired.id;
      _statusMessage = 'Paired with ${paired.name}';
      notifyListeners();
      return true;
    } catch (error) {
      if (_disposed) return false;
      _errorMessage = _formatError(error);
      notifyListeners();
      return false;
    }
  }

  Future<void> cancelCodePairing() async {
    final session = _activePairing;
    if (session == null) return;
    _activePairing = null;
    notifyListeners();
    await _transport.cancelCodePairing(session.deviceId);
  }

  Future<String?> acceptPairingLink(String rawLink) async {
    _errorMessage = null;
    try {
      final paired = await _transport.acceptPairingLink(rawLink);
      if (_disposed) return null;
      _pairedInstances = [..._pairedInstances, paired];
      _activeInstanceId = paired.id;
      _statusMessage = 'Paired with ${paired.name}';
      notifyListeners();
      return null;
    } catch (error) {
      return _formatError(error);
    }
  }

  Future<void> forgetInstance(String instanceId) async {
    _errorMessage = null;
    try {
      await _transport.forgetInstance(instanceId);
      if (_disposed) return;
      _pairedInstances = _pairedInstances
          .where((d) => d.id != instanceId)
          .toList();
      if (_activeInstanceId == instanceId) {
        _activeInstanceId = _pairedInstances.isEmpty
            ? null
            : _pairedInstances.first.id;
      }
      _statusMessage = 'Device forgotten';
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  Future<bool> launchGame(String gameId) async {
    final target = activeInstance;
    if (target == null || _pendingLaunch != null || _isStoppingGame) {
      return false;
    }

    final game = _findGame(gameId);
    final gameTitle = game?.title ?? gameId;
    final launchToken = ++_launchSequence;

    _errorMessage = null;
    _launchWaitTimer?.cancel();
    _pendingLaunch = PendingLaunch(
      gameId: gameId,
      gameTitle: gameTitle,
      instanceId: target.id,
      instanceName: target.name,
      startedAt: DateTime.now(),
    );
    _statusMessage = 'Starting $gameTitle on ${target.name}…';
    notifyListeners();

    _launchWaitTimer = Timer(_launchGuidanceDelay, () {
      if (_disposed || _launchSequence != launchToken) return;
      final current = _pendingLaunch;
      if (current == null || current.awaitingHostConfirmation) return;
      _pendingLaunch = current.copyWith(awaitingHostConfirmation: true);
      notifyListeners();
    });

    try {
      final updated = await _transport.launchGame(target.id, gameId);
      if (_disposed) return false;
      _launchWaitTimer?.cancel();
      _launchWaitTimer = null;
      if (_launchSequence == launchToken) {
        _pendingLaunch = null;
      }
      _replaceInstance(updated);
      final idx = _games.indexWhere((g) => g.id == gameId);
      if (idx != -1) {
        _games = [
          for (var i = 0; i < _games.length; i++)
            if (i == idx)
              _games[i].copyWith(lastPlayed: DateTime.now())
            else
              _games[i],
        ];
      }
      _statusMessage =
          'Playing ${updated.runningGameTitle ?? gameTitle} on ${updated.name}';
      notifyListeners();
      return true;
    } catch (error) {
      if (_disposed) return false;
      _launchWaitTimer?.cancel();
      _launchWaitTimer = null;
      if (_launchSequence == launchToken) {
        _pendingLaunch = null;
      }
      _errorMessage = _formatError(error);
      notifyListeners();
      return false;
    }
  }

  Future<bool> stopRunningGame() async {
    final target = activeInstance;
    if (target == null || !target.isPlaying || _isStoppingGame) return false;
    _errorMessage = null;
    final previousTitle = target.runningGameTitle;
    _isStoppingGame = true;
    _stoppingGameId = target.runningGameId;
    _stoppingGameTitle = previousTitle;
    _stoppingInstanceId = target.id;
    _statusMessage = 'Stopping ${previousTitle ?? 'game'} on ${target.name}…';
    notifyListeners();
    try {
      final updated = await _transport.stopGame(target.id);
      if (_disposed) return false;
      _replaceInstance(updated);
      _statusMessage = 'Stopped ${previousTitle ?? 'game'} on ${updated.name}';
      return true;
    } catch (error) {
      if (_disposed) return false;
      _errorMessage = _formatError(error);
      return false;
    } finally {
      if (!_disposed) {
        _isStoppingGame = false;
        _stoppingGameId = null;
        _stoppingGameTitle = null;
        _stoppingInstanceId = null;
        notifyListeners();
      }
    }
  }

  Future<void> toggleFavourite(String gameId) async {
    try {
      final updated = await _transport.toggleFavourite(gameId);
      if (_disposed) return;
      _games = [
        for (final game in _games)
          if (game.id == updated.id) updated else game,
      ];
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  Future<void> setConsoleMode(bool enabled) async {
    final target = activeInstance;
    if (target == null) return;
    _errorMessage = null;
    try {
      final updated = await _transport.setConsoleMode(
        target.id,
        enabled: enabled,
      );
      if (_disposed) return;
      _replaceInstance(updated);
      _lastRemoteAction = enabled
          ? 'Switched to console mode'
          : 'Switched to desktop mode';
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  Future<void> sendPadAction(PadAction action) async {
    final target = activeInstance;
    if (target == null) return;
    _errorMessage = null;
    try {
      await _transport.sendPadAction(target.id, action);
      if (_disposed) return;
      _lastRemoteAction = '${action.label} → ${target.name}';
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  Future<void> openView(RemoteView view) async {
    final target = activeInstance;
    if (target == null) return;
    _errorMessage = null;
    try {
      await _transport.openView(target.id, view);
      if (_disposed) return;
      _lastRemoteView = view;
      _lastRemoteAction = 'Opened ${view.label} on ${target.name}';
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  GameSummary? _findGame(String gameId) {
    for (final game in _games) {
      if (game.id == gameId) return game;
    }
    return null;
  }

  void _replaceInstance(PairedInstance updated) {
    _pairedInstances = [
      for (final item in _pairedInstances)
        if (item.id == updated.id) updated else item,
    ];
  }

  String _formatError(Object error) {
    if (error is CommandRefusedException) {
      return error.message;
    }
    if (error is StateError) {
      return error.message;
    }
    if (error is FormatException) {
      return error.message;
    }
    final raw = error.toString();
    const exceptionPrefix = 'Exception: ';
    if (raw.startsWith(exceptionPrefix)) {
      return raw.substring(exceptionPrefix.length);
    }
    return raw;
  }
}
