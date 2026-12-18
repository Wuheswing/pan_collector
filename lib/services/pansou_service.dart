import 'package:dio/dio.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';

class SearchResponse {
  const SearchResponse({
    required this.items,
    required this.total,
    this.isDemo = false,
  });

  final List<PanResource> items;
  final int total;
  final bool isDemo;
}

class PanSouService {
  PanSouService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 25),
                headers: {
                  'Accept': 'application/json',
                  'User-Agent': 'PanCollector/1.0 (iOS)',
                },
              ),
            );

  final Dio _dio;

  /// 测试 PanSou 服务器连通性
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
      // 兼容旧版没有 /api/health 的部署，改试探 /api/search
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

  /// 调用 PanSou 聚合搜索接口
  Future<SearchResponse> search({
    required String keyword,
    required String baseUrl,
    CloudDriveType? filterDrive,
    bool demoMode = false,
  }) async {
    final kw = keyword.trim();
    if (kw.isEmpty) {
      return const SearchResponse(items: [], total: 0);
    }

    final cleaned = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (demoMode || cleaned.isEmpty) {
      final mock = _buildDemoResults(kw);
      final filtered = filterDrive == null
          ? mock
          : mock.where((e) => e.driveType == filterDrive).toList();
      return SearchResponse(
        items: filtered,
        total: filtered.length,
        isDemo: true,
      );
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
      isDemo: false,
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

    // 1. 解析 merged_by_type: { "quark": [...], "baidu": [...] }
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

    // 2. 兼容 results 扁平列表（部分 PanSou 插件/版本返回）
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
    final match = RegExp(r'(?:提取码|密码|访问码|pwd)[：:\s]*([a-zA-Z0-9]{4,6})',
            caseSensitive: false)
        .firstMatch(text);
    return match?.group(1) ?? '';
  }

  static List<PanResource> _buildDemoResults(String kw) {
    final now = DateTime.now();
    return [
      PanResource(
        title: '$kw - 4K HDR 完整合集（夸克高速源）',
        url: 'https://pan.quark.cn/s/demoQuark123456',
        driveType: CloudDriveType.quark,
        password: '8888',
        source: '演示源 · 夸克频道',
        publishedAt: now.subtract(const Duration(hours: 2)),
        collectedAt: now,
      ),
      PanResource(
        title: '$kw 精选学习资料与配套源码',
        url: 'https://www.alipan.com/s/demoAliyun7890',
        driveType: CloudDriveType.aliyun,
        password: 'a1b2',
        source: '演示源 · 阿里云盘',
        publishedAt: now.subtract(const Duration(hours: 6)),
        collectedAt: now,
      ),
      PanResource(
        title: '$kw 典藏整理版（含目录与说明）',
        url: 'https://pan.baidu.com/s/1demoBaidu56789?pwd=xyzw',
        driveType: CloudDriveType.baidu,
        password: 'xyzw',
        source: '演示源 · 百度分享',
        publishedAt: now.subtract(const Duration(days: 1)),
        collectedAt: now,
      ),
      PanResource(
        title: '$kw 备用镜像（UC / 115）',
        url: 'https://drive.uc.cn/s/demoUc998877',
        driveType: CloudDriveType.uc,
        password: '',
        source: '演示源 · UC网盘',
        publishedAt: now.subtract(const Duration(days: 2)),
        collectedAt: now,
      ),
    ];
  }
}
