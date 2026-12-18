import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/cloud_drive_type.dart';
import '../models/drive_account.dart';

class SettingsService {
  static const _kPansouUrl = 'pansou_base_url';
  static const _kDemoMode = 'demo_mode_enabled';
  static const _kAutoCollectOnTransfer = 'auto_collect_on_transfer';
  static const _kSearchHistory = 'search_history';
  static const _kAccountPrefix = 'drive_account_';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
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

  Future<bool> isDemoMode() async {
    final prefs = await _getPrefs();
    // 未填写 PanSou 地址时默认开启演示模式，方便首次体验
    final url = prefs.getString(_kPansouUrl) ?? '';
    return prefs.getBool(_kDemoMode) ?? url.isEmpty;
  }

  Future<void> setDemoMode(bool enabled) async {
    final prefs = await _getPrefs();
    await prefs.setBool(_kDemoMode, enabled);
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
