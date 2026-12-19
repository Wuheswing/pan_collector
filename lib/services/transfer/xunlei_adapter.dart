import 'package:dio/dio.dart';

import '../../models/cloud_drive_type.dart';
import '../../models/drive_account.dart';
import '../../models/pan_resource.dart';
import 'cloud_drive_adapter.dart';

/// 迅雷云盘转存适配器（支持 Token / Cookie 认证与分享转存）
class XunleiDriveAdapter implements CloudDriveAdapter {
  XunleiDriveAdapter({Dio? dio})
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
  CloudDriveType get driveType => CloudDriveType.xunlei;

  Map<String, String> _headers(String credential) {
    final trimmed = credential.trim();
    final isBearer = trimmed.toLowerCase().startsWith('bearer ') ||
        (!trimmed.contains('=') && trimmed.length > 20);
    return {
      if (isBearer)
        'Authorization': trimmed.toLowerCase().startsWith('bearer ')
            ? trimmed
            : 'Bearer $trimmed'
      else
        'Cookie': trimmed,
      'Origin': 'https://pan.xunlei.com',
      'Referer': 'https://pan.xunlei.com/',
      'User-Agent':
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    };
  }

  @override
  Future<TransferResult> transfer({
    required PanResource resource,
    required DriveAccountConfig account,
  }) async {
    final shareId = RegExp(r'pan\.xunlei\.com/s/([a-zA-Z0-9_\-]+)')
        .firstMatch(resource.url)
        ?.group(1);
    if (shareId == null) {
      return const TransferResult(success: false, message: '无法解析迅雷云盘分享 ID');
    }

    final headers = _headers(account.credential);
    try {
      final shareResp = await _dio.get<dynamic>(
        'https://api-pan.xunlei.com/drive/v1/share',
        queryParameters: {
          'share_id': shareId,
          'pass_code': resource.password.trim(),
          'limit': '100',
          'thumbnail_size': 'SIZE_SMALL',
        },
        options: Options(headers: headers),
      );
      final sBody = shareResp.data;
      if (shareResp.statusCode != 200 || sBody is! Map<String, dynamic>) {
        final msg = sBody is Map ? (sBody['error_description'] ?? sBody['error'] ?? '读取分享失败') : '认证失败';
        return TransferResult(success: false, message: '迅雷校验失败：$msg');
      }

      final files = (sBody['files'] as List?) ?? const [];
      final passCodeToken = (sBody['pass_code_token'] ?? '').toString();
      if (files.isEmpty) {
        return const TransferResult(success: false, message: '该迅雷分享链接中无文件');
      }

      final fileIds = files
          .whereType<Map<String, dynamic>>()
          .map((e) => (e['id'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toList();

      final targetId = (account.targetFolderId.trim() == '0')
          ? ''
          : account.targetFolderId.trim();

      final restoreResp = await _dio.post<dynamic>(
        'https://api-pan.xunlei.com/drive/v1/share/restore',
        data: {
          'share_id': shareId,
          'pass_code_token': passCodeToken,
          'ancestor_ids': <String>[],
          'file_ids': fileIds,
          'parent_id': targetId,
          'specify_parent_id': targetId.isNotEmpty,
        },
        options: Options(headers: headers),
      );

      if (restoreResp.statusCode == 200) {
        return TransferResult(
          success: true,
          message: '已成功提交转存 ${fileIds.length} 项到迅雷云盘',
          savedCount: fileIds.length,
        );
      }
      final err = restoreResp.data is Map
          ? (restoreResp.data['error_description'] ?? restoreResp.data['error'] ?? '请检查迅雷凭证')
          : '状态码 ${restoreResp.statusCode}';
      return TransferResult(success: false, message: '迅雷转存失败：$err');
    } on DioException catch (e) {
      return TransferResult(success: false, message: '网络异常：${e.message ?? e.type.name}');
    } catch (e) {
      return TransferResult(success: false, message: '迅雷转存异常：$e');
    }
  }

  @override
  Future<List<CloudFolder>> listFolders({
    required DriveAccountConfig account,
    String parentId = '',
    String parentPath = '/',
  }) async {
    final pid = (parentId.trim() == '0' || parentId.trim() == 'root') ? '' : parentId.trim();
    final resp = await _dio.get<dynamic>(
      'https://api-pan.xunlei.com/drive/v1/files',
      queryParameters: {
        'parent_id': pid,
        'limit': '100',
        'filters': '{"phase":{"eq":"PHASE_TYPE_COMPLETE"},"trashed":{"eq":false}}',
      },
      options: Options(headers: _headers(account.credential)),
    );
    final body = resp.data;
    if (resp.statusCode != 200 || body is! Map<String, dynamic>) {
      throw Exception('读取迅雷云盘目录失败，请重新登录提取 Token');
    }
    final files = (body['files'] as List?) ?? const [];
    final prefix = parentPath == '/' ? '' : parentPath;
    return files
        .whereType<Map<String, dynamic>>()
        .where((e) => (e['kind'] ?? '').toString().contains('folder'))
        .map((e) {
          final name = (e['name'] ?? '未命名目录').toString();
          return CloudFolder(
            id: (e['id'] ?? '').toString(),
            name: name,
            path: '$prefix/$name',
          );
        })
        .where((f) => f.id.isNotEmpty)
        .toList();
  }
}
