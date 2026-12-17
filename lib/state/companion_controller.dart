import 'dart:async';
import 'dart:collection';
import 'dart:ui' show AppLifecycleState;

import 'package:flutter/foundation.dart';

import '../data/library_cache.dart';
import '../data/thumbnail_cache.dart';
import '../models/device.dart';
import '../models/game.dart';
import '../models/game_detail.dart';
import '../models/install_request.dart';
import '../models/remote_command.dart';
import '../platform/active_session_controls.dart';
import '../platform/multicast_lock.dart';
import '../platform/network_monitor.dart';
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

/// Tracks an in-flight Wake-on-LAN attempt while polling for the paired PC to
/// come back online over LAN.
class WakingInstance {
  const WakingInstance({
    required this.instanceId,
    required this.instanceName,
    required this.startedAt,
    this.elapsed = Duration.zero,
    this.timeout = defaultTimeout,
  });

  static const Duration defaultTimeout = Duration(seconds: 120);

  final String instanceId;
  final String instanceName;
  final DateTime startedAt;
  final Duration elapsed;
  final Duration timeout;

  WakingInstance copyWith({Duration? elapsed}) {
    return WakingInstance(
      instanceId: instanceId,
      instanceName: instanceName,
      startedAt: startedAt,
      elapsed: elapsed ?? this.elapsed,
      timeout: timeout,
    );
  }
}

/// Structured record of the last remote-control action so UI banners can
/// render localized feedback dynamically when the active locale changes.
@immutable
sealed class RemoteActionFeedback {
  const RemoteActionFeedback();
}

final class PadRemoteActionFeedback extends RemoteActionFeedback {
  const PadRemoteActionFeedback({
    required this.action,
    required this.instanceName,
  });

  final PadAction action;
  final String instanceName;
}

final class ViewRemoteActionFeedback extends RemoteActionFeedback {
  const ViewRemoteActionFeedback({
    required this.view,
    required this.instanceName,
  });

  final RemoteView view;
  final String instanceName;
}

final class ConsoleModeRemoteActionFeedback extends RemoteActionFeedback {
  const ConsoleModeRemoteActionFeedback({required this.enabled});

  final bool enabled;
}

final class TextEntryRemoteActionFeedback extends RemoteActionFeedback {
  const TextEntryRemoteActionFeedback({
    required this.instanceName,
    required this.submit,
    this.preview,
  });

  final String instanceName;
  final bool submit;
  final String? preview;
}

enum _Startup { pending, loading, ready, failed }

/// Application state controller coordinating the active Caskade instance,
/// synced library summaries, pairing sessions, and remote control actions.
class CompanionController extends ChangeNotifier {
  CompanionController({
    required CompanionTransport transport,
    Duration launchGuidanceDelay = const Duration(milliseconds: 1200),
    Duration wakeTimeout = WakingInstance.defaultTimeout,
    ActiveSessionBridge? activeSessionBridge,
    bool activeSessionControlsEnabled = true,
    MulticastLockBridge? multicastLockBridge,
    NetworkMonitorBridge? networkMonitorBridge,
    Duration reconnectBudget = const Duration(seconds: 3),
    Duration reconnectRetryDelay = const Duration(milliseconds: 200),
    ThumbnailDiskCache? thumbnailCache,
    LibraryCache? libraryCache,
    DateTime Function()? now,
  }) : _transport = transport,
       _launchGuidanceDelay = launchGuidanceDelay,
       _wakeTimeout = wakeTimeout,
       _reconnectBudget = reconnectBudget,
       _reconnectRetryDelay = reconnectRetryDelay,
       _activeSessionBridge =
           activeSessionBridge ?? createDefaultActiveSessionBridge(),
       _ownsActiveSessionBridge = activeSessionBridge == null,
       _activeSessionControlsEnabled = activeSessionControlsEnabled,
       _multicastLockBridge =
           multicastLockBridge ?? createDefaultMulticastLockBridge(),
       _ownsMulticastLockBridge = multicastLockBridge == null,
       _networkMonitorBridge =
           networkMonitorBridge ?? createDefaultNetworkMonitorBridge(),
       _ownsNetworkMonitorBridge = networkMonitorBridge == null,
       _libraryCache = libraryCache ?? LibraryCache.inMemory(),
       _ownsLibraryCache = libraryCache == null,
       _now = now ?? DateTime.now {
    _thumbnailCache =
        thumbnailCache ??
        ThumbnailDiskCache(fetcher: _fetchThumbnailFromActiveInstance);
    _thumbnailCache.fetcher ??= _fetchThumbnailFromActiveInstance;
    _activeSessionActionSub = _activeSessionBridge.actions.listen(
      _handleActiveSessionAction,
    );
    _nearbyChangesSub = _transport.nearbyChanges.listen(
      _handleNearbyChange,
      onError: (Object _) {},
    );
    _forgottenInstanceSub = _transport.forgottenInstanceIds.listen(
      _handleRemoteForget,
    );
    _stateUpdatesSub = _transport.stateUpdates.listen(
      _handleStatePush,
      onError: (Object _) {},
    );
    _networkChangesSub = _networkMonitorBridge.changes.listen(
      _handleNetworkChange,
      onError: (Object _) {},
    );
  }

  /// Number of games loaded per virtual page from [LibraryCache] into Dart
  /// memory, matching `GamesPage.maxPageSize` (200).
  static const int virtualPageSize = GamesPage.maxPageSize;

  /// Maximum number of virtual pages retained concurrently in Dart memory
  /// (5 pages × 200 rows = 1,000 rows max regardless of total library size).
  static const int maxCachedWindowPages = 5;

  final CompanionTransport _transport;
  final Duration _launchGuidanceDelay;
  final Duration _wakeTimeout;
  final Duration _reconnectBudget;
  final Duration _reconnectRetryDelay;
  final ActiveSessionBridge _activeSessionBridge;
  final bool _ownsActiveSessionBridge;
  final MulticastLockBridge _multicastLockBridge;
  final bool _ownsMulticastLockBridge;
  final NetworkMonitorBridge _networkMonitorBridge;
  final bool _ownsNetworkMonitorBridge;
  final LibraryCache _libraryCache;
  final bool _ownsLibraryCache;
  final DateTime Function() _now;
  late final ThumbnailDiskCache _thumbnailCache;
  StreamSubscription<ActiveSessionAction>? _activeSessionActionSub;
  StreamSubscription<NearbyChange>? _nearbyChangesSub;
  StreamSubscription<String>? _forgottenInstanceSub;
  StreamSubscription<InstanceStatePush>? _stateUpdatesSub;
  StreamSubscription<NetworkChangeEvent>? _networkChangesSub;
  final StreamController<void> _openRemoteRequests =
      StreamController<void>.broadcast();
  bool _pendingOpenRemote = false;
  bool _devicesTabActive = false;
  bool _multicastLockAcquired = false;
  Future<void> _multicastLockQueue = Future<void>.value();
  final Map<String, NearbyInstance> _allNearbyById = <String, NearbyInstance>{};

  AppLifecycleState _lifecycleState = AppLifecycleState.resumed;
  bool _isBackgrounded = false;
  bool _connectionsSuspended = false;
  bool _shouldReconnectOnResume = false;
  NetworkInterfaceKind? _currentNetworkKind;
  int _reconnectSeq = 0;
  Future<void>? _activeReconnect;

  bool _activeSessionControlsEnabled;
  bool _activeSessionPermissionDenied = false;
  bool _activeSessionPermissionRequested = false;
  ActiveSessionSnapshot? _publishedActiveSession;
  String? _trackedSessionKey;
  DateTime? _trackedSessionStartedAt;
  int _activeSessionSyncSeq = 0;

  static const _startupTimeout = Duration(seconds: 8);
  _Startup _startup = _Startup.pending;
  bool _disposed = false;
  String? _statusMessage;
  String? _noticeMessage;
  String? _errorMessage;
  List<PairedInstance> _pairedInstances = const [];
  List<NearbyInstance> _nearbyInstances = const [];
  String? _activeInstanceId;
  String? _cachedFallbackInstanceId;
  CodePairingSession? _activePairing;

