import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import 'pansou_service.dart';

class SearchProgressSnapshot {
  const SearchProgressSnapshot({
    required this.items,
    required this.completedSources,
    required this.totalSources,
    required this.isDone,
  });

  final List<PanResource> items;
  final int completedSources;
  final int totalSources;
  final bool isDone;
}

/// 手机端内置全品类多源深挖搜索引擎（无需电脑或任何自建服务器）
class BuiltinSearchService {
  BuiltinSearchService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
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
  static final _punctRe = RegExp(
    r'[\s\p{P}\p{S}：:·\-_《》【】（）()\[\].,，。!！?？/\\|]+',
    unicode: true,
  );
  static final _noiseSuffixRe = RegExp(
    r'(?:全集|未删减版?|完整版|高清|超清|蓝光|原盘|国语|中字|百度云|百度网盘|夸克网盘|阿里云盘|网盘资源|免费下载|下载|资源|合集|整理版)$',
    caseSensitive: false,
  );

  static final _panLinkRe = RegExp(
    r'https?://(?:pan\.quark\.cn/s/[0-9a-zA-Z]+|(?:www\.)?(?:alipan|aliyundrive)\.com/s/[0-9a-zA-Z]+|pan\.baidu\.com/s/[0-9a-zA-Z_\-]+(?:\?pwd=[0-9a-zA-Z]+)?|drive\.uc\.cn/s/[0-9a-zA-Z]+|pan\.xunlei\.com/s/[0-9a-zA-Z_\-]+(?:\?pwd=[0-9a-zA-Z]+)?|(?:115|115cdn)\.com/s/[0-9a-zA-Z]+|(?:www\.)?(?:123pan|123684|123865|123912)\.com/s/[0-9a-zA-Z\-]+|cloud\.189\.cn/t/[0-9a-zA-Z]+)|magnet:\?xt=urn:btih:[0-9a-zA-Z]{32,40}',
    caseSensitive: false,
  );

  /// 跨品类实测高产 Top 24 公开 TG 频道（涵盖学习资料、软件游戏、电子书、无损音乐、短剧、4K影视、全网盘综合）
  static const _tgChannels = [
    'xuexiziliaobaibaoku', // 学习资料/课程/考研
    'youxigs', // PC游戏/软件
    'rjyxfx', // 软件工具分享
    'tgbokee', // 电子书/社科图书
    'BooksRealm', // 图书小说
    'FLMdongtianfudi', // 无损音乐/专辑
    'shareAliyun', // 综合高产
    'gotopan', // 综合全网盘
    'wpan8', // 综合高产
    'kuyupan', // 夸克/综合
    'WFYSFX03', // 影视综合
    'yydf_hzl', // 综合资源
    'yunpanx', // 云盘综合
    'gokuapan', // 夸克高产
    'Q66Share', // 综合分享
    'baicaoZY', // 百草综合
    'QukanMovie', // 影视动漫
    'yp123pan', // 123云盘
    'Lsp115', // 115网盘
    'kduanju', // 热门短剧
    'WPpindao', // 网盘频道
    'Quark_Movies', // 夸克影视
    'Aliyun_4K_Movies', // 阿里4K
    'Baidu_netdisk', // 百度网盘
  ];

  /// 流式渐进搜索：边搜边推送已聚合去重的结果，既秒出首屏又能深挖全网冷门资源
  Stream<SearchProgressSnapshot> searchStream(
    String keyword, {
    CloudDriveType? filterDrive,
    bool includeTelegram = true,
  }) {
    final controller = StreamController<SearchProgressSnapshot>();
    final kw = keyword.trim();
    if (kw.isEmpty) {
      controller.add(
        const SearchProgressSnapshot(
          items: [],
          completedSources: 0,
          totalSources: 0,
          isDone: true,
        ),
      );
      controller.close();
      return controller.stream;
    }

    final jobs = <Future<List<PanResource>> Function()>[
      // 1. 影盘社深挖 1~4 页（最高 120 条）
      for (var p = 1; p <= 4; p++) () => _searchMelost(kw, page: p),
      // 2. 小云搜索深挖 1~3 页（软件/电子书/有声书/音乐/课程极强，最高 75 条）
      for (var p = 1; p <= 3; p++) () => _searchYunso(kw, page: p),
      // 3. 爱看公开聚合（最高 80 条）
      () => _searchIkanTv(kw),
      // 4. 影搜直连解密源（最高 25 条）
      () => _searchYingso(kw),
      // 5. 小鱼资源站深挖 1~2 页
      for (var p = 1; p <= 2; p++) () => _searchXiaoyu(kw, page: p),
      // 6. 爱盼多网盘详情聚合源
      () => _searchAipan(kw),
      // 7. 美体资源 1~2 页
      for (var p = 1; p <= 2; p++) () => _searchMeitizy(kw, page: p),
      // 8. 海豚搜内嵌源
      () => _searchHaitunsou(kw),
      // 9. MacCMS 4K 网盘源（虎斑 + 木偶）
      () => _searchMacCmsSite('虎斑资源', 'http://xhban.xyz:20720', kw),
      () => _searchMacCmsSite('木偶资源', 'https://www.muoua.top', kw),
      // 10. 新增 4 大免验证高产网盘论坛/资源站（BT之家1楼 / 剧透社 / 电影驿站 / KKV）
      () => _searchLou1(kw),
      () => _searchJutoushe(kw),
      () => _searchDyyjpro(kw),
      () => _searchKkv(kw),
      // 11. Nyaa 动漫/音乐/综合磁力源
      () => _searchNyaa(kw),
      // 12. 各大内容平台免登录直连搜索（B站视频 / GitHub开源 / 豆瓣影音）
      () => _searchBilibili(kw),
      () => _searchGithub(kw),
      () => _searchDouban(kw),
      // 13. 24 个全品类公开 TG 频道并发源
      if (includeTelegram)
        for (final ch in _tgChannels) () => _searchTelegramChannel(ch, kw),
    ];

    () async {
      final total = jobs.length;
      var completed = 0;
      final seen = <String>{};
      final merged = <PanResource>[];

      // 有界并发池（同时最多 10 个请求在飞，防止手机瞬时并发过高导致丢包超时）
      const concurrency = 10;
      var nextIndex = 0;

      Future<void> worker() async {
        while (true) {
          if (controller.isClosed) return;
          final idx = nextIndex++;
          if (idx >= total) return;

          List<PanResource> batch = const [];
          try {
            batch = await jobs[idx]();
          } catch (_) {
            batch = const [];
          }

          var added = false;
          for (final item in batch) {
            final norm = item.normalizedUrl;
            if (norm.isEmpty || !seen.add(norm)) continue;
            if (filterDrive != null && item.driveType != filterDrive) continue;
            merged.add(item);
            added = true;
          }

          completed++;
          if (added) {
            _sortResources(merged, kw);
          }

          if (!controller.isClosed && (added || completed == total)) {
            controller.add(
              SearchProgressSnapshot(
                items: List<PanResource>.unmodifiable(merged),
                completedSources: completed,
                totalSources: total,
                isDone: completed == total,
              ),
            );
          }
        }
      }

      await Future.wait(
        List.generate(min(concurrency, total), (_) => worker()),
      );

      if (!controller.isClosed) {
        await controller.close();
      }
    }();

    return controller.stream;
  }

