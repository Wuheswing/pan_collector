class WatchItem {
  const WatchItem({
    this.id,
    required this.keyword,
    this.lastCount = 0,
    this.newCount = 0,
    this.latestTitle = '',
    required this.createdAt,
    this.lastCheckedAt,
  });

  final int? id;
  final String keyword;
  final int lastCount;
  final int newCount;
  final String latestTitle;
  final DateTime createdAt;
  final DateTime? lastCheckedAt;

  Map<String, Object?> toDbMap() {
    return {
      if (id != null) 'id': id,
      'keyword': keyword.trim(),
      'last_count': lastCount,
      'new_count': newCount,
      'latest_title': latestTitle,
      'created_at': createdAt.millisecondsSinceEpoch,
      'last_checked_at': lastCheckedAt?.millisecondsSinceEpoch,
    };
  }

  factory WatchItem.fromDbMap(Map<String, Object?> map) {
    return WatchItem(
      id: map['id'] as int?,
      keyword: map['keyword'] as String? ?? '',
      lastCount: (map['last_count'] as int?) ?? 0,
      newCount: (map['new_count'] as int?) ?? 0,
      latestTitle: map['latest_title'] as String? ?? '',
      createdAt: map['created_at'] is int
          ? DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int)
          : DateTime.now(),
      lastCheckedAt: map['last_checked_at'] is int
          ? DateTime.fromMillisecondsSinceEpoch(map['last_checked_at'] as int)
          : null,
    );
  }
}
