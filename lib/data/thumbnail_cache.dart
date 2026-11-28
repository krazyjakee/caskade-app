import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Pre-generated thumbnail variant served by a connected Caskade desktop
/// instance over `caskade/sync/1`.
enum ThumbnailKind {
  /// Library card cover artwork (320 px target width, max 128 KiB).
  cover(maxDimensionPx: 320, maxBytes: 128 * 1024, wireName: 'cover'),

  /// Home hero banner artwork (960 px target width, max 256 KiB).
  hero(maxDimensionPx: 960, maxBytes: 256 * 1024, wireName: 'hero');

  const ThumbnailKind({
    required this.maxDimensionPx,
    required this.maxBytes,
    required this.wireName,
  });

  /// Maximum target width in pixels matching desktop Caskade's thumbnail tier.
  final int maxDimensionPx;

  /// Hard upper bound on image bytes accepted and cached on mobile.
  final int maxBytes;

  /// Canonical wire/cache suffix.
  final String wireName;
}

/// Asynchronous fetcher used to request a thumbnail from a connected host on a
/// cache miss.
typedef ThumbnailFetcher =
    Future<Uint8List?> Function(String gameId, ThumbnailKind kind);

/// Snapshot of thumbnail cache utilisation.
class ThumbnailCacheStats {
  const ThumbnailCacheStats({
    required this.entryCount,
    required this.totalBytes,
    required this.maxBytes,
  });

  final int entryCount;
  final int totalBytes;
  final int maxBytes;
}

/// Bounded LRU thumbnail cache backed by a local disk directory and an
/// in-memory hot tier for smooth 60/120 fps library scrolling.
///
/// When [directory] is omitted, the cache operates purely in memory with zero
/// filesystem I/O (suitable for unit/widget tests or ephemeral sessions).
class ThumbnailDiskCache {
  ThumbnailDiskCache({
    Directory? directory,
    this.maxBytes = defaultMaxBytes,
    int? maxMemoryBytes,
    this.fetcher,
  }) : _directory = directory,
       maxMemoryBytes = _resolveMemoryCap(
         directory: directory,
         maxBytes: maxBytes,
         requestedMemoryBytes: maxMemoryBytes,
       ) {
    if (maxBytes <= 0) {
      throw ArgumentError.value(maxBytes, 'maxBytes', 'Must be positive');
    }
    if (maxMemoryBytes != null && maxMemoryBytes <= 0) {
      throw ArgumentError.value(
        maxMemoryBytes,
        'maxMemoryBytes',
        'Must be positive',
      );
    }
  }

  /// Default on-disk LRU size cap (32 MiB).
  static const int defaultMaxBytes = 32 * 1024 * 1024;

  /// Default hot in-memory LRU size cap (8 MiB).
  static const int defaultMaxMemoryBytes = 8 * 1024 * 1024;

  /// Maximum accepted game identifier length.
  static const int maxGameIdLength = 256;

  /// Index filename persisted inside the cache directory.
  static const String indexFileName = 'index.json';

  static int _resolveMemoryCap({
    required Directory? directory,
    required int maxBytes,
    required int? requestedMemoryBytes,
  }) {
    final target =
        requestedMemoryBytes ??
        (directory == null ? maxBytes : defaultMaxMemoryBytes);
    return target < maxBytes ? target : maxBytes;
  }

  final Directory? _directory;

  /// Maximum total bytes retained on disk (or in memory when disk is disabled).
  final int maxBytes;

  /// Maximum total bytes retained in the hot in-memory LRU tier.
  final int maxMemoryBytes;

  /// Optional fetcher invoked on a cache miss when no per-call fetcher is
  /// supplied to [get].
  ThumbnailFetcher? fetcher;

  final LinkedHashMap<String, Uint8List> _memory =
      LinkedHashMap<String, Uint8List>();
  int _memoryBytes = 0;

  final LinkedHashMap<String, _DiskIndexEntry> _diskIndex =
      LinkedHashMap<String, _DiskIndexEntry>();
  int _diskBytes = 0;
  bool _diskLoaded = false;

  final Map<String, Future<Uint8List?>> _inFlight = {};
  Future<void> _diskQueue = Future<void>.value();

  /// Whether this cache persists thumbnails to disk.
  bool get hasDiskBacking => _directory != null;