  /// 一次性等待全部结果返回（供批量调用与测试使用）
  Future<List<PanResource>> searchAll(
    String keyword, {
    CloudDriveType? filterDrive,
    bool includeTelegram = true,
  }) async {
    List<PanResource> last = const [];
    await for (final snap in searchStream(
      keyword,
      filterDrive: filterDrive,
      includeTelegram: includeTelegram,
    )) {
      last = snap.items;
    }
    return last;
  }

  static void _sortResources(List<PanResource> list, String kw) {
    final cleanKw = kw.toLowerCase().replaceAll(_punctRe, '');
    list.sort((a, b) {
      // 1. 标题精确包含完整无标点关键词的排最前
      final aExact = cleanKw.isNotEmpty &&
              a.title.toLowerCase().replaceAll(_punctRe, '').contains(cleanKw)
          ? 0
          : 1;
      final bExact = cleanKw.isNotEmpty &&
              b.title.toLowerCase().replaceAll(_punctRe, '').contains(cleanKw)
          ? 0
          : 1;
      if (aExact != bExact) return aExact.compareTo(bExact);

      // 2. 支持一键转存的主流网盘（夸克/阿里/百度）优先
      final aPrio = a.driveType.supportsDirectTransfer ? 0 : 1;
      final bPrio = b.driveType.supportsDirectTransfer ? 0 : 1;
      if (aPrio != bPrio) return aPrio.compareTo(bPrio);

      // 3. 发布时间越新越靠前
      final aTime = a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bTime = b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bTime.compareTo(aTime);
    });
  }

  // ==================== 各直连数据源实现 ====================

  /// 1. 影盘社 (Melost) — 1~4 页深挖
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
      final url = _cleanShareUrl((item['link'] ?? '').toString());
      if (url.isEmpty) continue;
      final title = _cleanHtml((item['disk_name'] ?? '').toString());
      final files = _cleanHtml((item['files'] ?? '').toString());
      if (!smartMatchesKeyword('$title $files', kw)) continue;
      final rawPwd = (item['disk_pass'] ?? '').toString().trim();
      final pwd = rawPwd.isNotEmpty
          ? rawPwd
          : PanSouService.extractPassword(url, '$title $files');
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

  /// 2. 小云搜索 (Yunso) — 全品类软件/电子书/有声书/音乐/课程大源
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
      data: '',
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        headers: {
          'Accept': 'application/json, text/plain, */*',
          'Origin': 'https://www.yunso.net',
          'Referer':
              'https://www.yunso.net/index/user/s?wd=${Uri.encodeQueryComponent(kw)}',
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
      final url = _cleanShareUrl(decryptYunsoUrl(encUrl));
      if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
        continue;
      }
      if (!smartMatchesKeyword(rawTitle, kw)) continue;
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

