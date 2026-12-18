import 'cloud_drive_type.dart';

class DriveAccountConfig {
  const DriveAccountConfig({
    required this.driveType,
    this.credential = '',
    this.targetFolderId = '0',
    this.targetFolderPath = '/云盘搜藏',
    this.enabled = true,
  });

  final CloudDriveType driveType;
  /// 夸克/百度填 Cookie，阿里云盘填 refresh_token
  final String credential;
  /// 夸克/阿里目标目录 ID（根目录通常为 0 或 root）
  final String targetFolderId;
  /// 百度网盘目标路径或展示用路径
  final String targetFolderPath;
  final bool enabled;

  bool get isConfigured => enabled && credential.trim().isNotEmpty;

  DriveAccountConfig copyWith({
    String? credential,
    String? targetFolderId,
    String? targetFolderPath,
    bool? enabled,
  }) {
    return DriveAccountConfig(
      driveType: driveType,
      credential: credential ?? this.credential,
      targetFolderId: targetFolderId ?? this.targetFolderId,
      targetFolderPath: targetFolderPath ?? this.targetFolderPath,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'driveType': driveType.key,
        'credential': credential,
        'targetFolderId': targetFolderId,
        'targetFolderPath': targetFolderPath,
        'enabled': enabled,
      };

  factory DriveAccountConfig.fromJson(Map<String, dynamic> json) {
    final type = CloudDriveType.fromKey(json['driveType'] as String?);
    return DriveAccountConfig(
      driveType: type,
      credential: json['credential'] as String? ?? '',
      targetFolderId: json['targetFolderId'] as String? ??
          (type == CloudDriveType.aliyun ? 'root' : '0'),
      targetFolderPath: json['targetFolderPath'] as String? ?? '/云盘搜藏',
      enabled: json['enabled'] as bool? ?? true,
    );
  }
}
