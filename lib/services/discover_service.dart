import 'package:dio/dio.dart';

class DiscoverGroup {
  const DiscoverGroup({
    required this.icon,
    required this.title,
    required this.keywords,
    this.isHotRanked = false,
  });

  final String icon;
  final String title;
  final List<String> keywords;
  final bool isHotRanked;
}

/// 搜索页热门发现榜服务（实时拉取热门影单 + 全品类精选兜底词库）
class DiscoverService {
  DiscoverService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 5),
                receiveTimeout: const Duration(seconds: 6),
                headers: {
                  'User-Agent':
                      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1',
                  'Referer': 'https://movie.douban.com/',
                },
              ),
            );

  final Dio _dio;
  List<DiscoverGroup>? _cached;

  static const _fallbackGroups = [
    DiscoverGroup(
      icon: '🔥',
      title: '实时热门影单',
      isHotRanked: true,
      keywords: [
        '凡人修仙传',
        '三体',
        '剑来',
        '庆余年',
        '沙丘',
        '黑神话悟空',
        '宫崎骏',
        '进击的巨人',
        '流浪地球',
        '奥本海默',
      ],
    ),
    DiscoverGroup(
      icon: '📚',
      title: '电子书 / 学习资料',
      keywords: ['心理学', 'Python', '雅思', '考研英语', '资治通鉴', '经济学', '毛选', 'AI教程'],
    ),
    DiscoverGroup(
      icon: '💻',
      title: '效率软件 / 工具',
      keywords: ['Photoshop', 'Office', 'Final Cut', 'Premiere', 'AutoCAD', 'Blender'],
    ),
    DiscoverGroup(
      icon: '🎵',
      title: '无损音乐 / 专辑',
      keywords: ['周杰伦', '陈奕迅', '林俊杰', '邓紫棋', 'Taylor Swift', '古典音乐 FLAC'],
    ),
  ];

  Future<List<DiscoverGroup>> fetchDiscoverGroups() async {
    if (_cached != null) return _cached!;

    final liveTitles = <String>[];
    try {
      final resp = await _dio.get<dynamic>(
        'https://movie.douban.com/j/search_subjects',
        queryParameters: {
          'type': 'movie',
          'tag': '热门',
          'page_limit': '10',
          'page_start': '0',
        },
      );
      if (resp.data is Map<String, dynamic>) {
        final list = resp.data['subjects'];
        if (list is List) {
          for (final item in list) {
            if (item is Map && item['title'] != null) {
              final t = item['title'].toString().trim();
              if (t.isNotEmpty) liveTitles.add(t);
            }
          }
        }
      }
    } catch (_) {}

    if (liveTitles.isNotEmpty) {
      _cached = [
        DiscoverGroup(
          icon: '🔥',
          title: '实时热门影单',
          isHotRanked: true,
          keywords: liveTitles.take(10).toList(),
        ),
        ..._fallbackGroups.skip(1),
      ];
    } else {
      _cached = _fallbackGroups;
    }
    return _cached!;
  }
}
