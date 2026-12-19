import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'pages/library_page.dart';
import 'pages/search_page.dart';
import 'pages/settings_page.dart';
import 'pages/transfer_page.dart';
import 'services/link_validator_service.dart';
import 'services/local_db_service.dart';
import 'services/pansou_service.dart';
import 'services/settings_service.dart';
import 'services/transfer/transfer_manager.dart';
import 'widgets/glass_widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PanCollectorApp());
}

class PanCollectorApp extends StatelessWidget {
  const PanCollectorApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF007AFF); // iOS System Blue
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

class _HomeShellState extends State<HomeShell> {
  late final SettingsService _settingsService;
  late final LocalDbService _dbService;
  late final PanSouService _panSouService;
  late final LinkValidatorService _validatorService;
  late final TransferManager _transferManager;

  int _currentIndex = 0;
  int _refreshTick = 0;

  @override
  void initState() {
    super.initState();
    _settingsService = SettingsService();
    _dbService = LocalDbService();
    _panSouService = PanSouService();
    _validatorService = LinkValidatorService();
    _transferManager = TransferManager(
      settingsService: _settingsService,
      dbService: _dbService,
    );
  }

  void _bumpRefresh() {
    if (mounted) {
      setState(() => _refreshTick++);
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
        onDataChanged: _bumpRefresh,
      ),
      LibraryPage(
        dbService: _dbService,
        validatorService: _validatorService,
        transferManager: _transferManager,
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
