import 'package:material_ui/material_ui.dart';

enum CloudDriveType {
  quark,
  aliyun,
  baidu,
  uc,
  pan115,
  xunlei,
  pan123,
  tianyi,
  magnet,
  bilibili,
  github,
  douban,
  other;

  String get key => switch (this) {
        CloudDriveType.quark => 'quark',
        CloudDriveType.aliyun => 'aliyun',
        CloudDriveType.baidu => 'baidu',
        CloudDriveType.uc => 'uc',
        CloudDriveType.pan115 => '115',
        CloudDriveType.xunlei => 'xunlei',
        CloudDriveType.pan123 => '123',
        CloudDriveType.tianyi => 'tianyi',
        CloudDriveType.magnet => 'magnet',
        CloudDriveType.bilibili => 'bilibili',
        CloudDriveType.github => 'github',
        CloudDriveType.douban => 'douban',
        CloudDriveType.other => 'other',
      };

  String get label => switch (this) {
        CloudDriveType.quark => '夸克网盘',
        CloudDriveType.aliyun => '阿里云盘',
        CloudDriveType.baidu => '百度网盘',
        CloudDriveType.uc => 'UC网盘',
        CloudDriveType.pan115 => '115网盘',
        CloudDriveType.xunlei => '迅雷云盘',
        CloudDriveType.pan123 => '123云盘',
        CloudDriveType.tianyi => '天翼云盘',
        CloudDriveType.magnet => '磁力链接',
        CloudDriveType.bilibili => '哔哩哔哩',
        CloudDriveType.github => 'GitHub',
        CloudDriveType.douban => '豆瓣影音',
        CloudDriveType.other => '其他平台',
      };

  String get shortLabel => switch (this) {
        CloudDriveType.quark => '夸克',
        CloudDriveType.aliyun => '阿里',
        CloudDriveType.baidu => '百度',
        CloudDriveType.uc => 'UC',
        CloudDriveType.pan115 => '115',
        CloudDriveType.xunlei => '迅雷',
        CloudDriveType.pan123 => '123',
        CloudDriveType.tianyi => '天翼',
        CloudDriveType.magnet => '磁力',
        CloudDriveType.bilibili => 'B站',
        CloudDriveType.github => 'GitHub',
        CloudDriveType.douban => '豆瓣',
        CloudDriveType.other => '其他',
      };

  Color get color => switch (this) {
        CloudDriveType.quark => const Color(0xFF3B66F5),
        CloudDriveType.aliyun => const Color(0xFF635BFF),
        CloudDriveType.baidu => const Color(0xFF06A7FF),
        CloudDriveType.uc => const Color(0xFFFF7A00),
        CloudDriveType.pan115 => const Color(0xFF2777F8),
        CloudDriveType.xunlei => const Color(0xFF1F90FF),
        CloudDriveType.pan123 => const Color(0xFF2AC47E),
        CloudDriveType.tianyi => const Color(0xFFE64A19),
        CloudDriveType.magnet => const Color(0xFF8E24AA),
        CloudDriveType.bilibili => const Color(0xFFFB7299),
        CloudDriveType.github => const Color(0xFF475569),
        CloudDriveType.douban => const Color(0xFF00B51D),
        CloudDriveType.other => const Color(0xFF607D8B),
      };

  bool get isContentPlatform =>
      this == CloudDriveType.bilibili ||
      this == CloudDriveType.github ||
      this == CloudDriveType.douban;

  bool get supportsDirectTransfer =>
      this == CloudDriveType.quark ||
      this == CloudDriveType.aliyun ||
      this == CloudDriveType.baidu ||
      this == CloudDriveType.uc ||
      this == CloudDriveType.pan123 ||
      this == CloudDriveType.xunlei;

  static const List<CloudDriveType> transferableDrives = [
    CloudDriveType.quark,
    CloudDriveType.aliyun,
    CloudDriveType.baidu,
    CloudDriveType.uc,
    CloudDriveType.pan123,
    CloudDriveType.xunlei,
  ];

  static CloudDriveType fromKey(String? raw, {String? fallbackUrl}) {
    final lower = (raw ?? '').trim().toLowerCase();
    if (lower.contains('quark') || lower.contains('夸克')) {
      return CloudDriveType.quark;
    }
    if (lower.contains('ali') || lower.contains('阿里')) {
      return CloudDriveType.aliyun;
    }
    if (lower.contains('baidu') || lower.contains('百度')) {
      return CloudDriveType.baidu;
    }
    if (lower == 'uc' || lower.contains('uc网盘')) {
      return CloudDriveType.uc;
    }
    if (lower.contains('115')) {
      return CloudDriveType.pan115;
    }
    if (lower.contains('xunlei') || lower.contains('迅雷')) {
      return CloudDriveType.xunlei;
    }
    if (lower.contains('123')) {
      return CloudDriveType.pan123;
    }
    if (lower.contains('tianyi') || lower.contains('天翼') || lower.contains('189')) {
      return CloudDriveType.tianyi;
    }
    if (lower.contains('magnet') || lower.contains('磁力') || lower.contains('ed2k')) {
      return CloudDriveType.magnet;
    }
    if (lower.contains('bilibili') || lower.contains('b站') || lower.contains('哔哩')) {
      return CloudDriveType.bilibili;
    }
    if (lower.contains('github')) {
      return CloudDriveType.github;
    }
    if (lower.contains('douban') || lower.contains('豆瓣')) {
      return CloudDriveType.douban;
    }
    if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
      return detectFromUrl(fallbackUrl);
    }
    return CloudDriveType.other;
  }

  static CloudDriveType detectFromUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('pan.quark.cn')) return CloudDriveType.quark;
    if (lower.contains('alipan.com') || lower.contains('aliyundrive.com')) {
      return CloudDriveType.aliyun;
    }
    if (lower.contains('pan.baidu.com')) return CloudDriveType.baidu;
    if (lower.contains('drive.uc.cn')) return CloudDriveType.uc;
    if (lower.contains('115.com') || lower.contains('115cdn.com')) {
      return CloudDriveType.pan115;
    }
    if (lower.contains('pan.xunlei.com')) return CloudDriveType.xunlei;
    if (lower.contains('123pan.com') ||
        lower.contains('123684.com') ||
        lower.contains('123865.com') ||
        lower.contains('123912.com')) {
      return CloudDriveType.pan123;
    }
    if (lower.contains('cloud.189.cn')) return CloudDriveType.tianyi;
    if (lower.startsWith('magnet:') || lower.startsWith('ed2k:')) {
      return CloudDriveType.magnet;
    }
    if (lower.contains('bilibili.com') || lower.contains('b23.tv')) {
      return CloudDriveType.bilibili;
    }
    if (lower.contains('github.com')) return CloudDriveType.github;
    if (lower.contains('douban.com')) return CloudDriveType.douban;
    return CloudDriveType.other;
  }
}