  final LinkedHashMap<int, List<GameSummary>> _pageWindow =
      LinkedHashMap<int, List<GameSummary>>();
  final Set<int> _pendingWindowPages = <int>{};
  int _windowVersion = 0;
  int _totalVisibleGames = 0;
  int _totalCachedGames = 0;
  List<GameSummary> _recentlyPlayed = const [];

  bool _isSyncingLibrary = false;
  int _syncedLibraryCount = 0;
  int? _syncExpectedTotal;
  int _librarySyncSeq = 0;
  Future<void>? _activeLibrarySync;
  final Map<String, bool> _syncFavouriteOverrides = <String, bool>{};
  final Map<String, DateTime> _syncLastPlayedOverrides = <String, DateTime>{};

  PendingLaunch? _pendingLaunch;
  Timer? _launchWaitTimer;
  int _launchSequence = 0;

  WakingInstance? _wakingInstance;
  Timer? _wakeElapsedTimer;
  Timer? _wakeTimeoutTimer;
  Completer<PairedInstance>? _activeWakeAttempt;
  int _wakeSequence = 0;

  bool _isStoppingGame = false;
  String? _stoppingGameId;
  String? _stoppingGameTitle;
  String? _stoppingInstanceId;

  String? _powerActionInstanceId;
  HostPowerAction? _pendingPowerAction;

  LibraryFilter _filter = LibraryFilter.all;
  LibrarySort _sort = LibrarySort.recentlyPlayed;
  String _searchQuery = '';
  String? _lastRemoteAction;
  RemoteActionFeedback? _lastRemoteActionFeedback;
  RemoteView _lastRemoteView = RemoteView.home;

  bool get isDemoMode => _transport.isDemoMode;
  bool get isLoading =>
      _startup == _Startup.pending ||
      (isInitializing && _totalCachedGames == 0);
  bool get isInitializing => _startup == _Startup.loading;
  bool get startupFailed => _startup == _Startup.failed;
  String? get statusMessage => _statusMessage;
  String? get noticeMessage => _noticeMessage;
  String? get errorMessage => _errorMessage;
  List<PairedInstance> get pairedInstances => _pairedInstances;
  List<NearbyInstance> get nearbyInstances => _nearbyInstances;

  /// Bounded snapshot of games currently held in the sliding page cache.
  ///
  /// For large libraries, prefer [totalVisibleGames], [gameAtVisibleIndex],
  /// [ensureVisiblePageLoaded], and [gameById] so Dart memory stays bounded.
  List<GameSummary> get allGames =>
      List.unmodifiable([for (final page in _pageWindow.values) ...page]);

  CodePairingSession? get activePairing => _activePairing;
  PendingLaunch? get pendingLaunch => _pendingLaunch;
  String? get launchingGameId => _pendingLaunch?.gameId;
  String? get launchingGameTitle => _pendingLaunch?.gameTitle;
  bool get isLaunching => _pendingLaunch != null;
  WakingInstance? get wakingInstance => _wakingInstance;
  String? get wakingInstanceId => _wakingInstance?.instanceId;
  Duration? get wakingElapsed => _wakingInstance?.elapsed;
  bool isWaking(String instanceId) => _wakingInstance?.instanceId == instanceId;
  bool get isStoppingGame => _isStoppingGame;
  String? get stoppingGameId => _stoppingGameId;
  String? get stoppingGameTitle => _stoppingGameTitle;
  String? get powerActionInstanceId => _powerActionInstanceId;
  HostPowerAction? get pendingPowerAction => _pendingPowerAction;
  bool isSendingPowerAction(String instanceId) =>
      _powerActionInstanceId == instanceId;
  LibraryFilter get filter => _filter;
  LibrarySort get sort => _sort;
  String get searchQuery => _searchQuery;
  String? get lastRemoteAction => _lastRemoteAction;
  RemoteActionFeedback? get lastRemoteActionFeedback =>
      _lastRemoteActionFeedback;
  RemoteView get lastRemoteView => _lastRemoteView;
  bool get activeSessionControlsEnabled => _activeSessionControlsEnabled;
  bool get activeSessionControlsAvailable => _activeSessionBridge.isAvailable;
  bool get activeSessionPermissionDenied => _activeSessionPermissionDenied;
  ActiveSessionSnapshot? get publishedActiveSession => _publishedActiveSession;
  Stream<void> get openRemoteRequests => _openRemoteRequests.stream;
  ThumbnailDiskCache get thumbnailCache => _thumbnailCache;
  bool get isDevicesTabActive => _devicesTabActive;
  LibraryCache get libraryCache => _libraryCache;
  AppLifecycleState get lifecycleState => _lifecycleState;
  bool get isBackgrounded => _isBackgrounded;
  bool get connectionsSuspended => _connectionsSuspended;
  NetworkInterfaceKind? get currentNetworkKind => _currentNetworkKind;
  Future<void>? get activeReconnect => _activeReconnect;

  /// Total number of cached games matching the active filter and search query.
  int get totalVisibleGames => _totalVisibleGames;

  /// Total number of cached games stored for the active instance.
  int get totalCachedGames => _totalCachedGames;

  /// Number of virtual pages currently retained in Dart memory (never exceeds
  /// [maxCachedWindowPages]).
  int get cachedWindowPageCount => _pageWindow.length;

  /// Total number of `GameSummary` objects currently retained in Dart memory.
  int get cachedWindowGameCount =>
      _pageWindow.values.fold(0, (sum, page) => sum + page.length);

  /// Whether a paginated background `ListGames` sync is currently in progress.
  bool get isSyncingLibrary => _isSyncingLibrary;

  /// Number of games fetched so far during the current background sync pass.
  int get syncedLibraryCount => _syncedLibraryCount;

  /// Total library size reported by the host during the current sync pass.
  int? get syncExpectedTotal => _syncExpectedTotal;

  /// In-flight background library sync future, if any.
  Future<void>? get activeLibrarySync => _activeLibrarySync;

  /// Consumes a cold-launch "Open remote" request captured before the shell
  /// subscribed to [openRemoteRequests].
  bool consumePendingOpenRemote() {
    final pending = _pendingOpenRemote;
    _pendingOpenRemote = false;
    return pending;
  }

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
    final instance = activeInstance;
    final runningId = instance?.runningGameId;
    if (instance == null || runningId == null) return null;
    final cached = _findGame(runningId);
    if (cached != null) return cached;
    return GameSummary(
      id: runningId,
      title: instance.runningGameTitle ?? runningId,
      platform: instance.os.label,
      source: instance.name,
      status: GameStatus.installed,
      playtime: Duration.zero,
      favourite: false,
      accentSeed: runningId.hashCode.abs() % 8,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _devicesTabActive = false;
    _isBackgrounded = false;
    ++_wakeSequence;
    ++_librarySyncSeq;
    ++_reconnectSeq;
    _cancelActiveWakeAttempt();
    _stopWakeTimers();
    _launchWaitTimer?.cancel();
    _launchWaitTimer = null;
    unawaited(_nearbyChangesSub?.cancel());
    _nearbyChangesSub = null;
    unawaited(_activeSessionActionSub?.cancel());
    _activeSessionActionSub = null;
    unawaited(_forgottenInstanceSub?.cancel());
    _forgottenInstanceSub = null;
    unawaited(_stateUpdatesSub?.cancel());
    _stateUpdatesSub = null;
    unawaited(_networkChangesSub?.cancel());
    _networkChangesSub = null;
    unawaited(_openRemoteRequests.close());
    unawaited(
      _syncMulticastLock().whenComplete(() {
        if (_ownsMulticastLockBridge) {
          _multicastLockBridge.dispose();
        }
      }),
    );
    if (_ownsNetworkMonitorBridge) {
      _networkMonitorBridge.dispose();
    }
    if (_ownsActiveSessionBridge) {
      _activeSessionBridge.dispose();
    }
    if (_ownsLibraryCache) {
      _libraryCache.close();
    }
    super.dispose();
  }

  /// Most recently played games for the Now Playing shelf.
  List<GameSummary> get recentlyPlayed => _recentlyPlayed;

