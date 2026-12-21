import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/pan_resource.dart';
import '../widgets/drive_badge.dart';
import '../widgets/glass_widgets.dart';

/// 应用内网盘资源浏览页（无需跳转 Safari，与手机直登共享登录态，支持提取码自动辅助填充）
class InAppResourceBrowserPage extends StatefulWidget {
  const InAppResourceBrowserPage({
    super.key,
    required this.resource,
    this.isCollected = false,
    this.onCollect,
    this.onTransfer,
  });

  final PanResource resource;
  final bool isCollected;
  final VoidCallback? onCollect;
  final VoidCallback? onTransfer;

  @override
  State<InAppResourceBrowserPage> createState() => _InAppResourceBrowserPageState();
}

class _InAppResourceBrowserPageState extends State<InAppResourceBrowserPage> {
  late final WebViewController _controller;
  double _progress = 0;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _collected = false;

  @override
  void initState() {
    super.initState();
    _collected = widget.isCollected;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p / 100.0);
          },
          onPageFinished: (_) async {
            await _syncNavState();
            if (widget.resource.password.trim().isNotEmpty) {
              await _tryAutoFillPassword(widget.resource.password.trim());
            }
          },
          onNavigationRequest: (req) {
            final lower = req.url.toLowerCase();
            // 阻止网盘网页自动劫持跳去 App Store 或强制唤起外部客户端
            if (!lower.startsWith('http://') &&
                !lower.startsWith('https://') &&
                !lower.startsWith('about:')) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.resource.url));
  }

  Future<void> _syncNavState() async {
    final back = await _controller.canGoBack();
    final forward = await _controller.canGoForward();
    if (!mounted) return;
    setState(() {
      _canGoBack = back;
      _canGoForward = forward;
    });
  }

  /// 页面加载后，温和尝试帮用户将提取码填入常见的网盘访问码输入框
  Future<void> _tryAutoFillPassword(String pwd) async {
    final safePwd = jsonEncode(pwd);
    try {
      await _controller.runJavaScript('''
        (function() {
          try {
            var inputs = document.querySelectorAll('input[type="text"], input[type="password"], input:not([type])');
            for (var i = 0; i < inputs.length; i++) {
              var el = inputs[i];
              var ph = (el.placeholder || '').toLowerCase();
              var name = (el.name || '').toLowerCase();
              if (ph.indexOf('提取码') >= 0 || ph.indexOf('密码') >= 0 || ph.indexOf('访问码') >= 0 || ph.indexOf('code') >= 0 || name.indexOf('pwd') >= 0 || name.indexOf('code') >= 0) {
                if (!el.value) {
                  var setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value').set;
                  setter.call(el, $safePwd);
                  el.dispatchEvent(new Event('input', { bubbles: true }));
                  el.dispatchEvent(new Event('change', { bubbles: true }));
                }
                break;
              }
            }
          } catch (e) {}
        })();
      ''');
    } catch (_) {}
  }

  Future<void> _copyPassword() async {
    HapticFeedback.lightImpact();
    await Clipboard.setData(ClipboardData(text: widget.resource.password));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已复制提取码：${widget.resource.password}'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openExternal() async {
    HapticFeedback.lightImpact();
    final uri = Uri.tryParse(widget.resource.url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasPwd = widget.resource.password.trim().isNotEmpty;

    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          systemOverlayStyle:
              isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          backgroundColor: isDark
              ? const Color(0xFF0C1221).withValues(alpha: 0.85)
              : Colors.white.withValues(alpha: 0.88),
          elevation: 0,
          titleSpacing: 0,
          title: Row(
            children: [
              DriveBadge(type: widget.resource.driveType, compact: true),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.resource.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: '在外部浏览器/网盘 App 打开',
              onPressed: _openExternal,
              icon: const Icon(CupertinoIcons.compass, size: 21),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(hasPwd ? 38 : 2),
            child: Column(
              children: [
                if (_progress < 1.0)
                  LinearProgressIndicator(value: _progress, minHeight: 2)
                else
                  const SizedBox(height: 2),
                if (hasPwd)
                  Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.16 : 0.08),
                    child: Row(
                      children: [
                        Icon(
                          CupertinoIcons.lock_open_fill,
                          size: 14,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '提取码：${widget.resource.password}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: _copyPassword,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              gradient: kAccentPillGradient,
                            ),
                            child: const Text(
                              '复制提取码',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        body: WebViewWidget(controller: _controller),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0C1221).withValues(alpha: 0.92)
                  : Colors.white.withValues(alpha: 0.94),
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.10)
                      : Colors.black.withValues(alpha: 0.08),
                  width: 0.6,
                ),
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: '后退',
                  onPressed: _canGoBack ? () => _controller.goBack() : null,
                  icon: const Icon(CupertinoIcons.chevron_back, size: 20),
                ),
                IconButton(
                  tooltip: '前进',
                  onPressed: _canGoForward ? () => _controller.goForward() : null,
                  icon: const Icon(CupertinoIcons.chevron_forward, size: 20),
                ),
                IconButton(
                  tooltip: '刷新',
                  onPressed: () => _controller.reload(),
                  icon: const Icon(CupertinoIcons.refresh, size: 19),
                ),
                const Spacer(),
                if (widget.onCollect != null)
                  LiquidButton(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    onPressed: _collected
                        ? null
                        : () {
                            widget.onCollect?.call();
                            setState(() => _collected = true);
                          },
                    child: Row(
                      children: [
                        Icon(
                          _collected ? CupertinoIcons.bookmark_fill : CupertinoIcons.bookmark,
                          size: 14,
                        ),
                        const SizedBox(width: 4),
                        Text(_collected ? '已收藏' : '收藏', style: const TextStyle(fontSize: 12.5)),
                      ],
                    ),
                  ),
                if (widget.onTransfer != null) ...[
                  const SizedBox(width: 8),
                  LiquidButton(
                    primary: true,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    onPressed: () {
                      widget.onTransfer?.call();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('已提交一键转存任务，请稍候查看结果'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                    child: const Row(
                      children: [
                        Icon(CupertinoIcons.cloud_download, size: 14),
                        SizedBox(width: 4),
                        Text('一键转存', style: TextStyle(fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
