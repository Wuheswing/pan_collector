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

abstract class CloudDriveAdapter {
  CloudDriveType get driveType;

  Future<TransferResult> transfer({
    required PanResource resource,
    required DriveAccountConfig account,
  });
}
