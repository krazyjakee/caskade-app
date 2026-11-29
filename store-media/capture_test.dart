// Store listing screenshot capture (issue #30).
//
// Lives outside test/ so the normal `flutter test` suite never runs it. From
// the package root:
//
//   flutter test store-media/capture_test.dart
//
// Pumps CaskadeApp with a capture-only subclass of DemoCompanionTransport
// seeded from store-media/seed.json (fictional games and devices, no network),
// loads the bundled fonts so text renders with Oxanium, Inter and
// JetBrainsMono, and writes opaque RGB PNGs to
// store-media/screenshots/<store>/<device>/<language>/<shot>.png.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:caskade_app/app.dart';
import 'package:caskade_app/data/library_cache.dart';
import 'package:caskade_app/l10n/l10n.dart';
import 'package:caskade_app/models/device.dart';
import 'package:caskade_app/models/game.dart';
import 'package:caskade_app/models/game_detail.dart';
import 'package:caskade_app/platform/active_session_controls.dart';
import 'package:caskade_app/state/appearance_controller.dart';
import 'package:caskade_app/transport/companion_transport.dart';
import 'package:caskade_app/transport/demo_companion_transport.dart';
import 'package:caskade_app/widgets/game_card.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// One store screenshot size. Insets are logical safe-area paddings so the
/// layout matches the device; nothing is drawn in them (no fake status bar).
class _Device {
  const _Device(
    this.store,
    this.slug,
    this.width,
    this.height,
    this.pixelRatio,
    this.topInset,
    this.bottomInset,
    this.platform,
  );

  final String store;
  final String slug;
  final int width;
  final int height;
  final double pixelRatio;
  final double topInset;
  final double bottomInset;
  final TargetPlatform platform;
}

/// Keep in step with REQUIRED_SCREENSHOTS in check-dimensions.py.
const List<_Device> _devices = <_Device>[
  _Device('ios', 'iphone-6.7', 1290, 2796, 3, 59, 34, TargetPlatform.iOS),
  _Device('ios', 'ipad-13', 2048, 2732, 2, 24, 20, TargetPlatform.iOS),
  _Device('android', 'phone', 1080, 1920, 2.5, 24, 0, TargetPlatform.android),
  _Device('android', 'tablet-7', 1206, 2144, 2, 24, 0, TargetPlatform.android),
  _Device('android', 'tablet-10', 2880, 1620, 2, 24, 0, TargetPlatform.android),
];

const List<String> _languages = <String>['en', 'sv'];

enum _Shot {
  home('01-home'),
  libraryTab('02-library'),
  gameDetail('03-game-detail'),
  remote('04-remote'),
  devices('05-devices'),
  pairing('06-pairing');

  const _Shot(this.fileName);
  final String fileName;
}

const ValueKey<String> _captureKey = ValueKey<String>('store-media-capture');

