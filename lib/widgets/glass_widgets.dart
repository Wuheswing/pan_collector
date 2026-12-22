import 'dart:math' as math;
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/cloud_drive_type.dart';

/// 柔和的色彩提亮折射矩阵（保持暗色深邃高级不发灰，浅色冰透自然）
const List<double> _vibrancyMatrixLight = <double>[
  1.22, -0.11, -0.11, 0, 6,
  -0.11, 1.22, -0.11, 0, 6,
  -0.11, -0.11, 1.22, 0, 6,
  0, 0, 0, 1, 0,
];

const List<double> _vibrancyMatrixDark = <double>[
  1.28, -0.14, -0.14, 0, 2,
  -0.14, 1.28, -0.14, 0, 2,
  -0.14, -0.14, 1.28, 0, 2,
  0, 0, 0, 1, 0,
];

/// 效果图同款蓝紫发光渐变（用于搜索按钮、全部网盘激活态、主按钮）
const LinearGradient kAccentPillGradient = LinearGradient(
  begin: Alignment.centerLeft,
  end: Alignment.centerRight,
  colors: [
    Color(0xFF4BA3FF),
    Color(0xFF5D6BFF),
  ],
);

ImageFilter _liquidBackdropFilter({
  required double sigma,
  required bool isDark,
}) {
  return ImageFilter.compose(
    outer: ColorFilter.matrix(
      isDark ? _vibrancyMatrixDark : _vibrancyMatrixLight,
    ),
    inner: ImageFilter.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: TileMode.clamp,
    ),
  );
}

/// 克制高级的曜石深蓝微光背景（深色模式 1:1 复刻效果图，浅色模式为清透冰雾蓝）
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 26),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final baseGradient = isDark
        ? const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.45, 1.0],
            colors: [
              Color(0xFF0B101D),
              Color(0xFF10172B),
              Color(0xFF0A0F1C),
            ],
          )
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFE9F0FA),
              Color(0xFFF1EFF9),
              Color(0xFFE7F2F7),
            ],
          );

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: BoxDecoration(gradient: baseGradient)),
        AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final t = _ctrl.value * 2 * math.pi;
            final dx = math.sin(t) * 18;
            final dy = math.cos(t) * 14;
            return Stack(
              fit: StackFit.expand,
              children: [
                // 左上克制靛蓝环境微光
                Positioned(
                  top: -110 + dy,
                  left: -90 + dx,
                  child: _GlowOrb(
                    size: 320,
                    color: isDark
                        ? const Color(0xFF2B59C3).withValues(alpha: 0.16)
                        : const Color(0xFF60A5FA).withValues(alpha: 0.22),
                  ),
                ),
                // 右中柔紫深海微光
                Positioned(
                  top: 230 - dy,
                  right: -110 - dx,
                  child: _GlowOrb(
                    size: 300,
                    color: isDark
                        ? const Color(0xFF5B48B8).withValues(alpha: 0.14)
                        : const Color(0xFFA78BFA).withValues(alpha: 0.18),
                  ),
                ),
                // 底部中央淡蓝反光（承托底部悬浮液态胶囊）
                Positioned(
                  bottom: -110 + dx * 0.6,
                  left: 30,
                  right: 30,
                  child: Center(
                    child: _GlowOrb(
                      size: 340,
                      color: isDark
                          ? const Color(0xFF28559A).withValues(alpha: 0.16)
                          : const Color(0xFF38BDF8).withValues(alpha: 0.16),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        widget.child,
      ],
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color,
              color.withValues(alpha: 0.0),
            ],
          ),
        ),
      ),
    );
  }
}

