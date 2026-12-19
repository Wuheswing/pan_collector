import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/cloud_drive_type.dart';
import '../widgets/glass_widgets.dart';

/// 手机内置网页登录网盘并一键自动抓取 Cookie / Token
class DriveWebViewLoginPage extends StatefulWidget {
  const DriveWebViewLoginPage({super.key, required this.driveType});

  final CloudDriveType driveType;

  @override
  State<DriveWebViewLoginPage> createState() => _DriveWebViewLoginPageState();
}

class _DriveWebViewLoginPageState extends State<DriveWebViewLoginPage> {
  static const _cookieChannel = MethodChannel('com.pancollector/cookies');

  late final WebViewController _controller;
  double _progress = 0;
  bool _extracting = false;

  (String url, List<String> cookieDomains, String tip) get _meta =>
      switch (widget.driveType) {
        CloudDriveType.quark => (
            'https://pan.quark.cn/',
            ['quark.cn'],
            '登录夸克账号并进入文件列表后，点右上角「提取凭证」',
          ),
        CloudDriveType.aliyun => (
            'https://www.alipan.com/drive/home',
            ['alipan.com', 'aliyundrive.com'],
            '登录阿里云盘进入主页后，点右上角「提取凭证」自动读取 Refresh Token',
          ),
        CloudDriveType.baidu => (
            'https://pan.baidu.com/disk/main',
            ['baidu.com'],
            '登录百度网盘看到个人文件后，点右上角「提取凭证」',
          ),
        CloudDriveType.uc => (
            'https://drive.uc.cn/',
            ['uc.cn'],
            '登录 UC 网盘并进入文件列表后，点右上角「提取凭证」',
          ),
        CloudDriveType.pan123 => (
            'https://www.123pan.com/',
            ['123pan.com'],
            '登录 123 云盘进入文件页后，点右上角「提取凭证」',
          ),
        CloudDriveType.xunlei => (
            'https://pan.xunlei.com/',
            ['xunlei.com'],
            '登录迅雷云盘进入文件列表后，点右上角「提取凭证」',
          ),
        _ => ('https://pan.quark.cn/', ['quark.cn'], '登录后点右上角提取'),
      };

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p / 100.0);
          },
          onNavigationRequest: (req) {
            final lower = req.url.toLowerCase();
            // 拦截自定义 scheme 防止网页强制跳转打开外部网盘 App
            if (!lower.startsWith('http://') &&
                !lower.startsWith('https://') &&
                !lower.startsWith('about:')) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(_meta.$1));
  }

  Future<String> _readNativeCookies(List<String> domains) async {
    try {
      final res = await _cookieChannel.invokeMethod<String>(
        'getCookies',
        {'domains': domains},
      );
      if (res != null && res.trim().isNotEmpty) {
        return res.trim();
      }
    } catch (_) {}

    // 兜底：通过 JS 读取 document.cookie
    try {
      final raw = await _controller.runJavaScriptReturningResult('document.cookie');
      return _unwrapJsString(raw);
    } catch (_) {
      return '';
    }
  }

  String _unwrapJsString(Object? raw) {
    if (raw == null) return '';
    var s = raw.toString().trim();
    if (s == 'null' || s == 'undefined') return '';
    if (s.startsWith('"') && s.endsWith('"')) {
      try {
        final decoded = jsonDecode(s);
        if (decoded is String) return decoded.trim();
      } catch (_) {}
      s = s.substring(1, s.length - 1);
    }
    return s.trim();
  }

  Future<void> _extractCredential() async {
    setState(() => _extracting = true);
    try {
      String credential = '';
      switch (widget.driveType) {
        case CloudDriveType.aliyun:
          final raw = await _controller.runJavaScriptReturningResult('''
            (function() {
              try {
                var t = localStorage.getItem('token');
                if (t) {
                  var obj = JSON.parse(t);
                  if (obj && obj.refresh_token) return obj.refresh_token;
                }
              } catch (e) {}
              return '';
            })();
          ''');
          credential = _unwrapJsString(raw);
          break;

        case CloudDriveType.pan123:
          final raw = await _controller.runJavaScriptReturningResult(r'''
            (function() {
              try {
                var a = localStorage.getItem('authorToken') || localStorage.getItem('token') || '';
                if (a) return a.replace(/^"|"$/g, '');
                for (var i = 0; i < localStorage.length; i++) {
                  var k = localStorage.key(i);
                  if (k && k.toLowerCase().indexOf('token') >= 0) {
                    var v = localStorage.getItem(k);
                    if (v && v.length > 20) return v.replace(/^"|"$/g, '');
                  }
                }
              } catch (e) {}
              return '';
            })();
          ''');
          credential = _unwrapJsString(raw);
          break;

        case CloudDriveType.xunlei:
          final raw = await _controller.runJavaScriptReturningResult('''
            (function() {
              try {
                for (var i = 0; i < localStorage.length; i++) {
                  var k = localStorage.key(i);
                  if (k && k.indexOf('credentials_') === 0) {
                    var obj = JSON.parse(localStorage.getItem(k));
                    if (obj && obj.access_token) return obj.access_token;
                  }
                }
              } catch (e) {}
              return '';
            })();
          ''');
          credential = _unwrapJsString(raw);
          if (credential.isEmpty) {
            credential = await _readNativeCookies(_meta.$2);
          }
          break;

        default:
          credential = await _readNativeCookies(_meta.$2);
          break;
      }

      if (!mounted) return;
      if (credential.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('未检测到登录凭证，请确认已登录并进入网盘文件首页后再点提取'),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      HapticFeedback.mediumImpact();
      Navigator.pop(context, credential);
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(
            '登录${widget.driveType.label}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          backgroundColor: theme.colorScheme.surface.withValues(alpha: 0.85),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Center(
                child: LiquidButton(
                  primary: true,
                  borderRadius: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  onPressed: _extracting ? null : _extractCredential,
                  child: _extracting
                      ? const CupertinoActivityIndicator(radius: 8)
                      : const Text('提取凭证'),
                ),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(30),
            child: Column(
              children: [
                if (_progress < 1.0)
                  LinearProgressIndicator(value: _progress, minHeight: 2),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                  child: Text(
                    _meta.$3,
                    style: TextStyle(fontSize: 11.5, color: theme.colorScheme.primary),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: WebViewWidget(controller: _controller),
      ),
    );
  }
}