  /// Returns the first virtual page (`<= 200` items) of filtered and sorted
  /// games for small libraries and backwards compatibility.
  ///
  /// For large libraries, use [totalVisibleGames], [gameAtVisibleIndex], and
  /// [ensureVisiblePageLoaded] so memory remains bounded.
  List<GameSummary> get visibleGames {
    final page0 = _pageWindow[0];
    if (page0 != null) return List.unmodifiable(page0);
    final instanceId = _activeCacheInstanceId;
    if (instanceId == null ||
        _totalVisibleGames == 0 ||
        _libraryCache.isClosed) {
      return const [];
    }
    return _libraryCache
        .queryPage(
          instanceId: instanceId,
          filter: _filter,
          sort: _sort,
          searchQuery: _searchQuery,
          offset: 0,
          limit: virtualPageSize,
        )
        .games;
  }

  /// Looks up a single game summary from the in-memory sliding window or
  /// directly from the indexed SQLite cache.
  GameSummary? gameById(String gameId) => _findGame(gameId);

  /// Returns the cached game at [index] in the current filtered/sorted view,
  /// or `null` if its virtual page is not yet loaded into the sliding window.
  ///
  /// When `null` is returned for `0 <= index < totalVisibleGames`, call
  /// [ensureVisiblePageLoaded] to hydrate that page asynchronously without
  /// triggering state notifications during `build`.
  GameSummary? gameAtVisibleIndex(int index) {
    if (index < 0 || index >= _totalVisibleGames) return null;
    final pageIndex = index ~/ virtualPageSize;
    final page = _pageWindow.remove(pageIndex);
    if (page == null) return null;
    // Promote accessed page to most-recently-used.
    _pageWindow[pageIndex] = page;
    final localIndex = index % virtualPageSize;
    return localIndex < page.length ? page[localIndex] : null;
  }

  /// Schedules loading the SQLite cache page containing [index] into the
  /// bounded sliding window and notifies listeners once ready.
  void ensureVisiblePageLoaded(int index) {
    if (_disposed ||
        _libraryCache.isClosed ||
        index < 0 ||
        index >= _totalVisibleGames) {
      return;
    }
    final pageIndex = index ~/ virtualPageSize;
    if (_pageWindow.containsKey(pageIndex) ||
        _pendingWindowPages.contains(pageIndex)) {
      return;
    }
    final instanceId = _activeCacheInstanceId;
    if (instanceId == null) return;
    final version = _windowVersion;
    _pendingWindowPages.add(pageIndex);

    scheduleMicrotask(() {
      _pendingWindowPages.remove(pageIndex);
      if (_disposed ||
          _libraryCache.isClosed ||
          _windowVersion != version ||
          _activeCacheInstanceId != instanceId) {
        return;
      }
      final page = _libraryCache.queryPage(
        instanceId: instanceId,
        filter: _filter,
        sort: _sort,
        searchQuery: _searchQuery,
        offset: pageIndex * virtualPageSize,
        limit: virtualPageSize,
      );
      _totalVisibleGames = page.total;
      if (page.games.isNotEmpty) {
        _putWindowPage(pageIndex, page.games);
      }
      notifyListeners();
    });
  }

  Future<void> initialize() async {
    if (_disposed || isInitializing) return;
    _startup = _Startup.loading;
    _errorMessage = null;

    // Local-first startup: if SQLite already holds a cached snapshot, show it
    // immediately without waiting for network or transport startup.
    final cachedInstanceId = _libraryCache.isClosed
        ? null
        : _libraryCache.mostRecentInstanceId();
    if (cachedInstanceId != null &&
        _libraryCache.countGames(cachedInstanceId) > 0) {
      _cachedFallbackInstanceId = cachedInstanceId;
      _refreshWindowFromCache();
    }
    notifyListeners();

    try {
      final snapshot = await _transport.loadInitial().timeout(_startupTimeout);
      if (_disposed) return;
      _pairedInstances = List.of(snapshot.pairedInstances);
      for (final instance in snapshot.nearbyInstances) {
        _allNearbyById.putIfAbsent(instance.id, () => instance);
      }
      _rebuildNearbyInstances();
      _activeInstanceId = snapshot.activeInstanceId;

      final targetInstanceId = activeInstance?.id ?? _activeInstanceId;
      if (targetInstanceId != null && !_libraryCache.isClosed) {
        _cachedFallbackInstanceId = targetInstanceId;
        if (_libraryCache.countGames(targetInstanceId) == 0 &&
            snapshot.games.isNotEmpty) {
          final gen = _libraryCache.nextSyncGeneration(targetInstanceId);
          _libraryCache.replacePage(
            instanceId: targetInstanceId,
            games: snapshot.games,
            generation: gen,
          );
          _libraryCache.pruneStaleGeneration(
            instanceId: targetInstanceId,
            generation: gen,
            syncedAt: _now(),
          );
        }
        _refreshWindowFromCache();
      } else if (_cachedFallbackInstanceId == null) {
        _refreshWindowFromCache();
      }
      _startup = _Startup.ready;
    } catch (_) {
      if (_disposed) return;
      _startup = _Startup.failed;
    }
    notifyListeners();

    if (!startupFailed && !_disposed) {
      final current = activeInstance;
      if (current != null && current.link.isReachable) {
        unawaited(_startLibrarySync(current.id, quiet: true));
      }
      await _syncActiveSession();
      final pendingAction = await _activeSessionBridge.takePendingAction();
      if (!_disposed && pendingAction != null) {
        _handleActiveSessionAction(pendingAction);
      }
    }
  }

  /// Enables or disables OS-level active-session quick controls (Android
  /// ongoing notification / iOS Live Activity). Disabling immediately clears
  /// any active notification or Live Activity.
  Future<void> setActiveSessionControlsEnabled(bool enabled) async {
    if (_activeSessionControlsEnabled == enabled) return;
    _activeSessionControlsEnabled = enabled;
    _activeSessionPermissionDenied = false;
    notifyListeners();
    if (!enabled) {
      await _syncActiveSession(forceClear: true);
    } else {
      await _syncActiveSession(allowPermissionPrompt: true);
    }
  }

  /// Explicitly requests OS notification or Live Activity permission and
  /// publishes the current session if granted.
  Future<bool> requestActiveSessionPermission() async {
    _activeSessionPermissionRequested = true;
    final granted = await _activeSessionBridge.requestPermission();
    if (_disposed) return false;
    _activeSessionPermissionDenied = !granted;
    notifyListeners();
    if (granted) {
      await _syncActiveSession();
    }
    return granted;
  }

  /// Checks whether OS notifications / Live Activities are currently enabled.
  Future<bool> areActiveSessionNotificationsEnabled() =>
      _activeSessionBridge.areNotificationsEnabled();

  void setFilter(LibraryFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    _refreshWindowFromCache();
    notifyListeners();
  }

