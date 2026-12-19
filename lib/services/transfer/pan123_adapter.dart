import 'package:dio/dio.dart';

import '../../models/cloud_drive_type.dart';
import '../../models/drive_account.dart';
import '../../models/pan_resource.dart';
import 'cloud_drive_adapter.dart';

/// 123 云盘转存适配器（使用登录后的 Authorization Bearer Token）
class Pan123DriveAdapter implements CloudDriveAdapter {
  Pan123DriveAdapter({Dio? dio})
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
  CloudDriveType get driveType => CloudDriveType.pan123;

  Map<String, String> _headers(String token) {
    final cleaned = token.trim().replaceFirst(RegExp(r'^Bearer\s+', caseSensitive: false), '');
    return {
      'Authorization': 'Bearer $cleaned',
      'Platform': 'web',
      'App-Version': '3',
      'User-Agent':
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    };
  }

  @override
  Future<TransferResult> transfer({
    required PanResource resource,
    required DriveAccountConfig account,
  }) async {
    final shareKey = RegExp(r'(?:123pan|123684|123865|123912)\.com/s/([a-zA-Z0-9\-]+)')
        .firstMatch(resource.url)
        ?.group(1);
    if (shareKey == null) {
      return const TransferResult(success: false, message: '无法解析 123 云盘分享 Key');
    }

    final headers = _headers(account.credential);
    try {
      // 1. 获取分享文件列表
      final listResp = await _dio.get<dynamic>(
        'https://www.123pan.com/b/api/share/get',
        queryParameters: {
          'limit': '100',
          'next': '1',
          'orderBy': 'file_name',
          'orderDirection': 'asc',
          'shareKey': shareKey,
          'SharePwd': resource.password.trim(),
          'ParentFileId': '0',
          'Page': '1',
        },
        options: Options(headers: headers),
      );
      final listBody = listResp.data;
      if (listBody is! Map<String, dynamic> || listBody['code'] != 0) {
        final msg = listBody is Map ? (listBody['message'] ?? '分享校验失败') : '响应异常';
        return TransferResult(success: false, message: '123云盘读取失败：$msg');
      }
      final infoList = (listBody['data']?['InfoList'] as List?) ?? const [];
      if (infoList.isEmpty) {
        return const TransferResult(success: false, message: '该 123 云盘分享中无文件');
      }

      final fileIds = infoList
          .whereType<Map<String, dynamic>>()
          .map((e) => e['FileId'])
          .whereType<num>()
          .map((n) => n.toInt())
          .toList();
      if (fileIds.isEmpty) {
        return const TransferResult(success: false, message: '未找到可转存的 123 文件节点');
      }

      // 2. 执行转存到个人目标目录
      final targetId = int.tryParse(account.targetFolderId.trim()) ?? 0;
      final copyResp = await _dio.post<dynamic>(
        'https://www.123pan.com/b/api/file/copy_file',
        data: {
          'fileIdList': fileIds.map((id) => {'FileId': id}).toList(),
          'parentFileId': targetId,
          'shareKey': shareKey,
          'sharePwd': resource.password.trim(),
        },
        options: Options(headers: headers),
      );
      final copyBody = copyResp.data;
      if (copyBody is Map<String, dynamic> && copyBody['code'] == 0) {
        return TransferResult(
          success: true,
          message: '已成功转存 ${fileIds.length} 项到 123 云盘',
          savedCount: fileIds.length,
        );
      }
      final msg = copyBody is Map ? (copyBody['message'] ?? '请检查登录 Token') : '转存失败';
      return TransferResult(success: false, message: '123云盘转存失败：$msg');
    } on DioException catch (e) {
      return TransferResult(success: false, message: '网络异常：${e.message ?? e.type.name}');
    } catch (e) {
      return TransferResult(success: false, message: '123云盘转存异常：$e');
    }
  }

  @override
  Future<List<CloudFolder>> listFolders({
    required DriveAccountConfig account,
    String parentId = '0',
    String parentPath = '/',
  }) async {
    final pid = int.tryParse(parentId.trim()) ?? 0;
    final resp = await _dio.get<dynamic>(
      'https://www.123pan.com/b/api/file/list/new',
      queryParameters: {
        'driveId': '0',
        'limit': '100',
        'next': '0',
        'orderBy': 'file_name',
        'orderDirection': 'asc',
        'parentFileId': '$pid',
        'trashed': 'false',
        'Page': '1',
      },
      options: Options(headers: _headers(account.credential)),
    );
    final body = resp.data;
    if (body is! Map<String, dynamic> || body['code'] != 0) {
      throw Exception('读取 123 云盘目录失败，请重新登录提取 Token');
    }
    final list = (body['data']?['InfoList'] as List?) ?? const [];
    final prefix = parentPath == '/' ? '' : parentPath;
    return list
        .whereType<Map<String, dynamic>>()
        .where((e) => e['Type'] == 1)
        .map((e) {
          final name = (e['FileName'] ?? '未命名目录').toString();
          return CloudFolder(
            id: (e['FileId'] ?? '').toString(),
            name: name,
            path: '$prefix/$name',
          );
        })
        .where((f) => f.id.isNotEmpty)
        .toList();
  }
}
