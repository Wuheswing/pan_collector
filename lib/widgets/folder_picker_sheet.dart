import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';
import '../models/drive_account.dart';
import '../services/transfer/cloud_drive_adapter.dart';
import '../services/transfer/transfer_manager.dart';
import 'drive_badge.dart';
import 'glass_widgets.dart';

/// 可视化网盘目录选择器（支持逐层进入个人网盘文件夹并一键选定）
Future<CloudFolder?> showCloudFolderPicker({
  required BuildContext context,
  required TransferManager transferManager,
  required CloudDriveType driveType,
  required DriveAccountConfig account,
}) {
  return showGlassModalSheet<CloudFolder>(
    context: context,
    builder: (ctx) => _CloudFolderPickerBody(
      transferManager: transferManager,
      driveType: driveType,
      account: account,
    ),
  );
}

class _CloudFolderPickerBody extends StatefulWidget {
  const _CloudFolderPickerBody({
    required this.transferManager,
    required this.driveType,
    required this.account,
  });

  final TransferManager transferManager;
  final CloudDriveType driveType;
  final DriveAccountConfig account;

  @override
  State<_CloudFolderPickerBody> createState() => _CloudFolderPickerBodyState();
}

class _CloudFolderPickerBodyState extends State<_CloudFolderPickerBody> {
  final List<CloudFolder> _stack = [];
  List<CloudFolder> _children = [];
  bool _loading = true;
  String? _error;

  CloudFolder get _rootFolder => CloudFolder(
        id: switch (widget.driveType) {
          CloudDriveType.aliyun => 'root',
          CloudDriveType.baidu => '/',
          CloudDriveType.xunlei => '',
          _ => '0',
        },
        name: '网盘根目录',
        path: '/',
      );

  CloudFolder get _current => _stack.isEmpty ? _rootFolder : _stack.last;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.transferManager.listFolders(
        driveType: widget.driveType,
        account: widget.account,
        parentId: _current.id,
        parentPath: _current.path,
      );
      if (!mounted) return;
      setState(() {
        _children = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.68,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                if (_stack.isNotEmpty)
                  IconButton(
                    icon: const Icon(CupertinoIcons.back, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() => _stack.removeLast());
                      _loadCurrent();
                    },
                  ),
                DriveBadge(type: widget.driveType, compact: true),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _current.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  icon: const Icon(CupertinoIcons.refresh, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: _loadCurrent,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CupertinoActivityIndicator(radius: 13))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                CupertinoIcons.exclamationmark_triangle,
                                size: 36,
                                color: Colors.orange,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 13),
                              ),
                              const SizedBox(height: 12),
                              LiquidButton(
                                onPressed: _loadCurrent,
                                child: const Text('重试加载'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _children.isEmpty
                        ? Center(
                            child: Text(
                              '此目录下没有子文件夹，可直接选定当前目录',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : ListView.separated(
                            physics: const BouncingScrollPhysics(),
                            itemCount: _children.length,
                            separatorBuilder: (_, _) => const Divider(height: 1, indent: 52),
                            itemBuilder: (context, index) {
                              final f = _children[index];
                              return ListTile(
                                leading: Icon(
                                  CupertinoIcons.folder_fill,
                                  color: widget.driveType.color,
                                ),
                                title: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                                trailing: const Icon(CupertinoIcons.chevron_forward, size: 16),
                                onTap: () {
                                  setState(() => _stack.add(f));
                                  _loadCurrent();
                                },
                              );
                            },
                          ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
            child: SizedBox(
              width: double.infinity,
              child: LiquidButton(
                primary: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                onPressed: () => Navigator.pop(context, _current),
                child: Center(
                  child: Text('选定当前目录：${_current.path}'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
