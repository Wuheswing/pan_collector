import 'package:dio/dio.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';

class LinkValidatorService {
  LinkValidatorService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 10),
                followRedirects: true,
                validateStatus: (s) => s != null && s < 600,
                headers: {
                  'User-Agent':
                      'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1',
                },
              ),
            );

  final Dio _dio;

  Future<LinkStatus> checkResource(PanResource resource) async {
    final url = resource.url.trim();
    if (url.startsWith('magnet:') || url.startsWith('ed2k:')) {
      return LinkStatus.valid;
    }

    try {
      switch (resource.driveType) {
        case CloudDriveType.quark:
          return await _checkQuark(url, resource.password);
        case CloudDriveType.aliyun:
          return await _checkAliyun(url);
        case CloudDriveType.baidu:
          return await _checkBaidu(url);
        default:
          return await _checkGeneric(url);
      }
    } catch (_) {
      return LinkStatus.unchecked;
    }
  }

  Future<LinkStatus> _checkQuark(String url, String pwd) async {
    final pwdId = RegExp(r'pan\.quark\.cn/s/([a-zA-Z0-9]+)').firstMatch(url)?.group(1);
    if (pwdId == null) return LinkStatus.invalid;

    final resp = await _dio.post<dynamic>(
      'https://drive-h.quark.cn/1/clouddrive/share/sharepage/token',
      queryParameters: {'pr': 'ucpro', 'fr': 'pc'},
      data: {'pwd_id': pwdId, 'passcode': pwd},
      options: Options(headers: {'Referer': 'https://pan.quark.cn/'}),
    );
    final data = resp.data;
    if (data is Map<String, dynamic>) {
      final code = data['code'] ?? data['status'];
      // 0 表示正常，41008/41010 等通常是需要提取码（链接仍有效），41004/41006 表示已失效/删除
      if (code == 0 || code == 200 || code == 41008 || code == 41010) {
        return LinkStatus.valid;
      }
      return LinkStatus.invalid;
    }
    return LinkStatus.unchecked;
  }

  Future<LinkStatus> _checkAliyun(String url) async {
    final shareId = RegExp(r'(?:alipan|aliyundrive)\.com/s/([a-zA-Z0-9]+)')
        .firstMatch(url)
        ?.group(1);
    if (shareId == null) return LinkStatus.invalid;

    final resp = await _dio.post<dynamic>(
      'https://api.aliyundrive.com/adrive/v3/share_link/get_share_by_anonymous',
      queryParameters: {'share_id': shareId},
      data: {'share_id': shareId},
    );
    if (resp.statusCode == 200 && resp.data is Map<String, dynamic>) {
      final map = resp.data as Map<String, dynamic>;
      if (map['share_name'] != null || map['file_infos'] != null) {
        return LinkStatus.valid;
      }
    }
    return LinkStatus.invalid;
  }

  Future<LinkStatus> _checkBaidu(String url) async {
    final resp = await _dio.get<String>(url);
    if (resp.statusCode == 404) return LinkStatus.invalid;
    final body = resp.data ?? '';
    if (body.contains('啊哦，你来晚了') ||
        body.contains('分享的文件已经被取消') ||
        body.contains('此链接分享内容可能因为涉及侵权') ||
        body.contains('页面不存在')) {
      return LinkStatus.invalid;
    }
    if (resp.statusCode == 200) return LinkStatus.valid;
    return LinkStatus.unchecked;
  }

  Future<LinkStatus> _checkGeneric(String url) async {
    final resp = await _dio.get<String>(url);
    if (resp.statusCode != null && resp.statusCode! >= 200 && resp.statusCode! < 400) {
      final body = resp.data ?? '';
      if (body.contains('已失效') || body.contains('不存在') || body.contains('已取消分享')) {
        return LinkStatus.invalid;
      }
      return LinkStatus.valid;
    }
    return LinkStatus.invalid;
  }
}
