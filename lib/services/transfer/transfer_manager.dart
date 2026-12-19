import '../../models/cloud_drive_type.dart';
import '../../models/drive_account.dart';
import '../../models/pan_resource.dart';
import '../../models/transfer_record.dart';
import '../local_db_service.dart';
import '../settings_service.dart';
import 'aliyun_adapter.dart';
import 'baidu_adapter.dart';
import 'cloud_drive_adapter.dart';
import 'pan123_adapter.dart';
import 'quark_adapter.dart';
import 'uc_adapter.dart';
import 'xunlei_adapter.dart';

class TransferManager {
  TransferManager({
    required this.settingsService,
    required this.dbService,
    Map<CloudDriveType, CloudDriveAdapter>? adapters,
  }) : _adapters = adapters ??
            {
              CloudDriveType.quark: QuarkDriveAdapter(),
              CloudDriveType.aliyun: AliyunDriveAdapter(),
              CloudDriveType.baidu: BaiduDriveAdapter(),
              CloudDriveType.uc: UcDriveAdapter(),
              CloudDriveType.pan123: Pan123DriveAdapter(),
              CloudDriveType.xunlei: XunleiDriveAdapter(),
            };

  final SettingsService settingsService;
  final LocalDbService dbService;
  final Map<CloudDriveType, CloudDriveAdapter> _adapters;

  Future<List<CloudFolder>> listFolders({
    required CloudDriveType driveType,
    required DriveAccountConfig account,
    String parentId = '0',
    String parentPath = '/',
  }) async {
    final adapter = _adapters[driveType];
    if (adapter == null) {
      throw Exception('暂不支持浏览 ${driveType.label} 目录');
    }
    return adapter.listFolders(
      account: account,
      parentId: parentId,
      parentPath: parentPath,
    );
  }

  Future<TransferResult> transferResource(PanResource resource) async {
    final adapter = _adapters[resource.driveType];
    if (adapter == null) {
      return TransferResult(
        success: false,
        message: '暂不支持 ${resource.driveType.label} 自动转存，请复制链接后打开网盘转存',
      );
    }

    final account = await settingsService.getAccount(resource.driveType);
    if (!account.isConfigured) {
      return TransferResult(
        success: false,
        message: '请先在「设置 -> 网盘账号」中配置 ${resource.driveType.label} 凭证',
      );
    }

    final targetDisplay = account.targetFolderPath.isNotEmpty
        ? account.targetFolderPath
        : account.targetFolderId;

    final recordId = await dbService.insertTransferRecord(
      TransferRecord(
        title: resource.title,
        url: resource.url,
        password: resource.password,
        driveType: resource.driveType,
        targetPath: targetDisplay,
        status: TransferStatus.pending,
        message: '正在请求转存...',
        createdAt: DateTime.now(),
      ),
    );

    final result = await adapter.transfer(resource: resource, account: account);

    await dbService.updateTransferRecord(
      recordId,
      status: result.success ? TransferStatus.success : TransferStatus.failed,
      message: result.message,
    );

    if (result.success && await settingsService.isAutoCollectOnTransfer()) {
      await dbService.collectResource(
        resource.copyWith(
          linkStatus: LinkStatus.valid,
          collectedAt: DateTime.now(),
        ),
      );
    }

    return result;
  }
}