  /// 3. 爱看公开聚合源 (IkanTV)
  Future<List<PanResource>> _searchIkanTv(String kw) async {
    final resp = await _dio.get<dynamic>(
      'https://api.naspt.vip/api/open/pansou/search',
      queryParameters: {'kw': kw, 'limit': 80},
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
        final url = _cleanShareUrl((link['url'] ?? '').toString());
        if (url.isEmpty) continue;
        final workTitle = _cleanHtml((link['work_title'] ?? '').toString());
        final title = workTitle.isNotEmpty
            ? workTitle
            : (baseTitle.isNotEmpty ? baseTitle : content);
        if (!smartMatchesKeyword('$title $content', kw)) continue;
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

  /// 4. 影搜 (Yingso) — UTF-16 XOR 接口直连
  Future<List<PanResource>> _searchYingso(String kw) async {
    const apiBase = 'https://ysapi.yingso.fun';
    const headers = {
      'Accept': 'application/json, text/plain, */*',
      'Origin': 'https://yingso.fun',
      'Referer': 'https://yingso.fun/',
    };

    Map<String, dynamic>? cfg;
    for (final cand in const [
      ('/test1', '672134612'),
      ('/test', '12345678'),
    ]) {
      try {
        final r = await _dio.get<dynamic>(
          '$apiBase${cand.$1}',
          options: Options(headers: headers),
        );
        final map = _asMap(r.data);
        final enc = (map?['data'] ?? '').toString();
        if (map?['code'] == 200 && enc.isNotEmpty) {
          final decoded = _asMap(xorUtf16(enc, cand.$2));
          if (decoded != null && (decoded['url_version'] ?? '').toString().isNotEmpty) {
            cfg = decoded;
            break;
          }
        }
      } catch (_) {}
    }
    if (cfg == null) return const [];

    final ver = cfg['url_version'].toString();
    final userId = (cfg['user_id'] ?? '').toString();
    final start = (cfg['start'] as num?)?.toInt() ?? 0;
    final end = (cfg['end'] as num?)?.toInt() ?? 0;
    if (ver.isEmpty || userId.isEmpty || end <= start || end > 24) return const [];

    Map<String, String> encryptPayload(Map<String, dynamic> payload) {
      const alphabet = '0123456789abcdefghijklmnopqrstuvwxyz';
      final rnd = Random.secure();
      final no = List.generate(24, (_) => alphabet[rnd.nextInt(alphabet.length)]).join();
      final jsonStr = jsonEncode(payload);
      return {
        'no': no,
        'info': xorUtf16(jsonStr, no.substring(start, end)),
      };
    }

    final sResp = await _dio.post<dynamic>(
      '$apiBase/${Uri.encodeComponent(ver)}/search',
      data: encryptPayload({
        'pageSize': 25,
        'pageNum': 1,
        'title': kw,
        'root': 0,
        'cat': 'all',
        'userId': userId,
      }),
      options: Options(headers: headers),
    );
    final sBody = _asMap(sResp.data);
    final sList = sBody?['data'];
    if (sBody?['code'] != 200 || sList is! List || sList.isEmpty) return const [];

    final candidates = sList.take(20).map(_asMap).whereType<Map<String, dynamic>>().toList();
    final now = DateTime.now();

    Future<PanResource?> resolveOne(Map<String, dynamic> item) async {
      final id = (item['id'] as num?)?.toInt();
      final root = (item['root'] as num?)?.toInt() ?? 0;
      final title = _cleanHtml((item['title'] ?? '').toString());
      if (id == null || !smartMatchesKeyword(title, kw)) return null;

      for (final kp in const ['/getKey670I23762183', '/getKey']) {
        try {
          final kResp = await _dio.post<dynamic>(
            '$apiBase/${Uri.encodeComponent(ver)}$kp',
            data: encryptPayload({'id': id, 'userId': userId}),
            options: Options(headers: headers),
          );
          final kMap = _asMap(kResp.data);
          final rawKey = (kMap?['data'] ?? '').toString().trim();
          if (kMap?['code'] == 200 && rawKey.isNotEmpty) {
            final prefix = switch (root) {
              1 => 'https://www.aliyundrive.com/s/',
              2 => 'https://pan.quark.cn/s/',
              3 => 'https://pan.xunlei.com/s/',
              4 => 'https://pan.baidu.com/s/',
              5 => 'https://drive.uc.cn/s/',
              _ => '',
            };
            if (prefix.isEmpty && !rawKey.startsWith('http')) return null;
            final fullUrl = _cleanShareUrl(
              rawKey.startsWith('http')
                  ? rawKey
                  : '$prefix${rawKey.replaceFirst(RegExp(r'^/+'), '')}',
            );
            return PanResource(
              title: title.isEmpty ? fullUrl : title,
              url: fullUrl,
              driveType: CloudDriveType.detectFromUrl(fullUrl),
              password: PanSouService.extractPassword(fullUrl, title),
              source: '内置源 · 影搜',
              collectedAt: now,
            );
          }
        } catch (_) {}
      }
      return null;
    }

    final resolved = await Future.wait(candidates.map(resolveOne));
    return resolved.whereType<PanResource>().toList();
  }

  /// 5. 小鱼资源站 (Xiaoyu) — 页面直接内嵌 Base64 直链
  Future<List<PanResource>> _searchXiaoyu(String kw, {int page = 1}) async {
    final resp = await _dio.get<String>(
      'https://xykmovie.com/s/$page/${Uri.encodeComponent(kw)}',
      options: Options(
        headers: {
          'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          'Referer': 'https://xykmovie.com/',
        },
      ),
    );
    final html = resp.data ?? '';
    if (html.isEmpty) return const [];

    final openRe = RegExp(
      r'<a\b[^>]*class="[^"]*\bopen\b[^"]*"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final dataUrlRe = RegExp(r'\bdata-url="([^"]+)"');
    final dataCodeRe = RegExp(r'\bdata-code="([^"]*)"');

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final m in openRe.allMatches(html)) {
      final tag = m.group(0) ?? '';
      final title = _cleanHtml(m.group(1) ?? '');
      final b64 = dataUrlRe.firstMatch(tag)?.group(1) ?? '';
      if (b64.isEmpty) continue;
      final decodedUrl = _cleanShareUrl(_decodeBase64Url(b64));
      if (decodedUrl.isEmpty || !decodedUrl.startsWith('http')) continue;
      if (!smartMatchesKeyword(title, kw)) continue;
      final rawCode = _cleanHtml(dataCodeRe.firstMatch(tag)?.group(1) ?? '');
      final pwd = rawCode.isNotEmpty
          ? rawCode
          : PanSouService.extractPassword(decodedUrl, title);

      out.add(
        PanResource(
          title: title.isEmpty ? decodedUrl : title,
          url: decodedUrl,
          driveType: CloudDriveType.detectFromUrl(decodedUrl),
          password: pwd,
          source: '内置源 · 小鱼搜',
          collectedAt: now,
        ),
      );
    }
    return out;
  }