/// Backdrop colour (Nexus base) used to flatten any translucent pixel.
const List<int> _flattenRgb = <int>[6, 9, 20];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late final Map<String, dynamic> seed;

  setUpAll(() async {
    await _loadBundledFonts();
    seed =
        json.decode(File('store-media/seed.json').readAsStringSync())
            as Map<String, dynamic>;
  });

  for (final device in _devices) {
    for (final lang in _languages) {
      for (final shot in _Shot.values) {
        testWidgets('${device.store}/${device.slug}/$lang/${shot.fileName}', (
          tester,
        ) async {
          final previousShadows = debugDisableShadows;
          debugDisableShadows = false;
          tester.view.physicalSize = Size(
            device.width.toDouble(),
            device.height.toDouble(),
          );
          tester.view.devicePixelRatio = device.pixelRatio;
          final insets = FakeViewPadding(
            top: device.topInset * device.pixelRatio,
            bottom: device.bottomInset * device.pixelRatio,
          );
          tester.view.padding = insets;
          tester.view.viewPadding = insets;
          addTearDown(tester.view.reset);

          final locale = Locale(lang);
          final l10n = lookupAppLocalizations(locale);
          final appearance = AppearanceController(
            initial: AppearanceSettings(locale: locale),
          );
          addTearDown(appearance.dispose);

          try {
            await tester.pumpWidget(
              RepaintBoundary(
                key: _captureKey,
                child: CaskadeApp(
                  transport: _CaptureTransport.fromSeed(
                    seed,
                    device.store,
                    lang,
                  ),
                  appearanceController: appearance,
                  // iOS hides active-session controls until Live Activities
                  // ship (#31); Android shows them.
                  activeSessionBridge: NoopActiveSessionBridge(
                    available: device.store == 'android',
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await _navigate(tester, shot, l10n, seed);
            await _capture(
              tester,
              device,
              'store-media/screenshots/${device.store}/${device.slug}/'
              '$lang/${shot.fileName}.png',
            );
          } finally {
            debugDisableShadows = previousShadows;
          }
        }, variant: TargetPlatformVariant.only(device.platform));
      }
    }
  }
}

Future<void> _navigate(
  WidgetTester tester,
  _Shot shot,
  AppLocalizations l10n,
  Map<String, dynamic> seed,
) async {
  switch (shot) {
    case _Shot.home:
      break;
    case _Shot.libraryTab:
      await _openTab(tester, l10n.navLibrary);
    case _Shot.gameDetail:
      // Phones and the 7" tablet push the full page; wide layouts (iPad,
      // 10" tablet) fill the inline Quick Look panel instead.
      await _openTab(tester, l10n.navLibrary);
      final detailId = seed['detailGameId'] as String;
      final title =
          _maps(seed['games']).firstWhere((g) => g['id'] == detailId)['title']
              as String;
      final card = find
          .ancestor(of: find.text(title), matching: find.byType(GameListCard))
          .first;
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: card, matching: find.text(title)).first,
      );
      await tester.pumpAndSettle();
    case _Shot.remote:
      await _openTab(tester, l10n.navRemote);
    case _Shot.devices:
      await _openTab(tester, l10n.navDevices);
    case _Shot.pairing:
      await _openTab(tester, l10n.navDevices);
      final pair = find.text(l10n.actionPairPrompt).first;
      await tester.ensureVisible(pair);
      await tester.pumpAndSettle();
      await tester.tap(pair);
      await tester.pumpAndSettle();
  }
  expect(tester.takeException(), isNull);
}

Future<void> _openTab(WidgetTester tester, String label) async {
  final nav = find.byWidgetPredicate(
    (widget) => widget is NavigationBar || widget is NavigationRail,
  );
  await tester.tap(find.descendant(of: nav, matching: find.text(label)).first);
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, _Device device, String path) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  final captured = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: device.pixelRatio);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return (image.width, image.height, data!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
  final (width, height, rgba) = captured!;
  expect(
    (width, height),
    (device.width, device.height),
    reason: 'capture size for $path',
  );
  _writeOpaquePng(File(path), width, height, rgba);
}

// ---------------------------------------------------------------------------
// Fonts

/// Registers every family in the test bundle's FontManifest.json (Oxanium,
/// Inter, JetBrainsMono, icon fonts) so text is not drawn as Ahem boxes, and
/// aliases the platform default families to Inter as a fallback.
Future<void> _loadBundledFonts() async {
  final manifest =
      json.decode(await rootBundle.loadString('FontManifest.json'))
          as List<dynamic>;
  List<String>? interAssets;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final family = entry['family'] as String;
    final assets = <String>[
      for (final font
          in (entry['fonts'] as List<dynamic>).cast<Map<String, dynamic>>())
        font['asset'] as String,
    ];
    final names = <String>{family};
    if (family.startsWith('packages/')) {
      names.add(family.split('/').last);
    } else if (assets.isNotEmpty && assets.first.startsWith('packages/')) {
      names.add('packages/${assets.first.split('/')[1]}/$family');
    }
    for (final name in names) {
      await _registerFont(name, assets);
    }
    if (family == 'Inter') {
      interAssets = assets;
    }
  }
  final fallback = interAssets;
  if (fallback == null) {
    throw StateError('Inter is missing from FontManifest.json');
  }
  for (final alias in const <String>[
    'Roboto',
    'CupertinoSystemText',
    'CupertinoSystemDisplay',
    '.SF UI Text',
    '.SF UI Display',
    '.SF Pro Text',
    '.SF Pro Display',
  ]) {
    await _registerFont(alias, fallback);
  }
}