  void setSort(LibrarySort sort) {
    if (_sort == sort) return;
    _sort = sort;
    _refreshWindowFromCache();
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    _refreshWindowFromCache();
    notifyListeners();
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  void clearNotice() {
    if (_noticeMessage == null) return;
    _noticeMessage = null;
    notifyListeners();
  }

  Future<void> selectInstance(String instanceId) async {
    ++_reconnectSeq;
    _errorMessage = null;
    try {
      final selected = await _transport.selectInstance(instanceId);
      if (_disposed) return;
      _connectionsSuspended = false;
      _cancelLibrarySync();
      _activeInstanceId = selected.id;
      _cachedFallbackInstanceId = selected.id;
      _replaceInstance(selected);
      _refreshWindowFromCache();
      _statusMessage = 'Connected to ${selected.name}';
      notifyListeners();
      if (selected.link.isReachable) {
        unawaited(_startLibrarySync(selected.id, quiet: true));
      }
      await _syncActiveSession();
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
      if (updated.link.isReachable && updated.id == activeInstance?.id) {
        await _startLibrarySync(updated.id, quiet: false);
      }
      await _syncActiveSession();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  Future<bool> wakeInstance(String instanceId) async {
    final target = _findInstance(instanceId);
    if (target == null || isWaking(instanceId)) {
      return false;
    }

    final previous = _wakingInstance;
    if (previous != null) {
      ++_wakeSequence;
      _cancelActiveWakeAttempt();
      _stopWakeTimers();
      _wakingInstance = null;
      unawaited(_safeCancelTransportWake(previous.instanceId));
    }

    final wakeToken = ++_wakeSequence;
    final attempt = Completer<PairedInstance>();
    _activeWakeAttempt = attempt;
    _errorMessage = null;
    _wakingInstance = WakingInstance(
      instanceId: target.id,
      instanceName: target.name,
      startedAt: _now(),
      timeout: _wakeTimeout,
    );
    _statusMessage = 'Waking ${target.name}…';
    _stopWakeTimers();
    _wakeElapsedTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed || _wakeSequence != wakeToken) {
        timer.cancel();
        return;
      }
      final current = _wakingInstance;
      if (current == null || current.instanceId != target.id) {
        timer.cancel();
        return;
      }
      _wakingInstance = current.copyWith(
        elapsed: Duration(seconds: timer.tick),
      );
      notifyListeners();
    });
    _wakeTimeoutTimer = Timer(_wakeTimeout, () {
      if (!attempt.isCompleted) {
        attempt.completeError(
          TimeoutException('Wake-on-LAN timed out', _wakeTimeout),
        );
      }
    });
    notifyListeners();

    unawaited(
      _transport
          .wakeInstance(instanceId)
          .then(
            (updated) {
              if (!attempt.isCompleted) {
                attempt.complete(updated);
              }
            },
            onError: (Object error, StackTrace stackTrace) {
              if (!attempt.isCompleted) {
                attempt.completeError(error, stackTrace);
              }
            },
          ),
    );

    try {
      final updated = await attempt.future;
      if (_disposed || _wakeSequence != wakeToken) return false;
      _activeWakeAttempt = null;
      _stopWakeTimers();
      _wakingInstance = null;
      _replaceInstance(updated);
      _statusMessage = '${updated.name} is awake';
      notifyListeners();
      if (updated.link.isReachable && updated.id == activeInstance?.id) {
        unawaited(_startLibrarySync(updated.id, quiet: true));
      }
      await _syncActiveSession();
      return true;
    } on _WakeCancelledException {
      return false;
    } on TimeoutException {
      if (_disposed || _wakeSequence != wakeToken) return false;
      _activeWakeAttempt = null;
      _stopWakeTimers();
      _wakingInstance = null;
      unawaited(_safeCancelTransportWake(target.id));
      _errorMessage =
          '${target.name} did not wake up in time. Check that Wake-on-LAN is enabled on the PC and that both devices are on the same network.';
      notifyListeners();
      return false;
    } catch (error) {
      if (_disposed || _wakeSequence != wakeToken) return false;
      _activeWakeAttempt = null;
      _stopWakeTimers();
      _wakingInstance = null;
      _errorMessage = _formatError(error);
      notifyListeners();
      return false;
    }
  }