  /// 6. 爱盼 (Aipan) — 影视多网盘详情源
  Future<List<PanResource>> _searchAipan(String kw) async {
    const base = 'https://www.aipan.me';
    final resp = await _dio.get<dynamic>(
      '$base/api/movies/search',
      queryParameters: {'q': kw},
      options: Options(headers: {'Referer': '$base/'}),
    );
    final map = _asMap(resp.data);
    final movies = map?['movies'];
    if (movies is! List || movies.isEmpty) return const [];

    final topMovies = movies
        .map(_asMap)
        .whereType<Map<String, dynamic>>()
        .where((m) => (m['id'] ?? '').toString().trim().isNotEmpty)
        .take(6)
        .toList();

    final now = DateTime.now();
    Future<List<PanResource>> fetchDetail(Map<String, dynamic> movie) async {
      final id = movie['id'].toString().trim();
      final dResp = await _dio.get<dynamic>(
        '$base/api/movies/detail/${Uri.encodeComponent(id)}',
        options: Options(headers: {'Referer': '$base/movie/$id'}),
      );
      final detail = _asMap(dResp.data);
      if (detail == null) return const [];
      final baseTitle = _cleanHtml((detail['title'] ?? movie['title'] ?? '').toString());
      if (!smartMatchesKeyword(baseTitle, kw)) return const [];

      final items = <PanResource>[];
      void collectFromList(dynamic rawList, String titleField) {
        if (rawList is! List) return;
        for (final entry in rawList) {
          final em = _asMap(entry);
          if (em == null) continue;
          final rawUrl = _cleanShareUrl((em['url'] ?? '').toString());
          if (rawUrl.isEmpty) continue;
          if (!rawUrl.startsWith('http') && !rawUrl.startsWith('magnet:')) continue;
          final sub = _cleanHtml((em[titleField] ?? '').toString());
          final fullTitle = sub.isNotEmpty && sub != baseTitle
              ? '$baseTitle · $sub'
              : baseTitle;
          items.add(
            PanResource(
              title: fullTitle.isEmpty ? rawUrl : fullTitle,
              url: rawUrl,
              driveType: CloudDriveType.fromKey(
                (em['kind'] ?? '').toString(),
                fallbackUrl: rawUrl,
              ),
              password: PanSouService.extractPassword(rawUrl, '$fullTitle $rawUrl'),
              source: '内置源 · 爱盼',
              collectedAt: now,
            ),
          );
        }
      }

      collectFromList(detail['panLinks'], 'title');
      collectFromList(detail['resources'], 'name');
      return items;
    }

    final lists = await Future.wait(topMovies.map(fetchDetail));
    return lists.expand((e) => e).toList();
  }

