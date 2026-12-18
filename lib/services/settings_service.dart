import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/cloud_drive_type.dart';
import '../models/drive_account.dart';

enum SearchMode {
  /// 默认：手机直接并发请求多个内置资源源（无需电脑/服务器）
  builtin,
  /// 可选：连接自建或远程 PanSou 后端服务器
  pansouServer;

  static SearchMode fromKey(String? key) {
    if (key == SearchMode.pansouServer.name) return SearchMode.pansouServer;
    return SearchMode.builtin;
  }
}

class SettingsService {
  static const _kSearchMode = 'search_engine_mode';
  static const _kIncludeTelegram = 'builtin_include_tg';
  static const _kPansouUrl = 'pansou_base_url';
  static const _kAutoCollectOnTransfer = 'auto_collect_on_transfer';
  static const _kSearchHistory = 'search_history';
  static const _kAccountPrefix = 'drive_account_';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<SearchMode> getSearchMode() async {
    final prefs = await _getPrefs();
    return SearchMode.fromKey(prefs.getString(_kSearchMode));
  }

  Future<void> setSearchMode(SearchMode mode) async {
    final prefs = await _getPrefs();
    await prefs.setString(_kSearchMode, mode.name);
  }

  Future<bool> isIncludeTelegram() async {
    final prefs = await _getPrefs();
    return prefs.getBool(_kIncludeTelegram) ?? true;
  }

  Future<void> setIncludeTelegram(bool enabled) async {
    final prefs = await _getPrefs();
    await prefs.setBool(_kIncludeTelegram, enabled);
  }

  Future<String> getPansouUrl() async {
    final prefs = await _getPrefs();
    return prefs.getString(_kPansouUrl) ?? '';
  }

  Future<void> setPansouUrl(String url) async {
    final prefs = await _getPrefs();
    final cleaned = url.trim().replaceAll(RegExp(r'/+$'), '');
    await prefs.setString(_kPansouUrl, cleaned);
  }

  Future<bool> isAutoCollectOnTransfer() async {
    final prefs = await _getPrefs();
    return prefs.getBool(_kAutoCollectOnTransfer) ?? true;
  }

  Future<void> setAutoCollectOnTransfer(bool enabled) async {
    final prefs = await _getPrefs();
    await prefs.setBool(_kAutoCollectOnTransfer, enabled);
  }

  Future<List<String>> getSearchHistory() async {
    final prefs = await _getPrefs();
    return prefs.getStringList(_kSearchHistory) ?? const [];
  }

  Future<void> addSearchHistory(String keyword) async {
    final trimmed = keyword.trim();
    if (trimmed.isEmpty) return;
    final prefs = await _getPrefs();
    final current = List<String>.from(prefs.getStringList(_kSearchHistory) ?? const []);
    current.remove(trimmed);
    current.insert(0, trimmed);
    if (current.length > 15) {
      current.removeRange(15, current.length);
    }
    await prefs.setStringList(_kSearchHistory, current);
  }

  Future<void> clearSearchHistory() async {
    final prefs = await _getPrefs();
    await prefs.remove(_kSearchHistory);
  }

  Future<DriveAccountConfig> getAccount(CloudDriveType type) async {
    final prefs = await _getPrefs();
    final raw = prefs.getString('$_kAccountPrefix${type.key}');
    if (raw == null || raw.isEmpty) {
      return DriveAccountConfig(
        driveType: type,
        targetFolderId: type == CloudDriveType.aliyun ? 'root' : '0',
        targetFolderPath: '/云盘搜藏',
      );
    }
    try {
      return DriveAccountConfig.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return DriveAccountConfig(driveType: type);
    }
  }

  Future<void> saveAccount(DriveAccountConfig config) async {
    final prefs = await _getPrefs();
    await prefs.setString(
      '$_kAccountPrefix${config.driveType.key}',
      jsonEncode(config.toJson()),
    );
  }

  Future<Map<CloudDriveType, DriveAccountConfig>> getSupportedAccounts() async {
    final types = [
      CloudDriveType.quark,
      CloudDriveType.aliyun,
      CloudDriveType.baidu,
    ];
    final result = <CloudDriveType, DriveAccountConfig>{};
    for (final t in types) {
      result[t] = await getAccount(t);
    }
    return result;
  }
}
