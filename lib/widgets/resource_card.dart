import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/pan_resource.dart';
import '../pages/in_app_browser_page.dart';
import 'drive_badge.dart';
import 'glass_widgets.dart';

class ResourceCard extends StatelessWidget {
  const ResourceCard({
    super.key,
    required this.resource,
    this.isCollected = false,
    this.showLibraryMeta = false,
    this.isTransferring = false,
    this.selectionMode = false,
    this.isSelected = false,
    this.onToggleSelect,
    this.onCollect,
    this.onTransfer,
    this.onSniffedCollect,
    this.onSniffedTransfer,
    this.onEdit,
    this.onCheckLink,
    this.onDelete,
  });

  final PanResource resource;
  final bool isCollected;
  final bool showLibraryMeta;
  final bool isTransferring;
  final bool selectionMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;
  final VoidCallback? onCollect;
  final VoidCallback? onTransfer;
  final Future<void> Function(PanResource item)? onSniffedCollect;
  final Future<void> Function(PanResource item)? onSniffedTransfer;
  final VoidCallback? onEdit;
  final VoidCallback? onCheckLink;
  final VoidCallback? onDelete;

  Future<void> _copyLink(BuildContext context) async {
    HapticFeedback.lightImpact();
    final text = resource.password.isEmpty
        ? resource.url
        : '${resource.url} 提取码: ${resource.password}';
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            resource.password.isEmpty
                ? '已复制分享链接'
                : '已复制链接与提取码 (${resource.password})',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openUrl(BuildContext context) async {
    HapticFeedback.lightImpact();
    final raw = resource.url.trim();
    final lower = raw.toLowerCase();

    // 普通网盘/平台网页链接直接在 App 内部打开，不再强制跳去外部 Safari 浏览器
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      await Navigator.push<void>(
        context,
        CupertinoPageRoute<void>(
          builder: (_) => InAppResourceBrowserPage(
            resource: resource,
            isCollected: isCollected,
            onCollect: onCollect,
            onTransfer: onTransfer,
            onSniffedCollect: onSniffedCollect,
            onSniffedTransfer: onSniffedTransfer,
          ),
        ),
      );
      return;
    }

    // 磁力 / ed2k 链接：复制并尝试唤起外部下载工具
    await Clipboard.setData(ClipboardData(text: raw));
    final uri = Uri.tryParse(raw);
    final launched = uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已复制磁力/下载链接到剪贴板')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final dateText = DateFormat('MM-dd HH:mm')
        .format(resource.publishedAt ?? resource.collectedAt);

    return RepaintBoundary(
      child: GestureDetector(
        onTap: selectionMode ? onToggleSelect : () => _openUrl(context),
        child: GlassContainer(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          padding: const EdgeInsets.all(15),
          borderRadius: 22,
          blurSigma: 22,
          tintColor: isSelected ? const Color(0xFF3B82F6) : null,
          opacity: isSelected ? (isDark ? 0.50 : 0.30) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (selectionMode) ...[
                    Icon(
                      isSelected
                          ? CupertinoIcons.check_mark_circled_solid
                          : CupertinoIcons.circle,
                      size: 21,
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                  ],
                  DriveBadge(type: resource.driveType),
                  if (showLibraryMeta) ...[
                    const SizedBox(width: 6),
                    LinkStatusBadge(status: resource.linkStatus),
                  ],
                  if (resource.password.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.26 : 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '码: ${resource.password}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    dateText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                  if (showLibraryMeta &&
                      !selectionMode &&
                      (onEdit != null || onDelete != null))
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: const Icon(CupertinoIcons.ellipsis, size: 19),
                      onSelected: (v) {
                        if (v == 'edit') onEdit?.call();
                        if (v == 'check') onCheckLink?.call();
                        if (v == 'delete') onDelete?.call();
                      },
                      itemBuilder: (_) => [
                        if (onEdit != null)
                          const PopupMenuItem(value: 'edit', child: Text('编辑分类 / 标签 / 备注')),
                        if (onCheckLink != null)
                          const PopupMenuItem(value: 'check', child: Text('检测链接有效性')),
                        if (onDelete != null)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('删除收藏', style: TextStyle(color: Colors.red)),
                          ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                resource.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  letterSpacing: -0.1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                resource.source.isNotEmpty
                    ? '${resource.source} · ${resource.url}'
                    : resource.url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.82),
                  fontSize: 11.5,
                ),
              ),
              if (showLibraryMeta &&
                  (resource.category.isNotEmpty ||
                      resource.tags.isNotEmpty ||
                      resource.note.isNotEmpty)) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _MiniTag(
                      label: resource.category,
                      icon: CupertinoIcons.folder,
                      color: theme.colorScheme.primary,
                    ),
                    for (final t in resource.tags)
                      _MiniTag(
                        label: '#$t',
                        color: theme.colorScheme.tertiary,
                      ),
                  ],
                ),
                if (resource.note.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '备注：${resource.note}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
              if (!selectionMode) ...[
                const SizedBox(height: 11),
                Divider(
                  height: 1,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.white.withValues(alpha: 0.65),
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    if (onCollect != null)
                      Expanded(
                        child: LiquidButton(
                          onPressed: isCollected ? null : onCollect,
                          borderRadius: 14,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                isCollected
                                    ? CupertinoIcons.bookmark_fill
                                    : CupertinoIcons.bookmark,
                                size: 14,
                              ),
                              const SizedBox(width: 5),
                              Text(isCollected ? '已收藏' : '收藏'),
                            ],
                          ),
                        ),
                      ),
                    if (onCollect != null && onTransfer != null) const SizedBox(width: 8),
                    if (onTransfer != null)
                      Expanded(
                        child: resource.driveType.isContentPlatform
                            ? LiquidButton(
                                primary: true,
                                onPressed: () => _openUrl(context),
                                borderRadius: 14,
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(CupertinoIcons.play_circle_fill, size: 15),
                                    SizedBox(width: 5),
                                    Text('应用内直开'),
                                  ],
                                ),
                              )
                            : LiquidButton(
                                primary: resource.driveType.supportsDirectTransfer,
                                onPressed: isTransferring ? null : onTransfer,
                                borderRadius: 14,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (isTransferring)
                                      const SizedBox(
                                        width: 13,
                                        height: 13,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    else
                                      const Icon(CupertinoIcons.cloud_download, size: 15),
                                    const SizedBox(width: 5),
                                    Text(
                                      resource.driveType.supportsDirectTransfer ? '一键转存' : '转存',
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    const SizedBox(width: 6),
                    LiquidButton(
                      onPressed: () => _copyLink(context),
                      padding: const EdgeInsets.all(8),
                      borderRadius: 12,
                      child: const Icon(CupertinoIcons.doc_on_doc, size: 15),
                    ),
                    const SizedBox(width: 6),
                    LiquidButton(
                      onPressed: () => _openUrl(context),
                      padding: const EdgeInsets.all(8),
                      borderRadius: 12,
                      child: const Icon(CupertinoIcons.arrow_up_right_square, size: 15),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
