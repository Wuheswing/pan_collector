import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/pan_resource.dart';
import '../models/transfer_record.dart';
import '../services/local_db_service.dart';
import '../services/transfer/transfer_manager.dart';
import '../widgets/drive_badge.dart';
import '../widgets/glass_widgets.dart';

class TransferPage extends StatefulWidget {
  const TransferPage({
    super.key,
    required this.dbService,
    required this.transferManager,
    required this.refreshTick,
    required this.onDataChanged,
  });

  final LocalDbService dbService;
  final TransferManager transferManager;
  final int refreshTick;
  final VoidCallback onDataChanged;

  @override
  State<TransferPage> createState() => _TransferPageState();
}

class _TransferPageState extends State<TransferPage> {
  List<TransferRecord> _records = [];
  bool _loading = true;
  final Set<int> _retryingIds = {};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant TransferPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) {
      _reload();
    }
  }

  Future<void> _reload() async {
    final list = await widget.dbService.getTransferRecords();
    if (!mounted) return;
    setState(() {
      _records = list;
      _loading = false;
    });
  }

  Future<void> _retry(TransferRecord record) async {
    final id = record.id ?? -1;
    setState(() => _retryingIds.add(id));
    try {
      final res = await widget.transferManager.transferResource(
        PanResource(
          title: record.title,
          url: record.url,
          driveType: record.driveType,
          password: record.password,
          collectedAt: DateTime.now(),
        ),
      );
      widget.onDataChanged();
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.message),
            backgroundColor: res.success ? const Color(0xFF16A34A) : Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _retryingIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topPad = liquidTopInset(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: '转存记录',
        actions: [
          if (_records.isNotEmpty)
            IconButton(
              tooltip: '清空记录',
              onPressed: () async {
                await widget.dbService.clearTransferRecords();
                await _reload();
              },
              icon: const Icon(CupertinoIcons.trash, size: 20),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CupertinoActivityIndicator(radius: 14))
          : _records.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 90),
                    child: GlassContainer(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
                      borderRadius: 26,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.cloud_download,
                            size: 46,
                            color: theme.colorScheme.primary.withValues(alpha: 0.72),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '暂无转存记录',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '先在「设置」填入夸克/阿里/百度账号，即可在搜索页一键转存',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : RefreshIndicator(
                  edgeOffset: topPad,
                  onRefresh: _reload,
                  child: ListView.builder(
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: EdgeInsets.only(top: topPad + 10, bottom: 115),
                    itemCount: _records.length,
                    itemBuilder: (context, index) {
                      final r = _records[index];
                      final (color, icon) = switch (r.status) {
                        TransferStatus.success => (
                            const Color(0xFF16A34A),
                            CupertinoIcons.check_mark_circled_solid,
                          ),
                        TransferStatus.failed => (
                            const Color(0xFFDC2626),
                            CupertinoIcons.exclamationmark_circle_fill,
                          ),
                        TransferStatus.pending => (
                            Colors.orange,
                            CupertinoIcons.time_solid,
                          ),
                      };

                      return GlassContainer(
                        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        borderRadius: 20,
                        blurSigma: 20,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          title: Row(
                            children: [
                              DriveBadge(type: r.driveType, compact: true),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  r.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(icon, size: 14, color: color),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        r.message.isEmpty ? r.status.label : r.message,
                                        style: TextStyle(fontSize: 12, color: color),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '目标目录：${r.targetPath}  ·  ${DateFormat('MM-dd HH:mm').format(r.createdAt)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          trailing: r.status == TransferStatus.failed
                              ? LiquidButton(
                                  padding: const EdgeInsets.all(8),
                                  borderRadius: 12,
                                  onPressed: _retryingIds.contains(r.id) ? null : () => _retry(r),
                                  child: _retryingIds.contains(r.id)
                                      ? const CupertinoActivityIndicator(radius: 8)
                                      : const Icon(CupertinoIcons.refresh, size: 16),
                                )
                              : null,
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