  /// Current cache statistics (for disk-backed caches, call [loadStats] first
  /// if no read/write has occurred yet on this instance).
  ThumbnailCacheStats get stats => ThumbnailCacheStats(
    entryCount: _directory != null ? _diskIndex.length : _memory.length,
    totalBytes: _directory != null ? _diskBytes : _memoryBytes,
    maxBytes: maxBytes,
  );

  /// Loads the persisted disk index if needed and returns accurate cache stats.
  Future<ThumbnailCacheStats> loadStats() async {
    if (_directory != null) {
      await _enqueueDiskOp(_ensureDiskLoadedUnsafe);
    }
    return stats;
  }

  /// Checks whether [gameId] is safe to key and store without path traversal.
  static bool isValidGameId(String gameId) {
    if (gameId.isEmpty || gameId.length > maxGameIdLength) {
      return false;
    }
    if (gameId.contains('/') ||
        gameId.contains(r'\') ||
        gameId.contains('..')) {
      return false;
    }
    for (final unit in gameId.codeUnits) {
      if (unit < 0x20 || unit == 0x7F) {
        return false;
      }
    }
    return true;
  }

  /// Checks whether [bytes] start with PNG, JPEG, or WebP magic bytes.
  static bool hasSupportedImageHeader(Uint8List bytes) {
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return true;
    }
    // JPEG: FF D8 FF
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return true;
    }
    // WebP: RIFF....WEBP
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    return false;
  }

  /// Validates that [bytes] are non-empty, within [kind]'s wire byte limit, and
  /// match a supported thumbnail image header (PNG, JPEG, or WebP).
  static bool isValidThumbnailBytes(ThumbnailKind kind, Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > kind.maxBytes) {
      return false;
    }
    return hasSupportedImageHeader(bytes);
  }

  /// Produces a collision-resistant, path-safe filename for `(gameId, kind)`.
  static String safeFileName(String gameId, ThumbnailKind kind) {
    return '${_sha256Hex(gameId)}_${kind.wireName}.bin';
  }

  /// Synchronously returns hot in-memory thumbnail bytes if already warm,
  /// promoting the entry's in-memory recency.
  Uint8List? peekMemory(String gameId, ThumbnailKind kind) {
    if (!isValidGameId(gameId)) return null;
    final key = _cacheKey(gameId, kind);
    final hit = _memory.remove(key);
    if (hit != null) {
      _memory[key] = hit;
    }
    return hit;
  }

  /// Returns cached thumbnail bytes from memory or disk (working offline
  /// without calling [fetcher]), or fetches, validates, and caches them on a
  /// miss while deduplicating concurrent requests for the same `(gameId, kind)`.
  Future<Uint8List?> get(
    String gameId,
    ThumbnailKind kind, {
    ThumbnailFetcher? fetcher,
  }) async {
    if (!isValidGameId(gameId)) {
      return null;
    }
    final key = _cacheKey(gameId, kind);

    // 1. Hot in-memory tier.
    final memHit = _memory.remove(key);
    if (memHit != null) {
      _memory[key] = memHit;
      if (_directory != null) {
        await _enqueueDiskOp(() => _touchDiskEntryUnsafe(key));
      }
      return memHit;
    }

    // 2. Deduplicate concurrent in-flight disk + network lookups.
    final existing = _inFlight[key];
    if (existing != null) {
      return existing;
    }

    final future = _loadFromDiskOrFetch(
      key: key,
      gameId: gameId,
      kind: kind,
      fetcher: fetcher ?? this.fetcher,
    );
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[key], future)) {
        unawaited(_inFlight.remove(key));
      }
    }
  }

  Future<Uint8List?> _loadFromDiskOrFetch({
    required String key,
    required String gameId,
    required ThumbnailKind kind,
    required ThumbnailFetcher? fetcher,
  }) async {
    // Persistent disk LRU tier (served offline without touching fetcher).
    if (_directory != null && (!_diskLoaded || _diskIndex.containsKey(key))) {
      final diskHit = await _enqueueDiskOp(
        () => _readDiskEntryUnsafe(key, kind),
      );
      if (diskHit != null) {
        _putMemory(key, diskHit);
        return diskHit;
      }
    }

    if (fetcher == null) {
      return null;
    }

    Uint8List? fetched;
    try {
      fetched = await fetcher(gameId, kind);
    } catch (_) {
      return null;
    }
    if (fetched == null || !isValidThumbnailBytes(kind, fetched)) {
      return null;
    }
    final copy = Uint8List.fromList(fetched);
    if (copy.length <= maxBytes) {
      await put(gameId, kind, copy);
    }
    return copy;
  }

  /// Stores validated thumbnail bytes in the LRU cache, evicting least-recently
  /// used entries as needed to stay within [maxBytes].
  ///
  /// Returns `false` if [gameId] is unsafe, [bytes] fail validation, or
  /// [bytes] exceed [maxBytes].
  Future<bool> put(String gameId, ThumbnailKind kind, Uint8List bytes) async {
    if (!isValidGameId(gameId)) {
      return false;
    }
    if (!isValidThumbnailBytes(kind, bytes) || bytes.length > maxBytes) {
      return false;
    }

    final key = _cacheKey(gameId, kind);
    final copy = Uint8List.fromList(bytes);

    if (_directory == null) {
      _putMemory(key, copy);
      return true;
    }

    final fileName = safeFileName(gameId, kind);
    await _enqueueDiskOp(() => _writeDiskEntryUnsafe(key, fileName, copy));
    _putMemory(key, copy);
    return true;
  }

  /// Removes a single cached thumbnail from both memory and disk.
  Future<void> remove(String gameId, ThumbnailKind kind) async {
    if (!isValidGameId(gameId)) return;
    final key = _cacheKey(gameId, kind);
    _removeMemory(key);
    if (_directory != null) {
      await _enqueueDiskOp(() => _removeDiskEntryUnsafe(key));
    }
  }

  /// Clears all cached thumbnails from memory and disk.
  Future<void> clear() async {
    _memory.clear();
    _memoryBytes = 0;
    if (_directory != null) {
      await _enqueueDiskOp(_clearDiskUnsafe);
    }
  }

  void _putMemory(String key, Uint8List bytes) {
    if (bytes.length > maxMemoryBytes) {
      _removeMemory(key);
      return;
    }
    final existing = _memory.remove(key);
    if (existing != null) {
      _memoryBytes -= existing.length;
    }
    _memory[key] = bytes;
    _memoryBytes += bytes.length;
    while (_memoryBytes > maxMemoryBytes && _memory.isNotEmpty) {
      final oldestKey = _memory.keys.first;
      final removed = _memory.remove(oldestKey);
      if (removed != null) {
        _memoryBytes -= removed.length;
      }
    }
  }

  void _removeMemory(String key) {
    final removed = _memory.remove(key);
    if (removed != null) {
      _memoryBytes -= removed.length;
    }
  }

  Future<T> _enqueueDiskOp<T>(Future<T> Function() action) {
    final next = _diskQueue.then((_) => action());
    final tail = next.then<void>((_) {}, onError: (_, _) {});
    unawaited(tail);
    _diskQueue = tail;
    return next;
  }

  Future<void> _ensureDiskLoadedUnsafe() async {
    if (_diskLoaded) return;
    _diskLoaded = true;
    final dir = _directory;
    if (dir == null || !dir.existsSync()) return;

    final indexFile = _fileInDir(dir, indexFileName);
    final referencedFiles = <String>{};
    var dirty = false;

    if (indexFile.existsSync()) {
      try {
        final raw = await indexFile.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, Object?>) {
          final entries = decoded['entries'];
          if (entries is List<Object?>) {
            for (final item in entries) {
              if (item is! Map<String, Object?>) {
                dirty = true;
                continue;
              }
              final key = item['key'];
              final fileName = item['file'];
              if (key is! String ||
                  fileName is! String ||
                  !_isSafeFileName(fileName)) {
                dirty = true;
                continue;
              }
              final file = _fileInDir(dir, fileName);
              if (!file.existsSync()) {
                dirty = true;
                continue;
              }
              final actualSize = file.lengthSync();
              if (actualSize <= 0 || actualSize > ThumbnailKind.hero.maxBytes) {
                await _deleteQuietly(file);
                dirty = true;
                continue;
              }
              final prev = _diskIndex.remove(key);
              if (prev != null) {
                _diskBytes -= prev.bytes;
              }
              _diskIndex[key] = _DiskIndexEntry(
                fileName: fileName,
                bytes: actualSize,
              );
              _diskBytes += actualSize;
              referencedFiles.add(fileName);
            }
          }
        }
      } catch (_) {
        dirty = true;
      }
    }

    // Remove orphaned .bin / .tmp files left behind by interrupted writes.
    try {
      for (final entity in dir.listSync()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isEmpty
            ? ''
            : entity.uri.pathSegments.last;
        if (name == indexFileName) continue;
        if (!referencedFiles.contains(name)) {
          await _deleteQuietly(entity);
        }
      }
    } catch (_) {
      // Ignore directory enumeration failures on restricted filesystems.
    }

    if (await _evictDiskIfNeededUnsafe()) {
      dirty = true;
    }
    if (dirty && dir.existsSync()) {
      await _persistIndexUnsafe();
    }
  }

  Future<void> _touchDiskEntryUnsafe(String key) async {
    await _ensureDiskLoadedUnsafe();
    final entry = _diskIndex.remove(key);
    if (entry == null) return;
    _diskIndex[key] = entry;
    await _persistIndexUnsafe();
  }

  Future<Uint8List?> _readDiskEntryUnsafe(
    String key,
    ThumbnailKind kind,
  ) async {
    await _ensureDiskLoadedUnsafe();
    final dir = _directory;
    if (dir == null) return null;

    final entry = _diskIndex[key];
    if (entry == null) return null;

    final file = _fileInDir(dir, entry.fileName);
    if (!file.existsSync()) {
      _diskIndex.remove(key);
      _diskBytes -= entry.bytes;
      await _persistIndexUnsafe();
      return null;
    }

    try {
      final bytes = await file.readAsBytes();
      if (!isValidThumbnailBytes(kind, bytes)) {
        _diskIndex.remove(key);
        _diskBytes -= entry.bytes;
        await _deleteQuietly(file);
        await _persistIndexUnsafe();
        return null;
      }
      // Promote to most-recently-used.
      _diskIndex.remove(key);
      _diskIndex[key] = _DiskIndexEntry(
        fileName: entry.fileName,
        bytes: bytes.length,
      );
      _diskBytes += bytes.length - entry.bytes;
      await _persistIndexUnsafe();
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeDiskEntryUnsafe(
    String key,
    String fileName,
    Uint8List bytes,
  ) async {
    await _ensureDiskLoadedUnsafe();
    final dir = _directory;
    if (dir == null) return;
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }

    final existing = _diskIndex.remove(key);
    if (existing != null) {
      _diskBytes -= existing.bytes;
      if (existing.fileName != fileName) {
        await _deleteQuietly(_fileInDir(dir, existing.fileName));
      }
    }

    final target = _fileInDir(dir, fileName);
    final tmp = _fileInDir(dir, '$fileName.tmp');
    await tmp.writeAsBytes(bytes);
    await tmp.rename(target.path);

    _diskIndex[key] = _DiskIndexEntry(fileName: fileName, bytes: bytes.length);
    _diskBytes += bytes.length;

    await _evictDiskIfNeededUnsafe();
    await _persistIndexUnsafe();
  }

  Future<void> _removeDiskEntryUnsafe(String key) async {
    await _ensureDiskLoadedUnsafe();
    final dir = _directory;
    if (dir == null) return;
    final entry = _diskIndex.remove(key);
    if (entry == null) return;
    _diskBytes -= entry.bytes;
    await _deleteQuietly(_fileInDir(dir, entry.fileName));
    await _persistIndexUnsafe();
  }

  Future<bool> _evictDiskIfNeededUnsafe() async {
    final dir = _directory;
    if (dir == null) return false;
    var evicted = false;
    while (_diskBytes > maxBytes && _diskIndex.isNotEmpty) {
      final oldestKey = _diskIndex.keys.first;
      final oldest = _diskIndex.remove(oldestKey);
      if (oldest == null) break;
      _diskBytes -= oldest.bytes;
      _removeMemory(oldestKey);
      await _deleteQuietly(_fileInDir(dir, oldest.fileName));
      evicted = true;
    }
    return evicted;
  }

  Future<void> _clearDiskUnsafe() async {
    _diskIndex.clear();
    _diskBytes = 0;
    _diskLoaded = true;
    final dir = _directory;
    if (dir == null || !dir.existsSync()) return;
    try {
      for (final entity in dir.listSync()) {
        if (entity is File) {
          await _deleteQuietly(entity);
        }
      }
    } catch (_) {
      // Ignore cleanup errors on restricted filesystems.
    }
  }

  Future<void> _persistIndexUnsafe() async {
    final dir = _directory;
    if (dir == null) return;
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final payload = <String, Object?>{
      'version': 1,
      'entries': [
        for (final entry in _diskIndex.entries)
          <String, Object?>{
            'key': entry.key,
            'file': entry.value.fileName,
            'bytes': entry.value.bytes,
          },
      ],
    };
    final indexFile = _fileInDir(dir, indexFileName);
    final tmpFile = _fileInDir(dir, '$indexFileName.tmp');
    await tmpFile.writeAsString(jsonEncode(payload));
    await tmpFile.rename(indexFile.path);
  }

  static String _cacheKey(String gameId, ThumbnailKind kind) =>
      '${kind.wireName}:$gameId';

  static bool _isSafeFileName(String name) {
    if (name.isEmpty ||
        name.contains('/') ||
        name.contains(r'\') ||
        name.contains('..')) {
      return false;
    }
    return RegExp(r'^[0-9a-f]{64}_(cover|hero)\.bin$').hasMatch(name);
  }

  static File _fileInDir(Directory dir, String name) {
    final sep = Platform.pathSeparator;
    final base = dir.path.endsWith(sep) ? dir.path : '${dir.path}$sep';
    return File('$base$name');
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort file deletion.
    }
  }
}

