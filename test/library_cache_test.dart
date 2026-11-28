import 'dart:async';
import 'dart:io';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/data/library_cache.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/screens/library_screen.dart';
import 'package:caskade_app/state/companion_controller.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/game_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _testInstanceId = 'pc-main-library';

/// Generates [count] deterministic games with varied platforms, sources,
/// statuses, genres, favourites, playtimes, and recency for large-library
/// SQLite FTS5 and virtualisation benchmarks.
List<GameSummary> _generateLargeLibrary(int count) {
  const platforms = ['PC', 'GameCube', 'Super Nintendo', 'PlayStation 2'];
  const sources = ['Steam', 'GOG', 'Dolphin', 'Mesen', 'Epic'];
  const genresPool = [
    ['Roguelike', 'Action'],
    ['Platformer', 'Indie'],
    ['RPG', 'Adventure'],
    ['Metroidvania', 'Exploration'],
    ['Strategy', 'Tactics'],
  ];
  final anchor = DateTime.utc(2026, 11, 28, 12, 0);

  return List<GameSummary>.generate(count, (index) {
    final padded = index.toString().padLeft(5, '0');
    final isEmulated = index % 4 == 2;
    final isInstalled = index % 4 == 0 || index % 4 == 1;
    final status = isEmulated
        ? GameStatus.emulated
        : isInstalled
        ? GameStatus.installed
        : GameStatus.available;
    final hasPlayed = index < count ~/ 2;
    final isStarlight = index == 7777;
    return GameSummary(
      id: 'game-$padded',
      title: isStarlight
          ? 'Starlight Vanguard Zero'
          : 'Chronicle Quest $padded',
      platform: platforms[index % platforms.length],
      source: sources[index % sources.length],
      status: status,
      playtime: Duration(minutes: (count - index) * 3),
      favourite: index % 10 == 0 || isStarlight,
      accentSeed: index % 7,
      lastPlayed: hasPlayed ? anchor.subtract(Duration(minutes: index)) : null,
      releaseYear: 1995 + (index % 32),
      genres: isStarlight
          ? const ['Sci-Fi', 'Roguelike']
          : genresPool[index % genresPool.length],
      summary: 'Synthetic library entry #$padded for large-library testing.',
    );
  });
}

/// Paginated transport stub supporting configurable host game lists,
/// page-level failure injection, and controllable sync completion.
class _PaginatedTestTransport extends DemoCompanionTransport {
  _PaginatedTestTransport({
    required List<GameSummary> hostGames,
    bool initialReachable = true,
    this.pauseFirstPage = false,
  }) : _hostGames = List<GameSummary>.of(hostGames),
       _initialReachable = initialReachable;

  List<GameSummary> _hostGames;
  bool _initialReachable;
  int? failAtOffset;
  bool pauseFirstPage;
  Completer<void>? firstPageGate;
  Completer<void>? loadInitialGate;
  final List<(int offset, int limit)> pageRequests = [];

  set hostGames(List<GameSummary> games) =>
      _hostGames = List<GameSummary>.of(games);

  set reachable(bool value) => _initialReachable = value;

  PairedInstance _makeInstance() => PairedInstance(
    id: _testInstanceId,
    name: 'Living room PC',
    kind: DeviceKind.desktop,
    os: DeviceOs.linux,
    link: _initialReachable ? LinkQuality.lan : LinkQuality.offline,
    activeAccount: 'Alex',
    consoleMode: false,
    canWake: true,
    lastSync: DateTime.utc(2026, 11, 28, 12, 0),
  );

  @override
  Future<CompanionSnapshot> loadInitial() async {
    final gate = loadInitialGate;
    if (gate != null) {
      await gate.future;
    }
    return CompanionSnapshot(
      pairedInstances: [_makeInstance()],
      nearbyInstances: const [],
      games: const [],
      activeInstanceId: _testInstanceId,
    );
  }

  @override
  Future<PairedInstance> syncNow(String instanceId) async {
    return _makeInstance();
  }

  @override
  Future<GamesPage> listGamesPage(
    String instanceId, {
    int offset = 0,
    int limit = GamesPage.maxPageSize,
  }) async {
    final clampedOffset = GamesPage.clampOffset(offset);
    final clampedLimit = GamesPage.clampLimit(limit);
    pageRequests.add((clampedOffset, clampedLimit));

    if (pauseFirstPage && clampedOffset == 0) {
      final gate = firstPageGate ??= Completer<void>();
      await gate.future;
    }

    if (!_initialReachable) {
      throw StateError('Living room PC is offline.');
    }
    if (failAtOffset != null && clampedOffset == failAtOffset) {
      throw StateError('Connection dropped mid-sync at offset $clampedOffset');
    }

    final total = _hostGames.length;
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
      games: List.unmodifiable(_hostGames.sublist(clampedOffset, end)),
      total: total,
      offset: clampedOffset,
      limit: clampedLimit,
    );
  }
}