Future<void> _registerFont(String family, List<String> assets) async {
  final loader = FontLoader(family);
  for (final asset in assets) {
    loader.addFont(rootBundle.load(asset));
  }
  await loader.load();
}

// ---------------------------------------------------------------------------
// Capture-only transport

/// Demo transport whose household comes from store-media/seed.json. Fictional
/// games, per-store device names and OS labels (Apple hosts only for iOS
/// shots), and no "Demo" badge. App behaviour is unchanged.
class _CaptureTransport extends DemoCompanionTransport {
  _CaptureTransport({
    required this.paired,
    required this.nearby,
    required this.games,
    required this.details,
    required this.pairingCode,
  });

  factory _CaptureTransport.fromSeed(
    Map<String, dynamic> seed,
    String store,
    String lang,
  ) {
    final now = DateTime.now();
    final hosts =
        (seed['hosts'] as Map<String, dynamic>)[store] as Map<String, dynamic>;
    final gameSeeds = _maps(seed['games']);
    final games = <GameSummary>[
      for (final g in gameSeeds)
        GameSummary(
          id: g['id'] as String,
          title: g['title'] as String,
          platform: _tr(g['platform'], lang),
          source: _tr(g['source'], lang),
          status: GameStatus.values.byName(g['status'] as String),
          playtime: Duration(minutes: _int(g['playtimeMinutes'])),
          favourite: g['favourite'] == true,
          accentSeed: _int(g['accentSeed']),
          lastPlayed: now.subtract(
            Duration(minutes: _int(g['lastPlayedMinutesAgo'])),
          ),
          releaseYear: _int(g['releaseYear']),
          genres: _trList(g['genres'], lang),
          summary: _tr(g['summary'], lang),
        ),
    ];
    final paired = <PairedInstance>[
      for (final h in _maps(hosts['paired']))
        _pairedFromSeed(h, lang, now, games),
    ];
    final nearby = <NearbyInstance>[
      for (final n in _maps(hosts['nearby']))
        NearbyInstance(
          id: n['id'] as String,
          name: _tr(n['name'], lang),
          kind: DeviceKind.values.byName(n['kind'] as String),
          os: DeviceOs.values.byName(n['os'] as String),
        ),
    ];
    final details = <String, GameDetails>{
      for (final g in gameSeeds)
        if (g['details'] is Map<String, dynamic>)
          g['id'] as String: _detailsFromSeed(
            g['id'] as String,
            g['details'] as Map<String, dynamic>,
            lang,
            now,
            paired,
          ),
    };
    return _CaptureTransport(
      paired: paired,
      nearby: nearby,
      games: games,
      details: details,
      pairingCode: seed['pairingCode'] as String,
    );
  }

  final List<PairedInstance> paired;
  final List<NearbyInstance> nearby;
  final List<GameSummary> games;
  final Map<String, GameDetails> details;
  final String pairingCode;

  @override
  bool get isDemoMode => false;

  @override
  Future<CompanionSnapshot> loadInitial() async {
    return CompanionSnapshot(
      pairedInstances: List<PairedInstance>.unmodifiable(paired),
      nearbyInstances: List<NearbyInstance>.unmodifiable(nearby),
      games: List<GameSummary>.unmodifiable(games),
      activeInstanceId: paired.first.id,
    );
  }

  @override
  Future<PairedInstance> selectInstance(String instanceId) async =>
      paired.firstWhere((p) => p.id == instanceId);

