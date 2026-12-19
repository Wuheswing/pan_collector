import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import '../models/watch_item.dart';
import '../services/builtin_search_service.dart';
import '../services/discover_service.dart';
import '../services/local_db_service.dart';
import '../services/pansou_service.dart';
import '../services/settings_service.dart';
import '../services/transfer/transfer_manager.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/resource_card.dart';

enum _ResultSort { smart, latest, hasPassword }

class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.panSouService,
    required this.settingsService,
    required this.dbService,
    required this.transferManager,
    required this.discoverService,
    required this.onDataChanged,
  });

  final PanSouService panSouService;
  final SettingsService settingsService;
  final LocalDbService dbService;
  final TransferManager transferManager;
  final DiscoverService discoverService;
  final VoidCallback onDataChanged;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _searchCtrl = TextEditingController();
  final _subFilterCtrl = TextEditingController();
  StreamSubscription<SearchProgressSnapshot>? _searchSub;

  List<PanResource> _results = [];
  List<String> _history = [];
  List<DiscoverGroup> _discoverGroups = [];
  List<WatchItem> _watchlist = [];
  Set<String> _collectedUrls = {};
  final Set<String> _transferringUrls = {};
  final Set<String> _selectedUrls = {};

  CloudDriveType? _selectedDrive;
  _ResultSort _sortMode = _ResultSort.smart;
  bool _selectionMode = false;
  bool _batchBusy = false;
  bool _loading = false;
  bool _hasSearched = false;
  int _completedSources = 0;
  int _totalSources = 0;
  String? _error;

  static const _filterDrives = [
    CloudDriveType.quark,
    CloudDriveType.aliyun,
    CloudDriveType.baidu,
    CloudDriveType.uc,
    CloudDriveType.xunlei,
    CloudDriveType.pan123,
    CloudDriveType.pan115,
    CloudDriveType.tianyi,
    CloudDriveType.magnet,
  ];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchSub?.cancel();
    _searchCtrl.dispose();
    _subFilterCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final history = await widget.settingsService.getSearchHistory();
    final urls = await widget.dbService.getAllCollectedNormalizedUrls();
    final watch = await widget.dbService.getWatchlist();
    final groups = await widget.discoverService.fetchDiscoverGroups();
    if (!mounted) return;
    setState(() {
      _history = history;
      _collectedUrls = urls;
      _watchlist = watch;
      _discoverGroups = groups;
    });
  }

  /// 二次精筛与排序后的结果视图
  List<PanResource> get _visibleResults {
    final sub = _subFilterCtrl.text.trim().toLowerCase();
    var list = sub.isEmpty
        ? List<PanResource>.from(_results)
        : _results
            .where(
              (r) =>
                  r.title.toLowerCase().contains(sub) ||
                  r.source.toLowerCase().contains(sub) ||
                  r.driveType.label.toLowerCase().contains(sub),
            )
            .toList();

    switch (_sortMode) {
      case _ResultSort.smart:
        break;
      case _ResultSort.latest:
        list.sort((a, b) {
          final at = a.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bt = b.publishedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bt.compareTo(at);
        });
        break;
      case _ResultSort.hasPassword:
        list.sort((a, b) {
          final ap = a.password.isNotEmpty ? 0 : 1;
          final bp = b.password.isNotEmpty ? 0 : 1;
          return ap.compareTo(bp);
        });
        break;
    }
    return list;
  }

  int get _watchNewTotal =>
      _watchlist.fold<int>(0, (sum, w) => sum + (w.newCount > 0 ? 1 : 0));

  Future<void> _performSearch([String? overrideKeyword]) async {
    final kw = (overrideKeyword ?? _searchCtrl.text).trim();
    if (kw.isEmpty) return;
    if (overrideKeyword != null) {
      _searchCtrl.text = kw;
    }

    await _searchSub?.cancel();
    if (!mounted) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
      _hasSearched = true;
      _results = [];
      _selectedUrls.clear();
      _selectionMode = false;
      _subFilterCtrl.clear();
      _completedSources = 0;
      _totalSources = 0;
    });

    try {
      await widget.settingsService.addSearchHistory(kw);
      final mode = await widget.settingsService.getSearchMode();
      final baseUrl = await widget.settingsService.getPansouUrl();
      final includeTg = await widget.settingsService.isIncludeTelegram();
      final urls = await widget.dbService.getAllCollectedNormalizedUrls();
      final history = await widget.settingsService.getSearchHistory();
      if (mounted) {
        setState(() {
          _collectedUrls = urls;
          _history = history;
        });
      }

      _searchSub = widget.panSouService
          .searchProgressive(
            keyword: kw,
            mode: mode,
            baseUrl: baseUrl,
            filterDrive: _selectedDrive,
            includeTelegram: includeTg,
          )
          .listen(
        (snap) {
          if (!mounted) return;
          setState(() {
            _results = snap.items;
            _completedSources = snap.completedSources;
            _totalSources = snap.totalSources;
            if (snap.isDone) {
              _loading = false;
            }
          });
        },
        onError: (Object e) {
          if (!mounted) return;
          setState(() {
            _error = '搜索失败：$e';
            _loading = false;
          });
        },
        onDone: () {
          if (!mounted) return;
          setState(() => _loading = false);
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '搜索失败：$e';
        _loading = false;
      });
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

  Future<void> _batchCollectSelected() async {
    final chosen = _visibleResults
        .where((e) => _selectedUrls.contains(e.normalizedUrl))
        .toList();
    if (chosen.isEmpty) return;

    setState(() => _batchBusy = true);
    var added = 0;
    for (final it in chosen) {
      final r = await widget.dbService.collectResource(it);
      if (!r.isDuplicate) added++;
    }
    final urls = await widget.dbService.getAllCollectedNormalizedUrls();
    widget.onDataChanged();
    if (!mounted) return;
    setState(() {
      _collectedUrls = urls;
      _batchBusy = false;
      _selectionMode = false;
      _selectedUrls.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('批量收藏完成：新增 $added 条，跳过重复 ${chosen.length - added} 条')),
    );
  }

  Future<void> _batchTransferSelected() async {
    final chosen = _visibleResults
        .where((e) => _selectedUrls.contains(e.normalizedUrl))
        .toList();
    if (chosen.isEmpty) return;

    setState(() => _batchBusy = true);
    var ok = 0;
    for (final it in chosen) {
      final r = await widget.transferManager.transferResource(it);
      if (r.success) ok++;
    }
    final urls = await widget.dbService.getAllCollectedNormalizedUrls();
    widget.onDataChanged();
    if (!mounted) return;
    setState(() {
      _collectedUrls = urls;
      _batchBusy = false;
      _selectionMode = false;
      _selectedUrls.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('批量转存完成：成功 $ok / ${chosen.length}（详情见「转存」页）'),
        backgroundColor: ok > 0 ? const Color(0xFF16A34A) : Colors.red.shade700,
      ),
    );
  }

  Future<void> _subscribeCurrentKeyword() async {
    final kw = _searchCtrl.text.trim();
    if (kw.isEmpty) return;
    final added = await widget.dbService.addWatchKeyword(
      kw,
      initialCount: _results.length,
      latestTitle: _results.isNotEmpty ? _results.first.title : '',
    );
    final list = await widget.dbService.getWatchlist();
    if (!mounted) return;
    setState(() => _watchlist = list);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(added ? '已将「$kw」加入追更订阅清单' : '「$kw」已在追更清单中'),
      ),
    );
  }

  Future<void> _openWatchlistSheet() async {
    final refreshed = await widget.dbService.getWatchlist();
    if (mounted) setState(() => _watchlist = refreshed);
    if (!mounted) return;

    await showGlassModalSheet<void>(
      context: context,
      builder: (ctx) => _WatchlistSheet(
        dbService: widget.dbService,
        panSouService: widget.panSouService,
        settingsService: widget.settingsService,
        onTapKeyword: (kw) {
          Navigator.pop(ctx);
          _performSearch(kw);
        },
        onChanged: () async {
          final l = await widget.dbService.getWatchlist();
          if (mounted) setState(() => _watchlist = l);
        },
      ),
    );
  }

  Widget _buildSearchHeader(ThemeData theme, List<PanResource> visible) {
    return Column(
      children: [
        // 液态玻璃胶囊搜索栏
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: GlassContainer(
            borderRadius: 30,
            blurSigma: 26,
            padding: const EdgeInsets.fromLTRB(14, 5, 6, 5),
            child: Row(
              children: [
                Icon(CupertinoIcons.search, size: 19, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    decoration: const InputDecoration(
                      hintText: '搜影视、软件、游戏、电子书、音乐、课程...',
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _performSearch(),
                  ),
                ),
                if (_searchCtrl.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(CupertinoIcons.clear_circled_solid, size: 18),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {});
                    },
                  ),
                LiquidButton(
                  primary: true,
                  borderRadius: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  onPressed: () {
                    if (_loading) {
                      _searchSub?.cancel();
                      setState(() => _loading = false);
                    } else {
                      _performSearch();
                    }
                  },
                  child: Text(_loading ? '停止' : '搜索'),
                ),
              ],
            ),
          ),
        ),

        // 网盘筛选胶囊条
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: LiquidPillChip(
                  label: '全部网盘',
                  selected: _selectedDrive == null,
                  onTap: () {
                    setState(() => _selectedDrive = null);
                    if (_searchCtrl.text.trim().isNotEmpty) _performSearch();
                  },
                ),
              ),
              for (final drive in _filterDrives)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: LiquidPillChip(
                    label: drive.shortLabel,
                    selected: _selectedDrive == drive,
                    onTap: () {
                      setState(() => _selectedDrive = _selectedDrive == drive ? null : drive);
                      if (_searchCtrl.text.trim().isNotEmpty) _performSearch();
                    },
                  ),
                ),
            ],
          ),
        ),

        // 二次精准过滤 + 排序 + 订阅追更工具栏（有搜索结果时显示）
        if (_results.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
            child: Column(
              children: [
                GlassContainer(
                  borderRadius: 18,
                  blurSigma: 18,
                  showTopGloss: false,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Row(
                    children: [
                      Icon(
                        CupertinoIcons.line_horizontal_3_decrease,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _subFilterCtrl,
                          style: const TextStyle(fontSize: 13),
                          decoration: const InputDecoration(
                            hintText: '结果内二次筛词（如 4K / PDF / 完整版）...',
                            border: InputBorder.none,
                            isDense: true,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      if (_subFilterCtrl.text.isNotEmpty)
                        IconButton(
                          icon: const Icon(CupertinoIcons.clear_circled_solid, size: 16),
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            _subFilterCtrl.clear();
                            setState(() {});
                          },
                        ),
                      Text(
                        '${visible.length}/${_results.length}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 32,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    children: [
                      LiquidPillChip(
                        label: '智能排序',
                        selected: _sortMode == _ResultSort.smart,
                        onTap: () => setState(() => _sortMode = _ResultSort.smart),
                      ),
                      const SizedBox(width: 6),
                      LiquidPillChip(
                        label: '最新发布',
                        selected: _sortMode == _ResultSort.latest,
                        onTap: () => setState(() => _sortMode = _ResultSort.latest),
                      ),
                      const SizedBox(width: 6),
                      LiquidPillChip(
                        label: '含提取码优先',
                        selected: _sortMode == _ResultSort.hasPassword,
                        onTap: () => setState(() => _sortMode = _ResultSort.hasPassword),
                      ),
                      const SizedBox(width: 6),
                      LiquidPillChip(
                        label: '+ 订阅追更',
                        selected: false,
                        onTap: _subscribeCurrentKeyword,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        // 实时流式深挖进度条
        if (_loading && _totalSources > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
            child: GlassContainer(
              borderRadius: 16,
              blurSigma: 18,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  const CupertinoActivityIndicator(radius: 8),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      '正在深挖全网资源 ($_completedSources/$_totalSources 源) · 已汇总 ${_results.length} 条',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),

        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ),
        const SizedBox(height: 4),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topPad = liquidTopInset(context);
    final visible = _visibleResults;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: GlassAppBar(
        title: '云盘聚合搜索',
        actions: [
          if (_results.isNotEmpty)
            IconButton(
              tooltip: _selectionMode ? '退出多选' : '批量多选',
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() {
                  _selectionMode = !_selectionMode;
                  if (!_selectionMode) _selectedUrls.clear();
                });
              },
              icon: Icon(
                _selectionMode
                    ? CupertinoIcons.checkmark_square_fill
                    : CupertinoIcons.checkmark_square,
                size: 21,
                color: _selectionMode ? theme.colorScheme.primary : null,
              ),
            ),
          // 追更订阅中心按钮（带新更新红点）
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: '追更订阅清单',
                onPressed: _openWatchlistSheet,
                icon: const Icon(CupertinoIcons.bell, size: 21),
              ),
              if (_watchNewTotal > 0)
                Positioned(
                  right: 10,
                  top: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.only(top: topPad),
                sliver: SliverToBoxAdapter(child: _buildSearchHeader(theme, visible)),
              ),
              if (_loading && _results.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 90),
                      child: GlassContainer(
                        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
                        borderRadius: 24,
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CupertinoActivityIndicator(radius: 14),
                            SizedBox(height: 12),
                            Text('正在并发深挖 40+ 网盘资源源...', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else if (visible.isEmpty)
                SliverToBoxAdapter(child: _buildEmptyOrDiscover(theme))
              else
                SliverPadding(
                  padding: EdgeInsets.only(bottom: _selectionMode ? 180 : 115),
                  sliver: SliverList.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final item = visible[index];
                      return ResourceCard(
                        resource: item,
                        isCollected: _collectedUrls.contains(item.normalizedUrl),
                        isTransferring: _transferringUrls.contains(item.normalizedUrl),
                        selectionMode: _selectionMode,
                        isSelected: _selectedUrls.contains(item.normalizedUrl),
                        onToggleSelect: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            if (_selectedUrls.contains(item.normalizedUrl)) {
                              _selectedUrls.remove(item.normalizedUrl);
                            } else {
                              _selectedUrls.add(item.normalizedUrl);
                            }
                          });
                        },
                        onCollect: () => _collect(item),
                        onTransfer: () => _transfer(item),
                      );
                    },
                  ),
                ),
            ],
          ),

          // 多选模式悬浮液态批量操作栏
          if (_selectionMode)
            Positioned(
              left: 16,
              right: 16,
              bottom: MediaQuery.of(context).padding.bottom + 82,
              child: GlassContainer(
                borderRadius: 24,
                blurSigma: 28,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    LiquidButton(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      onPressed: () {
                        setState(() {
                          if (_selectedUrls.length == visible.length) {
                            _selectedUrls.clear();
                          } else {
                            _selectedUrls
                              ..clear()
                              ..addAll(visible.map((e) => e.normalizedUrl));
                          }
                        });
                      },
                      child: Text(
                        _selectedUrls.length == visible.length ? '取消全选' : '全选',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LiquidButton(
                        onPressed: _batchBusy || _selectedUrls.isEmpty
                            ? null
                            : _batchCollectSelected,
                        child: Center(child: Text('收藏 (${_selectedUrls.length})')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LiquidButton(
                        primary: true,
                        onPressed: _batchBusy || _selectedUrls.isEmpty
                            ? null
                            : _batchTransferSelected,
                        child: _batchBusy
                            ? const Center(child: CupertinoActivityIndicator(radius: 8))
                            : Center(child: Text('批量转存 (${_selectedUrls.length})')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyOrDiscover(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 118),
      child: Column(
        children: [
          if (_hasSearched && _error == null)
            GlassContainer(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              borderRadius: 20,
              child: Text(
                _results.isNotEmpty
                    ? '当前二次筛词没有匹配项，请清空「结果内二次筛词」查看全部 ${_results.length} 条结果。'
                    : '未找到匹配结果，建议换个更简短的核心词，或切换上方网盘筛选为「全部网盘」重试。',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          if (_history.isNotEmpty)
            GlassContainer(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              borderRadius: 22,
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
                        LiquidPillChip(
                          label: kw,
                          selected: false,
                          onTap: () => _performSearch(kw),
                        ),
                    ],
                  ),
                ],
              ),
            ),

          // 热门发现榜（实时影单 + 图书/软件/音乐）
          for (final group in _discoverGroups)
            GlassContainer(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              borderRadius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.title,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final kw in group.keywords)
                        LiquidPillChip(
                          label: kw,
                          selected: false,
                          onTap: () => _performSearch(kw),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 追更订阅中心液态抽屉
class _WatchlistSheet extends StatefulWidget {
  const _WatchlistSheet({
    required this.dbService,
    required this.panSouService,
    required this.settingsService,
    required this.onTapKeyword,
    required this.onChanged,
  });

  final LocalDbService dbService;
  final PanSouService panSouService;
  final SettingsService settingsService;
  final ValueChanged<String> onTapKeyword;
  final Future<void> Function() onChanged;

  @override
  State<_WatchlistSheet> createState() => _WatchlistSheetState();
}

class _WatchlistSheetState extends State<_WatchlistSheet> {
  final _addCtrl = TextEditingController();
  List<WatchItem> _items = [];
  bool _loading = true;
  bool _checkingAll = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _addCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final list = await widget.dbService.getWatchlist();
    if (!mounted) return;
    setState(() {
      _items = list;
      _loading = false;
    });
    await widget.onChanged();
  }

  Future<void> _add() async {
    final kw = _addCtrl.text.trim();
    if (kw.isEmpty) return;
    await widget.dbService.addWatchKeyword(kw);
    _addCtrl.clear();
    await _reload();
  }

  Future<void> _checkAllUpdates() async {
    if (_checkingAll || _items.isEmpty) return;
    setState(() => _checkingAll = true);
    try {
      final mode = await widget.settingsService.getSearchMode();
      final baseUrl = await widget.settingsService.getPansouUrl();
      final includeTg = await widget.settingsService.isIncludeTelegram();

      for (final item in List<WatchItem>.from(_items)) {
        if (item.id == null) continue;
        final resp = await widget.panSouService.search(
          keyword: item.keyword,
          mode: mode,
          baseUrl: baseUrl,
          includeTelegram: includeTg,
        );
        await widget.dbService.updateWatchCheckResult(
          item.id!,
          totalCount: resp.total,
          previousCount: item.lastCount,
          latestTitle: resp.items.isNotEmpty ? resp.items.first.title : item.latestTitle,
        );
      }
      await _reload();
    } finally {
      if (mounted) setState(() => _checkingAll = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.72,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                Icon(CupertinoIcons.bell_fill, size: 19, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  '关键词追更订阅',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                LiquidButton(
                  primary: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  onPressed: _checkingAll || _items.isEmpty ? null : _checkAllUpdates,
                  child: _checkingAll
                      ? const CupertinoActivityIndicator(radius: 8)
                      : const Text('检查全部更新'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _addCtrl,
                    decoration: const InputDecoration(
                      hintText: '输入要追更的剧名 / 软件 / 课程...',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 8),
                LiquidButton(
                  primary: true,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  onPressed: _add,
                  child: const Text('添加'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CupertinoActivityIndicator())
                : _items.isEmpty
                    ? Center(
                        child: Text(
                          '暂无追更关键词，添加后可一键检查全网是否有新资源更新',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        physics: const BouncingScrollPhysics(),
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
                        itemBuilder: (context, index) {
                          final w = _items[index];
                          final checkedText = w.lastCheckedAt == null
                              ? '未检查'
                              : '上次检查 ${DateFormat('MM-dd HH:mm').format(w.lastCheckedAt!)} · 共 ${w.lastCount} 条';
                          return ListTile(
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    w.keyword,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                ),
                                if (w.newCount > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.red.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '+${w.newCount} 新资源',
                                      style: const TextStyle(
                                        color: Colors.red,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              w.latestTitle.isNotEmpty
                                  ? '$checkedText\n最新：${w.latestTitle}'
                                  : checkedText,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: IconButton(
                              icon: const Icon(CupertinoIcons.trash, size: 18),
                              onPressed: () async {
                                if (w.id != null) {
                                  await widget.dbService.deleteWatchItem(w.id!);
                                  await _reload();
                                }
                              },
                            ),
                            onTap: () async {
                              if (w.id != null && w.newCount > 0) {
                                await widget.dbService.clearWatchNewBadge(w.id!);
                                await widget.onChanged();
                              }
                              widget.onTapKeyword(w.keyword);
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
