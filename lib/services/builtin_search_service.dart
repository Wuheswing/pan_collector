import 'dart:convert';

import 'package:dio/dio.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import 'pansou_service.dart';

/// 纯手机端内置多源并发网盘搜索引擎（无需电脑或任何自建后端）
class BuiltinSearchService {
  BuiltinSearchService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 7),
                receiveTimeout: const Duration(seconds: 10),
                headers: {
                  'User-Agent':
                      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/136.0.0.0 Safari/537.36',
                  'Accept-Language': 'zh-CN,zh;q=0.9,en;q=0.8',
                },
              ),
            );

  final Dio _dio;

  static const _yunsoKey = 'pWz1vnL1fTkOvTMW3f9M1jJWfneUIh50';
  static final _htmlTagRe = RegExp(r'<[^>]+>');
  static final _panLinkRe = RegExp(
    r'https?://(?:pan\.quark\.cn/s/[0-9a-zA-Z]+|(?:www\.)?(?:alipan|aliyundrive)\.com/s/[0-9a-zA-Z]+|pan\.baidu\.com/s/[0-9a-zA-Z_\-]+(?:\?pwd=[0-9a-zA-Z]+)?|drive\.uc\.cn/s/[0-9a-zA-Z]+|pan\.xunlei\.com/s/[0-9a-zA-Z_\-]+(?:\?pwd=[0-9a-zA-Z]+)?|(?:115|115cdn)\.com/s/[0-9a-zA-Z]+|(?:www\.)?(?:123pan|123684|123865|123912)\.com/s/[0-9a-zA-Z\-]+|cloud\.189\.cn/t/[0-9a-zA-Z]+)',
  );

  static const _tgChannels = [
    'Quark_Movies',
    'Aliyun_4K_Movies',
    'Baidu_netdisk',
    'wpan8',
    'SharePanFilms',
    'BooksRealm',
  ];

  /// 并发请求所有内置搜索源，自动去重、过滤并排序
  Future<List<PanResource>> searchAll(
    String keyword, {
    CloudDriveType? filterDrive,
    bool includeTelegram = true,
  }) async {
    final kw = keyword.trim();
    if (kw.isEmpty) return const [];

    final tasks = <Future<List<PanResource>>>[
      _safeRun(() => _searchMelost(kw, page: 1)),
      _safeRun(() => _searchMelost(kw, page: 2)),
      _safeRun(() => _searchIkanTv(kw)),
      _safeRun(() => _searchYunso(kw, page: 1)),
      _safeRun(() => _searchMeitizy(kw)),
      _safeRun(() => _searchHaitunsou(kw)),
      if (includeTelegram)
        for (final ch in _tgChannels) _safeRun(() => _searchTelegramChannel(ch, kw)),
    ];

    final batches = await Future.wait(tasks);
    final seen = <String>{};
    final merged = <PanResource>[];

    for (final list in batches) {
      for (final item in list) {
        final norm = item.normalizedUrl;
        if (norm.isEmpty || !seen.add(norm)) continue;
        if (filterDrive != null && item.driveType != filterDrive) continue;
        merged.add(item);
      }
    }

    // 优先展示支持一键转存的主流网盘（夸克/阿里/百度）且时间较新的结果
    merged.sort((a, b) {
      final aPrio = a.driveType.supportsDirectTransfer ? 0 : 1;
      final bPrio = b.driveType.supportsDirectTransfer ? 0 : 1;
      if (aPrio != bPrio) return aPrio.compareTo(bPrio);
      final aTime = a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bTime = b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bTime.compareTo(aTime);
    });

    return merged;
  }

  Future<List<PanResource>> _safeRun(
    Future<List<PanResource>> Function() runner,
  ) async {
    try {
      return await runner();
    } catch (_) {
      return const [];
    }
  }

  /// 1. 影盘社 (Melost) — 高产主力多网盘源
  Future<List<PanResource>> _searchMelost(String kw, {int page = 1}) async {
    final resp = await _dio.post<dynamic>(
      'https://www.melost.cn/v1/search/disk',
      data: {
        'page': page,
        'q': kw,
        'user': '',
        'exact': false,
        'user_distinct': false,
        'format': <String>[],
        'share_time': '',
        'share_year': '',
        'size': 30,
        'order': '',
        'type': '',
        'search_ticket': '',
        'exclude_user': <String>[],
        'adv_params': {
          'wechat_pwd': '',
          'search_code': '',
          'platform': 'pc',
          'fp_data': '',
          'automated': '0',
        },
      },
      options: Options(
        headers: {
          'Accept': 'application/json, text/plain, */*',
          'Origin': 'https://www.melost.cn',
          'Referer': 'https://www.melost.cn/search',
        },
      ),
    );

    final body = _asMap(resp.data);
    if (body == null || body['code'] != 200) return const [];
    final data = _asMap(body['data']);
    final list = data?['list'];
    if (list is! List) return const [];

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final raw in list) {
      final item = _asMap(raw);
      if (item == null) continue;
      final url = (item['link'] ?? '').toString().trim();
      if (url.isEmpty) continue;
      final title = _cleanHtml((item['disk_name'] ?? '').toString());
      if (!_matchesKeyword(title, kw)) continue;
      final rawPwd = (item['disk_pass'] ?? '').toString().trim();
      final pwd = rawPwd.isNotEmpty ? rawPwd : PanSouService.extractPassword(url, title);
      final drive = CloudDriveType.fromKey(
        (item['disk_type'] ?? '').toString(),
        fallbackUrl: url,
      );
      final dt = DateTime.tryParse((item['shared_time'] ?? '').toString().trim());

      out.add(
        PanResource(
          title: title.isEmpty ? url : title,
          url: url,
          driveType: drive,
          password: pwd,
          source: '内置源 · 影盘社',
          publishedAt: dt,
          collectedAt: now,
        ),
      );
    }
    return out;
  }

  /// 2. 爱看公开聚合源 (IkanTV)
  Future<List<PanResource>> _searchIkanTv(String kw) async {
    final resp = await _dio.get<dynamic>(
      'https://api.naspt.vip/api/open/pansou/search',
      queryParameters: {'kw': kw, 'limit': 50},
      options: Options(
        headers: {
          'Accept': 'application/json, text/plain, */*',
          'Referer': 'https://api.naspt.vip/',
        },
      ),
    );

    final body = _asMap(resp.data);
    if (body == null || body['code'] != 0) return const [];
    final list = body['data'];
    if (list is! List) return const [];

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final raw in list) {
      final item = _asMap(raw);
      if (item == null) continue;
      final baseTitle = _cleanHtml((item['title'] ?? '').toString());
      final content = _cleanHtml((item['content'] ?? '').toString());
      final dt = DateTime.tryParse((item['datetime'] ?? '').toString());
      final links = item['links'];
      if (links is! List) continue;

      for (final lRaw in links) {
        final link = _asMap(lRaw);
        if (link == null) continue;
        final url = (link['url'] ?? '').toString().trim();
        if (url.isEmpty) continue;
        final workTitle = _cleanHtml((link['work_title'] ?? '').toString());
        final title = workTitle.isNotEmpty
            ? workTitle
            : (baseTitle.isNotEmpty ? baseTitle : content);
        if (!_matchesKeyword('$title $content', kw)) continue;
        final rawPwd = (link['password'] ?? '').toString().trim();
        final pwd = rawPwd.isNotEmpty
            ? rawPwd
            : PanSouService.extractPassword(url, '$title $content');
        final drive = CloudDriveType.fromKey(
          (link['type'] ?? '').toString(),
          fallbackUrl: url,
        );

        out.add(
          PanResource(
            title: title.isEmpty ? url : title,
            url: url,
            driveType: drive,
            password: pwd,
            source: '内置源 · 爱看聚合',
            publishedAt: dt,
            collectedAt: now,
          ),
        );
      }
    }
    return out;
  }

  /// 3. 小云搜索 (Yunso) — 支持 Base64+XOR 链接还原
  Future<List<PanResource>> _searchYunso(String kw, {int page = 1}) async {
    final resp = await _dio.post<dynamic>(
      'https://www.yunso.net/api/Core/search2',
      queryParameters: {
        'requestID': '',
        'mode': '90002',
        'scope_content': '0',
        'stype': '',
        'wd': kw,
        'uk': '',
        'page': '$page',
        'limit': '25',
        'screen_filetype': '',
      },
      options: Options(
        headers: {
          'Accept': 'application/json, text/plain, */*',
          'Origin': 'https://www.yunso.net',
          'Referer': 'https://www.yunso.net/index/user/s?wd=${Uri.encodeQueryComponent(kw)}',
          'X-Requested-With': 'XMLHttpRequest',
        },
      ),
    );

    final body = _asMap(resp.data);
    if (body == null || body['code'] != 0) return const [];
    final htmlFragment = (body['data'] ?? '').toString();
    if (htmlFragment.isEmpty) return const [];

    final anchorRe = RegExp(
      r'<a\b[^>]*onclick="[^"]*open_sid[^"]*"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final urlAttrRe = RegExp(r'\burl="([^"]+)"');
    final paAttrRe = RegExp(r'\bpa="([^"]*)"');

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final m in anchorRe.allMatches(htmlFragment)) {
      final fullTag = m.group(0) ?? '';
      final rawTitle = _cleanHtml(m.group(1) ?? '');
      final encUrl = urlAttrRe.firstMatch(fullTag)?.group(1) ?? '';
      final url = decryptYunsoUrl(encUrl);
      if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
        continue;
      }
      if (!_matchesKeyword(rawTitle, kw)) continue;
      final pa = _cleanHtml(paAttrRe.firstMatch(fullTag)?.group(1) ?? '');
      final pwd = pa.isNotEmpty ? pa : PanSouService.extractPassword(url, rawTitle);

      out.add(
        PanResource(
          title: rawTitle.isEmpty ? url : rawTitle,
          url: url,
          driveType: CloudDriveType.detectFromUrl(url),
          password: pwd,
          source: '内置源 · 小云搜索',
          collectedAt: now,
        ),
      );
    }
    return out;
  }

  /// 4. 美体资源 (Meitizy)
  Future<List<PanResource>> _searchMeitizy(String kw) async {
    final resp = await _dio.post<dynamic>(
      'https://apis.451024.xyz/api/media/search',
      data: {'title': kw, 'page': 1, 'size': 10},
      options: Options(
        headers: {
          'Accept': 'application/json, text/plain, */*',
          'Origin': 'https://video.451024.xyz',
          'Referer': 'https://video.451024.xyz/',
        },
      ),
    );

    final body = _asMap(resp.data);
    final list = body?['data'];
    if (list is! List) return const [];

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final raw in list) {
      final item = _asMap(raw);
      if (item == null) continue;
      final url = (item['link'] ?? '').toString().trim();
      if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
        continue;
      }
      final title = _cleanHtml((item['title'] ?? '').toString());
      if (!_matchesKeyword(title, kw)) continue;
      final pwd = PanSouService.extractPassword(
        url,
        '$title ${(item['content'] ?? '')}',
      );
      final drive = CloudDriveType.fromKey(
        (item['link_type'] ?? '').toString(),
        fallbackUrl: url,
      );
      final dt = DateTime.tryParse((item['created_at'] ?? '').toString());

      out.add(
        PanResource(
          title: title.isEmpty ? url : title,
          url: url,
          driveType: drive,
          password: pwd,
          source: '内置源 · 美体资源',
          publishedAt: dt,
          collectedAt: now,
        ),
      );
    }
    return out;
  }

  /// 5. 海豚搜 (Haitunsou)
  Future<List<PanResource>> _searchHaitunsou(String kw) async {
    final resp = await _dio.get<String>(
      'https://www.haitunsou.com/s/${Uri.encodeComponent(kw)}.html',
      options: Options(
        headers: {
          'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          'Referer': 'https://www.haitunsou.com/',
        },
      ),
    );

    final html = resp.data ?? '';
    if (html.isEmpty) return const [];
    final jsonStr = _extractHaitunEmbeddedJson(html);
    if (jsonStr == null || jsonStr.isEmpty) return const [];

    final decoded = jsonDecode(jsonStr);
    if (decoded is! List) return const [];

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final raw in decoded) {
      final item = _asMap(raw);
      if (item == null) continue;
      final url = (item['url'] ?? '').toString().trim();
      if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
        continue;
      }
      var title = _cleanHtml((item['title'] ?? item['name'] ?? '').toString());
      title = title.replaceFirst(RegExp(r'^资源标题[：:]\s*'), '');
      final descIdx = title.indexOf(RegExp(r'资源描述[：:]'));
      if (descIdx > 0) {
        title = title.substring(0, descIdx).trim();
      }
      if (!_matchesKeyword(title, kw)) continue;
      final code = (item['code'] ?? '').toString().trim();
      final pwd = code.isNotEmpty ? code : PanSouService.extractPassword(url, title);
      final dt = DateTime.tryParse((item['times'] ?? '').toString().trim());

      out.add(
        PanResource(
          title: title.isEmpty ? url : title,
          url: url,
          driveType: CloudDriveType.detectFromUrl(url),
          password: pwd,
          source: '内置源 · 海豚搜',
          publishedAt: dt,
          collectedAt: now,
        ),
      );
    }
    return out;
  }

  /// 6. 公开 Telegram 网页频道预览直连（开启代理时自动补充海量最新资源，无代理时 4 秒静默跳过）
  Future<List<PanResource>> _searchTelegramChannel(String channel, String kw) async {
    final resp = await _dio.get<String>(
      'https://t.me/s/$channel',
      queryParameters: {'q': kw},
      options: Options(
        sendTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 5),
      ),
    );
    final html = resp.data ?? '';
    if (html.isEmpty) return const [];

    final msgBlocks = html.split('tgme_widget_message_text');
    if (msgBlocks.length <= 1) return const [];

    final now = DateTime.now();
    final out = <PanResource>[];
    for (var i = 1; i < msgBlocks.length; i++) {
      final block = msgBlocks[i];
      final endDiv = block.indexOf('</div>');
      final snippet = endDiv > 0 ? block.substring(0, endDiv) : block;
      final plain = _cleanHtml(snippet);
      final firstLine = plain
          .split('\n')
          .map((e) => e.trim())
          .firstWhere((e) => e.isNotEmpty, orElse: () => kw);

      for (final lm in _panLinkRe.allMatches(snippet)) {
        final url = lm.group(0) ?? '';
        if (url.isEmpty) continue;
        final pwd = PanSouService.extractPassword(url, plain);
        out.add(
          PanResource(
            title: firstLine.length > 80 ? firstLine.substring(0, 80) : firstLine,
            url: url,
            driveType: CloudDriveType.detectFromUrl(url),
            password: pwd,
            source: 'TG频道 · $channel',
            collectedAt: now,
          ),
        );
      }
    }
    return out;
  }

  /// 解密小云搜索 (Yunso) 的加密链接
  static String decryptYunsoUrl(String raw) {
    final val = _unescapeHtml(raw).trim();
    if (val.isEmpty) return '';
    if (val.startsWith('http://') || val.startsWith('https://')) {
      return val.replaceAll(RegExp(r'\?$'), '');
    }
    try {
      var padded = val.replaceAll('-', '+').replaceAll('_', '/');
      while (padded.length % 4 != 0) {
        padded += '=';
      }
      final bytes = base64Decode(padded);
      final direct = utf8.decode(bytes, allowMalformed: true).trim();
      if (direct.startsWith('http://') || direct.startsWith('https://')) {
        return direct.replaceAll(RegExp(r'\?$'), '');
      }
      final keyBytes = utf8.encode(_yunsoKey);
      final xored = List<int>.generate(
        bytes.length,
        (i) => bytes[i] ^ keyBytes[i % keyBytes.length],
      );
      return utf8.decode(xored, allowMalformed: true).trim().replaceAll(RegExp(r'\?$'), '');
    } catch (_) {
      return '';
    }
  }

  static String? _extractHaitunEmbeddedJson(String html) {
    const markers = [
      "const list = JSON.parse('",
      "let listItems = JSON.parse('",
    ];
    var start = -1;
    for (final m in markers) {
      final idx = html.indexOf(m);
      if (idx >= 0) {
        start = idx + m.length;
        break;
      }
    }
    if (start < 0) return null;

    final sb = StringBuffer();
    var escaped = false;
    for (var i = start; i < html.length; i++) {
      final ch = html[i];
      if (escaped) {
        escaped = false;
        switch (ch) {
          case 'n':
            sb.write('\n');
          case 'r':
            sb.write('\r');
          case 't':
            sb.write('\t');
          case 'u':
            if (i + 4 < html.length) {
              final hex = int.tryParse(html.substring(i + 1, i + 5), radix: 16);
              if (hex != null) {
                sb.writeCharCode(hex);
                i += 4;
              }
            }
          case 'x':
            if (i + 2 < html.length) {
              final hex = int.tryParse(html.substring(i + 1, i + 3), radix: 16);
              if (hex != null) {
                sb.writeCharCode(hex);
                i += 2;
              }
            }
          default:
            sb.write(ch);
        }
        continue;
      }
      if (ch == r'\') {
        escaped = true;
      } else if (ch == "'") {
        return sb.toString();
      } else {
        sb.write(ch);
      }
    }
    return null;
  }

  static Map<String, dynamic>? _asMap(dynamic data) {
    if (data is Map<String, dynamic>) return data;
    if (data is String && data.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
    }
    return null;
  }

  static bool _matchesKeyword(String text, String keyword) {
    if (text.isEmpty) return false;
    final lower = text.toLowerCase();
    final parts = keyword
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return true;
    for (final p in parts) {
      if (lower.contains(p)) return true;
    }
    return false;
  }

  static String _cleanHtml(String input) {
    if (input.isEmpty) return '';
    return _unescapeHtml(input.replaceAll(_htmlTagRe, ' '))
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .trim();
  }

  static String _unescapeHtml(String input) {
    return input
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ');
  }
}