  @override
  Future<PairedInstance> syncNow(String instanceId) async =>
      paired.firstWhere((p) => p.id == instanceId);

  @override
  Future<GamesPage> listGamesPage(
    String instanceId, {
    int offset = 0,
    int limit = GamesPage.maxPageSize,
  }) async {
    final start = GamesPage.clampOffset(offset).clamp(0, games.length);
    final clampedLimit = GamesPage.clampLimit(limit);
    final end = (start + clampedLimit).clamp(0, games.length);
    return GamesPage(
      games: List<GameSummary>.unmodifiable(games.sublist(start, end)),
      total: games.length,
      offset: start,
      limit: clampedLimit,
    );
  }

  @override
  Future<GameDetails> getGameDetails(String instanceId, String gameId) async {
    return details[gameId] ??
        GameDetails.fallbackFromSummary(
          games.firstWhere((g) => g.id == gameId),
        );
  }

  @override
  Future<CodePairingSession> startCodePairing(String nearbyDeviceId) async {
    final device = nearby.firstWhere((d) => d.id == nearbyDeviceId);
    return CodePairingSession(
      deviceId: device.id,
      deviceName: device.name,
      kind: device.kind,
      os: device.os,
      code: pairingCode,
      expiresAt: DateTime.now().add(const Duration(minutes: 2)),
    );
  }
}

PairedInstance _pairedFromSeed(
  Map<String, dynamic> h,
  String lang,
  DateTime now,
  List<GameSummary> games,
) {
  final runningId = h['running'] as String?;
  final running = runningId == null
      ? null
      : games.firstWhere((g) => g.id == runningId);
  final macs = (h['wakeMacs'] as List<dynamic>? ?? const <dynamic>[])
      .cast<String>();
  return PairedInstance(
    id: h['id'] as String,
    name: _tr(h['name'], lang),
    kind: DeviceKind.values.byName(h['kind'] as String),
    os: DeviceOs.values.byName(h['os'] as String),
    link: LinkQuality.values.byName(h['link'] as String),
    activeAccount: h['account'] as String,
    consoleMode: h['consoleMode'] == true,
    canWake: macs.isNotEmpty,
    wakeMacs: macs,
    wakeMacsAutoDiscovered: macs.isNotEmpty,
    discoveredWolMacs: macs,
    powerCapabilities: h['power'] == true
        ? const HostPowerCapabilities(sleep: true, reboot: true, shutdown: true)
        : HostPowerCapabilities.none,
    runningGameId: running?.id,
    runningGameTitle: running?.title,
    lastSync: now.subtract(Duration(minutes: _int(h['lastSyncMinutesAgo']))),
  );
}

GameDetails _detailsFromSeed(
  String gameId,
  Map<String, dynamic> d,
  String lang,
  DateTime now,
  List<PairedInstance> paired,
) {
  final achievements = d['achievements'] as Map<String, dynamic>;
  final saves = d['saves'] as Map<String, dynamic>;
  return GameDetails(
    gameId: gameId,
    ageRating: d['ageRating'] as String?,
    tags: _trList(d['tags'], lang),
    releases: <GameRelease>[
      for (final r in _maps(d['releases']))
        GameRelease(
          id: r['id'] as String,
          label: _tr(r['label'], lang),
          store: _tr(r['store'], lang),
          platform: _tr(r['platform'], lang),
          status: GameStatus.values.byName(r['status'] as String),
          playtime: Duration(minutes: _int(r['playtimeMinutes'])),
          installSizeBytes: (r['installSizeBytes'] as num?)?.toInt(),
          isPreferred: r['preferred'] == true,
        ),
    ],
    playtimeSources: <PlaytimeSource>[
      for (final p in _maps(d['playtimeSources']))
        PlaytimeSource(
          source: _tr(p['source'], lang),
          playtime: Duration(minutes: _int(p['minutes'])),
        ),
    ],
    recentSessions: <RecentPlaySession>[
      for (final s in _maps(d['sessions']))
        RecentPlaySession(
          startedAt: now.subtract(
            Duration(minutes: _int(s['startedMinutesAgo'])),
          ),
          duration: Duration(minutes: _int(s['durationMinutes'])),
          deviceName: paired[_int(s['host'])].name,
        ),
    ],
    achievements: AchievementSummary(
      unlocked: _int(achievements['unlocked']),
      total: _int(achievements['total']),
      recentUnlocked: _trList(achievements['recent'], lang),
    ),
    saves: SaveSummary(
      slotCount: _int(saves['slots']),
      locationLabel: _tr(saves['location'], lang),
      lastSyncedAt: now.subtract(
        Duration(minutes: _int(saves['syncedMinutesAgo'])),
      ),
    ),
  );
}

