import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../models/game.dart';

/// A bounded page of library games returned by `CompanionCommand::ListGames`
/// or queried from [LibraryCache].
class GamesPage {
  const GamesPage({
    required this.games,
    required this.total,
    required this.offset,
    required this.limit,
  });

  /// Upper bound per `ListGames` request matching `MAX_GAMES_PAGE = 200` in
  /// `rust/src/protocol.rs`.
  static const int maxPageSize = 200;

  /// Clamps a requested page size to the wire-protocol range `1..=200`.
  static int clampLimit(int limit) {
    if (limit < 1) return 1;
    if (limit > maxPageSize) return maxPageSize;
    return limit;
  }

  /// Clamps a requested offset to a non-negative integer.
  static int clampOffset(int offset) => offset < 0 ? 0 : offset;

  final List<GameSummary> games;
  final int total;
  final int offset;
  final int limit;

  /// Whether more items remain after this page.
  bool get hasMore => offset + games.length < total;
}

/// Local SQLite FTS5 cache for synced Caskade libraries.
///
/// Stores game summaries per paired `instance_id` with full-text search
/// (`games_fts` using `unicode61`) and covering indexes so filtering, sorting,
/// and pagination stay instant even over 10,000+ games — and the last synced
/// snapshot remains readable offline.
class LibraryCache {
  LibraryCache._(this._db, {this.filePath}) {
    _configureAndMigrate();
  }

  /// Opens a persistent file-backed SQLite library cache at [path].
  ///
  /// Missing parent directories are created automatically.
  factory LibraryCache.openFile(String path) {
    final parent = File(path).parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    final db = sqlite3.open(path);
    return LibraryCache._(db, filePath: path);
  }

  /// Opens an ephemeral in-memory SQLite library cache (fast isolated tests or
  /// default fallback when no disk path is configured).
  factory LibraryCache.inMemory() {
    final db = sqlite3.openInMemory();
    return LibraryCache._(db);
  }

  static final RegExp _ftsWordPattern = RegExp(r'[\p{L}\p{N}]+', unicode: true);

  final Database _db;

  /// Filesystem path for persistent caches, or `null` when in-memory.
  final String? filePath;

  bool _closed = false;

  /// Whether [close] has been called on this cache.
  bool get isClosed => _closed;

  /// Sanitises arbitrary user search input into a safe SQLite FTS5 `MATCH`
  /// expression using quoted prefix terms (for example `Hades II` ->
  /// `"Hades"* "II"*`).
  ///
  /// Returns `null` when [rawQuery] contains no indexable alphanumeric tokens
  /// (for example empty strings or punctuation-only queries like `---` or
  /// `***`).
  static String? sanitiseFtsQuery(String rawQuery) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return null;

