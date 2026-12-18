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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PanCollectorApp());
}

class PanCollectorApp extends StatelessWidget {
  const PanCollectorApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2563EB);
    return MaterialApp(
      title: '云盘搜藏',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          scrolledUnderElevation: 0,
        ),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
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

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) {
          setState(() {
            _currentIndex = idx;
            _refreshTick++;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.search_outlined),
            selectedIcon: Icon(Icons.search_rounded),
            label: '搜索',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmarks_outlined),
            selectedIcon: Icon(Icons.bookmarks_rounded),
            label: '资源库',
          ),
          NavigationDestination(
            icon: Icon(Icons.cloud_download_outlined),
            selectedIcon: Icon(Icons.cloud_download_rounded),
            label: '转存',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: '设置',
          ),
        ],
      ),
    );
  }
}
