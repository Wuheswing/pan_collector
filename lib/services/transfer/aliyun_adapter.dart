import 'package:dio/dio.dart';

import '../../models/cloud_drive_type.dart';
import '../../models/drive_account.dart';
import '../../models/pan_resource.dart';
import 'cloud_drive_adapter.dart';

class AliyunDriveAdapter implements CloudDriveAdapter {
  AliyunDriveAdapter({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 20),
                validateStatus: (s) => s != null && s < 600,
              ),
            );

  final Dio _dio;

  @override
  CloudDriveType get driveType => CloudDriveType.aliyun;

  @override
  Future<TransferResult> transfer({
    required PanResource resource,
    required DriveAccountConfig account,
  }) async {
    final shareId = RegExp(r'(?:alipan|aliyundrive)\.com/s/([a-zA-Z0-9]+)')
        .firstMatch(resource.url)
        ?.group(1);
    if (shareId == null) {
      return const TransferResult(success: false, message: '无法解析阿里云盘分享 ID');
    }

    try {
      // 1. 使用 refresh_token 刷新 access_token 与 default_drive_id
      final authResp = await _dio.post<dynamic>(
        'https://auth.aliyundrive.com/v2/account/token',
        data: {
          'grant_type': 'refresh_token',
          'refresh_token': account.credential.trim(),
        },
      );
      final authData = authResp.data;
      if (authResp.statusCode != 200 ||
          authData is! Map<String, dynamic> ||
          (authData['access_token'] ?? '').toString().isEmpty) {
        final msg = authData is Map ? (authData['message'] ?? 'Refresh Token 无效或已过期') : '认证失败';
        return TransferResult(success: false, message: '阿里云盘登录失败：$msg');
      }

      final accessToken = authData['access_token'].toString();
      final driveId =
          (authData['resource_drive_id'] ?? authData['default_drive_id'] ?? '').toString();
      if (driveId.isEmpty) {
        return const TransferResult(success: false, message: '未获取到阿里云盘 drive_id');
      }

      // 2. 获取 share_token
      final stResp = await _dio.post<dynamic>(
        'https://api.aliyundrive.com/v2/share_link/get_share_token',
        data: {
          'share_id': shareId,
          'share_pwd': resource.password.trim(),
        },
      );
      final stData = stResp.data;
      if (stResp.statusCode != 200 ||
          stData is! Map<String, dynamic> ||
          (stData['share_token'] ?? '').toString().isEmpty) {
        final msg = stData is Map ? (stData['message'] ?? '提取码错误或链接已失效') : '获取 share_token 失败';
        return TransferResult(success: false, message: '阿里云盘校验失败：$msg');
      }
      final shareToken = stData['share_token'].toString();

      // 3. 列出分享根目录文件
      final listResp = await _dio.post<dynamic>(
        'https://api.aliyundrive.com/adrive/v2/file/list_by_share',
        data: {
          'share_id': shareId,
          'parent_file_id': 'root',
          'limit': 50,
          'order_by': 'name',
          'order_direction': 'DESC',
        },
        options: Options(headers: {'x-share-token': shareToken}),
      );
      final listData = listResp.data;
      final items = (listData is Map ? listData['items'] : null) as List? ?? const [];
      if (items.isEmpty) {
        return const TransferResult(success: false, message: '该阿里云盘分享链接中无文件');
      }

      // 4. 批量复制（转存）到个人网盘目标目录
      final targetParentId = account.targetFolderId.trim().isEmpty
          ? 'root'
          : account.targetFolderId.trim();
      final requests = <Map<String, dynamic>>[];
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        if (item is Map<String, dynamic> && item['file_id'] != null) {
          requests.add({
            'id': '$i',
            'method': 'POST',
            'url': '/file/copy',
            'headers': {'Content-Type': 'application/json'},
            'body': {
              'file_id': item['file_id'],
              'share_id': shareId,
              'auto_rename': true,
              'to_parent_file_id': targetParentId,
              'to_drive_id': driveId,
            },
          });
        }
      }

      final batchResp = await _dio.post<dynamic>(
        'https://api.aliyundrive.com/adrive/v4/batch',
        data: {
          'requests': requests,
          'resource': 'file',
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer $accessToken',
            'x-share-token': shareToken,
          },
        ),
      );

      if (batchResp.statusCode == 200) {
        return TransferResult(
          success: true,
          message: '已成功转存 ${requests.length} 项到阿里云盘',
          savedCount: requests.length,
        );
      }

      final errMsg = batchResp.data is Map ? (batchResp.data['message'] ?? '转存失败') : '状态码 ${batchResp.statusCode}';
      return TransferResult(success: false, message: '阿里云盘转存失败：$errMsg');
    } on DioException catch (e) {
      return TransferResult(success: false, message: '网络异常：${e.message ?? e.type.name}');
    } catch (e) {
      return TransferResult(success: false, message: '阿里云盘转存异常：$e');
    }
  }

  @override
  Future<List<CloudFolder>> listFolders({
    required DriveAccountConfig account,
    String parentId = 'root',
    String parentPath = '/',
  }) async {
    final authResp = await _dio.post<dynamic>(
      'https://auth.aliyundrive.com/v2/account/token',
      data: {
        'grant_type': 'refresh_token',
        'refresh_token': account.credential.trim(),
      },
    );
    final authData = authResp.data;
    if (authResp.statusCode != 200 ||
        authData is! Map<String, dynamic> ||
        (authData['access_token'] ?? '').toString().isEmpty) {
      throw Exception('阿里云盘 Refresh Token 无效或已过期');
    }
    final accessToken = authData['access_token'].toString();
    final driveId =
        (authData['resource_drive_id'] ?? authData['default_drive_id'] ?? '').toString();
    final pid = (parentId.trim().isEmpty || parentId == '0') ? 'root' : parentId.trim();

    final listResp = await _dio.post<dynamic>(
      'https://api.aliyundrive.com/adrive/v3/file/list',
      data: {
        'drive_id': driveId,
        'parent_file_id': pid,
        'limit': 100,
        'type': 'folder',
        'order_by': 'name',
        'order_direction': 'ASC',
      },
      options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
    );
    final body = listResp.data;
    if (listResp.statusCode != 200 || body is! Map<String, dynamic>) {
      throw Exception('读取阿里云盘目录失败');
    }
    final items = (body['items'] as List?) ?? const [];
    final prefix = parentPath == '/' ? '' : parentPath;
    return items
        .whereType<Map<String, dynamic>>()
        .where((e) => e['type'] == 'folder')
        .map((e) {
          final name = (e['name'] ?? '未命名目录').toString();
          return CloudFolder(
            id: (e['file_id'] ?? '').toString(),
            name: name,
            path: '$prefix/$name',
          );
        })
        .where((f) => f.id.isNotEmpty)
        .toList();
  }
}