    final tokens = <String>[];
    for (final match in _ftsWordPattern.allMatches(trimmed)) {
      final token = match.group(0);
      if (token != null && token.isNotEmpty) {
        final escaped = token.replaceAll('"', '""');
        tokens.add('"$escaped"*');
      }
    }
    if (tokens.isEmpty) return null;
    return tokens.join(' ');
  }

  void _configureAndMigrate() {
    if (filePath != null) {
      _db.execute('PRAGMA journal_mode = WAL;');
      _db.execute('PRAGMA synchronous = NORMAL;');
    }
    _db.execute('PRAGMA temp_store = MEMORY;');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS library_sync_meta (
        instance_id TEXT PRIMARY KEY,
        sync_generation INTEGER NOT NULL DEFAULT 0,
        last_synced_ms INTEGER
      );
    ''');

    _db.execute('''
      CREATE TABLE IF NOT EXISTS games (
        instance_id TEXT NOT NULL,
        id TEXT NOT NULL,
        title TEXT NOT NULL,
        platform TEXT NOT NULL,
        source TEXT NOT NULL,
        status TEXT NOT NULL,
        playtime_ms INTEGER NOT NULL,
        favourite INTEGER NOT NULL,
        accent_seed INTEGER NOT NULL,
        last_played_ms INTEGER,
        release_year INTEGER,
        genres_json TEXT NOT NULL,
        genres_text TEXT NOT NULL,
        summary TEXT NOT NULL,
        sync_generation INTEGER NOT NULL,
        stream_app TEXT,
        PRIMARY KEY (instance_id, id)
      );
    ''');
    // Caches from before streaming to the phone lack the stream app's name.
    final columns = _db.select('PRAGMA table_info(games);');
    if (!columns.any((column) => column['name'] == 'stream_app')) {
      _db.execute('ALTER TABLE games ADD COLUMN stream_app TEXT;');
    }

    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_games_instance_last_played
        ON games (instance_id, last_played_ms DESC, title COLLATE NOCASE);
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_games_instance_title
        ON games (instance_id, title COLLATE NOCASE);
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_games_instance_playtime
        ON games (instance_id, playtime_ms DESC, title COLLATE NOCASE);
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_games_instance_status
        ON games (instance_id, status);
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_games_instance_favourite
        ON games (instance_id, favourite);
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_games_instance_generation
        ON games (instance_id, sync_generation);
    ''');

    _db.execute('''
      CREATE VIRTUAL TABLE IF NOT EXISTS games_fts USING fts5(
        title,
        platform,
        source,
        genres_text,
        content='games',
        content_rowid='rowid',
        tokenize='unicode61'
      );
    ''');

    _db.execute('''
      CREATE TRIGGER IF NOT EXISTS games_ai AFTER INSERT ON games BEGIN
        INSERT INTO games_fts(rowid, title, platform, source, genres_text)
        VALUES (new.rowid, new.title, new.platform, new.source, new.genres_text);
      END;
    ''');

    _db.execute('''
      CREATE TRIGGER IF NOT EXISTS games_ad AFTER DELETE ON games BEGIN
        INSERT INTO games_fts(games_fts, rowid, title, platform, source, genres_text)
        VALUES ('delete', old.rowid, old.title, old.platform, old.source, old.genres_text);
      END;
    ''');

    _db.execute('''
      CREATE TRIGGER IF NOT EXISTS games_au
      AFTER UPDATE OF title, platform, source, genres_text ON games BEGIN
        INSERT INTO games_fts(games_fts, rowid, title, platform, source, genres_text)
        VALUES ('delete', old.rowid, old.title, old.platform, old.source, old.genres_text);
        INSERT INTO games_fts(rowid, title, platform, source, genres_text)
        VALUES (new.rowid, new.title, new.platform, new.source, new.genres_text);
      END;
    ''');
  }

  /// Allocates and persists the next monotonic sync generation number for
  /// [instanceId].
  int nextSyncGeneration(String instanceId) {
    _ensureOpen();
    return _inTransaction(() {
      _db.execute(
        '''
        INSERT INTO library_sync_meta (instance_id, sync_generation)
        VALUES (?, 1)
        ON CONFLICT(instance_id) DO UPDATE SET
          sync_generation = library_sync_meta.sync_generation + 1;
        ''',
        [instanceId],
      );
      final rows = _db.select(
        'SELECT sync_generation FROM library_sync_meta WHERE instance_id = ?;',
        [instanceId],
      );
      return rows.first['sync_generation'] as int;
    });
  }

  /// Atomically upserts a single synced page of games tagged with [generation].
  ///
  /// Uses `ON CONFLICT DO UPDATE` inside a transaction so existing offline
  /// entries are never wiped mid-sync and FTS5 triggers stay exact.
  void replacePage({
    required String instanceId,
    required List<GameSummary> games,
    required int generation,
  }) {
    upsertPagesInTransaction(
      instanceId: instanceId,
      pages: [games],
      generation: generation,
    );
  }

  /// Atomically upserts multiple pages of games in a single SQLite transaction.
  void upsertPagesInTransaction({
    required String instanceId,
    required Iterable<List<GameSummary>> pages,
    required int generation,
  }) {
    _ensureOpen();
    _inTransaction(() {
      final stmt = _db.prepare('''
        INSERT INTO games (
          instance_id,
          id,
          title,
          platform,
          source,
          status,
          playtime_ms,
          favourite,
          accent_seed,
          last_played_ms,
          release_year,
          genres_json,
          genres_text,
          summary,
          sync_generation,
          stream_app
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(instance_id, id) DO UPDATE SET
          title = excluded.title,
          platform = excluded.platform,
          source = excluded.source,
          status = excluded.status,
          playtime_ms = excluded.playtime_ms,
          favourite = excluded.favourite,
          accent_seed = excluded.accent_seed,
          last_played_ms = excluded.last_played_ms,
          release_year = excluded.release_year,
          genres_json = excluded.genres_json,
          genres_text = excluded.genres_text,
          summary = excluded.summary,
          sync_generation = excluded.sync_generation,
          stream_app = excluded.stream_app;
      ''');
      try {
        for (final page in pages) {
          for (final game in page) {
            stmt.execute([
              instanceId,
              game.id,
              game.title,
              game.platform,
              game.source,
              game.status.name,
              game.playtime.inMilliseconds,
              game.favourite ? 1 : 0,
              game.accentSeed,
              game.lastPlayed?.millisecondsSinceEpoch,
              game.releaseYear,
              jsonEncode(game.genres),
              game.genres.join(' '),
              game.summary,
              generation,
              game.streamApp,
            ]);
          }
        }
        _db.execute(
          '''
          INSERT INTO library_sync_meta (instance_id, sync_generation)
          VALUES (?, ?)
          ON CONFLICT(instance_id) DO UPDATE SET
            sync_generation = MAX(library_sync_meta.sync_generation, excluded.sync_generation);
          ''',
          [instanceId, generation],
        );
      } finally {
        stmt.close();
      }
    });
  }

  /// Removes games belonging to [instanceId] that were not refreshed in
  /// [generation] and records the completion timestamp.
  ///
  /// Call this only after every page of a sync pass finishes so interrupted or
  /// offline syncs never discard the previous cached snapshot.
  int pruneStaleGeneration({
    required String instanceId,
    required int generation,
    DateTime? syncedAt,
  }) {
    _ensureOpen();
    return _inTransaction(() {
      _db.execute(
        'DELETE FROM games WHERE instance_id = ? AND sync_generation < ?;',
        [instanceId, generation],
      );
      final removed = _db.updatedRows;
      final nowMs = (syncedAt ?? DateTime.now()).millisecondsSinceEpoch;
      _db.execute(
        '''
        INSERT INTO library_sync_meta (instance_id, sync_generation, last_synced_ms)
        VALUES (?, ?, ?)
        ON CONFLICT(instance_id) DO UPDATE SET
          sync_generation = MAX(library_sync_meta.sync_generation, excluded.sync_generation),
          last_synced_ms = excluded.last_synced_ms;
        ''',
        [instanceId, generation, nowMs],
      );
      return removed;
    });
  }

  /// Queries a bounded page of games matching [filter], [searchQuery], and
  /// [sort] using SQLite indexes and FTS5.
  GamesPage queryPage({
    required String instanceId,
    required LibraryFilter filter,
    required LibrarySort sort,
    required String searchQuery,
    required int offset,
    required int limit,
  }) {
    _ensureOpen();
    final clampedOffset = GamesPage.clampOffset(offset);
    final clampedLimit = GamesPage.clampLimit(limit);

    final joins = StringBuffer();
    final where = <String>['g.instance_id = ?'];
    final args = <Object?>[instanceId];

    switch (filter) {
      case LibraryFilter.all:
        break;
      case LibraryFilter.installed:
        where.add('g.status = ?');
        args.add(GameStatus.installed.name);
      case LibraryFilter.recentlyPlayed:
        where.add('g.last_played_ms IS NOT NULL');
      case LibraryFilter.emulated:
        where.add('g.status = ?');
        args.add(GameStatus.emulated.name);
      case LibraryFilter.favourites:
        where.add('g.favourite = 1');
    }

    final trimmedQuery = searchQuery.trim();
    if (trimmedQuery.isNotEmpty) {
      final ftsQuery = sanitiseFtsQuery(trimmedQuery);
      if (ftsQuery != null) {
        joins.write(' JOIN games_fts ON games_fts.rowid = g.rowid');
        where.add('games_fts MATCH ?');
        args.add(ftsQuery);
      } else {
        // Punctuation-only search (for example `---` or `***`): never pass an
        // empty string to FTS5 MATCH; perform a safe escaped LIKE instead.
        final pattern = '%${_escapeLike(trimmedQuery.toLowerCase())}%';
        where.add(
          '(LOWER(g.title) LIKE ? ESCAPE \'\\\' OR '
          'LOWER(g.platform) LIKE ? ESCAPE \'\\\' OR '
          'LOWER(g.source) LIKE ? ESCAPE \'\\\' OR '
          'LOWER(g.genres_text) LIKE ? ESCAPE \'\\\')',
        );
        args
          ..add(pattern)
          ..add(pattern)
          ..add(pattern)
          ..add(pattern);
      }
    }

    final whereSql = where.join(' AND ');
    final orderBy = switch (sort) {
      LibrarySort.title => 'g.title COLLATE NOCASE ASC, g.id ASC',
      LibrarySort.playtime =>
        'g.playtime_ms DESC, g.title COLLATE NOCASE ASC, g.id ASC',
      LibrarySort.recentlyPlayed =>
        'g.last_played_ms DESC, g.title COLLATE NOCASE ASC, g.id ASC',
    };

    final countRows = _db.select(
      'SELECT COUNT(*) AS total FROM games g$joins WHERE $whereSql;',
      args,
    );
    final total = countRows.first['total'] as int;
    if (total == 0 || clampedOffset >= total) {
      return GamesPage(
        games: const [],
        total: total,
        offset: clampedOffset,
        limit: clampedLimit,
      );
    }

    final pageRows = _db.select(
      '''
      SELECT
        g.id,
        g.title,
        g.platform,
        g.source,
        g.status,
        g.playtime_ms,
        g.favourite,
        g.accent_seed,
        g.last_played_ms,
        g.release_year,
        g.genres_json,
        g.summary,
        g.stream_app
      FROM games g$joins
      WHERE $whereSql
      ORDER BY $orderBy
      LIMIT ? OFFSET ?;
      ''',
      [...args, clampedLimit, clampedOffset],
    );

    final games = <GameSummary>[for (final row in pageRows) _rowToGame(row)];
    return GamesPage(
      games: List.unmodifiable(games),
      total: total,
      offset: clampedOffset,
      limit: clampedLimit,
    );
  }

  /// Returns the total cached game count for [instanceId].
  int countGames(String instanceId) {
    _ensureOpen();
    final rows = _db.select(
      'SELECT COUNT(*) AS total FROM games WHERE instance_id = ?;',
      [instanceId],
    );
    return rows.first['total'] as int;
  }

  /// Fetches a single cached game by `(instanceId, gameId)`, or `null`.
  GameSummary? getGameById(String instanceId, String gameId) {
    _ensureOpen();
    final rows = _db.select(
      '''
      SELECT
        id,
        title,
        platform,
        source,
        status,
        playtime_ms,
        favourite,
        accent_seed,
        last_played_ms,
        release_year,
        genres_json,
        summary,
        stream_app
      FROM games
      WHERE instance_id = ? AND id = ?
      LIMIT 1;
      ''',
      [instanceId, gameId],
    );
    if (rows.isEmpty) return null;
    return _rowToGame(rows.first);
  }

  /// Updates the cached favourite flag for `(instanceId, gameId)` and returns
  /// the updated game summary if present.
  GameSummary? updateFavourite({
    required String instanceId,
    required String gameId,
    required bool favourite,
  }) {
    _ensureOpen();
    _db.execute(
      'UPDATE games SET favourite = ? WHERE instance_id = ? AND id = ?;',
      [favourite ? 1 : 0, instanceId, gameId],
    );
    return getGameById(instanceId, gameId);
  }

  /// Updates the cached `lastPlayed` timestamp for `(instanceId, gameId)` and
  /// returns the updated game summary if present.
  GameSummary? updateLastPlayed({
    required String instanceId,
    required String gameId,
    required DateTime lastPlayed,
  }) {
    _ensureOpen();
    _db.execute(
      'UPDATE games SET last_played_ms = ? WHERE instance_id = ? AND id = ?;',
      [lastPlayed.millisecondsSinceEpoch, instanceId, gameId],
    );
    return getGameById(instanceId, gameId);
  }

  /// Returns the most recently played games cached for [instanceId].
  List<GameSummary> getRecentlyPlayed(String instanceId, {int limit = 20}) {
    _ensureOpen();
    final clampedLimit = GamesPage.clampLimit(limit);
    final rows = _db.select(
      '''
      SELECT
        id,
        title,
        platform,
        source,
        status,
        playtime_ms,
        favourite,
        accent_seed,
        last_played_ms,
        release_year,
        genres_json,
        summary,
        stream_app
      FROM games
      WHERE instance_id = ? AND last_played_ms IS NOT NULL
      ORDER BY last_played_ms DESC, title COLLATE NOCASE ASC, id ASC
      LIMIT ?;
      ''',
      [instanceId, clampedLimit],
    );
    return List.unmodifiable([for (final row in rows) _rowToGame(row)]);
  }

  /// Returns the instance identifier with the most recently synced non-empty
  /// cached snapshot, or `null` if no cached games exist.
  String? mostRecentInstanceId() {
    _ensureOpen();
    final rows = _db.select('''
      SELECT g.instance_id
      FROM games g
      LEFT JOIN library_sync_meta m ON m.instance_id = g.instance_id
      GROUP BY g.instance_id
      ORDER BY COALESCE(m.last_synced_ms, 0) DESC, MAX(g.sync_generation) DESC
      LIMIT 1;
    ''');
    if (rows.isEmpty) return null;
    return rows.first['instance_id'] as String;
  }

  /// Returns the timestamp of the last completed full sync for [instanceId],
  /// or `null` if never completed.
  DateTime? lastSyncedAt(String instanceId) {
    _ensureOpen();
    final rows = _db.select(
      'SELECT last_synced_ms FROM library_sync_meta WHERE instance_id = ?;',
      [instanceId],
    );
    if (rows.isEmpty) return null;
    final ms = rows.first['last_synced_ms'] as int?;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Removes all cached games and sync metadata for [instanceId].
  void clearInstance(String instanceId) {
    _ensureOpen();
    _inTransaction(() {
      _db.execute('DELETE FROM games WHERE instance_id = ?;', [instanceId]);
      _db.execute('DELETE FROM library_sync_meta WHERE instance_id = ?;', [
        instanceId,
      ]);
    });
  }

  /// Closes the underlying SQLite database handle. Safe to call repeatedly.
  void close() {
    if (_closed) return;
    _closed = true;
    _db.close();
  }

  void _ensureOpen() {
    if (_closed) {
      throw StateError('LibraryCache has been closed.');
    }
  }

  T _inTransaction<T>(T Function() action) {
    _db.execute('BEGIN IMMEDIATE;');
    try {
      final result = action();
      _db.execute('COMMIT;');
      return result;
    } catch (_) {
      _db.execute('ROLLBACK;');
      rethrow;
    }
  }

  static String _escapeLike(String input) {
    return input
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }

  static GameSummary _rowToGame(Row row) {
    final lastPlayedMs = row['last_played_ms'] as int?;
    final genresRaw = row['genres_json'] as String;
    final genres = _decodeGenres(genresRaw);
    return GameSummary(
      id: row['id'] as String,
      title: row['title'] as String,
      platform: row['platform'] as String,
      source: row['source'] as String,
      status: _parseStatus(row['status'] as String),
      playtime: Duration(milliseconds: row['playtime_ms'] as int),
      favourite: (row['favourite'] as int) != 0,
      accentSeed: row['accent_seed'] as int,
      lastPlayed: lastPlayedMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastPlayedMs),
      releaseYear: row['release_year'] as int?,
      genres: genres,
      summary: row['summary'] as String,
      streamApp: row['stream_app'] as String?,
    );
  }

  static List<String> _decodeGenres(String raw) {
    if (raw.isEmpty || raw == '[]') return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List<Object?>) {
        return List.unmodifiable([
          for (final item in decoded)
            if (item is String) item,
        ]);
      }
    } catch (_) {
      // Fall back to empty genre list if corrupted.
    }
    return const [];
  }

  static GameStatus _parseStatus(String raw) {
    for (final value in GameStatus.values) {
      if (value.name == raw) return value;
    }
    return GameStatus.missing;
  }
}