/// 精致深透液态玻璃卡片容器（1:1 复刻效果图的半透明暗蓝玻璃与均匀细高光边）
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.padding,
    this.margin,
    this.blurSigma = 22,
    this.opacity,
    this.enableBlur = true,
    this.tintColor,
    this.showTopGloss = true,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blurSigma;
  final double? opacity;
  final bool enableBlur;
  final Color? tintColor;
  final bool showTopGloss;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fillAlpha = opacity ?? (isDark ? 0.42 : 0.62);
    final baseTint = tintColor ?? (isDark ? const Color(0xFF1A2236) : Colors.white);

    final shadowColor = isDark
        ? Colors.black.withValues(alpha: 0.30)
        : const Color(0xFF1E3A8A).withValues(alpha: 0.06);

    Widget glassBody = CustomPaint(
      foregroundPainter: _LiquidSpecularRimPainter(
        borderRadius: borderRadius,
        isDark: isDark,
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0.0, 0.5, 1.0],
            colors: isDark
                ? [
                    Color.lerp(baseTint, Colors.white, 0.07)!
                        .withValues(alpha: (fillAlpha + 0.06).clamp(0.0, 0.92)),
                    baseTint.withValues(alpha: fillAlpha),
                    Color.lerp(baseTint, const Color(0xFF0C1222), 0.25)!
                        .withValues(alpha: (fillAlpha + 0.08).clamp(0.0, 0.95)),
                  ]
                : [
                    Colors.white.withValues(alpha: (fillAlpha + 0.22).clamp(0.0, 0.92)),
                    baseTint.withValues(alpha: fillAlpha),
                    Colors.white.withValues(alpha: (fillAlpha + 0.08).clamp(0.0, 0.80)),
                  ],
          ),
        ),
        child: Stack(
          children: [
            if (showTopGloss)
              Positioned(
                top: 0,
                left: borderRadius * 0.5,
                right: borderRadius * 0.5,
                height: 16,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(borderRadius),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withValues(alpha: isDark ? 0.08 : 0.42),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Padding(
              padding: padding ?? EdgeInsets.zero,
              child: child,
            ),
          ],
        ),
      ),
    );

    if (enableBlur && blurSigma > 0) {
      glassBody = ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: _liquidBackdropFilter(sigma: blurSigma, isDark: isDark),
          child: glassBody,
        ),
      );
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            blurRadius: 20,
            spreadRadius: -4,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: glassBody,
    );
  }
}

/// 细腻优雅的液态玻璃边缘高光（左上/右下柔和亮边 + 四周清晰玻璃轮廓）
class _LiquidSpecularRimPainter extends CustomPainter {
  const _LiquidSpecularRimPainter({
    required this.borderRadius,
    required this.isDark,
  });

  final double borderRadius;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.55),
      Radius.circular(borderRadius),
    );

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.35, 0.65, 1.0],
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.24),
                Colors.white.withValues(alpha: 0.11),
                Colors.white.withValues(alpha: 0.08),
                Colors.white.withValues(alpha: 0.18),
              ]
            : [
                Colors.white.withValues(alpha: 0.92),
                Colors.white.withValues(alpha: 0.55),
                Colors.white.withValues(alpha: 0.35),
                Colors.white.withValues(alpha: 0.78),
              ],
      ).createShader(rect);

    canvas.drawRRect(rrect, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _LiquidSpecularRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius || oldDelegate.isDark != isDark;
}

/// 效果图同款清爽穿透顶栏（23px 粗标题 + 极细底部分割线）
class GlassAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GlassAppBar({
    super.key,
    required this.title,
    this.actions,
  });

  final String title;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRect(
      child: BackdropFilter(
        filter: _liquidBackdropFilter(sigma: 26, isDark: isDark),
        child: Container(
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0C1221).withValues(alpha: 0.56)
                : Colors.white.withValues(alpha: 0.58),
            border: Border(
              bottom: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
                width: 0.7,
              ),
            ),
          ),
          child: AppBar(
            systemOverlayStyle: isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            titleSpacing: 16,
            title: Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 22,
                letterSpacing: -0.3,
              ),
            ),
            centerTitle: false,
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            actions: actions,
          ),
        ),
      ),
    );
  }
}