  Future<void> cancelWake(String instanceId) async {
    final current = _wakingInstance;
    if (current == null || current.instanceId != instanceId) return;
    ++_wakeSequence;
    _cancelActiveWakeAttempt();
    _stopWakeTimers();
    _wakingInstance = null;
    _errorMessage = null;
    _statusMessage = 'Cancelled waking ${current.instanceName}';
    notifyListeners();
    await _safeCancelTransportWake(instanceId);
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
      _upsertInstance(paired);
      _rebuildNearbyInstances();
      _cancelLibrarySync();
      _activeInstanceId = paired.id;
      _cachedFallbackInstanceId = paired.id;
      _refreshWindowFromCache();
      _statusMessage = 'Paired with ${paired.name}';
      notifyListeners();
      if (paired.link.isReachable) {
        unawaited(_startLibrarySync(paired.id, quiet: true));
      } else {
        unawaited(_reconnectActiveInstance(notifyNetwork: false));
      }
      await _syncActiveSession();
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
      _upsertInstance(paired);
      _rebuildNearbyInstances();
      _cancelLibrarySync();
      _activeInstanceId = paired.id;
      _cachedFallbackInstanceId = paired.id;
      _refreshWindowFromCache();
      _statusMessage = 'Paired with ${paired.name}';
      notifyListeners();
      if (paired.link.isReachable) {
        unawaited(_startLibrarySync(paired.id, quiet: true));
      } else {
        unawaited(_reconnectActiveInstance(notifyNetwork: false));
      }
      await _syncActiveSession();
      return null;
    } catch (error) {
      return PairingLinkParser.redact(_formatError(error));
    }
  }

  Future<void> forgetInstance(String instanceId) async {
    _errorMessage = null;
    try {
      if (isWaking(instanceId)) {
        ++_wakeSequence;
        _cancelActiveWakeAttempt();
        _stopWakeTimers();
        _wakingInstance = null;
        unawaited(_safeCancelTransportWake(instanceId));
      }
      if (_pendingLaunch?.instanceId == instanceId) {
        ++_launchSequence;
        _launchWaitTimer?.cancel();
        _launchWaitTimer = null;
        _pendingLaunch = null;
      }
      await _transport.forgetInstance(instanceId);
      if (_disposed) return;
      _pairedInstances = _pairedInstances
          .where((d) => d.id != instanceId)
          .toList();
      _rebuildNearbyInstances();
      if (_activeInstanceId == instanceId) {
        _cancelLibrarySync();
        _activeInstanceId = _pairedInstances.isEmpty
            ? null
            : _pairedInstances.first.id;
        if (_activeInstanceId != null &&
            !_libraryCache.isClosed &&
            _libraryCache.countGames(_activeInstanceId!) > 0) {
          _cachedFallbackInstanceId = _activeInstanceId;
        }
        _refreshWindowFromCache();
      }
      _statusMessage = 'Device forgotten';
      notifyListeners();
      final nextActive = activeInstance;
      if (nextActive != null && nextActive.link.isReachable) {
        unawaited(_startLibrarySync(nextActive.id, quiet: true));
      }
      await _syncActiveSession();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  void _handleRemoteForget(String instanceId) {
    if (_disposed) return;
    final forgotten = _findInstance(instanceId);
    if (forgotten == null) return;

    if (isWaking(instanceId)) {
      ++_wakeSequence;
      _cancelActiveWakeAttempt();
      _stopWakeTimers();
      _wakingInstance = null;
      unawaited(_safeCancelTransportWake(instanceId));
    }
    if (_pendingLaunch?.instanceId == instanceId) {
      ++_launchSequence;
      _launchWaitTimer?.cancel();
      _launchWaitTimer = null;
      _pendingLaunch = null;
    }
    if (_activePairing?.deviceId == instanceId) {
      _activePairing = null;
    }

    _pairedInstances = _pairedInstances
        .where((d) => d.id != instanceId)
        .toList();
    _rebuildNearbyInstances();
    if (_activeInstanceId == instanceId) {
      _cancelLibrarySync();
      _activeInstanceId = _pairedInstances.isEmpty
          ? null
          : _pairedInstances.first.id;
      if (_activeInstanceId != null &&
          !_libraryCache.isClosed &&
          _libraryCache.countGames(_activeInstanceId!) > 0) {
        _cachedFallbackInstanceId = _activeInstanceId;
      }
      _refreshWindowFromCache();
    }

    final notice = '${forgotten.name} ended pairing';
    _errorMessage = null;
    _statusMessage = notice;
    _noticeMessage = notice;
    notifyListeners();
    unawaited(_syncActiveSession());
  }

  void _handleStatePush(InstanceStatePush push) {
    if (_disposed) return;
    final existing = _findInstance(push.instanceId);
    if (existing == null) return;

    final nextName = push.deviceName.trim().isEmpty
        ? existing.name
        : push.deviceName;
    final nextAccount = push.activeAccount ?? existing.activeAccount;
    final nextLink = existing.link.isReachable ? existing.link : push.link;
    final incomingMacs = WakeMacParser.normaliseList(push.wolMacs);
    final nextDiscovered = incomingMacs.isNotEmpty
        ? incomingMacs
        : existing.discoveredWolMacs;
    final shouldAdoptMacs =
        !existing.wakeMacsUserEdited && incomingMacs.isNotEmpty;
    final nextWakeMacs = shouldAdoptMacs ? incomingMacs : existing.wakeMacs;
    final nextAutoDiscovered = shouldAdoptMacs
        ? true
        : existing.wakeMacsAutoDiscovered;

    final unchanged =
        existing.name == nextName &&
        existing.activeAccount == nextAccount &&
        existing.consoleMode == push.consoleMode &&
        existing.runningGameId == push.runningGameId &&
        existing.runningGameTitle == push.runningGameTitle &&
        existing.link == nextLink &&
        existing.powerCapabilities == push.powerCapabilities &&
        existing.canRequestInstall == push.canRequestInstall &&
        existing.streamHostId == push.streamHostId &&
        existing.canPairStream == push.canPairStream &&
        existing.wakeMacsAutoDiscovered == nextAutoDiscovered &&
        listEquals(existing.wakeMacs, nextWakeMacs) &&
        listEquals(existing.discoveredWolMacs, nextDiscovered);
    if (unchanged) return;

    final updated = existing.copyWith(
      name: nextName,
      activeAccount: nextAccount,
      consoleMode: push.consoleMode,
      wakeMacs: nextWakeMacs,
      wakeMacsAutoDiscovered: nextAutoDiscovered,
      discoveredWolMacs: nextDiscovered,
      powerCapabilities: push.powerCapabilities,
      canRequestInstall: push.canRequestInstall,
      streamHostId: push.streamHostId,
      canPairStream: push.canPairStream,
      runningGameId: push.runningGameId,
      runningGameTitle: push.runningGameTitle,
      link: nextLink,
    );
    _replaceInstance(updated);
    notifyListeners();
    if (updated.id == activeInstance?.id) {
      unawaited(_syncActiveSession());
    }
  }

  /// The paired instance with [instanceId], if any.
  PairedInstance? pairedInstanceById(String instanceId) =>
      _findInstance(instanceId);

  /// Relays the code the phone's Moonlight shows while pairing with
  /// [instanceId]'s streaming host. See [CompanionTransport.pairStream].
  Future<void> pairStream(String instanceId, String code) =>
      _transport.pairStream(instanceId, code);

  /// Asks [instanceId] to queue an install from [link] for its user to
  /// confirm. See [CompanionTransport.requestInstall]; the install queue
  /// (`InstallQueueController`) decides when to call it.
  Future<InstallRequestReceipt> requestInstall(
    String instanceId,
    InstallLink link,
  ) => _transport.requestInstall(instanceId, link);

  /// Loads full game details (releases, playtime sources, tags, age rating,
  /// recent sessions, read-only saves & achievements) from the active Caskade
  /// instance, falling back cleanly to a cached [GameSummary] when offline or
  /// talking to an older host that does not yet implement `GetGameDetails`.
  Future<GameDetails> loadGameDetails(String gameId) async {
    final summary = _findGame(gameId);
    final fallback = summary != null
        ? GameDetails.fallbackFromSummary(summary)
        : GameDetails(gameId: gameId, isFallback: true);
    final target = activeInstance;
    if (target == null || !target.link.isReachable) {
      return fallback;
    }
    try {
      return await _transport.getGameDetails(target.id, gameId);
    } catch (_) {
      return fallback;
    }
  }

  Future<bool> launchGame(String gameId, {String? releaseId}) async {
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
      final updated = await _transport.launchGame(
        target.id,
        gameId,
        releaseId: releaseId,
      );
      if (_disposed) return false;
      _launchWaitTimer?.cancel();
      _launchWaitTimer = null;
      if (_launchSequence == launchToken) {
        _pendingLaunch = null;
      }
      _replaceInstance(updated);
      final playedAt = _now();
      if (_isSyncingLibrary) {
        _syncLastPlayedOverrides[gameId] = playedAt;
      }
      if (!_libraryCache.isClosed) {
        final updatedGame = _libraryCache.updateLastPlayed(
          instanceId: target.id,
          gameId: gameId,
          lastPlayed: playedAt,
        );
        if (updatedGame != null) {
          if (_sort == LibrarySort.recentlyPlayed ||
              _filter == LibraryFilter.recentlyPlayed) {
            _refreshWindowFromCache();
          } else {
            _updateWindowGameInPlace(updatedGame);
            _recentlyPlayed = _libraryCache.getRecentlyPlayed(
              target.id,
              limit: 20,
            );
          }
        }
      }
      _statusMessage =
          'Playing ${updated.runningGameTitle ?? gameTitle} on ${updated.name}';
      notifyListeners();
      await _syncActiveSession();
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
    var stopped = false;
    try {
      final updated = await _transport.stopGame(target.id);
      if (_disposed) return false;
      _replaceInstance(updated);
      _statusMessage = 'Stopped ${previousTitle ?? 'game'} on ${updated.name}';
      stopped = true;
    } catch (error) {
      if (_disposed) return false;
      _errorMessage = _formatError(error);
    } finally {
      if (!_disposed) {
        _isStoppingGame = false;
        _stoppingGameId = null;
        _stoppingGameTitle = null;
        _stoppingInstanceId = null;
        notifyListeners();
      }
    }
    if (stopped && !_disposed) {
      await _syncActiveSession();
    }
    return stopped;
  }

  Future<void> toggleFavourite(String gameId) async {
    try {
      final updated = await _transport.toggleFavourite(gameId);
      if (_disposed) return;
      if (_isSyncingLibrary) {
        _syncFavouriteOverrides[updated.id] = updated.favourite;
      }
      final cacheInstanceId = _activeCacheInstanceId;
      if (cacheInstanceId != null && !_libraryCache.isClosed) {
        _libraryCache.updateFavourite(
          instanceId: cacheInstanceId,
          gameId: updated.id,
          favourite: updated.favourite,
        );
        if (_filter == LibraryFilter.favourites) {
          _refreshWindowFromCache();
        } else {
          _updateWindowGameInPlace(updated);
        }
      } else {
        _updateWindowGameInPlace(updated);
      }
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
      _lastRemoteActionFeedback = ConsoleModeRemoteActionFeedback(
        enabled: enabled,
      );
      notifyListeners();
      await _syncActiveSession();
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
      _lastRemoteActionFeedback = PadRemoteActionFeedback(
        action: action,
        instanceName: target.name,
      );
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  /// Forwards sanitised, UTF-8 bounded keyboard text input to the active
  /// Caskade instance's search field or console-mode input.
  Future<void> sendTextEntry(String text, {bool submit = false}) async {
    final target = activeInstance;
    if (target == null) return;
    final payload = TextEntryPayload.sanitised(text, submit: submit);
    _errorMessage = null;
    try {
      await _transport.sendTextEntry(
        target.id,
        payload.text,
        submit: payload.submit,
      );
      if (_disposed) return;
      if (payload.text.isEmpty) {
        _lastRemoteAction = payload.submit
            ? 'Submitted on ${target.name}'
            : 'Cleared input → ${target.name}';
        _lastRemoteActionFeedback = TextEntryRemoteActionFeedback(
          instanceName: target.name,
          submit: payload.submit,
        );
      } else {
        final preview = payload.text.length > 36
            ? '${payload.text.substring(0, 36)}…'
            : payload.text;
        _lastRemoteAction = payload.submit
            ? 'Submitted "$preview" → ${target.name}'
            : 'Typed "$preview" → ${target.name}';
        _lastRemoteActionFeedback = TextEntryRemoteActionFeedback(
          instanceName: target.name,
          submit: payload.submit,
          preview: preview,
        );
      }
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
      _lastRemoteActionFeedback = ViewRemoteActionFeedback(
        view: view,
        instanceName: target.name,
      );
      notifyListeners();
    } catch (error) {
      if (_disposed) return;
      _errorMessage = _formatError(error);
      notifyListeners();
    }
  }

  /// Requests a host OS power action (`sleep`, `reboot`, `shutdown`) on
  /// `instanceId`. Refusals from the host surface verbatim in [errorMessage].
  Future<bool> sendPowerAction(
    String instanceId,
    HostPowerAction action,
  ) async {
    final target = _findInstance(instanceId);
    if (target == null ||
        !target.link.isReachable ||
        _powerActionInstanceId != null) {
      return false;
    }

    _errorMessage = null;
    _powerActionInstanceId = target.id;
    _pendingPowerAction = action;
    notifyListeners();

    var succeeded = false;
    try {
      await _transport.sendPowerAction(target.id, action);
      if (_disposed) return false;
      final latest = _findInstance(target.id) ?? target;
      _replaceInstance(
        latest.copyWith(
          link: LinkQuality.offline,
          runningGameId: null,
          runningGameTitle: null,
        ),
      );
      _statusMessage = switch (action) {
        HostPowerAction.sleep => 'Putting ${latest.name} to sleep…',
        HostPowerAction.reboot => 'Restarting ${latest.name}…',
        HostPowerAction.shutdown => 'Shutting down ${latest.name}…',
      };
      succeeded = true;
    } catch (error) {
      if (_disposed) return false;
      _errorMessage = _formatError(error);
    } finally {
      if (!_disposed) {
        _powerActionInstanceId = null;
        _pendingPowerAction = null;
        notifyListeners();
      }
    }

    if (succeeded && !_disposed && target.id == activeInstance?.id) {
      await _syncActiveSession();
    }
    return succeeded;
  }

  /// Saves a manual Wake-on-LAN MAC override for `instanceId`, or clears the
  /// manual override when [rawMac] is blank so automatic discovery applies.
  ///
  /// Returns `null` on success, or a plain-language validation/error message.
  Future<String?> updateWakeMacOverride(
    String instanceId,
    String rawMac,
  ) async {
    final target = _findInstance(instanceId);
    if (target == null) return 'Device not found.';
    final trimmed = rawMac.trim();
    final List<String> payload;
    if (trimmed.isEmpty) {
      payload = const <String>[];
    } else {
      final parsed = WakeMacParser.parse(trimmed);
      if (parsed == null) {
        return 'Enter a valid MAC address such as aa:bb:cc:dd:ee:ff.';
      }
      payload = <String>[parsed];
    }

    _errorMessage = null;
    try {
      final fromTransport = await _transport.setWakeMacOverride(
        instanceId,
        payload,
      );
      if (_disposed) return null;
      final current = _findInstance(instanceId) ?? target;
      final updated =
          fromTransport ??
          (payload.isEmpty
              ? current.copyWith(
                  canWake: current.discoveredWolMacs.isNotEmpty,
                  wakeMacs: current.discoveredWolMacs,
                  wakeMacsUserEdited: false,
                  wakeMacsAutoDiscovered: current.discoveredWolMacs.isNotEmpty,
                )
              : current.copyWith(
                  canWake: true,
                  wakeMacs: List<String>.unmodifiable(payload),
                  wakeMacsUserEdited: true,
                  wakeMacsAutoDiscovered: false,
                ));
      _replaceInstance(updated);
      notifyListeners();
      return null;
    } catch (error) {
      return _formatError(error);
    }
  }

  /// Handles mobile OS app lifecycle transitions (`resumed`, `inactive`,
  /// `paused`, `hidden`, `detached`) so active `Purpose::Control` streams do
  /// not drain battery in the background and automatically recover within
  /// seconds when unlocked.
  Future<void> handleAppLifecycleState(AppLifecycleState state) async {
    if (_disposed) return;
    _lifecycleState = state;

    switch (state) {
      case AppLifecycleState.inactive:
        // Transient overlay (control centre, app switcher peek, permission
        // dialog); keep active streams open unless the OS transitions to
        // hidden/paused.
        return;

      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        if (_isBackgrounded && _connectionsSuspended) {
          return;
        }
        final active = activeInstance;
        final wasActiveOrRecovering =
            active != null &&
            (active.link.isReachable ||
                active.link == LinkQuality.reconnecting);
        _shouldReconnectOnResume =
            _shouldReconnectOnResume || wasActiveOrRecovering;
        _isBackgrounded = true;
        _connectionsSuspended = true;
        ++_reconnectSeq;
        _cancelLibrarySync();
        final markedOffline = _markReachableInstancesOffline();
        if (markedOffline) {
          notifyListeners();
        }
        await Future.wait<void>([
          _syncMulticastLock(),
          _safeSuspendTransport(),
        ]);
        return;

      case AppLifecycleState.resumed:
        final wasSuspended = _isBackgrounded || _connectionsSuspended;
        if (!wasSuspended) {
          return;
        }
        _isBackgrounded = false;
        _connectionsSuspended = false;
        final shouldReconnect = _shouldReconnectOnResume;
        _shouldReconnectOnResume = false;
        unawaited(_syncMulticastLock());

        if (_currentNetworkKind == NetworkInterfaceKind.none) {
          if (_markReachableInstancesOffline()) {
            notifyListeners();
          }
          return;
        }

        if (shouldReconnect && activeInstance != null) {
          await _reconnectActiveInstance(notifyNetwork: true);
        } else {
          await _safeNotifyNetworkChange();
        }
        return;
    }
  }

  void _handleNetworkChange(NetworkChangeEvent event) {
    if (_disposed) return;
    final previous = _currentNetworkKind;
    _currentNetworkKind = event.kind;

    if (event.kind == NetworkInterfaceKind.none) {
      ++_reconnectSeq;
      _cancelLibrarySync();
      final active = activeInstance;
      if (active != null &&
          (active.link.isReachable ||
              active.link == LinkQuality.reconnecting)) {
        _shouldReconnectOnResume = true;
      }
      _connectionsSuspended = true;
      if (_markReachableInstancesOffline() || previous != event.kind) {
        notifyListeners();
      }
      unawaited(_safeSuspendTransport());
      return;
    }

    if (_isBackgrounded) {
      // Do not wake radios or open QUIC streams while backgrounded; reconnect
      // automatically once the app returns to the foreground.
      if (activeInstance != null) {
        _shouldReconnectOnResume = true;
      }
      return;
    }

    final isInitialBaseline =
        previous == null &&
        event.previousKind == null &&
        !_connectionsSuspended &&
        (activeInstance?.link.isReachable ?? false);
    if (isInitialBaseline) {
      return;
    }

    unawaited(_reconnectActiveInstance(notifyNetwork: true));
  }

  Future<void> retryConnection() async {
    if (startupFailed) return initialize();
    if (activeInstance?.link != LinkQuality.offline) return;
    await _reconnectActiveInstance(notifyNetwork: false);
  }

  Future<void> _reconnectActiveInstance({required bool notifyNetwork}) {
    final target = activeInstance;
    if (_disposed || _isBackgrounded || target == null) {
      if (notifyNetwork && !_disposed && !_isBackgrounded) {
        return _safeNotifyNetworkChange();
      }
      return Future<void>.value();
    }
    if (_currentNetworkKind == NetworkInterfaceKind.none) {
      if (_setInstanceLink(target.id, LinkQuality.offline)) {
        notifyListeners();
      }
      return Future<void>.value();
    }

    final token = ++_reconnectSeq;
    final targetId = target.id;
    _connectionsSuspended = false;
    _errorMessage = null;
    if (_setInstanceLink(targetId, LinkQuality.reconnecting)) {
      notifyListeners();
    }

    final future =
        _runReconnect(
          targetId: targetId,
          token: token,
          notifyNetwork: notifyNetwork,
        ).timeout(
          _reconnectBudget,
          onTimeout: () {
            // A bridge call can outlive the retry budget. Ignore its late result.
            if (_disposed ||
                token != _reconnectSeq ||
                activeInstance?.link != LinkQuality.reconnecting) {
              return;
            }
            ++_reconnectSeq;
            if (_setInstanceLink(targetId, LinkQuality.offline)) {
              notifyListeners();
            }
          },
        );
    _activeReconnect = future;
    return future;
  }

  Future<void> _runReconnect({
    required String targetId,
    required int token,
    required bool notifyNetwork,
  }) async {
    final stopwatch = Stopwatch()..start();
    if (notifyNetwork) {
      await _safeNotifyNetworkChange();
      if (_disposed || _isBackgrounded || _reconnectSeq != token) {
        return;
      }
    }

    const maxAttempts = 2;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (_disposed || _isBackgrounded || _reconnectSeq != token) {
        return;
      }
      try {
        final resumed =
            await _transport.resumeConnection(targetId) ??
            await _transport.selectInstance(targetId);
        if (_disposed || _isBackgrounded || _reconnectSeq != token) {
          return;
        }
        _replaceInstance(resumed);
        _statusMessage = 'Reconnected to ${resumed.name}';
        notifyListeners();
        if (resumed.link.isReachable &&
            resumed.id == activeInstance?.id &&
            _totalCachedGames == 0 &&
            !_isSyncingLibrary) {
          unawaited(_startLibrarySync(resumed.id, quiet: true));
        }
        await _syncActiveSession();
        return;
      } catch (error) {
        if (_disposed || _isBackgrounded || _reconnectSeq != token) {
          return;
        }
        final lower = error.toString().toLowerCase();
        final isPermanentRefusal = lower.contains('refused');
        final hasNextAttempt = attempt + 1 < maxAttempts;
        final withinBudget =
            stopwatch.elapsed + _reconnectRetryDelay < _reconnectBudget;
        if (isPermanentRefusal || !hasNextAttempt || !withinBudget) {
          if (_setInstanceLink(targetId, LinkQuality.offline)) {
            notifyListeners();
          }
          return;
        }
        await Future<void>.delayed(_reconnectRetryDelay);
        if (_disposed || _isBackgrounded || _reconnectSeq != token) {
          return;
        }
        await _safeNotifyNetworkChange();
      }
    }
  }

  bool _setInstanceLink(String instanceId, LinkQuality link) {
    final index = _pairedInstances.indexWhere((d) => d.id == instanceId);
    if (index == -1) return false;
    if (_pairedInstances[index].link == link) return false;
    final copy = List<PairedInstance>.of(_pairedInstances);
    copy[index] = copy[index].copyWith(link: link);
    _pairedInstances = copy;
    return true;
  }

  bool _markReachableInstancesOffline() {
    var changed = false;
    final copy = List<PairedInstance>.of(_pairedInstances);
    for (var i = 0; i < copy.length; i++) {
      if (copy[i].link != LinkQuality.offline) {
        copy[i] = copy[i].copyWith(link: LinkQuality.offline);
        changed = true;
      }
    }
    if (changed) {
      _pairedInstances = copy;
    }
    return changed;
  }

  Future<void> _safeSuspendTransport() async {
    try {
      await _transport.suspendConnections();
    } catch (_) {
      // Best-effort suspend; never throw into OS lifecycle callbacks.
    }
  }

  Future<void> _safeNotifyNetworkChange() async {
    try {
      await _transport.notifyNetworkChange();
    } catch (_) {
      // Best-effort path re-probe; reconnect handles reachability honestly.
    }
  }

  /// Updates whether the Devices tab is currently visible so Android's
  /// `WifiManager.MulticastLock` is acquired only while actively scanning on
  /// the Devices screen and released immediately on exit to save battery.
  Future<void> setDevicesTabActive(bool active) {
    if (_disposed || _devicesTabActive == active) {
      return _multicastLockQueue;
    }
    _devicesTabActive = active;
    return _syncMulticastLock();
  }

  Future<void> _syncMulticastLock() {
    _multicastLockQueue = _multicastLockQueue.then((_) async {
      final shouldHold = !_disposed && _devicesTabActive && !_isBackgrounded;
      if (shouldHold && !_multicastLockAcquired) {
        final acquired = await _multicastLockBridge.acquire();
        _multicastLockAcquired = acquired;
        if (acquired && (_disposed || !_devicesTabActive || _isBackgrounded)) {
          _multicastLockAcquired = false;
          await _multicastLockBridge.release();
        }
      } else if (!shouldHold && _multicastLockAcquired) {
        _multicastLockAcquired = false;
        await _multicastLockBridge.release();
      }
    });
    return _multicastLockQueue;
  }

  void _handleNearbyChange(NearbyChange change) {
    if (_disposed) return;
    var changed = false;
    switch (change) {
      case NearbyFound(:final instance):
        final existing = _allNearbyById[instance.id];
        if (existing != instance) {
          _allNearbyById[instance.id] = instance;
          changed = true;
        }
      case NearbyLost(:final instanceId):
        if (_allNearbyById.remove(instanceId) != null) {
          changed = true;
        }
    }
    if (!changed) return;
    if (_rebuildNearbyInstances()) {
      notifyListeners();
    }
  }

  bool _rebuildNearbyInstances() {
    final pairedIds = <String>{
      for (final device in _pairedInstances) device.id,
    };
    final next = <NearbyInstance>[
      for (final instance in _allNearbyById.values)
        if (!pairedIds.contains(instance.id)) instance,
    ];
    if (_nearbyInstances.length == next.length) {
      var identicalList = true;
      for (var i = 0; i < next.length; i++) {
        if (_nearbyInstances[i] != next[i]) {
          identicalList = false;
          break;
        }
      }
      if (identicalList) return false;
    }
    _nearbyInstances = next;
    return true;
  }

  void _handleActiveSessionAction(ActiveSessionAction action) {
    if (_disposed) return;
    switch (action) {
      case ActiveSessionAction.openRemote:
        if (_openRemoteRequests.hasListener) {
          _openRemoteRequests.add(null);
        } else {
          _pendingOpenRemote = true;
        }
      case ActiveSessionAction.stopGame:
        unawaited(stopRunningGame());
    }
  }

  ActiveSessionSnapshot? _computeDesiredActiveSession() {
    final instance = activeInstance;
    final runningId = instance?.runningGameId;
    if (instance == null || !instance.link.isReachable || runningId == null) {
      _trackedSessionKey = null;
      _trackedSessionStartedAt = null;
      return null;
    }

    final key = '${instance.id}:$runningId';
    if (_trackedSessionKey != key || _trackedSessionStartedAt == null) {
      _trackedSessionKey = key;
      _trackedSessionStartedAt = _now();
    }

    if (!_activeSessionControlsEnabled) {
      return null;
    }

    final title =
        instance.runningGameTitle ?? _findGame(runningId)?.title ?? runningId;
    return ActiveSessionSnapshot(
      gameId: runningId,
      gameTitle: title,
      instanceId: instance.id,
      instanceName: instance.name,
      startedAt: _trackedSessionStartedAt!,
    );
  }

  Future<void> _syncActiveSession({
    bool forceClear = false,
    bool allowPermissionPrompt = false,
  }) async {
    if (_disposed) return;
    final token = ++_activeSessionSyncSeq;
    final desired = _computeDesiredActiveSession();

    if (desired == null) {
      final hadPublished = _publishedActiveSession != null;
      _publishedActiveSession = null;
      if (hadPublished || forceClear) {
        await _activeSessionBridge.clear();
      }
      return;
    }

    if (_publishedActiveSession == desired) {
      return;
    }

    var permitted = await _activeSessionBridge.areNotificationsEnabled();
    if (_disposed || token != _activeSessionSyncSeq) return;

    if (!permitted &&
        (allowPermissionPrompt || !_activeSessionPermissionRequested)) {
      _activeSessionPermissionRequested = true;
      permitted = await _activeSessionBridge.requestPermission();
      if (_disposed || token != _activeSessionSyncSeq) return;
    }

    if (!permitted) {
      final changed = !_activeSessionPermissionDenied;
      _activeSessionPermissionDenied = true;
      _publishedActiveSession = null;
      if (changed) {
        notifyListeners();
      }
      return;
    }

    if (_activeSessionPermissionDenied) {
      _activeSessionPermissionDenied = false;
      notifyListeners();
    }

    _publishedActiveSession = desired;
    await _activeSessionBridge.showOrUpdate(desired);
  }

  PairedInstance? _findInstance(String instanceId) {
    for (final instance in _pairedInstances) {
      if (instance.id == instanceId) return instance;
    }
    return null;
  }

  void _stopWakeTimers() {
    _wakeElapsedTimer?.cancel();
    _wakeElapsedTimer = null;
    _wakeTimeoutTimer?.cancel();
    _wakeTimeoutTimer = null;
  }

  void _cancelActiveWakeAttempt() {
    final attempt = _activeWakeAttempt;
    _activeWakeAttempt = null;
    if (attempt != null && !attempt.isCompleted) {
      attempt.completeError(const _WakeCancelledException());
    }
  }

  Future<void> _safeCancelTransportWake(String instanceId) async {
    try {
      await _transport.cancelWake(instanceId);
    } catch (_) {
      // Cancellation is best-effort; never rethrow into UI callbacks.
    }
  }

  Future<Uint8List?> _fetchThumbnailFromActiveInstance(
    String gameId,
    ThumbnailKind kind,
  ) async {
    if (_disposed) return null;
    final instance = activeInstance;
    if (instance == null || !instance.link.isReachable) {
      return null;
    }
    return _transport.fetchGameThumbnail(instance.id, gameId, kind);
  }

  String? get _activeCacheInstanceId {
    final current = activeInstance?.id ?? _activeInstanceId;
    if (current != null &&
        !_libraryCache.isClosed &&
        _libraryCache.countGames(current) > 0) {
      return current;
    }
    if (_cachedFallbackInstanceId != null &&
        !_libraryCache.isClosed &&
        _libraryCache.countGames(_cachedFallbackInstanceId!) > 0) {
      return _cachedFallbackInstanceId;
    }
    return current ?? _cachedFallbackInstanceId;
  }

  void _putWindowPage(int pageIndex, List<GameSummary> games) {
    _pageWindow.remove(pageIndex);
    _pageWindow[pageIndex] = games;
    while (_pageWindow.length > maxCachedWindowPages) {
      _pageWindow.remove(_pageWindow.keys.first);
    }
  }

  void _refreshWindowFromCache() {
    if (_libraryCache.isClosed) return;
    ++_windowVersion;
    _pageWindow.clear();
    _pendingWindowPages.clear();
    final instanceId = _activeCacheInstanceId;
    if (instanceId == null) {
      _totalVisibleGames = 0;
      _totalCachedGames = 0;
      _recentlyPlayed = const [];
      return;
    }
    final page0 = _libraryCache.queryPage(
      instanceId: instanceId,
      filter: _filter,
      sort: _sort,
      searchQuery: _searchQuery,
      offset: 0,
      limit: virtualPageSize,
    );
    _totalVisibleGames = page0.total;
    _totalCachedGames = _libraryCache.countGames(instanceId);
    if (page0.games.isNotEmpty) {
      _putWindowPage(0, page0.games);
    }
    _recentlyPlayed = _libraryCache.getRecentlyPlayed(instanceId, limit: 20);
  }

  void _updateWindowGameInPlace(GameSummary updated) {
    for (final entry in _pageWindow.entries.toList()) {
      final list = entry.value;
      final index = list.indexWhere((g) => g.id == updated.id);
      if (index != -1) {
        final copy = List<GameSummary>.of(list);
        copy[index] = updated;
        _pageWindow[entry.key] = List.unmodifiable(copy);
      }
    }
    final recentIdx = _recentlyPlayed.indexWhere((g) => g.id == updated.id);
    if (recentIdx != -1) {
      final copy = List<GameSummary>.of(_recentlyPlayed);
      copy[recentIdx] = updated;
      _recentlyPlayed = List.unmodifiable(copy);
    }
  }

  void _cancelLibrarySync() {
    ++_librarySyncSeq;
    _isSyncingLibrary = false;
    _syncedLibraryCount = 0;
    _syncExpectedTotal = null;
    _activeLibrarySync = null;
    _syncFavouriteOverrides.clear();
    _syncLastPlayedOverrides.clear();
  }

  Future<void> _startLibrarySync(String instanceId, {required bool quiet}) {
    final future = _syncLibraryPages(instanceId, quiet: quiet);
    _activeLibrarySync = future;
    return future;
  }

  Future<void> _syncLibraryPages(
    String instanceId, {
    required bool quiet,
  }) async {
    if (_disposed || _libraryCache.isClosed) return;
    final syncToken = ++_librarySyncSeq;
    final generation = _libraryCache.nextSyncGeneration(instanceId);
    _syncFavouriteOverrides.clear();
    _syncLastPlayedOverrides.clear();

    _isSyncingLibrary = true;
    _syncedLibraryCount = 0;
    _syncExpectedTotal = null;
    notifyListeners();

    try {
      var offset = 0;
      var expectedTotal = 0;
      var receivedAnyPage = false;

      while (true) {
        if (_disposed ||
            _libraryCache.isClosed ||
            _librarySyncSeq != syncToken) {
          return;
        }
        final page = await _transport.listGamesPage(
          instanceId,
          offset: offset,
          limit: GamesPage.maxPageSize,
        );
        if (_disposed ||
            _libraryCache.isClosed ||
            _librarySyncSeq != syncToken) {
          return;
        }

        receivedAnyPage = true;
        expectedTotal = page.total;
        _syncExpectedTotal = expectedTotal;

        if (page.games.isNotEmpty) {
          final merged = _applyLocalSyncOverrides(page.games);
          _libraryCache.replacePage(
            instanceId: instanceId,
            games: merged,
            generation: generation,
          );
          _syncedLibraryCount += page.games.length;
        }

        if (_activeCacheInstanceId == instanceId &&
            (offset == 0 || _totalCachedGames == 0)) {
          _refreshWindowFromCache();
        }
        notifyListeners();

        offset += page.games.length;
        if (page.games.isEmpty || offset >= expectedTotal) {
          break;
        }
      }

      if (_disposed || _libraryCache.isClosed || _librarySyncSeq != syncToken) {
        return;
      }

      if (receivedAnyPage) {
        _libraryCache.pruneStaleGeneration(
          instanceId: instanceId,
          generation: generation,
          syncedAt: _now(),
        );
        if (_activeCacheInstanceId == instanceId) {
          _refreshWindowFromCache();
        }
      }
    } catch (error) {
      if (_disposed || _librarySyncSeq != syncToken) return;
      if (!quiet) {
        _errorMessage = _formatError(error);
      }
    } finally {
      if (!_disposed && _librarySyncSeq == syncToken) {
        _isSyncingLibrary = false;
        _syncExpectedTotal = null;
        _activeLibrarySync = null;
        _syncFavouriteOverrides.clear();
        _syncLastPlayedOverrides.clear();
        notifyListeners();
      }
    }
  }

  List<GameSummary> _applyLocalSyncOverrides(List<GameSummary> games) {
    if (_syncFavouriteOverrides.isEmpty && _syncLastPlayedOverrides.isEmpty) {
      return games;
    }
    return [
      for (final game in games)
        if (_syncFavouriteOverrides.containsKey(game.id) ||
            _syncLastPlayedOverrides.containsKey(game.id))
          game.copyWith(
            favourite: _syncFavouriteOverrides[game.id],
            lastPlayed: _syncLastPlayedOverrides[game.id],
          )
        else
          game,
    ];
  }

  GameSummary? _findGame(String gameId) {
    for (final page in _pageWindow.values) {
      for (final game in page) {
        if (game.id == gameId) return game;
      }
    }
    final instanceId = _activeCacheInstanceId;
    if (instanceId == null || _libraryCache.isClosed) return null;
    return _libraryCache.getGameById(instanceId, gameId);
  }

  void _replaceInstance(PairedInstance updated) {
    _pairedInstances = [
      for (final item in _pairedInstances)
        if (item.id == updated.id) updated else item,
    ];
  }

  void _upsertInstance(PairedInstance instance) {
    final exists = _pairedInstances.any((item) => item.id == instance.id);
    if (exists) {
      _replaceInstance(instance);
    } else {
      _pairedInstances = [..._pairedInstances, instance];
    }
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

class _WakeCancelledException implements Exception {
  const _WakeCancelledException();
}