  /// 7. 美体资源 (Meitizy)
  Future<List<PanResource>> _searchMeitizy(String kw, {int page = 1}) async {
    final resp = await _dio.post<dynamic>(
      'https://apis.451024.xyz/api/media/search',
      data: {'title': kw, 'page': page, 'size': 10},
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
      final url = _cleanShareUrl((item['link'] ?? '').toString());
      if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
        continue;
      }
      final title = _cleanHtml((item['title'] ?? '').toString());
      if (!smartMatchesKeyword(title, kw)) continue;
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

  /// 8. 海豚搜 (Haitunsou)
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
      final url = _cleanShareUrl((item['url'] ?? '').toString());
      if (url.isEmpty || (!url.startsWith('http://') && !url.startsWith('https://'))) {
        continue;
      }
      var title = _cleanHtml((item['title'] ?? item['name'] ?? '').toString());
      title = title.replaceFirst(RegExp(r'^资源标题[：:]\s*'), '');
      final descIdx = title.indexOf(RegExp(r'资源描述[：:]'));
      if (descIdx > 0) {
        title = title.substring(0, descIdx).trim();
      }
      if (!smartMatchesKeyword(title, kw)) continue;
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

  /// 9. MacCMS 玩偶系 4K 网盘站通用抓取（虎斑 / 木偶）
  Future<List<PanResource>> _searchMacCmsSite(
    String siteName,
    String baseUrl,
    String kw,
  ) async {
    final resp = await _dio.get<String>(
      '$baseUrl/index.php/vod/search/wd/${Uri.encodeComponent(kw)}.html',
      options: Options(headers: {'Referer': '$baseUrl/'}),
    );
    final html = resp.data ?? '';
    if (html.isEmpty) return const [];

    final itemRe = RegExp(
      r'<a\b[^>]*href="([^"]*/vod/detail/id/\d+\.html)"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final detailTargets = <({String path, String title})>[];
    final seenPaths = <String>{};
    for (final m in itemRe.allMatches(html)) {
      final path = (m.group(1) ?? '').trim();
      final title = _cleanHtml(m.group(2) ?? '');
      if (path.isEmpty || title.isEmpty || title == '查看详情') continue;
      if (!smartMatchesKeyword(title, kw)) continue;
      if (seenPaths.add(path)) {
        detailTargets.add((path: path, title: title));
        if (detailTargets.length >= 5) break;
      }
    }
    if (detailTargets.isEmpty) return const [];

    final now = DateTime.now();
    Future<List<PanResource>> fetchDetail(({String path, String title}) target) async {
      final fullDetailUrl =
          target.path.startsWith('http') ? target.path : '$baseUrl${target.path}';
      final dResp = await _dio.get<String>(
        fullDetailUrl,
        options: Options(headers: {'Referer': '$baseUrl/'}),
      );
      final dHtml = dResp.data ?? '';
      if (dHtml.isEmpty) return const [];

      final found = <PanResource>[];
      for (final lm in _panLinkRe.allMatches(dHtml)) {
        final link = _cleanShareUrl(lm.group(0) ?? '');
        if (link.isEmpty) continue;
        found.add(
          PanResource(
            title: target.title,
            url: link,
            driveType: CloudDriveType.detectFromUrl(link),
            password: PanSouService.extractPassword(link, link),
            source: '内置源 · $siteName',
            collectedAt: now,
          ),
        );
      }
      return found;
    }

    final batches = await Future.wait(detailTargets.map(fetchDetail));
    return batches.expand((e) => e).toList();
  }

  /// 10a. BT之家 1楼 (lou1) — 老牌 4K/蓝光/剧集神站 JSON API + 详情提取
  Future<List<PanResource>> _searchLou1(String kw) async {
    const base = 'http://www.1lou.me';
    final resp = await _dio.get<dynamic>(
      '$base/search/api/search.php',
      queryParameters: {'q': kw, 'page': '1', 'page_size': '8'},
      options: Options(headers: {'Referer': '$base/'}),
    );
    final body = _asMap(resp.data);
    if (body == null || body['ok'] != true) return const [];
    final data = _asMap(body['data']);
    final hits = data?['hits'];
    if (hits is! List || hits.isEmpty) return const [];

    final targets = hits
        .map(_asMap)
        .whereType<Map<String, dynamic>>()
        .take(6)
        .toList();

    final now = DateTime.now();
    Future<List<PanResource>> fetchThread(Map<String, dynamic> hit) async {
      final title = _cleanHtml((hit['subject'] ?? '').toString());
      final rawPath = (hit['thread_url'] ?? '').toString().trim();
      if (title.isEmpty || rawPath.isEmpty) return const [];
      if (!smartMatchesKeyword(title, kw)) return const [];
      final fullUrl = rawPath.startsWith('http')
          ? rawPath
          : '$base/${rawPath.replaceFirst(RegExp(r'^/+'), '')}';
      final dResp = await _dio.get<String>(
        fullUrl,
        options: Options(headers: {'Referer': '$base/'}),
      );
      final html = dResp.data ?? '';
      if (html.isEmpty) return const [];
      return _extractPanLinksFromDetailHtml(
        html,
        title: title,
        sourceName: '内置源 · BT之家1楼',
        now: now,
      );
    }

    final batches = await Future.wait(targets.map(fetchThread));
    return batches.expand((e) => e).toList();
  }

  /// 10b. 剧透社 (jutoushe)
  Future<List<PanResource>> _searchJutoushe(String kw) async {
    const base = 'https://1.star2.cn';
    final resp = await _dio.get<String>(
      '$base/search/',
      queryParameters: {'keyword': kw},
      options: Options(headers: {'Referer': '$base/'}),
    );
    final html = resp.data ?? '';
    if (html.isEmpty) return const [];

    final linkRe = RegExp(
      r'<a\b[^>]*class="[^"]*\bmain\b[^"]*"[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final targets = <({String url, String title})>[];
    for (final m in linkRe.allMatches(html)) {
      final path = (m.group(1) ?? '').trim();
      final title = _cleanHtml(m.group(2) ?? '');
      if (path.isEmpty || title.isEmpty || !smartMatchesKeyword(title, kw)) continue;
      targets.add((
        url: path.startsWith('http') ? path : '$base$path',
        title: title,
      ));
      if (targets.length >= 6) break;
    }
    if (targets.isEmpty) return const [];

    final now = DateTime.now();
    final batches = await Future.wait(
      targets.map((t) async {
        final dResp = await _dio.get<String>(
          t.url,
          options: Options(headers: {'Referer': '$base/'}),
        );
        return _extractPanLinksFromDetailHtml(
          dResp.data ?? '',
          title: t.title,
          sourceName: '内置源 · 剧透社',
          now: now,
        );
      }),
    );
    return batches.expand((e) => e).toList();
  }

  /// 10c. 电影驿站 (dyyjpro)
  Future<List<PanResource>> _searchDyyjpro(String kw) async {
    const base = 'https://dyyjpro.com';
    final resp = await _dio.get<String>(
      '$base/',
      queryParameters: {'cat': '', 's': kw},
      options: Options(headers: {'Referer': '$base/'}),
    );
    final html = resp.data ?? '';
    if (html.isEmpty) return const [];

    final postRe = RegExp(
      r'<a\b[^>]*href="(https?://dyyjpro\.com/\d+\.html?)"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final targets = <({String url, String title})>[];
    final seen = <String>{};
    for (final m in postRe.allMatches(html)) {
      final url = (m.group(1) ?? '').trim();
      final title = _cleanHtml(m.group(2) ?? '');
      if (url.isEmpty || title.length < 2 || !seen.add(url)) continue;
      if (!smartMatchesKeyword(title, kw)) continue;
      targets.add((url: url, title: title));
      if (targets.length >= 5) break;
    }
    if (targets.isEmpty) return const [];

    final now = DateTime.now();
    final batches = await Future.wait(
      targets.map((t) async {
        final dResp = await _dio.get<String>(
          t.url,
          options: Options(headers: {'Referer': '$base/'}),
        );
        return _extractPanLinksFromDetailHtml(
          dResp.data ?? '',
          title: t.title,
          sourceName: '内置源 · 电影驿站',
          now: now,
        );
      }),
    );
    return batches.expand((e) => e).toList();
  }

  /// 10d. KKV 网盘站
  Future<List<PanResource>> _searchKkv(String kw) async {
    const base = 'http://kkv.q-23.cn';
    final resp = await _dio.get<String>(
      '$base/',
      queryParameters: {'s': kw},
      options: Options(headers: {'Referer': '$base/'}),
    );
    final html = resp.data ?? '';
    if (html.isEmpty) return const [];

    final postRe = RegExp(
      r'<h2\b[^>]*class="[^"]*entry-title[^"]*"[^>]*>[\s\S]*?<a\b[^>]*href="([^"]+)"[^>]*>([\s\S]*?)</a>',
      caseSensitive: false,
    );
    final targets = <({String url, String title})>[];
    for (final m in postRe.allMatches(html)) {
      final url = (m.group(1) ?? '').trim();
      final title = _cleanHtml(m.group(2) ?? '');
      if (url.isEmpty || title.isEmpty || !smartMatchesKeyword(title, kw)) continue;
      targets.add((url: url, title: title));
      if (targets.length >= 5) break;
    }
    if (targets.isEmpty) return const [];

    final now = DateTime.now();
    final batches = await Future.wait(
      targets.map((t) async {
        final dResp = await _dio.get<String>(
          t.url,
          options: Options(headers: {'Referer': '$base/'}),
        );
        return _extractPanLinksFromDetailHtml(
          dResp.data ?? '',
          title: t.title,
          sourceName: '内置源 · KKV',
          now: now,
        );
      }),
    );
    return batches.expand((e) => e).toList();
  }

  List<PanResource> _extractPanLinksFromDetailHtml(
    String html, {
    required String title,
    required String sourceName,
    required DateTime now,
  }) {
    if (html.isEmpty) return const [];
    final plain = _cleanHtml(html);
    final found = <PanResource>[];
    final seen = <String>{};
    for (final lm in _panLinkRe.allMatches(html)) {
      final link = _cleanShareUrl(lm.group(0) ?? '');
      if (link.isEmpty || !seen.add(link)) continue;
      // 尽量从链接附近 120 字符提取对应的访问码
      final start = max(0, lm.start - 40);
      final end = min(html.length, lm.end + 120);
      final nearby = _cleanHtml(html.substring(start, end));
      var pwd = PanSouService.extractPassword(link, nearby);
      if (pwd.isEmpty) {
        pwd = PanSouService.extractPassword(link, plain);
      }
      found.add(
        PanResource(
          title: title,
          url: link,
          driveType: CloudDriveType.detectFromUrl(link),
          password: pwd,
          source: sourceName,
          collectedAt: now,
        ),
      );
    }
    return found;
  }

  /// 12a. 哔哩哔哩 (B站) 公开视频搜索直连
  Future<List<PanResource>> _searchBilibili(String kw) async {
    final resp = await _dio.get<dynamic>(
      'https://api.bilibili.com/x/web-interface/wbi/search/type',
      queryParameters: {
        'search_type': 'video',
        'keyword': kw,
        'page': '1',
        'page_size': '10',
      },
      options: Options(
        headers: {
          'Referer': 'https://m.bilibili.com/',
          'User-Agent':
              'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1',
        },
      ),
    );
    final body = _asMap(resp.data);
    if (body == null || body['code'] != 0) return const [];
    final data = _asMap(body['data']);
    final list = data?['result'];
    if (list is! List) return const [];

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final raw in list) {
      final item = _asMap(raw);
      if (item == null) continue;
      final bvid = (item['bvid'] ?? '').toString().trim();
      final rawTitle = _cleanHtml((item['title'] ?? '').toString());
      if (bvid.isEmpty || rawTitle.isEmpty) continue;
      final author = (item['author'] ?? '').toString().trim();
      final duration = (item['duration'] ?? '').toString().trim();
      final pubSec = (item['pubdate'] as num?)?.toInt();
      final dt = pubSec != null
          ? DateTime.fromMillisecondsSinceEpoch(pubSec * 1000)
          : null;
      final metaParts = <String>[
        if (author.isNotEmpty) 'UP:$author',
        if (duration.isNotEmpty) duration,
      ];

      out.add(
        PanResource(
          title: rawTitle,
          url: 'https://m.bilibili.com/video/$bvid',
          driveType: CloudDriveType.bilibili,
          source: metaParts.isEmpty ? 'B站直链' : 'B站 · ${metaParts.join(' · ')}',
          publishedAt: dt,
          collectedAt: now,
        ),
      );
    }
    return out;
  }

  /// 12b. GitHub 开源仓库搜索直连（软件 / 教程 / 资料库神器）
  Future<List<PanResource>> _searchGithub(String kw) async {
    final resp = await _dio.get<dynamic>(
      'https://api.github.com/search/repositories',
      queryParameters: {
        'q': kw,
        'sort': 'stars',
        'per_page': '8',
      },
      options: Options(
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'PanCollector/1.2 (iOS)',
        },
      ),
    );
    final body = _asMap(resp.data);
    final items = body?['items'];
    if (items is! List) return const [];

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final raw in items) {
      final item = _asMap(raw);
      if (item == null) continue;
      final fullName = (item['full_name'] ?? '').toString().trim();
      final htmlUrl = (item['html_url'] ?? '').toString().trim();
      if (fullName.isEmpty || htmlUrl.isEmpty) continue;
      final desc = (item['description'] ?? '').toString().trim();
      final stars = (item['stargazers_count'] as num?)?.toInt() ?? 0;
      final updated = DateTime.tryParse((item['updated_at'] ?? '').toString());
      final title = desc.isNotEmpty ? '$fullName — $desc' : fullName;

      out.add(
        PanResource(
          title: title,
          url: htmlUrl,
          driveType: CloudDriveType.github,
          source: 'GitHub · ★ $stars',
          publishedAt: updated,
          collectedAt: now,
        ),
      );
    }
    return out;
  }

  /// 12c. 豆瓣影音条目搜索直连
  Future<List<PanResource>> _searchDouban(String kw) async {
    final resp = await _dio.get<dynamic>(
      'https://movie.douban.com/j/subject_suggest',
      queryParameters: {'q': kw},
      options: Options(
        headers: {
          'Referer': 'https://movie.douban.com/',
          'User-Agent':
              'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1',
        },
      ),
    );
    final list = resp.data;
    if (list is! List) return const [];

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final raw in list.take(6)) {
      final item = _asMap(raw);
      if (item == null) continue;
      final title = (item['title'] ?? '').toString().trim();
      final url = (item['url'] ?? '').toString().trim();
      if (title.isEmpty || url.isEmpty) continue;
      final year = (item['year'] ?? '').toString().trim();
      final sub = (item['sub_title'] ?? '').toString().trim();
      final display = year.isNotEmpty ? '$title ($year)' : title;

      out.add(
        PanResource(
          title: sub.isNotEmpty && sub != title ? '$display · $sub' : display,
          url: url,
          driveType: CloudDriveType.douban,
          source: '豆瓣影音',
          collectedAt: now,
        ),
      );
    }
    return out;
  }

