import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import '../models/transfer_record.dart';
import '../models/watch_item.dart';

class LocalDbService {
  static const _dbName = 'pan_collector.db';
  static const _dbVersion = 2;

  Database? _db;

  /// 允许单元测试传入内存数据库路径 inMemoryDatabasePath
  final String? customPath;

  LocalDbService({this.customPath});

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    final dbPath = customPath ?? p.join(await getDatabasesPath(), _dbName);
    _db = await openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE resources (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            url TEXT NOT NULL,
            normalized_url TEXT NOT NULL UNIQUE,
            drive_type TEXT NOT NULL,
            password TEXT NOT NULL DEFAULT '',
            source TEXT NOT NULL DEFAULT '',
            category TEXT NOT NULL DEFAULT '未分类',
            tags TEXT NOT NULL DEFAULT '',
            note TEXT NOT NULL DEFAULT '',
            link_status TEXT NOT NULL DEFAULT 'unchecked',
            published_at INTEGER,
            collected_at INTEGER NOT NULL,
            last_checked_at INTEGER
          )
        ''');

        await db.execute('''
          CREATE TABLE transfer_records (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            url TEXT NOT NULL,
            password TEXT NOT NULL DEFAULT '',
            drive_type TEXT NOT NULL,
            target_path TEXT NOT NULL,
            status TEXT NOT NULL,
            message TEXT NOT NULL DEFAULT '',
            created_at INTEGER NOT NULL
          )
        ''');

        await _createWatchlistTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createWatchlistTable(db);
        }
      },
    );
    return _db!;
  }

  Future<void> _createWatchlistTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS watchlist (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        keyword TEXT NOT NULL UNIQUE,
        last_count INTEGER NOT NULL DEFAULT 0,
        new_count INTEGER NOT NULL DEFAULT 0,
        latest_title TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        last_checked_at INTEGER
      )
    ''');
  }

  /// 收藏资源（按 normalized_url 自动去重，已存在则返回 isDuplicate=true）
  Future<({PanResource item, bool isDuplicate})> collectResource(
    PanResource resource,
  ) async {
    final db = await database;
    final existing = await db.query(
      'resources',
      where: 'normalized_url = ?',
      whereArgs: [resource.normalizedUrl],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      return (item: PanResource.fromDbMap(existing.first), isDuplicate: true);
    }

    final id = await db.insert('resources', resource.toDbMap());
    return (item: resource.copyWith(id: id), isDuplicate: false);
  }

  Future<bool> isUrlCollected(String url) async {
    final db = await database;
    final normalized = url.trim().replaceAll(RegExp(r'/+$'), '');
    final rows = await db.query(
      'resources',
      columns: ['id'],
      where: 'normalized_url = ?',
      whereArgs: [normalized],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<Set<String>> getAllCollectedNormalizedUrls() async {
    final db = await database;
    final rows = await db.query('resources', columns: ['normalized_url']);
    return rows.map((r) => r['normalized_url'] as String).toSet();
  }

  Future<List<PanResource>> queryResources({
    String keyword = '',
    CloudDriveType? driveType,
    String? category,
    LinkStatus? linkStatus,
  }) async {
    final db = await database;
    final whereParts = <String>[];
    final args = <Object?>[];

    if (keyword.trim().isNotEmpty) {
      final like = '%${keyword.trim()}%';
      whereParts.add('(title LIKE ? OR tags LIKE ? OR note LIKE ? OR url LIKE ?)');
      args.addAll([like, like, like, like]);
    }
    if (driveType != null) {
      whereParts.add('drive_type = ?');
      args.add(driveType.key);
    }
    if (category != null && category.isNotEmpty && category != '全部') {
      whereParts.add('category = ?');
      args.add(category);
    }
    if (linkStatus != null) {
      whereParts.add('link_status = ?');
      args.add(linkStatus.key);
    }

    final rows = await db.query(
      'resources',
      where: whereParts.isEmpty ? null : whereParts.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'collected_at DESC',
    );
    return rows.map(PanResource.fromDbMap).toList();
  }

  Future<List<String>> getCategories() async {
    final db = await database;
    final rows = await db.rawQuery(
      'SELECT DISTINCT category FROM resources ORDER BY category ASC',
    );
    return rows
        .map((e) => (e['category'] as String? ?? '未分类').trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  Future<void> updateResource(PanResource resource) async {
    if (resource.id == null) return;
    final db = await database;
    await db.update(
      'resources',
      resource.toDbMap(),
      where: 'id = ?',
      whereArgs: [resource.id],
    );
  }

  Future<void> updateLinkStatus(int id, LinkStatus status) async {
    final db = await database;
    await db.update(
      'resources',
      {
        'link_status': status.key,
        'last_checked_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteResource(int id) async {
    final db = await database;
    await db.delete('resources', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteInvalidResources() async {
    final db = await database;
    return db.delete(
      'resources',
      where: 'link_status = ?',
      whereArgs: [LinkStatus.invalid.key],
    );
  }

  // ---- 转存记录 ----

  Future<int> insertTransferRecord(TransferRecord record) async {
    final db = await database;
    return db.insert('transfer_records', record.toDbMap());
  }

  Future<void> updateTransferRecord(
    int id, {
    required TransferStatus status,
    required String message,
  }) async {
    final db = await database;
    await db.update(
      'transfer_records',
      {
        'status': status.name,
        'message': message,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<TransferRecord>> getTransferRecords() async {
    final db = await database;
    final rows = await db.query(
      'transfer_records',
      orderBy: 'created_at DESC',
      limit: 200,
    );
    return rows.map(TransferRecord.fromDbMap).toList();
  }

  Future<void> clearTransferRecords() async {
    final db = await database;
    await db.delete('transfer_records');
  }

  // ---- 追更订阅清单 ----

  Future<bool> addWatchKeyword(String keyword, {int initialCount = 0, String latestTitle = ''}) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return false;
    final db = await database;
    final exists = await db.query(
      'watchlist',
      where: 'keyword = ?',
      whereArgs: [kw],
      limit: 1,
    );
    if (exists.isNotEmpty) return false;

    await db.insert(
      'watchlist',
      WatchItem(
        keyword: kw,
        lastCount: initialCount,
        newCount: 0,
        latestTitle: latestTitle,
        createdAt: DateTime.now(),
        lastCheckedAt: initialCount > 0 ? DateTime.now() : null,
      ).toDbMap(),
    );
    return true;
  }

  Future<List<WatchItem>> getWatchlist() async {
    final db = await database;
    final rows = await db.query(
      'watchlist',
      orderBy: 'new_count DESC, created_at DESC',
    );
    return rows.map(WatchItem.fromDbMap).toList();
  }

  Future<void> updateWatchCheckResult(
    int id, {
    required int totalCount,
    required int previousCount,
    required String latestTitle,
  }) async {
    final db = await database;
    final delta = totalCount > previousCount ? totalCount - previousCount : 0;
    await db.update(
      'watchlist',
      {
        'last_count': totalCount,
        'new_count': delta,
        'latest_title': latestTitle,
        'last_checked_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> clearWatchNewBadge(int id) async {
    final db = await database;
    await db.update(
      'watchlist',
      {'new_count': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteWatchItem(int id) async {
    final db = await database;
    await db.delete('watchlist', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }
}
