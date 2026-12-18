import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';
import '../models/drive_account.dart';
import '../services/pansou_service.dart';
import '../services/settings_service.dart';
import '../widgets/drive_badge.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.settingsService,
    required this.panSouService,
  });

  final SettingsService settingsService;
  final PanSouService panSouService;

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

    final (credLabel, credHint, folderLabel) = switch (type) {
      CloudDriveType.quark => (
          '夸克网盘 Cookie',
          '在浏览器登录 pan.quark.cn，F12 复制请求头中的完整 Cookie',
          '目标文件夹 FID（根目录填 0）',
        ),
      CloudDriveType.aliyun => (
          '阿里云盘 Refresh Token',
          '在 alipan.com 控制台 localStorage.token 中复制 refresh_token',
          '目标文件夹 File ID（根目录填 root）',
        ),
      CloudDriveType.baidu => (
          '百度网盘 Cookie',
          '在 pan.baidu.com 登录，复制包含 BDUSS 和 STOKEN 的完整 Cookie',
          '目标保存路径（如 /云盘搜藏，需先在网盘建好目录）',
        ),
      _ => ('账号凭证', '', '目标目录'),
    };

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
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
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: credCtrl,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: credLabel,
                  helperText: credHint,
                  helperMaxLines: 2,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              if (type == CloudDriveType.baidu)
                TextField(
                  controller: folderPathCtrl,
                  decoration: InputDecoration(
                    labelText: folderLabel,
                    border: const OutlineInputBorder(),
                  ),
                )
              else
                TextField(
                  controller: folderIdCtrl,
                  decoration: InputDecoration(
                    labelText: folderLabel,
                    border: const OutlineInputBorder(),
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        credCtrl.clear();
                        Navigator.pop(ctx, true);
                      },
                      child: const Text('清除凭证'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('保存配置'),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('设置与网盘账号', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // 1. 搜索引擎模式选择
          Text('搜索引擎模式', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.65)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SegmentedButton<SearchMode>(
                    segments: const [
                      ButtonSegment(
                        value: SearchMode.builtin,
                        icon: Icon(Icons.phone_iphone_rounded, size: 18),
                        label: Text('手机内置直连'),
                      ),
                      ButtonSegment(
                        value: SearchMode.pansouServer,
                        icon: Icon(Icons.dns_outlined, size: 18),
                        label: Text('自定义服务器'),
                      ),
                    ],
                    selected: {_searchMode},
                    onSelectionChanged: (s) async {
                      final next = s.first;
                      await widget.settingsService.setSearchMode(next);
                      setState(() => _searchMode = next);
                    },
                  ),
                  const SizedBox(height: 10),
                  if (_searchMode == SearchMode.builtin) ...[
                    Text(
                      '已内置影盘社、爱看聚合、小云搜索、美体资源、海豚搜等多个直连源，无需开启电脑或配置服务器，4G/5G/Wi-Fi 均可直接搜全网资源。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('同时并发检索公开 TG 频道', style: TextStyle(fontSize: 14)),
                      subtitle: const Text(
                        '手机开启网络代理时可额外搜到最新 TG 频道资源（未开代理时自动静默跳过）',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: _includeTelegram,
                      onChanged: (v) async {
                        await widget.settingsService.setIncludeTelegram(v);
                        setState(() => _includeTelegram = v);
                      },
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
                          child: OutlinedButton.icon(
                            onPressed: _testing ? null : _testPansou,
                            icon: _testing
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.wifi_tethering_rounded, size: 18),
                            label: const Text('测试连通性'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: _savePansouUrl,
                            child: const Text('保存地址'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),
          // 2. 网盘转存账号配置
          Text('一键转存网盘账号', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.65)),
            ),
            child: Column(
              children: [
                for (final type in [
                  CloudDriveType.quark,
                  CloudDriveType.aliyun,
                  CloudDriveType.baidu,
                ]) ...[
                  ListTile(
                    leading: DriveBadge(type: type, compact: true),
                    title: Text(type.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      (_accounts[type]?.isConfigured ?? false)
                          ? '已配置 · 目标目录：${type == CloudDriveType.baidu ? _accounts[type]!.targetFolderPath : _accounts[type]!.targetFolderId}'
                          : '未配置凭证，点击设置 Cookie / Token',
                      style: TextStyle(
                        fontSize: 12,
                        color: (_accounts[type]?.isConfigured ?? false)
                            ? const Color(0xFF16A34A)
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _editAccount(type),
                  ),
                  if (type != CloudDriveType.baidu) const Divider(height: 1, indent: 16),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),
          // 3. 偏好设置
          Text('收集偏好', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.65)),
            ),
            child: SwitchListTile(
              title: const Text('转存成功后自动收藏入库', style: TextStyle(fontSize: 14)),
              subtitle: const Text('一键转存成功时同步保存到本地 SQLite 资源库并标记为有效', style: TextStyle(fontSize: 12)),
              value: _autoCollect,
              onChanged: (v) async {
                await widget.settingsService.setAutoCollectOnTransfer(v);
                setState(() => _autoCollect = v);
              },
            ),
          ),
        ],
      ),
    );
  }
}