  /// 11. Nyaa 动漫/音乐/综合磁力源
  Future<List<PanResource>> _searchNyaa(String kw) async {
    final resp = await _dio.get<String>(
      'https://nyaa.si/',
      queryParameters: {'f': '0', 'c': '0_0', 'q': kw},
      options: Options(
        sendTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 8),
        headers: {'Referer': 'https://nyaa.si/'},
      ),
    );
    final html = resp.data ?? '';
    if (html.isEmpty) return const [];

    final rowRe = RegExp(r'<tr\b[^>]*>([\s\S]*?)</tr>', caseSensitive: false);
    final titleRe = RegExp(
      r'<a\b[^>]*href="/view/\d+"[^>]*title="([^"]+)"',
      caseSensitive: false,
    );
    final magnetRe = RegExp(r'href="(magnet:\?xt=urn:btih:[^"]+)"', caseSensitive: false);

    final now = DateTime.now();
    final out = <PanResource>[];
    for (final rm in rowRe.allMatches(html)) {
      final row = rm.group(1) ?? '';
      final title = _unescapeHtml(titleRe.firstMatch(row)?.group(1) ?? '').trim();
      final magnet = _unescapeHtml(magnetRe.firstMatch(row)?.group(1) ?? '').trim();
      if (title.isEmpty || magnet.isEmpty) continue;
      if (!smartMatchesKeyword(title, kw)) continue;
      out.add(
        PanResource(
          title: title,
          url: magnet,
          driveType: CloudDriveType.magnet,
          source: '内置源 · Nyaa磁力',
          collectedAt: now,
        ),
      );
      if (out.length >= 35) break;
    }
    return out;
  }

  /// 11. 公开 Telegram 频道直连搜索
  Future<List<PanResource>> _searchTelegramChannel(String channel, String kw) async {
    final resp = await _dio.get<String>(
      'https://t.me/s/$channel',
      queryParameters: {'q': kw},
      options: Options(
        sendTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 8),
      ),
    );
    final html = resp.data ?? '';
    if (html.isEmpty) return const [];
    return parseTelegramHtml(html, channel: channel, fallbackKeyword: kw);
  }

  /// 解析 Telegram 网页频道预览 HTML，严格跳过属性尾并清洗多余前缀
  static List<PanResource> parseTelegramHtml(
    String html, {
    required String channel,
    required String fallbackKeyword,
  }) {
    final msgBlocks = html.split('tgme_widget_message_text');
    if (msgBlocks.length <= 1) return const [];

    final now = DateTime.now();
    final out = <PanResource>[];
    for (var i = 1; i < msgBlocks.length; i++) {
      final block = msgBlocks[i];
      // 跳过 class="tgme_widget_message_text js-message_text" dir="auto"> 这一段起始标签尾
      final gtIdx = block.indexOf('>');
      if (gtIdx < 0 || gtIdx + 1 >= block.length) continue;
      final afterOpenTag = block.substring(gtIdx + 1);
      final endDiv = afterOpenTag.indexOf('</div>');
      final snippet = endDiv > 0 ? afterOpenTag.substring(0, endDiv) : afterOpenTag;

      final plain = _cleanHtml(
        snippet.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n'),
      );
      var firstLine = plain
          .split('\n')
          .map((e) => e.trim())
          .firstWhere(
            (e) => e.isNotEmpty && !e.startsWith('http'),
            orElse: () => fallbackKeyword,
          );
      // 清洗常见模板前缀（如 "名称：" / "标题：" / 残余属性片段）
      firstLine = firstLine
          .replaceFirst(RegExp(r'^[^>]*dir="auto"\s*>\s*'), '')
          .replaceFirst(RegExp(r'^(?:资源名称|名称|片名|标题)[：:\s]+'), '')
          .trim();
      if (firstLine.isEmpty) firstLine = fallbackKeyword;

      for (final lm in _panLinkRe.allMatches(snippet)) {
        final url = _cleanShareUrl(lm.group(0) ?? '');
        if (url.isEmpty) continue;
        final pwd = PanSouService.extractPassword(url, plain);
        out.add(
          PanResource(
            title: firstLine.length > 90 ? firstLine.substring(0, 90) : firstLine,
            url: url,
            driveType: CloudDriveType.detectFromUrl(url),
            password: pwd,
            source: 'TG · $channel',
            collectedAt: now,
          ),
        );
      }
    }
    return out;
  }

  // ==================== 工具与智能匹配算法 ====================

  /// 智能宽松关键词匹配：忽略标点空格差异、自动剥离“全集/高清/网盘”等后缀噪音词，杜绝误杀
  static bool smartMatchesKeyword(String text, String keyword) {
    final rawText = text.trim();
    final rawKw = keyword.trim();
    if (rawText.isEmpty) return false;
    if (rawKw.isEmpty) return true;

    final lowerText = rawText.toLowerCase();
    final normText = lowerText.replaceAll(_punctRe, '');

    // 1. 按空白分词，全部 token 命中或核心去噪词命中即通过
    final tokens = rawKw
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll(_noiseSuffixRe, '').replaceAll(_punctRe, ''))
        .where((t) => t.isNotEmpty)
        .toList();

    if (tokens.isEmpty) return true;

    // 只要任一有效核心词（长度>=2）在无标点文本中命中即保留
    var matchedCount = 0;
    for (final tk in tokens) {
      if (normText.contains(tk)) {
        matchedCount++;
      }
    }
    if (matchedCount == tokens.length) return true;
    if (tokens.length > 1 && matchedCount >= (tokens.length / 2).ceil()) return true;

    // 2. 处理像 "黑神话悟空" / "庆余年第二季" 这类连写长词：首尾核心双字/三字命中也放行
    final mergedKw = tokens.join();
    if (mergedKw.length >= 4) {
      final head = mergedKw.substring(0, 2);
      final tail = mergedKw.substring(mergedKw.length - 2);
      if (normText.contains(head) && normText.contains(tail)) {
        return true;
      }
    }

    return false;
  }

  /// UTF-16 code unit 异或编解码（用于 Yingso 接口协议）
  static String xorUtf16(String input, String key) {
    if (key.isEmpty) return '';
    final inUnits = input.codeUnits;
    final keyUnits = key.codeUnits;
    final outUnits = List<int>.generate(
      inUnits.length,
      (i) => inUnits[i] ^ keyUnits[i % keyUnits.length],
    );
    return String.fromCharCodes(outUnits);
  }

  /// 解密小云搜索 (Yunso) 的加密链接并清理尾部冗余符号
  static String decryptYunsoUrl(String raw) {
    final val = _unescapeHtml(raw).trim();
    if (val.isEmpty) return '';
    if (val.startsWith('http://') || val.startsWith('https://')) {
      return _cleanShareUrl(val);
    }
    try {
      var padded = val.replaceAll('-', '+').replaceAll('_', '/');
      while (padded.length % 4 != 0) {
        padded += '=';
      }
      final bytes = base64Decode(padded);
      final direct = utf8.decode(bytes, allowMalformed: true).trim();
      if (direct.startsWith('http://') || direct.startsWith('https://')) {
        return _cleanShareUrl(direct);
      }
      final keyBytes = utf8.encode(_yunsoKey);
      final xored = List<int>.generate(
        bytes.length,
        (i) => bytes[i] ^ keyBytes[i % keyBytes.length],
      );
      return _cleanShareUrl(utf8.decode(xored, allowMalformed: true));
    } catch (_) {
      return '';
    }
  }

  static String _decodeBase64Url(String raw) {
    try {
      var padded = raw.trim().replaceAll('-', '+').replaceAll('_', '/');
      while (padded.length % 4 != 0) {
        padded += '=';
      }
      var res = utf8.decode(base64Decode(padded), allowMalformed: true).trim();
      if (res.isNotEmpty && !res.contains('://')) {
        res = 'https://${res.replaceFirst(RegExp(r'^/+'), '')}';
      }
      return res;
    } catch (_) {
      return '';
    }
  }

  static String _cleanShareUrl(String raw) {
    var u = _unescapeHtml(raw).trim();
    u = u.replaceAll(RegExp(r'[?&]+$'), '');
    return u;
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
