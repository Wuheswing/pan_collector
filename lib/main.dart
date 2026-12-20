import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'models/pan_resource.dart';
import 'pages/library_page.dart';
import 'pages/search_page.dart';
import 'pages/settings_page.dart';
import 'pages/transfer_page.dart';
import 'services/backup_service.dart';
import 'services/clipboard_sniffer_service.dart';
import 'services/discover_service.dart';
import 'services/link_validator_service.dart';
import 'services/local_db_service.dart';
import 'services/pansou_service.dart';
import 'services/settings_service.dart';
import 'services/transfer/transfer_manager.dart';
import 'widgets/drive_badge.dart';
import 'widgets/glass_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PanCollectorApp());
}

class PanCollectorApp extends StatelessWidget {
  const PanCollectorApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF007AFF);
    return MaterialApp(
      title: '云盘搜藏',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: Colors.transparent,
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          scrolledUnderElevation: 0,
        ),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: Colors.transparent,
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          scrolledUnderElevation: 0,
        ),
      ),
      themeMode: ThemeMode.system,
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  late final SettingsService _settingsService;
  late final LocalDbService _dbService;
  late final PanSouService _panSouService;
  late final LinkValidatorService _validatorService;
  late final TransferManager _transferManager;
  late final BackupService _backupService;
  late final DiscoverService _discoverService;
  late final ClipboardSnifferService _clipboardSniffer;

  int _currentIndex = 0;
  int _refreshTick = 0;
  bool _showingClipboardSheet = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settingsService = SettingsService();
    _dbService = LocalDbService();
    _panSouService = PanSouService();
    _validatorService = LinkValidatorService();
    _transferManager = TransferManager(
      settingsService: _settingsService,
      dbService: _dbService,
    );
    _backupService = BackupService(dbService: _dbService);
    _discoverService = DiscoverService();
    _clipboardSniffer = ClipboardSnifferService();

    WidgetsBinding.instance.addPostFrameCallback((_) => _sniffClipboard());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _sniffClipboard();
    }
  }

  void _bumpRefresh() {
    if (mounted) {
      setState(() => _refreshTick++);
    }
  }

  /// 剪贴板智能嗅探：从微信/小红书/B站复制网盘链接切回 App 时自动弹出液态识别抽屉
  Future<void> _sniffClipboard() async {
    if (!mounted || _showingClipboardSheet) return;
    final found = await _clipboardSniffer.checkClipboard();
    if (found.isEmpty || !mounted) return;

    _showingClipboardSheet = true;
    try {
      await showGlassModalSheet<void>(
        context: context,
        builder: (ctx) => _ClipboardFoundSheet(
          items: found,
          dbService: _dbService,
          transferManager: _transferManager,
          onDataChanged: _bumpRefresh,
        ),
      );
    } finally {
      _showingClipboardSheet = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      SearchPage(
        panSouService: _panSouService,
        settingsService: _settingsService,
        dbService: _dbService,
        transferManager: _transferManager,
        discoverService: _discoverService,
        onDataChanged: _bumpRefresh,
        onOpenSettings: () {
          setState(() {
            _currentIndex = 3;
            _refreshTick++;
          });
        },
      ),
      LibraryPage(
        dbService: _dbService,
        validatorService: _validatorService,
        transferManager: _transferManager,
        backupService: _backupService,
        refreshTick: _refreshTick,
        onDataChanged: _bumpRefresh,
      ),
      TransferPage(
        dbService: _dbService,
        transferManager: _transferManager,
        refreshTick: _refreshTick,
        onDataChanged: _bumpRefresh,
      ),
      SettingsPage(
        settingsService: _settingsService,
        panSouService: _panSouService,
        transferManager: _transferManager,
      ),
    ];

    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: IndexedStack(
          index: _currentIndex,
          children: pages,
        ),
        bottomNavigationBar: GlassBottomNavBar(
          currentIndex: _currentIndex,
          onTap: (idx) {
            setState(() {
              _currentIndex = idx;
              _refreshTick++;
            });
          },
          items: const [
            (
              icon: CupertinoIcons.search,
              activeIcon: CupertinoIcons.search,
              label: '搜索',
            ),
            (
              icon: CupertinoIcons.bookmark,
              activeIcon: CupertinoIcons.bookmark_fill,
              label: '资源库',
            ),
            (
              icon: CupertinoIcons.cloud_download,
              activeIcon: CupertinoIcons.cloud_download_fill,
              label: '转存',
            ),
            (
              icon: CupertinoIcons.gear_alt,
              activeIcon: CupertinoIcons.gear_alt_fill,
              label: '设置',
            ),
          ],
        ),
      ),
    );
  }
}

class _ClipboardFoundSheet extends StatefulWidget {
  const _ClipboardFoundSheet({
    required this.items,
    required this.dbService,
    required this.transferManager,
    required this.onDataChanged,
  });

  final List<PanResource> items;
  final LocalDbService dbService;
  final TransferManager transferManager;
  final VoidCallback onDataChanged;

  @override
  State<_ClipboardFoundSheet> createState() => _ClipboardFoundSheetState();
}

class _ClipboardFoundSheetState extends State<_ClipboardFoundSheet> {
  bool _busy = false;

  Future<void> _collectAll() async {
    setState(() => _busy = true);
    var added = 0;
    for (final it in widget.items) {
      final res = await widget.dbService.collectResource(it);
      if (!res.isDuplicate) added++;
    }
    widget.onDataChanged();
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(added > 0 ? '已收藏 $added 条剪贴板资源到本地库' : '这些链接已在收藏库中'),
      ),
    );
  }

  Future<void> _transferAll() async {
    setState(() => _busy = true);
    var ok = 0;
    String lastMsg = '';
    for (final it in widget.items) {
      final res = await widget.transferManager.transferResource(it);
      lastMsg = res.message;
      if (res.success) ok++;
    }
    widget.onDataChanged();
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.items.length == 1
              ? lastMsg
              : '批量转存完成：成功 $ok / ${widget.items.length}',
        ),
        backgroundColor: ok > 0 ? const Color(0xFF16A34A) : Colors.red.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = widget.items.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(CupertinoIcons.doc_on_clipboard_fill, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                widget.items.length == 1
                    ? '检测到剪贴板网盘分享'
                    : '检测到 ${widget.items.length} 条剪贴板网盘链接',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GlassContainer(
            borderRadius: 16,
            blurSigma: 12,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    DriveBadge(type: first.driveType),
                    if (first.password.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        '提取码：${first.password}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  first.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 3),
                Text(
                  first.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: LiquidButton(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  onPressed: _busy ? null : _collectAll,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(CupertinoIcons.bookmark_fill, size: 15),
                      SizedBox(width: 6),
                      Text('一键收藏'),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LiquidButton(
                  primary: true,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  onPressed: _busy ? null : _transferAll,
                  child: _busy
                      ? const Center(child: CupertinoActivityIndicator(radius: 8))
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(CupertinoIcons.cloud_download_fill, size: 15),
                            SizedBox(width: 6),
                            Text('一键转存'),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
