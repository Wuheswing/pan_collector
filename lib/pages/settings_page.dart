import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';
import '../models/drive_account.dart';
import '../services/pansou_service.dart';
import '../services/settings_service.dart';
import '../services/transfer/transfer_manager.dart';
import '../widgets/drive_badge.dart';
import '../widgets/folder_picker_sheet.dart';
import '../widgets/glass_widgets.dart';
import 'drive_webview_login_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settingsService,
    required this.panSouService,
    required this.transferManager,
  });

  final SettingsService settingsService;
  final PanSouService panSouService;
  final TransferManager transferManager;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _pansouCtrl = TextEditingController();
  SearchMode _searchMode = SearchMode.builtin;
  bool _includeTelegram = true;
  bool _autoCollect = true;
  bool _testing = false;
  Map<CloudDriveType, DriveAccountConfig> _accounts = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pansouCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final mode = await widget.settingsService.getSearchMode();
    final includeTg = await widget.settingsService.isIncludeTelegram();
    final url = await widget.settingsService.getPansouUrl();
    final autoCollect = await widget.settingsService.isAutoCollectOnTransfer();
    final accounts = await widget.settingsService.getSupportedAccounts();
    if (!mounted) return;
    setState(() {
      _searchMode = mode;
      _includeTelegram = includeTg;
      _pansouCtrl.text = url;
      _autoCollect = autoCollect;
      _accounts = accounts;
    });
  }

  Future<void> _savePansouUrl() async {
    final url = _pansouCtrl.text.trim();
    await widget.settingsService.setPansouUrl(url);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('自定义 PanSou 服务地址已保存')),
      );
    }
  }

  Future<void> _testPansou() async {
    setState(() => _testing = true);
    try {
      await widget.settingsService.setPansouUrl(_pansouCtrl.text.trim());
      final res = await widget.panSouService.testConnection(_pansouCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.message),
            backgroundColor: res.ok ? const Color(0xFF16A34A) : Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _editAccount(CloudDriveType type) async {
    final current = _accounts[type] ?? DriveAccountConfig(driveType: type);
    final credCtrl = TextEditingController(text: current.credential);
    final folderIdCtrl = TextEditingController(text: current.targetFolderId);
    final folderPathCtrl = TextEditingController(text: current.targetFolderPath);

    final (credLabel, folderLabel) = switch (type) {
      CloudDriveType.quark => ('夸克网盘 Cookie', '目标文件夹 FID（根目录填 0）'),
      CloudDriveType.aliyun => ('阿里云盘 Refresh Token', '目标文件夹 File ID（根目录填 root）'),
      CloudDriveType.baidu => ('百度网盘 Cookie', '目标保存路径（如 /云盘搜藏）'),
      CloudDriveType.uc => ('UC 网盘 Cookie', '目标文件夹 FID（根目录填 0）'),
      CloudDriveType.pan123 => ('123 云盘 Token', '目标文件夹 ID（根目录填 0）'),
      CloudDriveType.xunlei => ('迅雷云盘 Token / Cookie', '目标文件夹 ID（根目录留空）'),
      _ => ('账号凭证', '目标目录'),
    };

    final saved = await showGlassModalSheet<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SingleChildScrollView(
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
              Row(
                children: [
                  DriveBadge(type: type),
                  const SizedBox(width: 8),
                  Text(
                    '配置一键转存账号',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 手机直接网页登录自动抓取凭证按钮
              SizedBox(
                width: double.infinity,
                child: LiquidButton(
                  primary: true,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  onPressed: () async {
                    final captured = await Navigator.push<String>(
                      ctx,
                      CupertinoPageRoute<String>(
                        builder: (_) => DriveWebViewLoginPage(driveType: type),
                      ),
                    );
                    if (captured != null && captured.isNotEmpty) {
                      setModalState(() => credCtrl.text = captured);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text('已自动提取 ${type.label} 登录凭证！'),
                            backgroundColor: const Color(0xFF16A34A),
                          ),
                        );
                      }
                    }
                  },
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(CupertinoIcons.device_phone_portrait, size: 16),
                      SizedBox(width: 6),
                      Text('手机直接登录自动获取凭证（免电脑 F12）'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: credCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: credLabel,
                  hintText: '点上方按钮自动获取，也可手动粘贴',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: type == CloudDriveType.baidu
                        ? TextField(
                            controller: folderPathCtrl,
                            decoration: InputDecoration(
                              labelText: folderLabel,
                              border: const OutlineInputBorder(),
                            ),
                          )
                        : TextField(
                            controller: folderIdCtrl,
                            decoration: InputDecoration(
                              labelText: folderLabel,
                              helperText: folderPathCtrl.text.isNotEmpty
                                  ? '当前路径：${folderPathCtrl.text}'
                                  : null,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  LiquidButton(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                    onPressed: () async {
                      if (credCtrl.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(content: Text('请先登录或粘贴账号凭证后再浏览目录')),
                        );
                        return;
                      }
                      final tempAccount = current.copyWith(
                        credential: credCtrl.text.trim(),
                      );
                      final picked = await showCloudFolderPicker(
                        context: ctx,
                        transferManager: widget.transferManager,
                        driveType: type,
                        account: tempAccount,
                      );
                      if (picked != null) {
                        setModalState(() {
                          folderIdCtrl.text = picked.id;
                          folderPathCtrl.text = picked.path;
                        });
                      }
                    },
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(CupertinoIcons.folder_open, size: 18),
                        SizedBox(height: 2),
                        Text('选目录', style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: LiquidButton(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      onPressed: () {
                        credCtrl.clear();
                        Navigator.pop(ctx, true);
                      },
                      child: const Center(child: Text('清除凭证')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: LiquidButton(
                      primary: true,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Center(child: Text('保存配置')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (saved == true) {
      await widget.settingsService.saveAccount(
        current.copyWith(
          credential: credCtrl.text.trim(),
          targetFolderId: folderIdCtrl.text.trim(),
          targetFolderPath: folderPathCtrl.text.trim(),
        ),
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${type.label} 账号配置已更新')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final topPad = liquidTopInset(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: '设置与网盘账号'),
      body: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(14, topPad + 14, 14, 118),
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Text(
              '搜索引擎模式',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          GlassContainer(
            padding: const EdgeInsets.all(14),
            borderRadius: 22,
            blurSigma: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LiquidSegmentedControl<SearchMode>(
                  value: _searchMode,
                  items: const [
                    (
                      value: SearchMode.builtin,
                      icon: CupertinoIcons.device_phone_portrait,
                      label: '手机内置直连',
                    ),
                    (
                      value: SearchMode.pansouServer,
                      icon: CupertinoIcons.globe,
                      label: '自定义服务器',
                    ),
                  ],
                  onChanged: (next) async {
                    await widget.settingsService.setSearchMode(next);
                    setState(() => _searchMode = next);
                  },
                ),
                const SizedBox(height: 12),
                if (_searchMode == SearchMode.builtin) ...[
                  Text(
                    '已内置 10 大直连资源引擎（支持多页深挖）+ 24 个全领域公开频道，无需开启电脑或配置服务器，4G/5G/Wi-Fi 均可直接搜全网资源。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '同时并发检索公开 TG 频道',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '开启网络代理时可额外搜到 24 个全品类频道（无代理时自动静默跳过）',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      CupertinoSwitch(
                        activeTrackColor: theme.colorScheme.primary,
                        value: _includeTelegram,
                        onChanged: (v) async {
                          await widget.settingsService.setIncludeTelegram(v);
                          setState(() => _includeTelegram = v);
                        },
                      ),
                    ],
                  ),
                ] else ...[
                  TextField(
                    controller: _pansouCtrl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'PanSou 服务地址',
                      hintText: '例如：https://你的域名 或 http://192.168.1.10:8888',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: LiquidButton(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          onPressed: _testing ? null : _testPansou,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_testing)
                                const CupertinoActivityIndicator(radius: 8)
                              else
                                const Icon(CupertinoIcons.wifi, size: 15),
                              const SizedBox(width: 6),
                              const Text('测试连通性'),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LiquidButton(
                          primary: true,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          onPressed: _savePansouUrl,
                          child: const Center(child: Text('保存地址')),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Text(
              '一键转存网盘账号（支持 6 大网盘直登与选目录）',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          GlassContainer(
            borderRadius: 22,
            blurSigma: 22,
            child: Column(
              children: [
                for (var i = 0; i < CloudDriveType.transferableDrives.length; i++) ...[
                  () {
                    final type = CloudDriveType.transferableDrives[i];
                    final acc = _accounts[type];
                    final configured = acc?.isConfigured ?? false;
                    final dirText = (acc?.targetFolderPath.isNotEmpty ?? false)
                        ? acc!.targetFolderPath
                        : (acc?.targetFolderId ?? '/');
                    return ListTile(
                      leading: DriveBadge(type: type, compact: true),
                      title: Text(type.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        configured
                            ? '已配置 · 保存到：$dirText'
                            : '点击手机直登抓凭证 & 可视化选目录',
                        style: TextStyle(
                          fontSize: 12,
                          color: configured
                              ? const Color(0xFF16A34A)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: const Icon(CupertinoIcons.chevron_forward, size: 16),
                      onTap: () => _editAccount(type),
                    );
                  }(),
                  if (i < CloudDriveType.transferableDrives.length - 1)
                    Divider(
                      height: 1,
                      indent: 16,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.12)
                          : Colors.white.withValues(alpha: 0.65),
                    ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Text(
              '收集偏好',
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          GlassContainer(
            borderRadius: 22,
            blurSigma: 22,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '转存成功后自动收藏入库',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '一键转存成功时同步保存到本地 SQLite 资源库并标记为有效',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                CupertinoSwitch(
                  activeTrackColor: theme.colorScheme.primary,
                  value: _autoCollect,
                  onChanged: (v) async {
                    await widget.settingsService.setAutoCollectOnTransfer(v);
                    setState(() => _autoCollect = v);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
