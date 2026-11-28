import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:caskade_app/app.dart';
import 'package:caskade_app/data/thumbnail_cache.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/theme/caskade_theme.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/game_card.dart';
import 'package:caskade_app/widgets/game_cover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Spec-valid 1x1 RGBA PNG (#38D9F5 cyan) for real image decode tests.
final Uint8List _validPng = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xB0,
  0xB8,
  0xF9,
  0xF5,
  0x3F,
  0x00,
  0x06,
  0x59,
  0x03,
  0x06,
  0xD8,
  0xAF,
  0x24,
  0x79,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

/// Generates a PNG-headered payload of exact [size] bytes for LRU sizing tests.
Uint8List _sizedPng(int size, {int fill = 0x41}) {
  assert(size >= _validPng.length);
  final bytes = Uint8List(size);
  bytes.setRange(0, _validPng.length, _validPng);
  for (var i = _validPng.length; i < size; i++) {
    bytes[i] = fill;
  }
  return bytes;
}

/// Generates a JPEG-headered payload of exact [size] bytes.
Uint8List _sizedJpeg(int size) {
  final bytes = Uint8List(size);
  bytes[0] = 0xFF;
  bytes[1] = 0xD8;
  bytes[2] = 0xFF;
  bytes[3] = 0xE0;
  return bytes;
}

/// Generates a WebP-headered payload of exact [size] bytes.
Uint8List _sizedWebp(int size) {
  final bytes = Uint8List(size);
  const header = [
    0x52, 0x49, 0x46, 0x46, // RIFF
    0x24, 0x00, 0x00, 0x00,
    0x57, 0x45, 0x42, 0x50, // WEBP
  ];
  bytes.setRange(0, header.length, header);
  return bytes;
}

GameSummary _sampleGame(String id, String title, {int accentSeed = 0}) {
  return GameSummary(
    id: id,
    title: title,
    platform: 'PC',
    source: 'Steam',
    status: GameStatus.installed,
    playtime: const Duration(hours: 12),
    favourite: false,
    accentSeed: accentSeed,
    summary: 'Explore a richly crafted world.',
  );
}

class _ThumbnailDemoTransport extends DemoCompanionTransport {
  _ThumbnailDemoTransport({this.artwork = const {}, this.throwOnFetch = false});

  final Map<(String, ThumbnailKind), Uint8List?> artwork;
  final bool throwOnFetch;
  final List<(String, ThumbnailKind)> requests = [];

  @override
  Future<Uint8List?> fetchGameThumbnail(
    String instanceId,
    String gameId,
    ThumbnailKind kind,
  ) async {
    requests.add((gameId, kind));
    if (throwOnFetch) {
      throw StateError('Instance is offline');
    }
    return artwork[(gameId, kind)];
  }
}

/// Advances alternating FakeAsync microtasks and real `dart:io` disk hops until
/// [done] returns true (or a bounded iteration cap is reached), so disk-backed
/// [ThumbnailDiskCache] calls complete deterministically inside `testWidgets`.
Future<void> _flushDiskCache(
  WidgetTester tester, {
  bool Function()? done,
}) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    if (done != null && done()) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  await tester.pumpAndSettle();
}

