import 'cloud_drive_type.dart';

enum LinkStatus {
  unchecked,
  valid,
  invalid;

  String get key => name;

  String get label => switch (this) {
        LinkStatus.unchecked => '未检测',
        LinkStatus.valid => '有效',
        LinkStatus.invalid => '已失效',
      };

  static LinkStatus fromKey(String? value) {
    return LinkStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => LinkStatus.unchecked,
    );
  }
}

class PanResource {
  const PanResource({
    this.id,
    required this.title,
    required this.url,
    required this.driveType,
    this.password = '',
    this.source = '',
    this.category = '未分类',
    this.tags = const [],
    this.note = '',
    this.linkStatus = LinkStatus.unchecked,
    this.publishedAt,
    required this.collectedAt,
    this.lastCheckedAt,
  });

  final int? id;
  final String title;
  final String url;
  final CloudDriveType driveType;
  final String password;
  final String source;
  final String category;
  final List<String> tags;
  final String note;
  final LinkStatus linkStatus;
  final DateTime? publishedAt;
  final DateTime collectedAt;
  final DateTime? lastCheckedAt;

  /// 标准化去重链接（移除首尾空白与末尾斜杠）
  String get normalizedUrl => url.trim().replaceAll(RegExp(r'/+$'), '');

  PanResource copyWith({
    int? id,
    String? title,
    String? url,
    CloudDriveType? driveType,
    String? password,
    String? source,
    String? category,
    List<String>? tags,
    String? note,
    LinkStatus? linkStatus,
    DateTime? publishedAt,
    DateTime? collectedAt,
    DateTime? lastCheckedAt,
  }) {
    return PanResource(
      id: id ?? this.id,
      title: title ?? this.title,
      url: url ?? this.url,
      driveType: driveType ?? this.driveType,
      password: password ?? this.password,
      source: source ?? this.source,
      category: category ?? this.category,
      tags: tags ?? this.tags,
      note: note ?? this.note,
      linkStatus: linkStatus ?? this.linkStatus,
      publishedAt: publishedAt ?? this.publishedAt,
      collectedAt: collectedAt ?? this.collectedAt,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'url': url.trim(),
      'normalized_url': normalizedUrl,
      'drive_type': driveType.key,
      'password': password.trim(),
      'source': source,
      'category': category.trim().isEmpty ? '未分类' : category.trim(),
      'tags': tags.map((e) => e.trim()).where((e) => e.isNotEmpty).join(','),
      'note': note,
      'link_status': linkStatus.key,
      'published_at': publishedAt?.millisecondsSinceEpoch,
      'collected_at': collectedAt.millisecondsSinceEpoch,
      'last_checked_at': lastCheckedAt?.millisecondsSinceEpoch,
    };
  }

  factory PanResource.fromDbMap(Map<String, Object?> map) {
    final rawTags = (map['tags'] as String? ?? '').trim();
    final url = map['url'] as String? ?? '';
    return PanResource(
      id: map['id'] as int?,
      title: map['title'] as String? ?? '未命名资源',
      url: url,
      driveType: CloudDriveType.fromKey(
        map['drive_type'] as String?,
        fallbackUrl: url,
      ),
      password: map['password'] as String? ?? '',
      source: map['source'] as String? ?? '',
      category: map['category'] as String? ?? '未分类',
      tags: rawTags.isEmpty
          ? const []
          : rawTags.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
      note: map['note'] as String? ?? '',
      linkStatus: LinkStatus.fromKey(map['link_status'] as String?),
      publishedAt: map['published_at'] is int
          ? DateTime.fromMillisecondsSinceEpoch(map['published_at'] as int)
          : null,
      collectedAt: map['collected_at'] is int
          ? DateTime.fromMillisecondsSinceEpoch(map['collected_at'] as int)
          : DateTime.now(),
      lastCheckedAt: map['last_checked_at'] is int
          ? DateTime.fromMillisecondsSinceEpoch(map['last_checked_at'] as int)
          : null,
    );
  }
}
