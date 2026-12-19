import '../../models/cloud_drive_type.dart';
import '../../models/drive_account.dart';
import '../../models/pan_resource.dart';

class TransferResult {
  const TransferResult({
    required this.success,
    required this.message,
    this.savedCount = 0,
  });

  final bool success;
  final String message;
  final int savedCount;
}

class CloudFolder {
  const CloudFolder({
    required this.id,
    required this.name,
    required this.path,
  });

  final String id;
  final String name;
  final String path;
}

abstract class CloudDriveAdapter {
  CloudDriveType get driveType;

  Future<TransferResult> transfer({
    required PanResource resource,
    required DriveAccountConfig account,
  });

  /// 列出个人网盘某个目录下的子文件夹（供可视化目录选择器调用）
  Future<List<CloudFolder>> listFolders({
    required DriveAccountConfig account,
    String parentId = '0',
    String parentPath = '/',
  });
}
