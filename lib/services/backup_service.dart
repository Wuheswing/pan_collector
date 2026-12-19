import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import 'local_db_service.dart';

enum ExportFormat { json, markdown, csv }

class BackupService {
  BackupService({required this.dbService});

  final LocalDbService dbService;

  static String encodeJsonBackup(List<PanResource> items) {
    final payload = {
      'app': 'PanCollector',
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'count': items.length,
      'items': items
          .map(
            (e) => {
              'title': e.title,
              'url': e.url,
              'drive_type': e.driveType.key,
              'password': e.password,
              'source': e.source,
              'category': e.category,
              'tags': e.tags,
              'note': e.note,
              'link_status': e.linkStatus.key,
              'collected_at': e.collectedAt.toIso8601String(),
            },
          )
          .toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  static String encodeMarkdown(List<PanResource> items) {
    final sb = StringBuffer();
    sb.writeln('# 云盘搜藏资源清单');
    sb.writeln('');
    sb.writeln('> 导出时间：${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())} · 共 ${items.length} 条');
    sb.writeln('');
    for (var i = 0; i < items.length; i++) {
      final it = items[i];
      final pwdPart = it.password.isEmpty ? '' : ' | 提取码：`${it.password}`';
      final tagPart = it.tags.isEmpty ? '' : ' | 标签：${it.tags.map((t) => '#$t').join(' ')}';
      sb.writeln('${i + 1}. **[${it.driveType.label}] ${it.title}**');
      sb.writeln('   - 链接：${it.url}$pwdPart');
      sb.writeln('   - 分类：${it.category}$tagPart');
      if (it.note.isNotEmpty) {
        sb.writeln('   - 备注：${it.note}');
      }
      sb.writeln('');
    }
    return sb.toString();
  }

  static String encodeCsv(List<PanResource> items) {
    String esc(String v) => '"${v.replaceAll('"', '""')}"';
    final sb = StringBuffer('\uFEFF'); // UTF-8 BOM，确保 Excel / Numbers 打开不乱码
    sb.writeln('标题,网盘类型,分享链接,提取码,分类,标签,状态,备注,收藏时间');
    for (final it in items) {
      sb.writeln([
        esc(it.title),
        esc(it.driveType.label),
        esc(it.url),
        esc(it.password),
        esc(it.category),
        esc(it.tags.join(';')),
        esc(it.linkStatus.label),
        esc(it.note),
        esc(DateFormat('yyyy-MM-dd HH:mm').format(it.collectedAt)),
      ].join(','));
    }
    return sb.toString();
  }

  /// 导出文件并调用 iOS 原生分享面板（可直接存到「文件 / iCloud 云盘」或发微信）
  Future<({bool ok, String message})> exportAndShare(ExportFormat format) async {
    final items = await dbService.queryResources();
    if (items.isEmpty) {
      return (ok: false, message: '本地资源库暂无数据可导出');
    }

    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final (ext, content, subject) = switch (format) {
      ExportFormat.json => ('json', encodeJsonBackup(items), '云盘搜藏完整备份 ($stamp)'),
      ExportFormat.markdown => ('md', encodeMarkdown(items), '云盘搜藏 Markdown 清单'),
      ExportFormat.csv => ('csv', encodeCsv(items), '云盘搜藏 CSV 表格'),
    };

    final dir = await getTemporaryDirectory();
    final filePath = p.join(dir.path, 'pan_collector_backup_$stamp.$ext');
    await File(filePath).writeAsString(content, encoding: utf8);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath)],
        subject: subject,
      ),
    );
    return (ok: true, message: '已生成 ${items.length} 条记录的 .$ext 文件');
  }

  /// 从 JSON 字符串解析并合并恢复到本地数据库（自动去重）
  Future<({int added, int skipped})> importFromJsonString(String rawJson) async {
    final decoded = jsonDecode(rawJson);
    List<dynamic> rawList;
    if (decoded is Map<String, dynamic> && decoded['items'] is List) {
      rawList = decoded['items'] as List<dynamic>;
    } else if (decoded is List) {
      rawList = decoded;
    } else {
      throw const FormatException('不支持的备份 JSON 格式');
    }

    var added = 0;
    var skipped = 0;
    for (final entry in rawList) {
      if (entry is! Map<String, dynamic>) continue;
      final url = (entry['url'] ?? '').toString().trim();
      if (url.isEmpty) continue;

      final rawTags = entry['tags'];
      final tags = rawTags is List
          ? rawTags.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
          : (rawTags is String && rawTags.isNotEmpty
              ? rawTags.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
              : const <String>[]);

      final resource = PanResource(
        title: (entry['title'] ?? url).toString(),
        url: url,
        driveType: CloudDriveType.fromKey(
          entry['drive_type']?.toString(),
          fallbackUrl: url,
        ),
        password: (entry['password'] ?? '').toString(),
        source: (entry['source'] ?? '备份恢复').toString(),
        category: (entry['category'] ?? '未分类').toString(),
        tags: tags,
        note: (entry['note'] ?? '').toString(),
        linkStatus: LinkStatus.fromKey(entry['link_status']?.toString()),
        collectedAt: DateTime.tryParse((entry['collected_at'] ?? '').toString()) ??
            DateTime.now(),
      );

      final res = await dbService.collectResource(resource);
      if (res.isDuplicate) {
        skipped++;
      } else {
        added++;
      }
    }
    return (added: added, skipped: skipped);
  }

  /// 调起 iOS「文件 / iCloud 云盘」选择 JSON 备份文件恢复
  Future<({bool cancelled, int added, int skipped, String message})> pickAndImportJson() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: '选择云盘搜藏 JSON 备份文件',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked == null) {
      return (cancelled: true, added: 0, skipped: 0, message: '已取消导入');
    }
    final bytes = await picked.readAsBytes();
    final raw = utf8.decode(bytes, allowMalformed: true);

    final result = await importFromJsonString(raw);
    return (
      cancelled: false,
      added: result.added,
      skipped: result.skipped,
      message: '恢复完成：新增 ${result.added} 条，跳过重复 ${result.skipped} 条',
    );
  }
}
