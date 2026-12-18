import 'cloud_drive_type.dart';

enum TransferStatus {
  pending,
  success,
  failed;

  String get label => switch (this) {
        TransferStatus.pending => '转存中',
        TransferStatus.success => '已转存',
        TransferStatus.failed => '失败',
      };

  static TransferStatus fromKey(String? value) {
    return TransferStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TransferStatus.failed,
    );
  }
}

class TransferRecord {
  const TransferRecord({
    this.id,
    required this.title,
    required this.url,
    required this.password,
    required this.driveType,
    required this.targetPath,
    required this.status,
    this.message = '',
    required this.createdAt,
  });

  final int? id;
  final String title;
  final String url;
  final String password;
  final CloudDriveType driveType;
  final String targetPath;
  final TransferStatus status;
  final String message;
  final DateTime createdAt;

  Map<String, Object?> toDbMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'url': url,
      'password': password,
      'drive_type': driveType.key,
      'target_path': targetPath,
      'status': status.name,
      'message': message,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory TransferRecord.fromDbMap(Map<String, Object?> map) {
    final url = map['url'] as String? ?? '';
    return TransferRecord(
      id: map['id'] as int?,
      title: map['title'] as String? ?? '未命名资源',
      url: url,
      password: map['password'] as String? ?? '',
      driveType: CloudDriveType.fromKey(
        map['drive_type'] as String?,
        fallbackUrl: url,
      ),
      targetPath: map['target_path'] as String? ?? '/云盘搜藏',
      status: TransferStatus.fromKey(map['status'] as String?),
      message: map['message'] as String? ?? '',
      createdAt: map['created_at'] is int
          ? DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int)
          : DateTime.now(),
    );
  }
}
