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
    return Scaffold(
      backgroundColor: Colors.transparent,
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
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _records.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: GlassContainer(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                      borderRadius: 22,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cloud_done_outlined,
                            size: 48,
                            color: theme.colorScheme.primary.withValues(alpha: 0.65),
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
                  onRefresh: _reload,
                  child: ListView.builder(
                    padding: const EdgeInsets.only(top: 10, bottom: 110),
                    itemCount: _records.length,
                    itemBuilder: (context, index) {
                      final r = _records[index];
                      final (color, icon) = switch (r.status) {
                        TransferStatus.success => (
                            const Color(0xFF16A34A),
                            Icons.check_circle_rounded,
                          ),
                        TransferStatus.failed => (
                            const Color(0xFFDC2626),
                            Icons.error_rounded,
                          ),
                        TransferStatus.pending => (
                            Colors.orange,
                            Icons.hourglass_top_rounded,
                          ),
                      };

                      return GlassContainer(
                        margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        borderRadius: 16,
                        blurSigma: 14,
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
                              ? IconButton(
                                  tooltip: '重试',
                                  onPressed: _retryingIds.contains(r.id) ? null : () => _retry(r),
                                  icon: _retryingIds.contains(r.id)
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(strokeWidth: 2),
                                        )
                                      : const Icon(Icons.refresh_rounded),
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