void main() {
  group('ThumbnailDiskCache', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('caskade_thumb_test_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'sanitises filenames via SHA-256 and rejects path-traversal IDs',
      () async {
        // NIST FIPS 180-4 vector for "abc".
        expect(
          ThumbnailDiskCache.safeFileName('abc', ThumbnailKind.cover),
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad_cover.bin',
        );
        expect(
          ThumbnailDiskCache.safeFileName('abc', ThumbnailKind.hero),
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad_hero.bin',
        );

        final cache = ThumbnailDiskCache(directory: tempDir);
        for (final badId in [
          '',
          '../escape',
          '../../etc/passwd',
          'dir/sub',
          r'dir\sub',
          'bad\nid',
          'a' * 257,
        ]) {
          expect(
            ThumbnailDiskCache.isValidGameId(badId),
            isFalse,
            reason: 'Should reject $badId',
          );
          expect(
            await cache.put(badId, ThumbnailKind.cover, _validPng),
            isFalse,
          );
          expect(
            await cache.get(
              badId,
              ThumbnailKind.cover,
              fetcher: (_, _) async => _validPng,
            ),
            isNull,
          );
        }

        // Nothing was written to disk.
        expect(tempDir.listSync(), isEmpty);
        expect(cache.stats.entryCount, 0);
      },
    );

    test('validates byte caps and PNG/JPEG/WebP magic headers', () async {
      final cache = ThumbnailDiskCache(directory: tempDir);

      // Valid PNG, JPEG, and WebP at exact limits succeed.
      expect(
        await cache.put(
          'png-max',
          ThumbnailKind.cover,
          _sizedPng(ThumbnailKind.cover.maxBytes),
        ),
        isTrue,
      );
      expect(
        await cache.put('jpeg-ok', ThumbnailKind.cover, _sizedJpeg(64)),
        isTrue,
      );
      expect(
        await cache.put(
          'webp-max',
          ThumbnailKind.hero,
          _sizedWebp(ThumbnailKind.hero.maxBytes),
        ),
        isTrue,
      );

      // One byte over the cap is strictly rejected.
      expect(
        await cache.put(
          'cover-too-big',
          ThumbnailKind.cover,
          _sizedPng(ThumbnailKind.cover.maxBytes + 1),
        ),
        isFalse,
      );
      expect(
        await cache.put(
          'hero-too-big',
          ThumbnailKind.hero,
          _sizedWebp(ThumbnailKind.hero.maxBytes + 1),
        ),
        isFalse,
      );

      // Empty and malformed non-image payloads are rejected.
      expect(
        await cache.put('empty', ThumbnailKind.cover, Uint8List(0)),
        isFalse,
      );
      expect(
        await cache.put(
          'svg',
          ThumbnailKind.cover,
          Uint8List.fromList('<svg/>'.codeUnits),
        ),
        isFalse,
      );
      expect(
        await cache.get(
          'oversized-from-fetcher',
          ThumbnailKind.cover,
          fetcher: (_, _) async => _sizedPng(ThumbnailKind.cover.maxBytes + 1),
        ),
        isNull,
      );
    });

    test(
      'persists thumbnails to disk and serves them offline across restarts',
      () async {
        var fetchCalls = 0;
        final onlineCache = ThumbnailDiskCache(
          directory: tempDir,
          fetcher: (gameId, kind) async {
            fetchCalls += 1;
            expect(gameId, 'hades-ii');
            expect(kind, ThumbnailKind.cover);
            return _validPng;
          },
        );

        final first = await onlineCache.get('hades-ii', ThumbnailKind.cover);
        expect(first, equals(_validPng));
        expect(fetchCalls, 1);

        // Fresh instance pointed at the same directory with an offline/throwing
        // fetcher must serve directly from disk without touching the network.
        var offlineFetchCalls = 0;
        final offlineCache = ThumbnailDiskCache(
          directory: tempDir,
          fetcher: (_, _) async {
            offlineFetchCalls += 1;
            throw StateError('Offline: network unreachable');
          },
        );

        final cached = await offlineCache.get('hades-ii', ThumbnailKind.cover);
        expect(cached, equals(_validPng));
        expect(offlineFetchCalls, 0);

        final stats = await offlineCache.loadStats();
        expect(stats.entryCount, 1);
        expect(stats.totalBytes, _validPng.length);
      },
    );

    test(
      'evicts least-recently-used entries when maxBytes is exceeded and updates recency on hit',
      () async {
        // Cap allows two 400-byte entries (800 <= 1000) but not three (1200).
        final cache = ThumbnailDiskCache(directory: tempDir, maxBytes: 1000);

        final bytesA = _sizedPng(400, fill: 0x11);
        final bytesB = _sizedPng(400, fill: 0x22);
        final bytesC = _sizedPng(400, fill: 0x33);

        expect(await cache.put('game-a', ThumbnailKind.cover, bytesA), isTrue);
        expect(await cache.put('game-b', ThumbnailKind.cover, bytesB), isTrue);
        expect(cache.stats.entryCount, 2);
        expect(cache.stats.totalBytes, 800);

        // Touch game-a so it becomes MRU and game-b becomes LRU.
        final hitA = await cache.get('game-a', ThumbnailKind.cover);
        expect(hitA, equals(bytesA));

        // Inserting game-c must evict game-b (LRU), keeping game-a and game-c.
        expect(await cache.put('game-c', ThumbnailKind.cover, bytesC), isTrue);
        expect(cache.stats.entryCount, 2);
        expect(cache.stats.totalBytes, 800);

        // Verify persisted state on a cold cache instance with no fetcher.
        final reopened = ThumbnailDiskCache(directory: tempDir, maxBytes: 1000);
        expect(
          await reopened.get('game-a', ThumbnailKind.cover),
          equals(bytesA),
        );
        expect(await reopened.get('game-b', ThumbnailKind.cover), isNull);
        expect(
          await reopened.get('game-c', ThumbnailKind.cover),
          equals(bytesC),
        );

        // Evicted file was physically deleted from disk.
        final evictedFile = File(
          '${tempDir.path}${Platform.pathSeparator}'
          '${ThumbnailDiskCache.safeFileName('game-b', ThumbnailKind.cover)}',
        );
        expect(evictedFile.existsSync(), isFalse);

        // clear() wipes memory and disk cleanly.
        await reopened.clear();
        expect(reopened.stats.entryCount, 0);
        expect(reopened.stats.totalBytes, 0);
        expect(tempDir.listSync(), isEmpty);
      },
    );

    test(
      'deduplicates concurrent in-flight fetches for the same key',
      () async {
        final fetcherStarted = Completer<void>();
        final completer = Completer<Uint8List?>();
        var fetchCalls = 0;

        final cache = ThumbnailDiskCache(
          directory: tempDir,
          fetcher: (gameId, kind) {
            fetchCalls += 1;
            if (!fetcherStarted.isCompleted) {
              fetcherStarted.complete();
            }
            return completer.future;
          },
        );

        final futures = [
          cache.get('celeste', ThumbnailKind.cover),
          cache.get('celeste', ThumbnailKind.cover),
          cache.get('celeste', ThumbnailKind.cover),
        ];

        await fetcherStarted.future;
        expect(fetchCalls, 1);
        completer.complete(_validPng);

        final results = await Future.wait(futures);
        expect(fetchCalls, 1);
        for (final result in results) {
          expect(result, equals(_validPng));
        }
      },
    );
  });

  group('GameCoverArt & GameHeroBanner widgets', () {
    testWidgets(
      'GameCoverArt renders real PNG with cacheWidth 320 and falls back on null or corrupt bytes',
      (tester) async {
        final cache = ThumbnailDiskCache(
          fetcher: (gameId, kind) async {
            if (gameId == 'has-art') return _validPng;
            if (gameId == 'corrupt-raw') {
              return Uint8List.fromList(const [1, 2, 3, 4]);
            }
            if (gameId == 'corrupt-png') {
              // Starts with valid PNG signature so it passes header sniffing,
              // exercising Image.memory's errorBuilder fallback cleanly.
              return Uint8List.fromList(const [
                0x89,
                0x50,
                0x4E,
                0x47,
                0x0D,
                0x0A,
                0x1A,
                0x0A,
                0x00,
                0x01,
              ]);
            }
            return null;
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: CaskadeTheme.nexus(),
            home: Scaffold(
              body: Row(
                children: [
                  GameCoverArt(
                    game: _sampleGame('has-art', 'Hades II'),
                    cache: cache,
                  ),
                  GameCoverArt(
                    game: _sampleGame('no-art', 'Celeste', accentSeed: 1),
                    cache: cache,
                  ),
                  GameCoverArt(
                    game: _sampleGame('corrupt-raw', 'Outer Wilds'),
                    cache: cache,
                  ),
                  GameCoverArt(
                    game: _sampleGame('corrupt-png', 'Hollow Knight'),
                    cache: cache,
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // has-art rendered an Image with cacheWidth == 320.
        final hasArtFinder = find.byWidgetPredicate(
          (w) => w is GameCoverArt && w.game.id == 'has-art',
        );
        final imageFinder = find.descendant(
          of: hasArtFinder,
          matching: find.byType(Image),
        );
        expect(imageFinder, findsOneWidget);
        final imageWidget = tester.widget<Image>(imageFinder);
        final provider = imageWidget.image;
        expect(provider, isA<ResizeImage>());
        expect((provider as ResizeImage).width, 320);

        // no-art and corrupt-raw show monogram fallback without Image widget.
        final noArtFinder = find.byWidgetPredicate(
          (w) => w is GameCoverArt && w.game.id == 'no-art',
        );
        expect(
          find.descendant(of: noArtFinder, matching: find.byType(Image)),
          findsNothing,
        );
        expect(
          find.descendant(of: noArtFinder, matching: find.text('CE')),
          findsOneWidget,
        );

        final corruptRawFinder = find.byWidgetPredicate(
          (w) => w is GameCoverArt && w.game.id == 'corrupt-raw',
        );
        expect(
          find.descendant(of: corruptRawFinder, matching: find.byType(Image)),
          findsNothing,
        );
        expect(
          find.descendant(of: corruptRawFinder, matching: find.text('OW')),
          findsOneWidget,
        );

        // corrupt-png falls back cleanly via errorBuilder with monogram visible.
        final corruptPngFinder = find.byWidgetPredicate(
          (w) => w is GameCoverArt && w.game.id == 'corrupt-png',
        );
        expect(
          find.descendant(of: corruptPngFinder, matching: find.text('HK')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'GameCoverArt loads lazily as rows enter the viewport in a ListView',
      (tester) async {
        final fetchedIds = <String>[];
        final cache = ThumbnailDiskCache(
          fetcher: (gameId, kind) async {
            fetchedIds.add(gameId);
            return _validPng;
          },
        );
        final games = List.generate(
          30,
          (i) => _sampleGame('game-$i', 'Game $i', accentSeed: i),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: CaskadeTheme.nexus(),
            home: Scaffold(
              body: ListView.separated(
                itemCount: games.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) => GameListCard(
                  game: games[index],
                  isRunning: false,
                  canLaunch: true,
                  thumbnailCache: cache,
                  onTap: () {},
                  onPlayOrStop: () {},
                  onToggleFavourite: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Early rows were fetched, while off-screen row 29 has NOT been fetched.
        expect(fetchedIds, contains('game-0'));
        expect(fetchedIds, isNot(contains('game-29')));

        // Scroll to the bottom so row 29 enters the viewport.
        await tester.scrollUntilVisible(
          find.text('Game 29'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(fetchedIds, contains('game-29'));
      },
    );

    testWidgets(
      'NowPlayingScreen and GameListCard render cached hero and cover artwork offline',
      (tester) async {
        final tempDir = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('caskade_widget_thumb_'),
        ))!;
        addTearDown(() async {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final onlineTransport = _ThumbnailDemoTransport(
          artwork: {
            ('hades-ii', ThumbnailKind.hero): _validPng,
            ('hades-ii', ThumbnailKind.cover): _validPng,
          },
        );
        final onlineCache = ThumbnailDiskCache(directory: tempDir);

        await tester.pumpWidget(
          CaskadeApp(transport: onlineTransport, thumbnailCache: onlineCache),
        );
        // Wait until both the Home hero and Library cover have finished
        // fetching, persisting to disk, and updating widget state.
        await _flushDiskCache(
          tester,
          done: () =>
              find
                  .descendant(
                    of: find.byType(GameHeroBanner),
                    matching: find.byType(Image),
                  )
                  .evaluate()
                  .isNotEmpty &&
              onlineCache.peekMemory('hades-ii', ThumbnailKind.cover) != null,
        );

        // Home hero fetched and rendered 960 px hero image.
        final heroBanner = find.byType(GameHeroBanner);
        expect(heroBanner, findsOneWidget);
        final heroImageFinder = find.descendant(
          of: heroBanner,
          matching: find.byType(Image),
        );
        expect(heroImageFinder, findsOneWidget);
        final heroImage = tester.widget<Image>(heroImageFinder);
        expect((heroImage.image as ResizeImage).width, 960);

        // Switch to Library and verify Hades II cover rendered with artwork,
        // while Celeste (no artwork) falls back cleanly to its monogram.
        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();

        final hadesCard = find.ancestor(
          of: find.text('Hades II'),
          matching: find.byType(GameListCard),
        );
        expect(
          find.descendant(of: hadesCard, matching: find.byType(Image)),
          findsOneWidget,
        );

        final celesteCard = find.ancestor(
          of: find.text('Celeste'),
          matching: find.byType(GameListCard),
        );
        expect(
          find.descendant(of: celesteCard, matching: find.byType(Image)),
          findsNothing,
        );
        expect(
          find.descendant(of: celesteCard, matching: find.text('CE')),
          findsOneWidget,
        );

        // Restart the app offline (fetcher throws) pointing at the same disk
        // cache: both Hades II hero and cover remain visible offline!
        final offlineTransport = _ThumbnailDemoTransport(throwOnFetch: true);
        final offlineCache = ThumbnailDiskCache(directory: tempDir);

        await tester.pumpWidget(
          CaskadeApp(
            key: const ValueKey('offline-restart'),
            transport: offlineTransport,
            thumbnailCache: offlineCache,
          ),
        );
        await _flushDiskCache(
          tester,
          done: () =>
              find
                  .descendant(
                    of: find.byType(GameHeroBanner),
                    matching: find.byType(Image),
                  )
                  .evaluate()
                  .isNotEmpty &&
              offlineCache.peekMemory('hades-ii', ThumbnailKind.cover) != null,
        );

        expect(
          find.descendant(
            of: find.byType(GameHeroBanner),
            matching: find.byType(Image),
          ),
          findsOneWidget,
        );
        expect(
          offlineTransport.requests.contains(('hades-ii', ThumbnailKind.hero)),
          isFalse,
        );

        // Switch to Library offline and verify Hades II cover is also served
        // from disk without hitting the offline transport.
        await tester.tap(find.text('Library'));
        await tester.pumpAndSettle();

        final offlineHadesCard = find.ancestor(
          of: find.text('Hades II'),
          matching: find.byType(GameListCard),
        );
        expect(
          find.descendant(of: offlineHadesCard, matching: find.byType(Image)),
          findsOneWidget,
        );
        expect(
          offlineTransport.requests.contains(('hades-ii', ThumbnailKind.cover)),
          isFalse,
        );
      },
    );
  });
}
