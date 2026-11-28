import 'package:flutter/foundation.dart';

import '../models/device.dart';
import '../models/game.dart';
import '../models/remote_command.dart';
import '../transport/companion_transport.dart';

/// Application state controller coordinating the active Caskade instance,
/// synced library summaries, pairing sessions, and remote control actions.
class CompanionController extends ChangeNotifier {
  CompanionController({required CompanionTransport transport})
    : _transport = transport;

  final CompanionTransport _transport;

  bool _loading = true;
  String? _statusMessage;
  String? _errorMessage;
  List<PairedInstance> _pairedInstances = const [];
  List<NearbyInstance> _nearbyInstances = const [];
  List<GameSummary> _games = const [];
  String? _activeInstanceId;
  CodePairingSession? _activePairing;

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
  LibraryFilter get filter => _filter;
  LibrarySort get sort => _sort;
  String get searchQuery => _searchQuery;
  String? get lastRemoteAction => _lastRemoteAction;
  RemoteView get lastRemoteView => _lastRemoteView;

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
    for (final game in _games) {
      if (game.id == runningId) return game;
    }
    return null;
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
      _pairedInstances = List.of(snapshot.pairedInstances);
      _nearbyInstances = List.of(snapshot.nearbyInstances);
      _games = List.of(snapshot.games);
      _activeInstanceId = snapshot.activeInstanceId;
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _loading = false;
      notifyListeners();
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
      _activeInstanceId = selected.id;
      _replaceInstance(selected);
      _statusMessage = 'Connected to ${selected.name}';
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  Future<void> syncNow(String instanceId) async {
    _errorMessage = null;
    try {
      final updated = await _transport.syncNow(instanceId);
      _replaceInstance(updated);
      _statusMessage = 'Synced with ${updated.name}';
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  Future<void> wakeInstance(String instanceId) async {
    _errorMessage = null;
    try {
      final updated = await _transport.wakeInstance(instanceId);
      _replaceInstance(updated);
      _statusMessage = '${updated.name} is awake';
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  Future<CodePairingSession?> startCodePairing(String nearbyDeviceId) async {
    _errorMessage = null;
    try {
      final session = await _transport.startCodePairing(nearbyDeviceId);
      _activePairing = session;
      notifyListeners();
      return session;
    } catch (error) {
      _errorMessage = error.toString();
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
      _errorMessage = error.toString();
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
      _pairedInstances = [..._pairedInstances, paired];
      _activeInstanceId = paired.id;
      _statusMessage = 'Paired with ${paired.name}';
      notifyListeners();
      return null;
    } on FormatException catch (error) {
      return error.message;
    } catch (error) {
      return error.toString();
    }
  }

  Future<void> forgetInstance(String instanceId) async {
    _errorMessage = null;
    try {
      await _transport.forgetInstance(instanceId);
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
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  Future<bool> launchGame(String gameId) async {
    final target = activeInstance;
    if (target == null) return false;
    _errorMessage = null;
    try {
      final updated = await _transport.launchGame(target.id, gameId);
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
          'Starting ${updated.runningGameTitle} on ${updated.name}';
      notifyListeners();
      return true;
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> stopRunningGame() async {
    final target = activeInstance;
    if (target == null || !target.isPlaying) return;
    _errorMessage = null;
    final previousTitle = target.runningGameTitle;
    try {
      final updated = await _transport.stopGame(target.id);
      _replaceInstance(updated);
      _statusMessage = 'Stopped ${previousTitle ?? 'game'} on ${updated.name}';
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  Future<void> toggleFavourite(String gameId) async {
    try {
      final updated = await _transport.toggleFavourite(gameId);
      _games = [
        for (final game in _games)
          if (game.id == updated.id) updated else game,
      ];
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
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
      _replaceInstance(updated);
      _lastRemoteAction = enabled
          ? 'Switched to console mode'
          : 'Switched to desktop mode';
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  Future<void> sendPadAction(PadAction action) async {
    final target = activeInstance;
    if (target == null) return;
    _errorMessage = null;
    try {
      await _transport.sendPadAction(target.id, action);
      _lastRemoteAction = '${action.label} → ${target.name}';
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  Future<void> openView(RemoteView view) async {
    final target = activeInstance;
    if (target == null) return;
    _errorMessage = null;
    try {
      await _transport.openView(target.id, view);
      _lastRemoteView = view;
      _lastRemoteAction = 'Opened ${view.label} on ${target.name}';
      notifyListeners();
    } catch (error) {
      _errorMessage = error.toString();
      notifyListeners();
    }
  }

  void _replaceInstance(PairedInstance updated) {
    _pairedInstances = [
      for (final item in _pairedInstances)
        if (item.id == updated.id) updated else item,
    ];
  }
}
