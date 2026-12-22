import 'dart:convert';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/cloud_drive_type.dart';
import '../models/pan_resource.dart';
import '../services/clipboard_sniffer_service.dart';
import '../widgets/drive_badge.dart';
import '../widgets/glass_widgets.dart';

/// 应用内网盘/平台资源浏览页
/// - 无需跳转 Safari，与手机直登共享登录态
/// - 支持提取码自动辅助填充
/// - 支持「嗅探本页网盘」：逛小红书/知乎/微博/B站/论坛时一键提取网页里藏着的所有网盘链接
class InAppResourceBrowserPage extends StatefulWidget {
  const InAppResourceBrowserPage({
    super.key,
    required this.resource,
    this.isCollected = false,
    this.onCollect,
    this.onTransfer,
    this.onSniffedCollect,
    this.onSniffedTransfer,
  });

  final PanResource resource;
  final bool isCollected;
  final VoidCallback? onCollect;
  final VoidCallback? onTransfer;
  final Future<void> Function(PanResource item)? onSniffedCollect;
  final Future<void> Function(PanResource item)? onSniffedTransfer;

  @override
  State<InAppResourceBrowserPage> createState() => _InAppResourceBrowserPageState();
}

class _InAppResourceBrowserPageState extends State<InAppResourceBrowserPage> {
  late final WebViewController _controller;
  double _progress = 0;
  bool _canGoBack = false;
  bool _canGoForward = false;
  bool _collected = false;
  bool _sniffing = false;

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

  /// 一键嗅探当前网页中的所有网盘分享链接（适合逛小红书/知乎/微博/B站/论坛帖时直接抓取转存）
  Future<void> _sniffCurrentPageLinks() async {
    if (_sniffing) return;
    HapticFeedback.lightImpact();
    setState(() => _sniffing = true);
    try {
      final raw = await _controller.runJavaScriptReturningResult(r'''
        (function() {
          try {
            var parts = [document.title || '', document.body ? document.body.innerText : ''];
            var anchors = document.querySelectorAll('a[href]');
            for (var i = 0; i < anchors.length; i++) {
              parts.push(anchors[i].href);
            }
            return parts.join('\n');
          } catch (e) {
            return '';
          }
        })();
      ''');

      var text = raw.toString();
      if (text.startsWith('"') && text.endsWith('"')) {
        try {
          final decoded = jsonDecode(text);
          if (decoded is String) text = decoded;
        } catch (_) {}
      }

      final found = ClipboardSnifferService.parseClipboardText(text);
      if (!mounted) return;

      if (found.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('当前页面未发现夸克/阿里/百度/UC/迅雷/123等网盘分享链接（可先点进具体帖子再嗅探）'),
            duration: Duration(seconds: 3),
          ),
        );
        return;
      }

      await showGlassModalSheet<void>(
        context: context,
        builder: (ctx) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.62,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Row(
                  children: [
                    Icon(CupertinoIcons.sparkles, size: 19, color: Theme.of(ctx).colorScheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      '从当前页面嗅探到 ${found.length} 条网盘链接',
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  itemCount: found.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
                  itemBuilder: (context, index) {
                    final item = found[index];
                    return ListTile(
                      title: Row(
                        children: [
                          DriveBadge(type: item.driveType, compact: true),
                          if (item.password.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Text(
                              '码:${item.password}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Theme.of(ctx).colorScheme.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${item.title}\n${item.url}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.onSniffedCollect != null)
                            IconButton(
                              tooltip: '收藏',
                              icon: const Icon(CupertinoIcons.bookmark, size: 19),
                              onPressed: () async {
                                await widget.onSniffedCollect!(item);
                              },
                            ),
                          if (widget.onSniffedTransfer != null &&
                              item.driveType.supportsDirectTransfer)
                            IconButton(
                              tooltip: '一键转存',
                              icon: Icon(
                                CupertinoIcons.cloud_download_fill,
                                size: 20,
                                color: Theme.of(ctx).colorScheme.primary,
                              ),
                              onPressed: () async {
                                await widget.onSniffedTransfer!(item);
                              },
                            ),
                          IconButton(
                            tooltip: '复制',
                            icon: const Icon(CupertinoIcons.doc_on_doc, size: 18),
                            onPressed: () async {
                              final cp = item.password.isEmpty
                                  ? item.url
                                  : '${item.url} 提取码: ${item.password}';
                              await Clipboard.setData(ClipboardData(text: cp));
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(content: Text('已复制链接')),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _sniffing = false);
    }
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
    final isPlatform = widget.resource.driveType.isContentPlatform ||
        widget.resource.driveType == CloudDriveType.other;

    return AuroraBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          systemOverlayStyle:
              isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          backgroundColor: isDark
              ? const Color(0xFF0C1221).withValues(alpha: 0.88)
              : Colors.white.withValues(alpha: 0.90),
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
              tooltip: '在外部浏览器/客户端打开',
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
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0C1221).withValues(alpha: 0.94)
                  : Colors.white.withValues(alpha: 0.95),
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
                // 嗅探当前网页中隐藏的所有网盘分享链接
                LiquidButton(
                  primary: isPlatform,
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  onPressed: _sniffing ? null : _sniffCurrentPageLinks,
                  child: Row(
                    children: [
                      if (_sniffing)
                        const CupertinoActivityIndicator(radius: 7)
                      else
                        const Icon(CupertinoIcons.sparkles, size: 14),
                      const SizedBox(width: 4),
                      const Text('嗅探网盘', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
                if (widget.onCollect != null) ...[
                  const SizedBox(width: 6),
                  LiquidButton(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    onPressed: _collected
                        ? null
                        : () {
                            widget.onCollect?.call();
                            setState(() => _collected = true);
                          },
                    child: Icon(
                      _collected ? CupertinoIcons.bookmark_fill : CupertinoIcons.bookmark,
                      size: 15,
                    ),
                  ),
                ],
                if (widget.onTransfer != null &&
                    widget.resource.driveType.supportsDirectTransfer) ...[
                  const SizedBox(width: 6),
                  LiquidButton(
                    primary: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
                        Text('转存', style: TextStyle(fontSize: 12)),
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
