import 'package:dio/dio.dart';

import '../../models/cloud_drive_type.dart';
import '../../models/drive_account.dart';
import '../../models/pan_resource.dart';
import 'cloud_drive_adapter.dart';

/// UC 网盘转存适配器（支持 stoken 校验、批量转存与目录浏览）
class UcDriveAdapter implements CloudDriveAdapter {
  UcDriveAdapter({Dio? dio})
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
  CloudDriveType get driveType => CloudDriveType.uc;

  Map<String, String> _headers(String cookie) => {
        'Cookie': cookie.trim(),
        'Referer': 'https://drive.uc.cn/',
        'Origin': 'https://drive.uc.cn',
        'User-Agent':
            'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Accept': 'application/json, text/plain, */*',
      };

  @override
  Future<TransferResult> transfer({
    required PanResource resource,
    required DriveAccountConfig account,
  }) async {
    final pwdId = RegExp(r'drive\.uc\.cn/s/([a-zA-Z0-9]+)')
        .firstMatch(resource.url)
        ?.group(1);
    if (pwdId == null) {
      return const TransferResult(success: false, message: '无法解析 UC 网盘分享 ID');
    }

    final headers = _headers(account.credential);
    try {
      final tokenResp = await _dio.post<dynamic>(
        'https://pc-api.uc.cn/1/clouddrive/share/sharepage/token',
        queryParameters: {'pr': 'UCBrowser', 'fr': 'pc'},
        data: {'pwd_id': pwdId, 'passcode': resource.password.trim()},
        options: Options(headers: headers),
      );
      final tokenBody = tokenResp.data;
      if (tokenBody is! Map<String, dynamic> || tokenBody['code'] != 0) {
        final msg = tokenBody is Map ? (tokenBody['message'] ?? '校验失败') : '响应异常';
        return TransferResult(success: false, message: 'UC 校验失败：$msg');
      }
      final stoken = (tokenBody['data']?['stoken'] ?? '').toString();
      if (stoken.isEmpty) {
        return const TransferResult(success: false, message: '未获取到 UC stoken');
      }

      final detailResp = await _dio.get<dynamic>(
        'https://pc-api.uc.cn/1/clouddrive/share/sharepage/detail',
        queryParameters: {
          'pr': 'UCBrowser',
          'fr': 'pc',
          'pwd_id': pwdId,
          'stoken': stoken,
          'pdir_fid': '0',
          'force': '0',
          '_page': '1',
          '_size': '50',
          '_fetch_total': '1',
        },
        options: Options(headers: headers),
      );
      final detailBody = detailResp.data;
      final detailData = detailBody is Map ? detailBody['data'] : null;
      final list = (detailData is Map ? detailData['list'] : null) as List? ?? const [];
      if (list.isEmpty) {
        return const TransferResult(success: false, message: '该 UC 分享链接中无文件');
      }

      final fidList = <String>[];
      final tokenList = <String>[];
      for (final f in list) {
        if (f is Map<String, dynamic>) {
          final fid = (f['fid'] ?? '').toString();
          final ft = (f['share_fid_token'] ?? '').toString();
          if (fid.isNotEmpty && ft.isNotEmpty) {
            fidList.add(fid);
            tokenList.add(ft);
          }
        }
      }

      final targetFid = account.targetFolderId.trim().isEmpty
          ? '0'
          : account.targetFolderId.trim();
      final saveResp = await _dio.post<dynamic>(
        'https://pc-api.uc.cn/1/clouddrive/share/sharepage/save',
        queryParameters: {'pr': 'UCBrowser', 'fr': 'pc'},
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
        final msg = saveBody is Map ? (saveBody['message'] ?? '转存失败，请检查 Cookie') : '转存失败';
        return TransferResult(success: false, message: 'UC 转存失败：$msg');
      }

      return TransferResult(
        success: true,
        message: '已成功提交转存 ${fidList.length} 项到 UC 网盘',
        savedCount: fidList.length,
      );
    } on DioException catch (e) {
      return TransferResult(success: false, message: '网络异常：${e.message ?? e.type.name}');
    } catch (e) {
      return TransferResult(success: false, message: 'UC 转存异常：$e');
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
      'https://pc-api.uc.cn/1/clouddrive/file/sort',
      queryParameters: {
        'pr': 'UCBrowser',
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
      throw Exception('读取 UC 网盘目录失败，请检查 Cookie');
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
