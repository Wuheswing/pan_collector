import 'package:dio/dio.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import 'builtin_search_service.dart';
import 'settings_service.dart';

class SearchResponse {
  const SearchResponse({
    required this.items,
    required this.total,
    required this.mode,
  });

  final List<PanResource> items;
  final int total;
  final SearchMode mode;
}

class PanSouService {
  PanSouService({Dio? dio, BuiltinSearchService? builtinService})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 25),
                headers: {
                  'Accept': 'application/json',
                  'User-Agent': 'PanCollector/1.1 (iOS)',
                },
              ),
            ),
        _builtin = builtinService ?? BuiltinSearchService(dio: dio);

  final Dio _dio;
  final BuiltinSearchService _builtin;

  /// 测试自定义 PanSou 服务器连通性
  Future<({bool ok, String message})> testConnection(String baseUrl) async {
    final cleaned = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) {
      return (ok: false, message: '请先填写 PanSou 服务地址');
    }
    try {
      final resp = await _dio.get<dynamic>(
        '$cleaned/api/health',
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (resp.statusCode == 200) {
        return (ok: true, message: '连接成功（/api/health 响应正常）');
      }
      final searchResp = await _dio.get<dynamic>(
        '$cleaned/api/search',
        queryParameters: {'kw': 'test', 'res': 'merge'},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (searchResp.statusCode == 200) {
        return (ok: true, message: '连接成功（搜索接口可用）');
      }
      return (ok: false, message: '服务返回状态码 ${searchResp.statusCode}');
    } on DioException catch (e) {
      return (ok: false, message: '无法连接服务器：${e.message ?? e.type.name}');
    } catch (e) {
      return (ok: false, message: '连接异常：$e');
    }
  }

  /// 流式渐进搜索：内置引擎边搜边推送实时快照，自定义服务器一次返回快照
  Stream<SearchProgressSnapshot> searchProgressive({
    required String keyword,
    SearchMode mode = SearchMode.builtin,
    String baseUrl = '',
    CloudDriveType? filterDrive,
    bool includeTelegram = true,
  }) async* {
    final kw = keyword.trim();
    if (kw.isEmpty) {
      yield const SearchProgressSnapshot(
        items: [],
        completedSources: 0,
        totalSources: 0,
        isDone: true,
      );
      return;
    }

    if (mode == SearchMode.builtin) {
      yield* _builtin.searchStream(
        kw,
        filterDrive: filterDrive,
        includeTelegram: includeTelegram,
      );
      return;
    }

    final resp = await search(
      keyword: kw,
      mode: mode,
      baseUrl: baseUrl,
      filterDrive: filterDrive,
      includeTelegram: includeTelegram,
    );
    yield SearchProgressSnapshot(
      items: resp.items,
      completedSources: 1,
      totalSources: 1,
      isDone: true,
    );
  }

  /// 聚合搜索入口：默认使用手机内置多源直连引擎，也可切换自定义 PanSou 服务器
  Future<SearchResponse> search({
    required String keyword,
    SearchMode mode = SearchMode.builtin,
    String baseUrl = '',
    CloudDriveType? filterDrive,
    bool includeTelegram = true,
  }) async {
    final kw = keyword.trim();
    if (kw.isEmpty) {
      return SearchResponse(items: const [], total: 0, mode: mode);
    }

    if (mode == SearchMode.builtin) {
      final items = await _builtin.searchAll(
        kw,
        filterDrive: filterDrive,
        includeTelegram: includeTelegram,
      );
      return SearchResponse(
        items: items,
        total: items.length,
        mode: SearchMode.builtin,
      );
    }

    final cleaned = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (cleaned.isEmpty) {
      throw Exception('当前选择了自定义服务器模式，但尚未填写 PanSou 服务地址');
    }

    final queryParams = <String, dynamic>{
      'kw': kw,
      'res': 'merge',
      if (filterDrive != null) 'cloud_types': filterDrive.key,
    };

    final resp = await _dio.get<dynamic>(
      '$cleaned/api/search',
      queryParameters: queryParams,
    );

    final parsed = parsePanSouPayload(resp.data);
    final filtered = filterDrive == null
        ? parsed
        : parsed.where((e) => e.driveType == filterDrive).toList();

    return SearchResponse(
      items: filtered,
      total: filtered.length,
      mode: SearchMode.pansouServer,
    );
  }

  /// 解析 PanSou 返回的 JSON（同时兼容 merged_by_type 和 results 两种结构）
  static List<PanResource> parsePanSouPayload(dynamic rawData) {
    if (rawData is! Map<String, dynamic>) return const [];

    final data = rawData['data'] is Map<String, dynamic>
        ? rawData['data'] as Map<String, dynamic>
        : rawData;

    final results = <PanResource>[];
    final seenUrls = <String>{};
    final now = DateTime.now();

    void addItem(Map<String, dynamic> item, {String? groupDriveKey}) {
      final url = (item['url'] ?? item['link'] ?? '').toString().trim();
      if (url.isEmpty) return;

      final normalized = url.replaceAll(RegExp(r'/+$'), '');
      if (!seenUrls.add(normalized)) return;

      final note = (item['note'] ?? item['title'] ?? item['name'] ?? '').toString().trim();
      final rawPwd = (item['password'] ?? item['pwd'] ?? item['code'] ?? '').toString().trim();
      final pwd = rawPwd.isNotEmpty ? rawPwd : extractPassword(url, note);
      final drive = CloudDriveType.fromKey(
        (item['type'] ?? item['cloud_type'] ?? groupDriveKey)?.toString(),
        fallbackUrl: url,
      );

      DateTime? published;
      final dtRaw = item['datetime'] ?? item['time'] ?? item['created_at'];
      if (dtRaw is String && dtRaw.isNotEmpty) {
        published = DateTime.tryParse(dtRaw);
      }

      results.add(
        PanResource(
          title: note.isEmpty ? url : note,
          url: url,
          driveType: drive,
          password: pwd,
          source: (item['source'] ?? item['channel'] ?? 'PanSou').toString(),
          publishedAt: published,
          collectedAt: now,
        ),
      );
    }

    final merged = data['merged_by_type'];
    if (merged is Map<String, dynamic>) {
      for (final entry in merged.entries) {
        final list = entry.value;
        if (list is List) {
          for (final item in list) {
            if (item is Map<String, dynamic>) {
              addItem(item, groupDriveKey: entry.key);
            }
          }
        }
      }
    }

    final flat = data['results'];
    if (flat is List) {
      for (final entry in flat) {
        if (entry is Map<String, dynamic>) {
          final links = entry['links'];
          if (links is List) {
            final baseTitle = (entry['title'] ?? '').toString();
            final source = (entry['channel'] ?? entry['source'] ?? 'PanSou').toString();
            final dt = entry['datetime'];
            for (final link in links) {
              if (link is Map<String, dynamic>) {
                addItem({
                  'url': link['url'],
                  'password': link['password'],
                  'type': link['type'],
                  'note': baseTitle.isNotEmpty ? baseTitle : link['url'],
                  'source': source,
                  'datetime': dt,
                });
              }
            }
          } else {
            addItem(entry);
          }
        }
      }
    }

    return results;
  }

  /// 从 URL 参数或文本中智能提取 4~6 位提取码
  static String extractPassword(String url, String text) {
    final uri = Uri.tryParse(url);
    final queryPwd = uri?.queryParameters['pwd'] ?? uri?.queryParameters['code'];
    if (queryPwd != null && queryPwd.trim().isNotEmpty) {
      return queryPwd.trim();
    }
    final match = RegExp(
      r'(?:提取码|密码|访问码|pwd)[：:\s]*([a-zA-Z0-9]{4,6})',
      caseSensitive: false,
    ).firstMatch(text);
    return match?.group(1) ?? '';
  }
}
