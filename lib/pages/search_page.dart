import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import '../services/local_db_service.dart';
import '../services/pansou_service.dart';
import '../services/settings_service.dart';
import '../services/transfer/transfer_manager.dart';
import '../widgets/glass_widgets.dart';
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
  bool _hasSearched = false;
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
      _hasSearched = true;
    });

    try {
      await widget.settingsService.addSearchHistory(kw);
      final mode = await widget.settingsService.getSearchMode();
      final baseUrl = await widget.settingsService.getPansouUrl();
      final includeTg = await widget.settingsService.isIncludeTelegram();

      final resp = await widget.panSouService.search(
        keyword: kw,
        mode: mode,
        baseUrl: baseUrl,
        filterDrive: _selectedDrive,
        includeTelegram: includeTg,
      );
      final urls = await widget.dbService.getAllCollectedNormalizedUrls();
      final history = await widget.settingsService.getSearchHistory();
      if (!mounted) return;
      setState(() {
        _results = resp.items;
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
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: GlassAppBar(
        title: '云盘聚合搜索',
        actions: [
          if (_results.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: Text(
                  '共 ${_results.length} 条',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // 毛玻璃搜索栏
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: GlassContainer(
              borderRadius: 28,
              blurSigma: 20,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: const InputDecoration(
                        hintText: '直接搜影视、电子书、软件、学习资料...',
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _performSearch(),
                    ),
                  ),
                  if (_searchCtrl.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      visualDensity: VisualDensity.compact,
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
              ),
            ),
          ),

          // 半透明网盘筛选栏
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
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.white.withValues(alpha: 0.55),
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
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.white.withValues(alpha: 0.55),
                      onSelected: (selected) {
                        setState(() => _selectedDrive = selected ? drive : null);
                        if (_searchCtrl.text.trim().isNotEmpty) _performSearch();
                      },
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

          Expanded(
            child: _loading
                ? Center(
                    child: GlassContainer(
                      padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
                      borderRadius: 20,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 12),
                          Text('正在并发检索各大网盘资源源...', style: TextStyle(fontSize: 13)),
                        ],
                      ),
                    ),
                  )
                : _results.isEmpty
                    ? _buildEmptyOrHistory(theme, isDark)
                    : ListView.builder(
                        padding: const EdgeInsets.only(top: 6, bottom: 110),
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

  Widget _buildEmptyOrHistory(ThemeData theme, bool isDark) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 110),
      children: [
        if (_hasSearched && _error == null)
          GlassContainer(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            borderRadius: 16,
            child: const Text(
              '未找到匹配结果，建议换个更简短的关键词，或切换上方网盘筛选为「全部网盘」重试。',
              style: TextStyle(fontSize: 13),
            ),
          ),
        if (_history.isNotEmpty) ...[
          GlassContainer(
            margin: const EdgeInsets.only(bottom: 18),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
            borderRadius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '最近搜索',
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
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
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final kw in _history)
                      ActionChip(
                        label: Text(kw),
                        backgroundColor: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.white.withValues(alpha: 0.65),
                        onPressed: () => _performSearch(kw),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        GlassContainer(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
          borderRadius: 22,
          child: Column(
            children: [
              Icon(
                Icons.phone_iphone_rounded,
                size: 48,
                color: theme.colorScheme.primary.withValues(alpha: 0.75),
              ),
              const SizedBox(height: 12),
              Text(
                '手机内置多源直连引擎已就绪',
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                '无需绑定电脑，直接输入关键词即可并发搜索\n夸克 / 阿里 / 百度 / UC / 迅雷等全网资源',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
