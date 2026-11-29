import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqlite3/sqlite3.dart';

import '../models/install_request.dart';

/// Local SQLite store for install requests waiting for a paired desktop
/// (#34), so the queue survives restarts.
///
/// Rows hold download URLs, which can carry signed tokens: nothing here logs
/// them, and on Android the file lives in the app's no-backup directory.
class InstallQueueStore {
  InstallQueueStore._(this._db, {this.filePath}) {
    _migrate();
  }

  /// Opens a persistent file-backed store at [path], creating missing parent
  /// directories.
  factory InstallQueueStore.openFile(String path) {
    final parent = File(path).parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    return InstallQueueStore._(sqlite3.open(path), filePath: path);
  }

  /// Opens an ephemeral in-memory store (tests, demo mode, and hosts without
  /// an app data directory).
  factory InstallQueueStore.inMemory() {
    return InstallQueueStore._(sqlite3.openInMemory());
  }

  /// Opens the app's persistent store on Android and iOS, falling back to an
  /// in-memory store elsewhere or when the file can't be opened.
  factory InstallQueueStore.openDefault() {
    final path = defaultInstallQueuePath();
    if (path != null) {
      try {
        return InstallQueueStore.openFile(path);
      } on Object {
        // Fall through: a queue that only lasts this session beats none.
      }
    }
    return InstallQueueStore.inMemory();
  }

  static const int _schemaVersion = 1;

  final Database _db;

  /// Filesystem path for persistent stores, or `null` when in-memory.
  final String? filePath;

  bool _closed = false;

  bool get isClosed => _closed;

  void _migrate() {
    if (filePath != null) {
      _db.execute('PRAGMA journal_mode = WAL;');
      _db.execute('PRAGMA synchronous = NORMAL;');
    }
    _db.execute('''
      CREATE TABLE IF NOT EXISTS install_queue (
        id TEXT PRIMARY KEY,
        target_instance_id TEXT NOT NULL,
        url TEXT NOT NULL,
        label TEXT,
        created_ms INTEGER NOT NULL,
        status TEXT NOT NULL,
        last_error TEXT,
        position INTEGER NOT NULL,
        host_request_id TEXT
      );
    ''');
    _db.execute('''
      CREATE INDEX IF NOT EXISTS idx_install_queue_position
        ON install_queue (position, created_ms);
    ''');
    _db.execute('PRAGMA user_version = $_schemaVersion;');
  }

  /// All saved requests in queue order.
  List<InstallQueueItem> loadAll() {
    if (_closed) return const <InstallQueueItem>[];
    final rows = _db.select(
      'SELECT * FROM install_queue ORDER BY position ASC, created_ms ASC;',
    );
    return [for (final row in rows) _fromRow(row)];
  }

  /// Inserts or replaces [item].
  void save(InstallQueueItem item) {
    if (_closed) return;
    _db.execute(
      '''
      INSERT OR REPLACE INTO install_queue (
        id, target_instance_id, url, label, created_ms, status, last_error,
        position, host_request_id
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);
      ''',
      <Object?>[
        item.id,
        item.targetInstanceId,
        item.url,
        item.label,
        item.createdAt.millisecondsSinceEpoch,
        item.status.name,
        item.lastError,
        item.position,
        item.hostRequestId,
      ],
    );
  }

  void delete(String id) {
    if (_closed) return;
    _db.execute('DELETE FROM install_queue WHERE id = ?;', <Object?>[id]);
  }

  void deleteWithStatus(InstallQueueStatus status) {
    if (_closed) return;
    _db.execute('DELETE FROM install_queue WHERE status = ?;', <Object?>[
      status.name,
    ]);
  }

  void deleteAll() {
    if (_closed) return;
    _db.execute('DELETE FROM install_queue;');
  }

  /// Closes the database handle. Safe to call repeatedly.
  void close() {
    if (_closed) return;
    _closed = true;
    _db.close();
  }

  static InstallQueueItem _fromRow(Row row) {
    return InstallQueueItem(
      id: row['id'] as String,
      targetInstanceId: row['target_instance_id'] as String,
      url: row['url'] as String,
      label: row['label'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_ms'] as int),
      status: InstallQueueStatus.fromWire(row['status'] as String),
      lastError: row['last_error'] as String?,
      position: row['position'] as int,
      hostRequestId: row['host_request_id'] as String?,
    );
  }
}

/// Where the persistent install queue lives, or `null` on hosts without an
/// app data directory (tests and desktop previews use an in-memory store).
///
/// Derived from the app's temporary directory, which Flutter places inside
/// the app's private data directory on both platforms: Android's
/// `no_backup` directory (download tokens stay out of cloud backups) and
/// iOS's `Library/Application Support`.
String? defaultInstallQueuePath() {
  if (kIsWeb) return null;
  try {
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    final appRoot = Directory.systemTemp.parent;
    if (!appRoot.existsSync()) return null;
    final dir = Platform.isAndroid
        ? '${appRoot.path}/no_backup/caskade'
        : '${appRoot.path}/Library/Application Support/caskade';
    return '$dir/install_queue.sqlite';
  } on Object {
    return null;
  }
}
