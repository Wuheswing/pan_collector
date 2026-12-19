import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import '../services/backup_service.dart';
import '../services/link_validator_service.dart';
import '../services/local_db_service.dart';
import '../services/transfer/transfer_manager.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/resource_card.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.dbService,
    required this.validatorService,
    required this.transferManager,
    required this.backupService,
    required this.refreshTick,
    required this.onDataChanged,
  });

  final LocalDbService dbService;
  final LinkValidatorService validatorService;
  final TransferManager transferManager;
  final BackupService backupService;
  final int refreshTick;
  final VoidCallback onDataChanged;

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final _filterCtrl = TextEditingController();
  List<PanResource> _items = [];
  List<String> _categories = ['全部'];
  String _selectedCategory = '全部';
  CloudDriveType? _selectedDrive;
  LinkStatus? _selectedStatus;
  bool _loading = true;
  bool _batchChecking = false;
  int _checkedCount = 0;
  final Set<int> _transferringIds = {};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(covariant LibraryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) {
      _reload();
    }
  }

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final cats = await widget.dbService.getCategories();
    final items = await widget.dbService.queryResources(
      keyword: _filterCtrl.text,
      driveType: _selectedDrive,
      category: _selectedCategory == '全部' ? null : _selectedCategory,
      linkStatus: _selectedStatus,
    );
    if (!mounted) return;
    setState(() {
      _categories = ['全部', ...cats];
      if (!_categories.contains(_selectedCategory)) {
        _selectedCategory = '全部';
      }
      _items = items;
      _loading = false;
    });
  }

  Future<void> _checkSingle(PanResource item) async {
    if (item.id == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('正在检测链接有效性...'), duration: Duration(seconds: 1)),
    );
    final status = await widget.validatorService.checkResource(item);
    await widget.dbService.updateLinkStatus(item.id!, status);
    await _reload();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('检测完成：${status.label}')),
      );
    }
  }

  Future<void> _batchCheckAll() async {
    if (_batchChecking || _items.isEmpty) return;
    setState(() {
      _batchChecking = true;
      _checkedCount = 0;
    });
    final snapshot = List<PanResource>.from(_items);
    for (final item in snapshot) {
      if (!mounted) break;
      if (item.id != null) {
        final status = await widget.validatorService.checkResource(item);
        await widget.dbService.updateLinkStatus(item.id!, status);
      }
      if (mounted) {
        setState(() => _checkedCount++);
      }
    }
    if (mounted) {
      setState(() => _batchChecking = false);
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('批量检测完成，共检查 ${snapshot.length} 条资源')),
        );
      }
    }
  }

  Future<void> _cleanInvalid() async {
    final deleted = await widget.dbService.deleteInvalidResources();
    widget.onDataChanged();
    await _reload();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(deleted > 0 ? '已清理 $deleted 条失效资源' : '当前没有标记为失效的资源')),
      );
    }
  }

  Future<void> _handleExport(ExportFormat format) async {
    try {
      final res = await widget.backupService.exportAndShare(format);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.message),
            backgroundColor: res.ok ? const Color(0xFF16A34A) : Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导出失败：$e'), backgroundColor: Colors.red.shade700),
        );
      }
    }
  }

  Future<void> _handleImport() async {
    try {
      final res = await widget.backupService.pickAndImportJson();
      if (res.cancelled) return;
      widget.onDataChanged();
      await _reload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.message),
            backgroundColor: const Color(0xFF16A34A),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('导入失败：$e'), backgroundColor: Colors.red.shade700),
        );
      }
    }
  }

  Future<void> _editMeta(PanResource item) async {
    final catCtrl = TextEditingController(text: item.category);
    final tagsCtrl = TextEditingController(text: item.tags.join(', '));
    final noteCtrl = TextEditingController(text: item.note);
    final pwdCtrl = TextEditingController(text: item.password);

    final saved = await showGlassModalSheet<bool>(
      context: context,
      builder: (ctx) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '编辑资源信息',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: catCtrl,
              decoration: const InputDecoration(
                labelText: '分类（如：影视 / 电子书 / 软件 / 学习）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: tagsCtrl,
              decoration: const InputDecoration(
                labelText: '标签（多个用英文逗号分隔）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pwdCtrl,
              decoration: const InputDecoration(
                labelText: '提取码',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '备注',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: LiquidButton(
                primary: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Center(child: Text('保存修改')),
              ),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final tags = tagsCtrl.text
          .split(RegExp(r'[,，]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      await widget.dbService.updateResource(
        item.copyWith(
          category: catCtrl.text.trim().isEmpty ? '未分类' : catCtrl.text.trim(),
          tags: tags,
          password: pwdCtrl.text.trim(),
          note: noteCtrl.text.trim(),
        ),
      );
      await _reload();
    }
  }

  Future<void> _transfer(PanResource item) async {
    final id = item.id ?? -1;
    setState(() => _transferringIds.add(id));
    try {
      final res = await widget.transferManager.transferResource(item);
      widget.onDataChanged();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: res.success ? const Color(0xFF16A34A) : Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _transferringIds.remove(id));
    }
  }

  Widget _buildHeader(ThemeData theme) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: GlassContainer(
            borderRadius: 28,
            blurSigma: 24,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                Icon(CupertinoIcons.slider_horizontal_3, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _filterCtrl,
                    decoration: const InputDecoration(
                      hintText: '在收藏库中筛选标题、标签、备注...',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onChanged: (_) => _reload(),
                  ),
                ),
                if (_filterCtrl.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(CupertinoIcons.clear_circled_solid, size: 18),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      _filterCtrl.clear();
                      _reload();
                    },
                  ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              for (final cat in _categories)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: LiquidPillChip(
                    label: cat,
                    selected: _selectedCategory == cat,
                    onTap: () {
                      setState(() => _selectedCategory = cat);
                      _reload();
                    },
                  ),
                ),
              const VerticalDivider(width: 14, indent: 8, endIndent: 8),
              for (final st in LinkStatus.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: LiquidPillChip(
                    label: st.label,
                    selected: _selectedStatus == st,
                    onTap: () {
                      setState(() => _selectedStatus = _selectedStatus == st ? null : st);
                      _reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        if (_batchChecking)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 2),
            child: LinearProgressIndicator(
              value: _items.isEmpty ? null : _checkedCount / _items.length,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        const SizedBox(height: 6),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topPad = liquidTopInset(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: '本地资源库 (${_items.length})',
        actions: [
          IconButton(
            tooltip: '批量检测有效性',
            onPressed: _batchChecking ? null : _batchCheckAll,
            icon: _batchChecking
                ? const CupertinoActivityIndicator(radius: 9)
                : const Icon(CupertinoIcons.checkmark_shield, size: 22),
          ),
          PopupMenuButton<String>(
            icon: const Icon(CupertinoIcons.ellipsis_circle, size: 22),
            onSelected: (v) {
              if (v == 'export_json') _handleExport(ExportFormat.json);
              if (v == 'export_md') _handleExport(ExportFormat.markdown);
              if (v == 'export_csv') _handleExport(ExportFormat.csv);
              if (v == 'import_json') _handleImport();
              if (v == 'clean_invalid') _cleanInvalid();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'export_json', child: Text('💾 备份到 iCloud / 文件 (JSON)')),
              PopupMenuItem(value: 'import_json', child: Text('📂 从 JSON 备份导入恢复')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'export_md', child: Text('📝 导出 Markdown 资源清单')),
              PopupMenuItem(value: 'export_csv', child: Text('📊 导出 CSV 表格 (Excel)')),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'clean_invalid',
                child: Text('🗑️ 一键清理已失效链接', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        edgeOffset: topPad,
        onRefresh: _reload,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(top: topPad),
              sliver: SliverToBoxAdapter(child: _buildHeader(theme)),
            ),
            if (_loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CupertinoActivityIndicator(radius: 14)),
              )
            else if (_items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 90),
                    child: GlassContainer(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
                      borderRadius: 26,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.bookmark,
                            size: 46,
                            color: theme.colorScheme.primary.withValues(alpha: 0.72),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '本地资源库还是空的',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '在搜索页点击「收藏」，或点右上角菜单从 iCloud JSON 备份恢复',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 115),
                sliver: SliverList.builder(
                  itemCount: _items.length,
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    return ResourceCard(
                      resource: item,
                      showLibraryMeta: true,
                      isTransferring: _transferringIds.contains(item.id),
                      onTransfer: () => _transfer(item),
                      onEdit: () => _editMeta(item),
                      onCheckLink: () => _checkSingle(item),
                      onDelete: () async {
                        if (item.id != null) {
                          await widget.dbService.deleteResource(item.id!);
                          widget.onDataChanged();
                          await _reload();
                        }
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
