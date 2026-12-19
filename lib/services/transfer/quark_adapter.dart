import 'package:dio/dio.dart';

import '../../models/cloud_drive_type.dart';
import '../../models/drive_account.dart';
import '../../models/pan_resource.dart';
import 'cloud_drive_adapter.dart';

class QuarkDriveAdapter implements CloudDriveAdapter {
  QuarkDriveAdapter({Dio? dio})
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
  CloudDriveType get driveType => CloudDriveType.quark;

  Map<String, String> _headers(String cookie) => {
        'Cookie': cookie.trim(),
        'Referer': 'https://pan.quark.cn/',
        'Origin': 'https://pan.quark.cn',
        'User-Agent':
            'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Accept': 'application/json, text/plain, */*',
      };

  @override
  Future<TransferResult> transfer({
    required PanResource resource,
    required DriveAccountConfig account,
  }) async {
    final pwdId = RegExp(r'pan\.quark\.cn/s/([a-zA-Z0-9]+)')
        .firstMatch(resource.url)
        ?.group(1);
    if (pwdId == null) {
      return const TransferResult(success: false, message: '无法解析夸克分享链接 ID');
    }

    final headers = _headers(account.credential);

    try {
      // 1. 获取 stoken
      final tokenResp = await _dio.post<dynamic>(
        'https://drive-h.quark.cn/1/clouddrive/share/sharepage/token',
        queryParameters: {'pr': 'ucpro', 'fr': 'pc'},
        data: {'pwd_id': pwdId, 'passcode': resource.password.trim()},
        options: Options(headers: headers),
      );

      final tokenBody = tokenResp.data;
      if (tokenBody is! Map<String, dynamic> || tokenBody['code'] != 0) {
        final msg = tokenBody is Map ? (tokenBody['message'] ?? '获取分享凭证失败') : '响应格式异常';
        return TransferResult(success: false, message: '夸克校验失败：$msg');
      }
      final stoken = (tokenBody['data']?['stoken'] ?? '').toString();
      if (stoken.isEmpty) {
        return const TransferResult(success: false, message: '未获取到夸克 stoken');
      }

      // 2. 获取分享根目录文件列表
      final detailResp = await _dio.get<dynamic>(
        'https://drive-h.quark.cn/1/clouddrive/share/sharepage/detail',
        queryParameters: {
          'pr': 'ucpro',
          'fr': 'pc',
          'pwd_id': pwdId,
          'stoken': stoken,
          'pdir_fid': '0',
          'force': '0',
          '_page': '1',
          '_size': '50',
          '_fetch_banner': '0',
          '_fetch_share': '0',
          '_fetch_total': '1',
          '_sort': 'file_type:asc,updated_at:desc',
        },
        options: Options(headers: headers),
      );

      final detailBody = detailResp.data;
      if (detailBody is! Map<String, dynamic> || detailBody['code'] != 0) {
        final msg = detailBody is Map ? (detailBody['message'] ?? '读取文件列表失败') : '响应异常';
        return TransferResult(success: false, message: '夸克读取列表失败：$msg');
      }

      final fileList = (detailBody['data']?['list'] as List?) ?? const [];
      if (fileList.isEmpty) {
        return const TransferResult(success: false, message: '该夸克分享链接中无文件');
      }

      final fidList = <String>[];
      final tokenList = <String>[];
      for (final f in fileList) {
        if (f is Map<String, dynamic>) {
          final fid = (f['fid'] ?? '').toString();
          final fidToken = (f['share_fid_token'] ?? '').toString();
          if (fid.isNotEmpty && fidToken.isNotEmpty) {
            fidList.add(fid);
            tokenList.add(fidToken);
          }
        }
      }
      if (fidList.isEmpty) {
        return const TransferResult(success: false, message: '未找到可转存的文件节点');
      }

      // 3. 提交转存任务
      final targetFid = account.targetFolderId.trim().isEmpty
          ? '0'
          : account.targetFolderId.trim();
      final saveResp = await _dio.post<dynamic>(
        'https://drive-h.quark.cn/1/clouddrive/share/sharepage/save',
        queryParameters: {'pr': 'ucpro', 'fr': 'pc'},
        data: {
          'fid_list': fidList,
          'fid_token_list': tokenList,
          'to_pdir_fid': targetFid,
          'pwd_id': pwdId,
          'stoken': stoken,
          'pdir_fid': '0',
          'scene': 'link',
        },
        options: Options(headers: headers),
      );

      final saveBody = saveResp.data;
      if (saveBody is! Map<String, dynamic> || saveBody['code'] != 0) {
        final msg = saveBody is Map ? (saveBody['message'] ?? '转存被拒绝，请检查 Cookie') : '转存失败';
        return TransferResult(success: false, message: '夸克转存失败：$msg');
      }

      final taskId = (saveBody['data']?['task_id'] ?? '').toString();
      if (taskId.isNotEmpty) {
        // 轮询最多 5 次确认异步转存完成
        for (var i = 0; i < 5; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          final taskResp = await _dio.get<dynamic>(
            'https://drive-h.quark.cn/1/clouddrive/task',
            queryParameters: {
              'pr': 'ucpro',
              'fr': 'pc',
              'task_id': taskId,
              'retry_index': '$i',
            },
            options: Options(headers: headers),
          );
          final taskData = taskResp.data;
          if (taskData is Map<String, dynamic> && taskData['code'] == 0) {
            final status = taskData['data']?['status'];
            if (status == 2) {
              return TransferResult(
                success: true,
                message: '已成功转存 ${fidList.length} 项到夸克网盘',
                savedCount: fidList.length,
              );
            }
          }
        }
      }

      return TransferResult(
        success: true,
        message: '已提交转存任务（共 ${fidList.length} 项），请稍后在夸克网盘查看',
        savedCount: fidList.length,
      );
    } on DioException catch (e) {
      return TransferResult(success: false, message: '网络异常：${e.message ?? e.type.name}');
    } catch (e) {
      return TransferResult(success: false, message: '夸克转存异常：$e');
    }
  }

  @override
  Future<List<CloudFolder>> listFolders({
    required DriveAccountConfig account,
    String parentId = '0',
    String parentPath = '/',
  }) async {
    final fid = parentId.trim().isEmpty ? '0' : parentId.trim();
    final resp = await _dio.get<dynamic>(
      'https://drive-pc.quark.cn/1/clouddrive/file/sort',
      queryParameters: {
        'pr': 'ucpro',
        'fr': 'pc',
        'pdir_fid': fid,
        '_page': '1',
        '_size': '100',
        '_fetch_total': '1',
        '_sort': 'file_type:asc,updated_at:desc',
      },
      options: Options(headers: _headers(account.credential)),
    );
    final body = resp.data;
    if (body is! Map<String, dynamic> || body['code'] != 0) {
      throw Exception(body is Map ? (body['message'] ?? '读取目录失败，请检查 Cookie') : '读取夸克目录失败');
    }
    final list = (body['data']?['list'] as List?) ?? const [];
    final prefix = parentPath == '/' ? '' : parentPath;
    return list
        .whereType<Map<String, dynamic>>()
        .where((e) => e['dir'] == true || e['file_type'] == 0)
        .map((e) {
          final name = (e['file_name'] ?? '未命名目录').toString();
          return CloudFolder(
            id: (e['fid'] ?? '').toString(),
            name: name,
            path: '$prefix/$name',
          );
        })
        .where((f) => f.id.isNotEmpty)
        .toList();
  }
}