class _DiskIndexEntry {
  const _DiskIndexEntry({required this.fileName, required this.bytes});

  final String fileName;
  final int bytes;
}

/// Pure-Dart FIPS 180-4 SHA-256 hex digest used for deterministic, path-safe
/// thumbnail filenames without external package dependencies.
String _sha256Hex(String input) {
  const k = <int>[
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];

  final data = utf8.encode(input);
  final bitLen = data.length * 8;
  final paddedLen = ((data.length + 9 + 63) ~/ 64) * 64;
  final padded = Uint8List(paddedLen)
    ..setRange(0, data.length, data)
    ..[data.length] = 0x80;

  final lenView = ByteData.sublistView(padded, paddedLen - 8);
  lenView.setUint32(0, (bitLen ~/ 0x100000000) & 0xFFFFFFFF);
  lenView.setUint32(4, bitLen & 0xFFFFFFFF);

  var h0 = 0x6a09e667;
  var h1 = 0xbb67ae85;
  var h2 = 0x3c6ef372;
  var h3 = 0xa54ff53a;
  var h4 = 0x510e527f;
  var h5 = 0x9b05688c;
  var h6 = 0x1f83d9ab;
  var h7 = 0x5be0cd19;

  final w = Uint32List(64);
  final view = ByteData.sublistView(padded);

  int rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xFFFFFFFF;

  for (var offset = 0; offset < paddedLen; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = view.getUint32(offset + i * 4);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xFFFFFFFF;
    }

    var a = h0;
    var b = h1;
    var c = h2;
    var d = h3;
    var e = h4;
    var f = h5;
    var g = h6;
    var h = h7;

    for (var i = 0; i < 64; i++) {
      final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xFFFFFFFF) & g);
      final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xFFFFFFFF;
      final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xFFFFFFFF;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xFFFFFFFF;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xFFFFFFFF;
    }

    h0 = (h0 + a) & 0xFFFFFFFF;
    h1 = (h1 + b) & 0xFFFFFFFF;
    h2 = (h2 + c) & 0xFFFFFFFF;
    h3 = (h3 + d) & 0xFFFFFFFF;
    h4 = (h4 + e) & 0xFFFFFFFF;
    h5 = (h5 + f) & 0xFFFFFFFF;
    h6 = (h6 + g) & 0xFFFFFFFF;
    h7 = (h7 + h) & 0xFFFFFFFF;
  }

  final words = [h0, h1, h2, h3, h4, h5, h6, h7];
  final buffer = StringBuffer();
  for (final word in words) {
    buffer.write(word.toRadixString(16).padLeft(8, '0'));
  }
  return buffer.toString();
}
