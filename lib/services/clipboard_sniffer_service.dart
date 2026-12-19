import 'package:flutter/services.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import 'pansou_service.dart';

class ClipboardSnifferService {
  static final _linkRe = RegExp(
    r'https?://(?:pan\.quark\.cn/s/[0-9a-zA-Z]+|(?:www\.)?(?:alipan|aliyundrive)\.com/s/[0-9a-zA-Z]+|pan\.baidu\.com/s/[0-9a-zA-Z_\-]+(?:\?pwd=[0-9a-zA-Z]+)?|drive\.uc\.cn/s/[0-9a-zA-Z]+|pan\.xunlei\.com/s/[0-9a-zA-Z_\-]+(?:\?pwd=[0-9a-zA-Z]+)?|(?:115|115cdn)\.com/s/[0-9a-zA-Z]+|(?:www\.)?(?:123pan|123684|123865|123912)\.com/s/[0-9a-zA-Z\-]+|cloud\.189\.cn/t/[0-9a-zA-Z]+)|magnet:\?xt=urn:btih:[0-9a-zA-Z]{32,40}',
    caseSensitive: false,
  );

  String _lastHandledText = '';

  /// 从任意复制的文本中提取识别出的网盘分享资源列表
  static List<PanResource> parseClipboardText(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return const [];

    final matches = _linkRe.allMatches(text).toList();
    if (matches.isEmpty) return const [];

    // 尝试将去掉链接、提取码和多余空白后的第一行作为资源标题
    final cleanedText = text
        .replaceAll(_linkRe, '')
        .replaceAll(RegExp(r'(?:提取码|密码|访问码|pwd)[：:\s]*[a-zA-Z0-9]{4,6}', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:链接|地址)[：:]?'), '')
        .trim();
    final guessedTitle = cleanedText
        .split('\n')
        .map((e) => e.trim())
        .firstWhere(
          (e) => e.length >= 2,
          orElse: () => '来自剪贴板的网盘资源',
        );

    final seen = <String>{};
    final now = DateTime.now();
    final out = <PanResource>[];

    for (final m in matches) {
      final url = (m.group(0) ?? '').trim();
      if (url.isEmpty || !seen.add(url)) continue;
      final pwd = PanSouService.extractPassword(url, text);
      final drive = CloudDriveType.detectFromUrl(url);
      out.add(
        PanResource(
          title: guessedTitle.length > 70 ? guessedTitle.substring(0, 70) : guessedTitle,
          url: url,
          driveType: drive,
          password: pwd,
          source: '剪贴板识别',
          collectedAt: now,
        ),
      );
    }
    return out;
  }

  /// 检查当前系统剪贴板是否有新的网盘链接（相同内容不会重复打扰）
  Future<List<PanResource>> checkClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = (data?.text ?? '').trim();
      if (text.isEmpty || text == _lastHandledText) return const [];
      final found = parseClipboardText(text);
      if (found.isNotEmpty) {
        _lastHandledText = text;
      }
      return found;
    } catch (_) {
      return const [];
    }
  }
}