/// 效果图同款 iOS 26 悬浮大液态玻璃胶囊底栏（透明水滴高光指示器 + 冰蓝选中态）
class GlassBottomNavBar extends StatelessWidget {
  const GlassBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<({IconData icon, IconData activeIcon, String label})> items;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset > 0 ? bottomInset : 12),
      child: GlassContainer(
        borderRadius: 34,
        blurSigma: 32,
        opacity: isDark ? 0.44 : 0.56,
        padding: const EdgeInsets.all(5),
        child: SizedBox(
          height: 58,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / items.length;
              return Stack(
                children: [
                  // 透明高光液态水滴滑动指示器（还原效果图左下角玻璃泡泡质感）
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 340),
                    curve: Curves.easeOutBack,
                    left: currentIndex * itemWidth,
                    top: 0,
                    bottom: 0,
                    width: itemWidth,
                    child: IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(29),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: isDark
                                ? [
                                    Colors.white.withValues(alpha: 0.22),
                                    const Color(0xFF4B6B99).withValues(alpha: 0.24),
                                  ]
                                : [
                                    Colors.white.withValues(alpha: 0.92),
                                    const Color(0xFFDBEAFE).withValues(alpha: 0.65),
                                  ],
                          ),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.30)
                                : Colors.white.withValues(alpha: 0.95),
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? const Color(0xFF569BFF).withValues(alpha: 0.18)
                                  : const Color(0xFF3B82F6).withValues(alpha: 0.14),
                              blurRadius: 14,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: List.generate(items.length, (index) {
                      final item = items[index];
                      final selected = index == currentIndex;
                      final activeColor = isDark
                          ? const Color(0xFF7BC0FF)
                          : const Color(0xFF2563EB);
                      final inactiveColor = isDark
                          ? Colors.white.withValues(alpha: 0.58)
                          : const Color(0xFF475569).withValues(alpha: 0.78);

                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (index != currentIndex) {
                              HapticFeedback.selectionClick();
                            }
                            onTap(index);
                          },
                          child: AnimatedScale(
                            duration: const Duration(milliseconds: 180),
                            scale: selected ? 1.03 : 0.97,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  selected ? item.activeIcon : item.icon,
                                  size: 22,
                                  color: selected ? activeColor : inactiveColor,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  item.label,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight:
                                        selected ? FontWeight.w600 : FontWeight.w500,
                                    color: selected ? activeColor : inactiveColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 各大网盘专属精致彩色迷你徽章图标（还原效果图筛选条左侧彩色小图标）
class DriveMiniIcon extends StatelessWidget {
  const DriveMiniIcon({super.key, required this.type, this.size = 16});

  final CloudDriveType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.30),
        color: switch (type) {
          CloudDriveType.baidu => Colors.white,
          CloudDriveType.quark => const Color(0xFF1F356E),
          _ => type.color,
        },
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.25),
          width: 0.5,
        ),
      ),
      alignment: Alignment.center,
      child: switch (type) {
        CloudDriveType.quark => Container(
            width: size * 0.58,
            height: size * 0.58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: const Color(0xFF569BFF),
                width: size * 0.16,
              ),
            ),
          ),
        CloudDriveType.aliyun => Icon(
            CupertinoIcons.cloud_fill,
            size: size * 0.64,
            color: Colors.white,
          ),
        CloudDriveType.baidu => Icon(
            CupertinoIcons.cloud_fill,
            size: size * 0.68,
            color: const Color(0xFF06A7FF),
          ),
        CloudDriveType.uc => Text(
            'UC',
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.44,
              fontWeight: FontWeight.w900,
              height: 1.0,
            ),
          ),
        CloudDriveType.xunlei => Icon(
            CupertinoIcons.bolt_fill,
            size: size * 0.64,
            color: Colors.white,
          ),
        CloudDriveType.pan123 => Text(
            '123',
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.36,
              fontWeight: FontWeight.w900,
              height: 1.0,
            ),
          ),
        CloudDriveType.pan115 => Text(
            '115',
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.36,
              fontWeight: FontWeight.w900,
              height: 1.0,
            ),
          ),
        CloudDriveType.tianyi => Icon(
            CupertinoIcons.cloud_fill,
            size: size * 0.64,
            color: Colors.white,
          ),
        CloudDriveType.magnet => Icon(
            CupertinoIcons.link,
            size: size * 0.64,
            color: Colors.white,
          ),
        CloudDriveType.bilibili => Icon(
            CupertinoIcons.play_rectangle_fill,
            size: size * 0.64,
            color: Colors.white,
          ),
        CloudDriveType.github => Icon(
            CupertinoIcons.chevron_left_slash_chevron_right,
            size: size * 0.62,
            color: Colors.white,
          ),
        CloudDriveType.douban => Text(
            '豆',
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.56,
              fontWeight: FontWeight.w900,
              height: 1.0,
            ),
          ),
        CloudDriveType.other => Icon(
            CupertinoIcons.folder_fill,
            size: size * 0.60,
            color: Colors.white,
          ),
      },
    );
  }
}

/// 效果图同款精致玻璃胶囊标签（支持前置网盘小图标或热榜彩色排名编号）
class LiquidPillChip extends StatelessWidget {
  const LiquidPillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
    this.rank,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;
  final int? rank;