void main() {
  group('LibraryCache SQLite FTS5 (10,000-game scale & offline snapshot)', () {
    test(
      'inserts 10,000 games into a file-backed DB, searches/filters/sorts sub-second, and survives offline reopen',
      () {
        final tempDir = Directory.systemTemp.createTempSync(
          'caskade_library_cache_10k_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final dbPath = '${tempDir.path}/library_cache.sqlite3';
        final games = _generateLargeLibrary(10000);

        final cache = LibraryCache.openFile(dbPath);
        final generation = cache.nextSyncGeneration(_testInstanceId);
        final pages = <List<GameSummary>>[
          for (var i = 0; i < games.length; i += GamesPage.maxPageSize)
            games.sublist(
              i,
              (i + GamesPage.maxPageSize) > games.length
                  ? games.length
                  : i + GamesPage.maxPageSize,
            ),
        ];
        cache.upsertPagesInTransaction(
          instanceId: _testInstanceId,
          pages: pages,
          generation: generation,
        );
        cache.pruneStaleGeneration(
          instanceId: _testInstanceId,
          generation: generation,
        );

        expect(cache.countGames(_testInstanceId), 10000);

        // Verify limit clamping to GamesPage.maxPageSize (200).
        final clamped = cache.queryPage(
          instanceId: _testInstanceId,
          filter: LibraryFilter.all,
          sort: LibrarySort.title,
          searchQuery: '',
          offset: 0,
          limit: 5000,
        );
        expect(clamped.total, 10000);
        expect(clamped.limit, GamesPage.maxPageSize);
        expect(clamped.games, hasLength(GamesPage.maxPageSize));
        expect(clamped.hasMore, isTrue);

        // Measure FTS5 search over 10,000 games.
        final searchWatch = Stopwatch()..start();
        final uniqueHit = cache.queryPage(
          instanceId: _testInstanceId,
          filter: LibraryFilter.all,
          sort: LibrarySort.title,
          searchQuery: 'Starlight Vanguard',
          offset: 0,
          limit: 50,
        );
        searchWatch.stop();

        expect(uniqueHit.total, 1);
        expect(uniqueHit.games.single.id, 'game-07777');
        expect(uniqueHit.games.single.title, 'Starlight Vanguard Zero');
        expect(searchWatch.elapsedMilliseconds, lessThan(500));

        // Filter + FTS5 + pagination combined.
        final filteredWatch = Stopwatch()..start();
        final favEmulated = cache.queryPage(
          instanceId: _testInstanceId,
          filter: LibraryFilter.favourites,
          sort: LibrarySort.playtime,
          searchQuery: 'Roguelike',
          offset: 0,
          limit: 50,
        );
        filteredWatch.stop();

        expect(favEmulated.total, greaterThan(0));
        expect(favEmulated.games.every((g) => g.favourite), isTrue);
        expect(
          favEmulated.games.every((g) => g.genres.contains('Roguelike')),
          isTrue,
        );
        // Playtime descending order check.
        for (var i = 1; i < favEmulated.games.length; i++) {
          expect(
            favEmulated.games[i - 1].playtime >= favEmulated.games[i].playtime,
            isTrue,
          );
        }
        expect(filteredWatch.elapsedMilliseconds, lessThan(500));

        // Mutate favourite + lastPlayed directly in SQLite.
        final toggled = cache.updateFavourite(
          instanceId: _testInstanceId,
          gameId: 'game-00001',
          favourite: true,
        );
        expect(toggled?.favourite, isTrue);

        final recentStamp = DateTime.utc(2026, 11, 29, 8, 0);
        cache.updateLastPlayed(
          instanceId: _testInstanceId,
          gameId: 'game-09999',
          lastPlayed: recentStamp,
        );
        final recentlyPlayed = cache.getRecentlyPlayed(
          _testInstanceId,
          limit: 5,
        );
        expect(recentlyPlayed.first.id, 'game-09999');

        // Close and reopen the DB file offline (airplane mode).
        cache.close();
        expect(cache.isClosed, isTrue);

        final reopened = LibraryCache.openFile(dbPath);
        addTearDown(reopened.close);

        expect(reopened.countGames(_testInstanceId), 10000);
        expect(reopened.mostRecentInstanceId(), _testInstanceId);
        expect(
          reopened.getGameById(_testInstanceId, 'game-00001')?.favourite,
          isTrue,
        );

        final offlineSearch = reopened.queryPage(
          instanceId: _testInstanceId,
          filter: LibraryFilter.favourites,
          sort: LibrarySort.title,
          searchQuery: 'Starlight',
          offset: 0,
          limit: 20,
        );
        expect(offlineSearch.total, 1);
        expect(offlineSearch.games.single.id, 'game-07777');

        // Deep pagination offset (page 49 of 50) works offline.
        final lastPage = reopened.queryPage(
          instanceId: _testInstanceId,
          filter: LibraryFilter.all,
          sort: LibrarySort.title,
          searchQuery: '',
          offset: 9800,
          limit: 200,
        );
        expect(lastPage.total, 10000);
        expect(lastPage.games, hasLength(200));
        expect(lastPage.hasMore, isFalse);
      },
    );

    test(
      'FTS5 query sanitisation handles quotes, punctuation, operators, and wildcards without errors',
      () {
        final cache = LibraryCache.inMemory();
        addTearDown(cache.close);

        final gen = cache.nextSyncGeneration(_testInstanceId);
        cache.replacePage(
          instanceId: _testInstanceId,
          generation: gen,
          games: const [
            GameSummary(
              id: 'cpp-tactics',
              title: 'C++ Tactics: Reborn',
              platform: 'PC',
              source: 'Steam',
              status: GameStatus.installed,
              playtime: Duration(hours: 5),
              favourite: false,
              accentSeed: 0,
              genres: ['Strategy'],
            ),
            GameSummary(
              id: 'foo-bar',
              title: 'foo:bar Odyssey',
              platform: 'PC',
              source: 'GOG',
              status: GameStatus.installed,
              playtime: Duration(hours: 2),
              favourite: false,
              accentSeed: 1,
              genres: ['Adventure'],
            ),
            GameSummary(
              id: 'or-dash',
              title: 'Either OR -dash Runner',
              platform: 'GameCube',
              source: 'Dolphin',
              status: GameStatus.emulated,
              playtime: Duration(hours: 1),
              favourite: true,
              accentSeed: 2,
              genres: ['Platformer'],
            ),
          ],
        );

        expect(LibraryCache.sanitiseFtsQuery('"quoted"'), '"quoted"*');
        expect(LibraryCache.sanitiseFtsQuery('C++'), '"C"*');
        expect(LibraryCache.sanitiseFtsQuery('foo:bar'), '"foo"* "bar"*');
        expect(LibraryCache.sanitiseFtsQuery('a*b'), '"a"* "b"*');
        expect(LibraryCache.sanitiseFtsQuery('OR'), '"OR"*');
        expect(LibraryCache.sanitiseFtsQuery('-dash'), '"dash"*');
        expect(LibraryCache.sanitiseFtsQuery('---'), isNull);
        expect(LibraryCache.sanitiseFtsQuery('***'), isNull);
        expect(LibraryCache.sanitiseFtsQuery('""'), isNull);

        const trickyQueries = [
          '"quoted"',
          'C++',
          'foo:bar',
          'a*b',
          'OR',
          '-dash',
          'NOT NEAR (foo)',
          'title:foo*',
          '---',
          '***',
          '""',
          '   ',
          r'a\b%c_d',
        ];

        for (final query in trickyQueries) {
          expect(
            () => cache.queryPage(
              instanceId: _testInstanceId,
              filter: LibraryFilter.all,
              sort: LibrarySort.title,
              searchQuery: query,
              offset: 0,
              limit: 20,
            ),
            returnsNormally,
            reason: 'FTS5 query should not throw for input: $query',
          );
        }

        // Verify expected hits for sanitised special-char queries.
        final cppHit = cache.queryPage(
          instanceId: _testInstanceId,
          filter: LibraryFilter.all,
          sort: LibrarySort.title,
          searchQuery: 'C++',
          offset: 0,
          limit: 10,
        );
        expect(cppHit.games.map((g) => g.id), contains('cpp-tactics'));

        final colonHit = cache.queryPage(
          instanceId: _testInstanceId,
          filter: LibraryFilter.all,
          sort: LibrarySort.title,
          searchQuery: 'foo:bar',
          offset: 0,
          limit: 10,
        );
        expect(colonHit.games.map((g) => g.id), ['foo-bar']);

        final orHit = cache.queryPage(
          instanceId: _testInstanceId,
          filter: LibraryFilter.all,
          sort: LibrarySort.title,
          searchQuery: 'OR',
          offset: 0,
          limit: 10,
        );
        expect(orHit.games.map((g) => g.id), ['or-dash']);

        final dashHit = cache.queryPage(
          instanceId: _testInstanceId,
          filter: LibraryFilter.all,
          sort: LibrarySort.title,
          searchQuery: '-dash',
          offset: 0,
          limit: 10,
        );
        expect(dashHit.games.map((g) => g.id), ['or-dash']);
      },
    );
  });

  group('CompanionController paginated ListGames sync & local-first cache', () {
    test(
      'syncs 200-item bounded pages across multiple pages, prunes deleted games, and preserves snapshot if interrupted offline',
      () async {
        final hostGames = _generateLargeLibrary(550);
        final transport = _PaginatedTestTransport(hostGames: hostGames);
        final cache = LibraryCache.inMemory();
        addTearDown(cache.close);

        final controller = CompanionController(
          transport: transport,
          libraryCache: cache,
        );
        addTearDown(controller.dispose);

        await controller.initialize();
        await controller.activeLibrarySync;

        // Verify bounded 200-item page requests: 0, 200, 400.
        expect(transport.pageRequests, [(0, 200), (200, 200), (400, 200)]);
        expect(controller.totalCachedGames, 550);
        expect(controller.totalVisibleGames, 550);
        expect(cache.countGames(_testInstanceId), 550);
        expect(controller.isSyncingLibrary, isFalse);

        // Shrink host library to 430 games and re-sync: 120 stale games pruned.
        transport.pageRequests.clear();
        transport.hostGames = hostGames.sublist(0, 430);
        await controller.syncNow(_testInstanceId);

        expect(transport.pageRequests, [(0, 200), (200, 200), (400, 200)]);
        expect(controller.totalCachedGames, 430);
        expect(cache.countGames(_testInstanceId), 430);
        expect(cache.getGameById(_testInstanceId, 'game-00549'), isNull);

        // Simulate connection dropping halfway through sync (page 1 fails).
        transport.pageRequests.clear();
        transport.hostGames = hostGames.sublist(0, 430);
        transport.failAtOffset = 200;
        await controller.syncNow(_testInstanceId);

        // Previous 430-game snapshot must remain intact (no stale prune!).
        expect(cache.countGames(_testInstanceId), 430);
        expect(controller.totalCachedGames, 430);
        expect(controller.isSyncingLibrary, isFalse);
      },
    );

    test(
      'shows cached snapshot immediately on launch before transport resolves and refreshes quietly in background',
      () async {
        final initialGames = _generateLargeLibrary(250);
        final cache = LibraryCache.inMemory();
        addTearDown(cache.close);

        // Pre-seed local cache as if loaded from previous session.
        final gen = cache.nextSyncGeneration(_testInstanceId);
        cache.replacePage(
          instanceId: _testInstanceId,
          games: initialGames,
          generation: gen,
        );
        cache.pruneStaleGeneration(
          instanceId: _testInstanceId,
          generation: gen,
        );

        final updatedGames = _generateLargeLibrary(260);
        final transport = _PaginatedTestTransport(
          hostGames: updatedGames,
          pauseFirstPage: true,
        );
        final loadGate = Completer<void>();
        transport.loadInitialGate = loadGate;

        final controller = CompanionController(
          transport: transport,
          libraryCache: cache,
        );
        addTearDown(controller.dispose);

        final initFuture = controller.initialize();

        // Even while loadInitial() is still pending, cached library is ready!
        expect(controller.isLoading, isFalse);
        expect(controller.totalVisibleGames, 250);
        expect(controller.gameAtVisibleIndex(0), isNotNull);

        // Allow loadInitial() to complete; quiet background sync starts.
        loadGate.complete();
        await initFuture;

        expect(controller.isSyncingLibrary, isTrue);
        expect(controller.totalVisibleGames, 250);

        // Let background sync finish and verify new total appears seamlessly.
        transport.firstPageGate!.complete();
        await controller.activeLibrarySync;

        expect(controller.isSyncingLibrary, isFalse);
        expect(controller.totalVisibleGames, 260);
        expect(cache.countGames(_testInstanceId), 260);
      },
    );
  });

  group('Virtualised LibraryScreen over 10,000-game offline cache', () {
    testWidgets(
      'scrolls and searches 10,000 cached games offline with bounded page window in memory',
      (tester) async {
        final tempDir = Directory.systemTemp.createTempSync(
          'caskade_library_screen_10k_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        final dbPath = '${tempDir.path}/offline_10k.sqlite3';

        // Seed 10,000 games into a real file-backed SQLite database and reopen
        // it to simulate cold-start offline browsing.
        final writer = LibraryCache.openFile(dbPath);
        final gen = writer.nextSyncGeneration(_testInstanceId);
        final allGames = _generateLargeLibrary(10000);
        writer.upsertPagesInTransaction(
          instanceId: _testInstanceId,
          pages: [allGames],
          generation: gen,
        );
        writer.pruneStaleGeneration(
          instanceId: _testInstanceId,
          generation: gen,
        );
        writer.close();

        final offlineCache = LibraryCache.openFile(dbPath);
        addTearDown(offlineCache.close);

        // Airplane mode: host is offline so no network pages can be fetched.
        final offlineTransport = _PaginatedTestTransport(
          hostGames: const [],
          initialReachable: false,
        );
        final controller = CompanionController(
          transport: offlineTransport,
          libraryCache: offlineCache,
        );
        addTearDown(controller.dispose);
        await controller.initialize();
        controller.setSort(LibrarySort.title);

        await tester.pumpWidget(
          MaterialApp(
            theme: CaskadeTheme.nexus(),
            home: Scaffold(
              body: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => LibraryScreen(controller: controller),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Offline cached indicator and first title render immediately.
        expect(find.text('Offline snapshot'), findsOneWidget);
        expect(find.text('Chronicle Quest 00000'), findsOneWidget);
        expect(controller.totalVisibleGames, 10000);
        expect(controller.cachedWindowPageCount, 1);

        // Jump through many distant page offsets across the 10,000-item list
        // and verify Dart memory stays capped at maxCachedWindowPages (5).
        final listViewFinder = find.byType(ListView).last;
        final scrollableState = tester.state<ScrollableState>(
          find.descendant(
            of: listViewFinder,
            matching: find.byType(Scrollable),
          ),
        );
        final scrollPosition = scrollableState.position;

        for (final fraction in [
          0.05,
          0.12,
          0.25,
          0.40,
          0.55,
          0.72,
          0.88,
          0.99,
        ]) {
          final target = scrollPosition.maxScrollExtent * fraction;
          scrollPosition.jumpTo(target);
          await tester.pumpAndSettle();

          expect(find.byType(GameListCard), findsWidgets);
          expect(
            controller.cachedWindowPageCount,
            lessThanOrEqualTo(CompanionController.maxCachedWindowPages),
          );
          expect(
            controller.cachedWindowGameCount,
            lessThanOrEqualTo(
              CompanionController.maxCachedWindowPages *
                  CompanionController.virtualPageSize,
            ),
          );
        }

        // FTS5 search works instantly in airplane mode on the 10,000-game DB.
        await tester.enterText(find.byType(TextField), 'Starlight Vanguard');
        await tester.pumpAndSettle();

        expect(find.text('Starlight Vanguard Zero'), findsOneWidget);
        expect(controller.totalVisibleGames, 1);

        // Clear search and filter to Favourites offline.
        await tester.tap(find.byTooltip('Clear search'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Favourites'));
        await tester.pumpAndSettle();

        expect(controller.totalVisibleGames, 1001);
        expect(find.byType(GameListCard), findsWidgets);
      },
    );

    testWidgets(
      'displays non-blocking Syncing library… indicator during background refresh',
      (tester) async {
        final cache = LibraryCache.inMemory();
        addTearDown(cache.close);
        final gen = cache.nextSyncGeneration(_testInstanceId);
        cache.replacePage(
          instanceId: _testInstanceId,
          games: _generateLargeLibrary(10),
          generation: gen,
        );
        cache.pruneStaleGeneration(
          instanceId: _testInstanceId,
          generation: gen,
        );

        final transport = _PaginatedTestTransport(
          hostGames: _generateLargeLibrary(25),
          pauseFirstPage: true,
        );

        await tester.pumpWidget(
          CaskadeApp(transport: transport, libraryCache: cache),
        );
        await tester.pump();
        await tester.pump();

        await tester.tap(find.text('Library'));
        await tester.pump();

        // Cached games are browsable immediately while Syncing library… shows.
        expect(find.text('Syncing library…'), findsOneWidget);
        expect(find.text('Chronicle Quest 00000'), findsOneWidget);

        // Release the background sync and verify indicator clears cleanly.
        transport.firstPageGate!.complete();
        await tester.pumpAndSettle();

        expect(find.text('Syncing library…'), findsNothing);
        expect(cache.countGames(_testInstanceId), 25);
      },
    );
  });
}
