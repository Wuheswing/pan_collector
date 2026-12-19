import 'dart:convert';

import 'package:dio/dio.dart';

import '../../models/cloud_drive_type.dart';
import '../../models/drive_account.dart';
import '../../models/pan_resource.dart';
import 'cloud_drive_adapter.dart';

class BaiduDriveAdapter implements CloudDriveAdapter {
  BaiduDriveAdapter({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 20),
                followRedirects: true,
                validateStatus: (s) => s != null && s < 600,
              ),
            );

  final Dio _dio;

  @override
  CloudDriveType get driveType => CloudDriveType.baidu;

  @override
  Future<TransferResult> transfer({
    required PanResource resource,
    required DriveAccountConfig account,
  }) async {
    final surlMatch = RegExp(r'pan\.baidu\.com/s/1?([a-zA-Z0-9_-]+)').firstMatch(resource.url);
    if (surlMatch == null) {
      return const TransferResult(success: false, message: '无法解析百度网盘分享链接');
    }
    final shortUrl = surlMatch.group(1)!;
    var cookie = account.credential.trim();

    try {
      final baseHeaders = {
        'Cookie': cookie,
        'User-Agent':
            'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        'Referer': 'https://pan.baidu.com/s/1$shortUrl',
      };

      // 1. 若有提取码，先校验提取码换取 BDCLND
      if (resource.password.trim().isNotEmpty) {
        final verifyResp = await _dio.post<dynamic>(
          'https://pan.baidu.com/share/verify',
          queryParameters: {
            'surl': shortUrl,
            't': '${DateTime.now().millisecondsSinceEpoch}',
            'channel': 'chunlei',
            'web': '1',
            'app_id': '250528',
            'clienttype': '0',
          },
          data: {'pwd': resource.password.trim(), 'vcode': '', 'vcode_str': ''},
          options: Options(
            contentType: Headers.formUrlEncodedContentType,
            headers: baseHeaders,
          ),
        );
        final vData = verifyResp.data is String
            ? jsonDecode(verifyResp.data as String)
            : verifyResp.data;
        if (vData is Map<String, dynamic> && vData['errno'] == 0) {
          final randsk = (vData['randsk'] ?? '').toString();
          if (randsk.isNotEmpty) {
            cookie = '$cookie; BDCLND=$randsk';
          }
        }
      }

      // 2. 拉取分享页面 HTML，提取 shareid / uk / bdstoken / fs_id
      final pageResp = await _dio.get<String>(
        'https://pan.baidu.com/s/1$shortUrl',
        options: Options(headers: {...baseHeaders, 'Cookie': cookie}),
      );
      final html = pageResp.data ?? '';
      if (html.contains('啊哦，你来晚了') || html.contains('分享的文件已经被取消')) {
        return const TransferResult(success: false, message: '百度网盘分享链接已失效');
      }

      final shareId = RegExp(r'"shareid"\s*:\s*(\d+)').firstMatch(html)?.group(1);
      final uk = RegExp(r'"share_uk"\s*:\s*"?(\d+)"?').firstMatch(html)?.group(1) ??
          RegExp(r'"uk"\s*:\s*(\d+)').firstMatch(html)?.group(1);
      final bdstoken = RegExp(r'"bdstoken"\s*:\s*"([^"]+)"').firstMatch(html)?.group(1);
      final fsIds = RegExp(r'"fs_id"\s*:\s*(\d+)')
          .allMatches(html)
          .map((m) => m.group(1)!)
          .toSet()
          .toList();

      if (shareId == null || uk == null || bdstoken == null || bdstoken.isEmpty || fsIds.isEmpty) {
        return const TransferResult(
          success: false,
          message: '未能解析分享参数（请确认百度 Cookie 包含有效的 BDUSS 与 STOKEN，且提取码正确）',
        );
      }

      // 3. 执行转存请求
      final targetPath = account.targetFolderPath.trim().isEmpty
          ? '/'
          : account.targetFolderPath.trim();
      final transferResp = await _dio.post<dynamic>(
        'https://pan.baidu.com/share/transfer',
        queryParameters: {
          'shareid': shareId,
          'from': uk,
          'bdstoken': bdstoken,
          'channel': 'chunlei',
          'web': '1',
          'app_id': '250528',
          'clienttype': '0',
          'ondup': 'newcopy',
        },
        data: {
          'fsidlist': '[${fsIds.join(',')}]',
          'path': targetPath,
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: {...baseHeaders, 'Cookie': cookie},
        ),
      );

      final tData = transferResp.data is String
          ? jsonDecode(transferResp.data as String)
          : transferResp.data;
      if (tData is Map<String, dynamic> && tData['errno'] == 0) {
        return TransferResult(
          success: true,
          message: '已成功转存 ${fsIds.length} 项到百度网盘 $targetPath',
          savedCount: fsIds.length,
        );
      }
      final errno = tData is Map ? tData['errno'] : '未知';
      return TransferResult(
        success: false,
        message: '百度网盘转存失败（错误码 $errno，常见原因：目标目录不存在或空间不足）',
      );
    } on DioException catch (e) {
      return TransferResult(success: false, message: '网络异常：${e.message ?? e.type.name}');
    } catch (e) {
      return TransferResult(success: false, message: '百度网盘转存异常：$e');
    }
  }

  @override
  Future<List<CloudFolder>> listFolders({
    required DriveAccountConfig account,
    String parentId = '0',
    String parentPath = '/',
  }) async {
    final dir = parentPath.trim().isEmpty ? '/' : parentPath.trim();
    final resp = await _dio.get<dynamic>(
      'https://pan.baidu.com/api/list',
      queryParameters: {
        'dir': dir,
        'folder': '1',
        'order': 'name',
        'num': '100',
        'page': '1',
        'web': '1',
        'app_id': '250528',
      },
      options: Options(
        headers: {
          'Cookie': account.credential.trim(),
          'Referer': 'https://pan.baidu.com/disk/main',
          'User-Agent':
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
        },
      ),
    );
    final body = resp.data is String ? jsonDecode(resp.data as String) : resp.data;
    if (body is! Map<String, dynamic> || body['errno'] != 0) {
      throw Exception('读取百度网盘目录失败，请检查 Cookie 中的 BDUSS/STOKEN');
    }
    final list = (body['list'] as List?) ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .where((e) => e['isdir'] == 1)
        .map((e) {
          final path = (e['path'] ?? '/').toString();
          final name = (e['server_filename'] ?? path.split('/').last).toString();
          return CloudFolder(id: path, name: name, path: path);
        })
        .toList();
  }
}