  Color _rankColor(int r, bool isDark) => switch (r) {
        1 => const Color(0xFFFACC15), // 耀眼金
        2 => const Color(0xFFFB923C), // 琥珀橙
        3 => const Color(0xFFF87171), // 珊瑚红橙
        _ => isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: leading != null ? 11 : 13,
          vertical: 7.5,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: selected
              ? kAccentPillGradient
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? [
                          const Color(0xFF28324B).withValues(alpha: 0.72),
                          const Color(0xFF1C2438).withValues(alpha: 0.68),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.78),
                          Colors.white.withValues(alpha: 0.50),
                        ],
                ),
          border: Border.all(
            color: selected
                ? Colors.white.withValues(alpha: 0.35)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.white.withValues(alpha: 0.85)),
            width: 0.9,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: const Color(0xFF4F7BFF).withValues(alpha: 0.42),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 6),
            ],
            if (rank != null) ...[
              Text(
                '$rank',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: _rankColor(rank!, isDark),
                  height: 1.1,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected
                    ? Colors.white
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.88)
                        : const Color(0xFF1E293B)),
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 液态玻璃分段切换条
class LiquidSegmentedControl<T> extends StatelessWidget {
  const LiquidSegmentedControl({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final List<({T value, IconData icon, String label})> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final selectedIdx = math.max(0, items.indexWhere((e) => e.value == value));

    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        color: isDark
            ? Colors.black.withValues(alpha: 0.30)
            : Colors.black.withValues(alpha: 0.06),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.12)
              : Colors.white.withValues(alpha: 0.65),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth / items.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                left: selectedIdx * w,
                top: 0,
                bottom: 0,
                width: w,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: isDark ? kAccentPillGradient : null,
                    color: isDark ? null : Colors.white.withValues(alpha: 0.92),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: isDark ? 0.30 : 0.95),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: isDark
                            ? const Color(0xFF4F7BFF).withValues(alpha: 0.35)
                            : Colors.black.withValues(alpha: 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final item in items)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onChanged(item.value);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              item.icon,
                              size: 16,
                              color: item.value == value
                                  ? (isDark ? Colors.white : theme.colorScheme.primary)
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: item.value == value
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: item.value == value
                                    ? (isDark ? Colors.white : theme.colorScheme.onSurface)
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 液态玻璃按钮（主按钮为效果图同款蓝紫渐变发光胶囊）
class LiquidButton extends StatefulWidget {
  const LiquidButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.primary = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.borderRadius = 18,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final bool primary;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  State<LiquidButton> createState() => _LiquidButtonState();
}

class _LiquidButtonState extends State<LiquidButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final disabled = widget.onPressed == null;

    return GestureDetector(
      onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: disabled
          ? null
          : () {
              HapticFeedback.lightImpact();
              widget.onPressed?.call();
            },
      child: AnimatedScale(
        duration: const Duration(milliseconds: 120),
        scale: _pressed ? 0.95 : 1.0,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: disabled ? 0.50 : 1.0,
          child: Container(
            padding: widget.padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              gradient: widget.primary
                  ? kAccentPillGradient
                  : LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? [
                              const Color(0xFF28324B).withValues(alpha: 0.72),
                              const Color(0xFF1C2438).withValues(alpha: 0.68),
                            ]
                          : [
                              Colors.white.withValues(alpha: 0.78),
                              Colors.white.withValues(alpha: 0.48),
                            ],
                    ),
              border: Border.all(
                color: widget.primary
                    ? Colors.white.withValues(alpha: 0.36)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.14)
                        : Colors.white.withValues(alpha: 0.85)),
                width: 0.9,
              ),
              boxShadow: widget.primary
                  ? [
                      BoxShadow(
                        color: const Color(0xFF4F7BFF).withValues(alpha: 0.42),
                        blurRadius: 14,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: widget.primary
                    ? Colors.white
                    : (isDark ? Colors.white.withValues(alpha: 0.92) : theme.colorScheme.onSurface),
              ),
              child: IconTheme.merge(
                data: IconThemeData(
                  size: 15,
                  color: widget.primary
                      ? Colors.white
                      : (isDark ? const Color(0xFF7BC0FF) : theme.colorScheme.primary),
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 弹出 iOS 液态玻璃底部抽屉
Future<T?> showGlassModalSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: _liquidBackdropFilter(sigma: 30, isDark: isDark),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [
                        const Color(0xFF192238).withValues(alpha: 0.88),
                        const Color(0xFF0E1526).withValues(alpha: 0.94),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.84),
                        Colors.white.withValues(alpha: 0.72),
                      ],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.90),
                width: 1.0,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(ctx)
                        .colorScheme
                        .onSurfaceVariant
                        .withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Flexible(child: builder(ctx)),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// 获取页面顶部穿透毛玻璃 AppBar 所需的起始安全高度
double liquidTopInset(BuildContext context) {
  return MediaQuery.of(context).padding.top + 56;
}
