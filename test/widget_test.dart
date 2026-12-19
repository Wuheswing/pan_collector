import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pan_collector/models/cloud_drive_type.dart';
import 'package:pan_collector/models/pan_resource.dart';
import 'package:pan_collector/services/builtin_search_service.dart';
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

  group('LocalDbService 本地资源库测试', () {
    late LocalDbService db;

    setUp(() {
      db = LocalDbService(customPath: inMemoryDatabasePath);
    });

    tearDown(() async {
      await db.close();
    });

    test('支持收藏自动去重、编辑标签与状态过滤', () async {
      final item = PanResource(
        title: 'Flutter 实战电子书',
        url: 'https://pan.quark.cn/s/flutter123/',
        driveType: CloudDriveType.quark,
        password: '1234',
        collectedAt: DateTime.now(),
      );

      final first = await db.collectResource(item);
      expect(first.isDuplicate, isFalse);
      expect(first.item.id, isNotNull);

      final second = await db.collectResource(
        item.copyWith(url: 'https://pan.quark.cn/s/flutter123'),
      );
      expect(second.isDuplicate, isTrue);

      await db.updateResource(
        first.item.copyWith(category: '电子书', tags: ['Flutter', 'iOS']),
      );
      await db.updateLinkStatus(first.item.id!, LinkStatus.valid);

      final queried = await db.queryResources(
        category: '电子书',
        linkStatus: LinkStatus.valid,
      );
      expect(queried.length, 1);
      expect(queried.first.tags, ['Flutter', 'iOS']);
      expect(queried.first.linkStatus, LinkStatus.valid);
    });
  });
}