List<Map<String, dynamic>> _maps(Object? value) =>
    (value as List<dynamic>).cast<Map<String, dynamic>>();

int _int(Object? value) => (value as num).toInt();

/// Resolves a seed string that is either plain or a `{en, sv}` map.
String _tr(Object? value, String lang) {
  if (value is String) return value;
  final map = value as Map<String, dynamic>;
  return (map[lang] ?? map['en']) as String;
}

List<String> _trList(Object? value, String lang) {
  if (value == null) return const <String>[];
  if (value is List<dynamic>) return value.cast<String>();
  final map = value as Map<String, dynamic>;
  return ((map[lang] ?? map['en']) as List<dynamic>).cast<String>();
}

// ---------------------------------------------------------------------------
// PNG output

/// Writes premultiplied RGBA pixels as an 8-bit RGB PNG (no alpha channel, as
/// Google Play requires), flattening any translucent pixel over [_flattenRgb].
void _writeOpaquePng(File file, int width, int height, Uint8List rgba) {
  final stride = width * 3;
  final raw = Uint8List((stride + 1) * height);
  final row = Uint8List(stride);
  final previous = Uint8List(stride);
  var src = 0;
  var out = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < stride; x += 3) {
      final inverse = 255 - rgba[src + 3];
      for (var c = 0; c < 3; c++) {
        final value = rgba[src + c] + (_flattenRgb[c] * inverse + 127) ~/ 255;
        row[x + c] = value > 255 ? 255 : value;
      }
      src += 4;
    }
    raw[out++] = 2; // PNG "Up" filter.
    for (var i = 0; i < stride; i++) {
      raw[out++] = (row[i] - previous[i]) & 0xff;
    }
    previous.setAll(0, row);
  }

  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // Bit depth.
    ..setUint8(9, 2); // Colour type 2: truecolour, no alpha.
  file.parent.createSync(recursive: true);
  final sink = file.openSync(mode: FileMode.write);
  try {
    sink.writeFromSync(const <int>[137, 80, 78, 71, 13, 10, 26, 10]);
    _writePngChunk(sink, 'IHDR', header.buffer.asUint8List());
    _writePngChunk(sink, 'sRGB', const <int>[0]);
    _writePngChunk(sink, 'IDAT', ZLibCodec(level: 6).encode(raw));
    _writePngChunk(sink, 'IEND', const <int>[]);
  } finally {
    sink.closeSync();
  }
}

void _writePngChunk(RandomAccessFile sink, String type, List<int> data) {
  final typeBytes = ascii.encode(type);
  final length = ByteData(4)..setUint32(0, data.length);
  var crc = _crc32Update(0xffffffff, typeBytes);
  crc = _crc32Update(crc, data) ^ 0xffffffff;
  final crcBytes = ByteData(4)..setUint32(0, crc & 0xffffffff);
  sink
    ..writeFromSync(length.buffer.asUint8List())
    ..writeFromSync(typeBytes)
    ..writeFromSync(data)
    ..writeFromSync(crcBytes.buffer.asUint8List());
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
});

int _crc32Update(int crc, List<int> bytes) {
  var c = crc;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xff] ^ (c >>> 8);
  }
  return c;
}
