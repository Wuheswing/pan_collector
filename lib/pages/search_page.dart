import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import '../services/local_db_service.dart';
import '../services/pansou_service.dart';
import '../services/settings_service.dart';
import '../services/transfer/transfer_manager.dart';
import '../widgets/resource_card.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.panSouService,
    required this.settingsService,
    required this.dbService,
    required this.transferManager,
    required this.onDataChanged,
  });

  final PanSouService panSouService;
  final SettingsService settingsService;
  final LocalDbService dbService;
  final TransferManager transferManager;
  final VoidCallback onDataChanged;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchCtrl = TextEditingController();
  List<PanResource> _results = [];
  List<String> _history = [];
  Set<String> _collectedUrls = {};
  final Set<String> _transferringUrls = {};
  CloudDriveType? _selectedDrive;
  bool _loading = false;
  bool _isDemoResult = false;
  String? _error;

  static const _filterDrives = [
    CloudDriveType.quark,
    CloudDriveType.aliyun,
    CloudDriveType.baidu,
    CloudDriveType.uc,
    CloudDriveType.pan115,
    CloudDriveType.xunlei,
    CloudDriveType.pan123,
  ];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final history = await widget.settingsService.getSearchHistory();
    final urls = await widget.dbService.getAllCollectedNormalizedUrls();
    if (!mounted) return;
    setState(() {
      _history = history;
      _collectedUrls = urls;
    });
  }

  Future<void> _performSearch([String? overrideKeyword]) async {
    final kw = (overrideKeyword ?? _searchCtrl.text).trim();
    if (kw.isEmpty) return;
    if (overrideKeyword != null) {
      _searchCtrl.text = kw;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await widget.settingsService.addSearchHistory(kw);
      final baseUrl = await widget.settingsService.getPansouUrl();
      final demo = await widget.settingsService.isDemoMode();
      final resp = await widget.panSouService.search(
        keyword: kw,
        baseUrl: baseUrl,
        filterDrive: _selectedDrive,
        demoMode: demo,
      );
      final urls = await widget.dbService.getAllCollectedNormalizedUrls();
      final history = await widget.settingsService.getSearchHistory();
      if (!mounted) return;
      setState(() {
        _results = resp.items;
        _isDemoResult = resp.isDemo;
        _collectedUrls = urls;
        _history = history;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '搜索失败：$e';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _collect(PanResource item) async {
    final res = await widget.dbService.collectResource(item);
    final urls = await widget.dbService.getAllCollectedNormalizedUrls();
    widget.onDataChanged();
    if (!mounted) return;
    setState(() => _collectedUrls = urls);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.isDuplicate ? '该链接已在本地资源库中（已自动去重）' : '已收藏到本地资源库'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _transfer(PanResource item) async {
    final key = item.normalizedUrl;
    setState(() => _transferringUrls.add(key));
    try {
      final result = await widget.transferManager.transferResource(item);
      final urls = await widget.dbService.getAllCollectedNormalizedUrls();
      widget.onDataChanged();
      if (!mounted) return;
      setState(() => _collectedUrls = urls);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.message),
          backgroundColor: result.success ? const Color(0xFF16A34A) : Colors.red.shade700,
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _transferringUrls.remove(key));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('云盘聚合搜索', style: TextStyle(fontWeight: FontWeight.w700)),
        centerTitle: false,
      ),
      body: Column(
        children: [
          // 搜索输入栏
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
            child: SearchBar(
              controller: _searchCtrl,
              hintText: '搜影视、电子书、软件、学习资料...',
              elevation: const WidgetStatePropertyAll(0),
              backgroundColor: WidgetStatePropertyAll(
                theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
              ),
              leading: const Icon(Icons.search_rounded),
              trailing: [
                if (_searchCtrl.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {});
                    },
                  ),
                FilledButton(
                  onPressed: _loading ? null : () => _performSearch(),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: const Text('搜索'),
                ),
              ],
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _performSearch(),
            ),
          ),

          // 网盘筛选栏
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: const Text('全部网盘'),
                    selected: _selectedDrive == null,
                    onSelected: (_) {
                      setState(() => _selectedDrive = null);
                      if (_searchCtrl.text.trim().isNotEmpty) _performSearch();
                    },
                  ),
                ),
                for (final drive in _filterDrives)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(drive.shortLabel),
                      selected: _selectedDrive == drive,
                      onSelected: (selected) {
                        setState(() => _selectedDrive = selected ? drive : null);
                        if (_searchCtrl.text.trim().isNotEmpty) _performSearch();
                      },
                    ),
                  ),
              ],
            ),
          ),

          // 演示模式提醒条
          if (_isDemoResult && _results.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(14, 6, 14, 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 16, color: Colors.orange),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '当前为演示数据。前往「设置」填入你的 PanSou 服务地址即可搜真实全网资源。',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),

          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),

          // 主体内容
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _results.isEmpty
                    ? _buildEmptyOrHistory(theme)
                    : ListView.builder(
                        padding: const EdgeInsets.only(top: 4, bottom: 24),
                        itemCount: _results.length,
                        itemBuilder: (context, index) {
                          final item = _results[index];
                          return ResourceCard(
                            resource: item,
                            isCollected: _collectedUrls.contains(item.normalizedUrl),
                            isTransferring: _transferringUrls.contains(item.normalizedUrl),
                            onCollect: () => _collect(item),
                            onTransfer: () => _transfer(item),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyOrHistory(ThemeData theme) {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (_history.isNotEmpty) ...[
          Row(
            children: [
              Text('最近搜索', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
              const Spacer(),
              TextButton(
                onPressed: () async {
                  await widget.settingsService.clearSearchHistory();
                  if (mounted) setState(() => _history = []);
                },
                child: const Text('清空', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final kw in _history)
                ActionChip(
                  label: Text(kw),
                  onPressed: () => _performSearch(kw),
                ),
            ],
          ),
          const SizedBox(height: 24),
        ],
        Center(
          child: Column(
            children: [
              Icon(
                Icons.cloud_sync_rounded,
                size: 56,
                color: theme.colorScheme.primary.withValues(alpha: 0.35),
              ),
              const SizedBox(height: 10),
              Text(
                '输入关键词，聚合搜索夸克 / 阿里 / 百度等网盘',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '搜到后可一键收藏入库，或直接转存到你的个人网盘',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
