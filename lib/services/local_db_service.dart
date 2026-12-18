import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import '../models/transfer_record.dart';

class LocalDbService {
  static const _dbName = 'pan_collector.db';
  static const _dbVersion = 1;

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
      },
    );
    return _db!;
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

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }
}
