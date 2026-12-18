import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/pan_resource.dart';
import 'drive_badge.dart';

class ResourceCard extends StatelessWidget {
  const ResourceCard({
    super.key,
    required this.resource,
    this.isCollected = false,
    this.showLibraryMeta = false,
    this.isTransferring = false,
    this.onCollect,
    this.onTransfer,
    this.onEdit,
    this.onCheckLink,
    this.onDelete,
  });

  final PanResource resource;
  final bool isCollected;
  final bool showLibraryMeta;
  final bool isTransferring;
  final VoidCallback? onCollect;
  final VoidCallback? onTransfer;
  final VoidCallback? onEdit;
  final VoidCallback? onCheckLink;
  final VoidCallback? onDelete;

  Future<void> _copyLink(BuildContext context) async {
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
    final uri = Uri.tryParse(resource.url);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法外部打开此链接，请尝试复制链接')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateText = DateFormat('MM-dd HH:mm')
        .format(resource.publishedAt ?? resource.collectedAt);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 顶部：网盘徽章 + 状态 + 时间 + 编辑/删除菜单
            Row(
              children: [
                DriveBadge(type: resource.driveType),
                if (showLibraryMeta) ...[
                  const SizedBox(width: 6),
                  LinkStatusBadge(status: resource.linkStatus),
                ],
                if (resource.password.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '码: ${resource.password}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  dateText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (showLibraryMeta && (onEdit != null || onDelete != null))
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    iconSize: 20,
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
            const SizedBox(height: 8),
            // 标题
            Text(
              resource.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 4),
            // URL 与来源
            Text(
              resource.url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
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
                    icon: Icons.folder_outlined,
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
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            // 底部快捷操作区
            Row(
              children: [
                if (onCollect != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isCollected ? null : onCollect,
                      icon: Icon(
                        isCollected ? Icons.bookmark_added : Icons.bookmark_add_outlined,
                        size: 16,
                      ),
                      label: Text(isCollected ? '已收藏' : '收藏', style: const TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                if (onCollect != null && onTransfer != null) const SizedBox(width: 8),
                if (onTransfer != null)
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: isTransferring ? null : onTransfer,
                      icon: isTransferring
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.cloud_download_outlined, size: 16),
                      label: Text(
                        resource.driveType.supportsDirectTransfer ? '一键转存' : '转存',
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: '复制链接',
                  onPressed: () => _copyLink(context),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  tooltip: '外部打开',
                  onPressed: () => _openUrl(context),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ],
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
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
            style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
