import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pan_collector/models/cloud_drive_type.dart';
import 'package:pan_collector/models/pan_resource.dart';
import 'package:pan_collector/services/backup_service.dart';
import 'package:pan_collector/services/builtin_search_service.dart';
import 'package:pan_collector/services/clipboard_sniffer_service.dart';
import 'package:pan_collector/services/local_db_service.dart';
import 'package:pan_collector/services/pansou_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('BuiltinSearchService 内置直连引擎测试', () {
    test('能够正确解密小云搜索 (Yunso) 的 Base64+XOR 链接与直链', () {
      const plainUrl = 'https://pan.quark.cn/s/987654321abc';
      expect(BuiltinSearchService.decryptYunsoUrl('$plainUrl?'), plainUrl);

      const key = 'pWz1vnL1fTkOvTMW3f9M1jJWfneUIh50';
      final rawBytes = utf8.encode(plainUrl);
      final keyBytes = utf8.encode(key);
      final encBytes = List<int>.generate(
        rawBytes.length,
        (i) => rawBytes[i] ^ keyBytes[i % keyBytes.length],
      );
      final b64 = base64Encode(encBytes);
      expect(BuiltinSearchService.decryptYunsoUrl(b64), plainUrl);
    });

    test('智能宽松匹配能够忽略标点与噪音后缀，防止误杀', () {
      expect(
        BuiltinSearchService.smartMatchesKeyword('《黑神话：悟空》豪华典藏版', '黑神话悟空'),
        isTrue,
      );
      expect(
        BuiltinSearchService.smartMatchesKeyword('庆余年2 4K HDR 60帧', '庆余年 全集'),
        isTrue,
      );
      expect(
        BuiltinSearchService.smartMatchesKeyword('完全无关的标题', 'Photoshop'),
        isFalse,
      );
    });

    test('xorUtf16 对称加解密正确', () {
      const raw = '{"url_version":"v3","user_id":"u1"}';
      final enc = BuiltinSearchService.xorUtf16(raw, '672134612');
      expect(BuiltinSearchService.xorUtf16(enc, '672134612'), raw);
    });

    test('Telegram 网页解析不残留 js-message_text HTML 属性并洗净标题前缀', () {
      const html = '''
        <div class="tgme_widget_message_text js-message_text" dir="auto">名称：沉默的羔羊 (1991) Dolby Vision 2160p<br/>链接：https://pan.baidu.com/s/11bTFW4abc?pwd=2fqq</div>
      ''';
      final items = BuiltinSearchService.parseTelegramHtml(
        html,
        channel: 'tgbokee',
        fallbackKeyword: '沉默的羔羊',
      );
      expect(items.length, 1);
      expect(items.first.title, '沉默的羔羊 (1991) Dolby Vision 2160p');
      expect(items.first.title, isNot(contains('js-message_text')));
      expect(items.first.password, '2fqq');
    });
  });

  group('ClipboardSnifferService 剪贴板智能嗅探测试', () {
    test('能从分享文案中自动提取标题、链接、网盘类型与提取码', () {
      const text = '我用夸克网盘分享了「三体 4K HDR 完整典藏版」\n链接：https://pan.quark.cn/s/xyz998877\n提取码：8a9b';
      final found = ClipboardSnifferService.parseClipboardText(text);
      expect(found.length, 1);
      expect(found.first.driveType, CloudDriveType.quark);
      expect(found.first.password, '8a9b');
      expect(found.first.title, contains('三体'));
    });
  });

  group('PanSouService 解析测试', () {
    test('能够解析 merged_by_type 结构并自动识别网盘与提取码', () {
      final payload = {
        'code': 0,
        'data': {
          'merged_by_type': {
            'quark': [
              {
                'url': 'https://pan.quark.cn/s/abc123456',
                'password': '8888',
                'note': '测试夸克资源',
                'source': 'tg_channel',
              },
            ],
            'baidu': [
              {
                'url': 'https://pan.baidu.com/s/1xyz98765?pwd=qwer',
                'note': '测试百度资源',
              },
            ],
          },
        },
      };

      final items = PanSouService.parsePanSouPayload(payload);
      expect(items.length, 2);
      expect(items[0].driveType, CloudDriveType.quark);
      expect(items[0].password, '8888');
      expect(items[1].driveType, CloudDriveType.baidu);
      expect(items[1].password, 'qwer');
    });

    test('自动从文本中提取访问码', () {
      expect(
        PanSouService.extractPassword('https://pan.quark.cn/s/demo', '资料合集 提取码：ab12'),
        'ab12',
      );
    });
  });

  group('LocalDbService & BackupService 持久化、备份恢复与追更测试', () {
    late LocalDbService db;
    late BackupService backup;

    setUp(() {
      db = LocalDbService(customPath: inMemoryDatabasePath);
      backup = BackupService(dbService: db);
    });

    tearDown(() async {
      await db.close();
    });

    test('支持收藏去重、JSON 导出导入去重恢复以及 Markdown/CSV 格式化', () async {
      final item = PanResource(
        title: 'Flutter 实战电子书',
        url: 'https://pan.quark.cn/s/flutter123/',
        driveType: CloudDriveType.quark,
        password: '1234',
        category: '电子书',
        tags: ['Flutter', 'iOS'],
        collectedAt: DateTime.now(),
      );

      final first = await db.collectResource(item);
      expect(first.isDuplicate, isFalse);

      final second = await db.collectResource(
        item.copyWith(url: 'https://pan.quark.cn/s/flutter123'),
      );
      expect(second.isDuplicate, isTrue);

      final items = await db.queryResources();
      final jsonStr = BackupService.encodeJsonBackup(items);
      expect(BackupService.encodeMarkdown(items), contains('Flutter 实战电子书'));
      expect(BackupService.encodeCsv(items), contains('Flutter;iOS'));

      // 同库导入自动跳过重复，清空后导入完整恢复
      final dupImport = await backup.importFromJsonString(jsonStr);
      expect(dupImport.added, 0);
      expect(dupImport.skipped, 1);

      await db.deleteResource(first.item.id!);
      final restored = await backup.importFromJsonString(jsonStr);
      expect(restored.added, 1);
      expect(restored.skipped, 0);
    });

    test('支持关键词追更订阅与新增资源数更新', () async {
      final added = await db.addWatchKeyword('凡人修仙传', initialCount: 10);
      expect(added, isTrue);
      final list = await db.getWatchlist();
      expect(list.length, 1);
      await db.updateWatchCheckResult(
        list.first.id!,
        totalCount: 15,
        previousCount: list.first.lastCount,
        latestTitle: '凡人修仙传 第130集 4K',
      );
      final updated = await db.getWatchlist();
      expect(updated.first.newCount, 5);
      expect(updated.first.latestTitle, '凡人修仙传 第130集 4K');
    });
  });
}
