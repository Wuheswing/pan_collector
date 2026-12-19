import 'dart:math' as math;
import 'dart:ui';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 苹果风格高饱和度折射滤镜矩阵（模拟 iOS UIBlurEffect 的 saturate(1.65) 通透提亮感）
const List<double> _vibrancyMatrixLight = <double>[
  1.32, -0.16, -0.16, 0, 10,
  -0.16, 1.32, -0.16, 0, 10,
  -0.16, -0.16, 1.32, 0, 10,
  0, 0, 0, 1, 0,
];

const List<double> _vibrancyMatrixDark = <double>[
  1.45, -0.22, -0.22, 0, 4,
  -0.22, 1.45, -0.22, 0, 4,
  -0.22, -0.22, 1.45, 0, 4,
  0, 0, 0, 1, 0,
];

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

/// 极其柔和缓慢呼吸流动的 iOS 壁纸级氛围光晕底，让每块液态玻璃都能折射出细腻色彩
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
      duration: const Duration(seconds: 22),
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
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF060B18),
              Color(0xFF0E1730),
              Color(0xFF091926),
            ],
          )
        : const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFDFECFF),
              Color(0xFFECE6FF),
              Color(0xFFD9F4F7),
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
            final dx1 = math.sin(t) * 26;
            final dy1 = math.cos(t) * 20;
            final dx2 = math.cos(t * 0.8) * 30;
            final dy2 = math.sin(t * 0.8) * 24;
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  top: -90 + dy1,
                  left: -70 + dx1,
                  child: _GlowOrb(
                    size: 320,
                    color: isDark
                        ? const Color(0xFF3B82F6).withValues(alpha: 0.34)
                        : const Color(0xFF3B82F6).withValues(alpha: 0.38),
                  ),
                ),
                Positioned(
                  top: 210 + dy2,
                  right: -90 + dx2,
                  child: _GlowOrb(
                    size: 310,
                    color: isDark
                        ? const Color(0xFFA855F7).withValues(alpha: 0.28)
                        : const Color(0xFF9333EA).withValues(alpha: 0.26),
                  ),
                ),
                Positioned(
                  bottom: -60 - dy1,
                  left: -40 - dx2,
                  child: _GlowOrb(
                    size: 300,
                    color: isDark
                        ? const Color(0xFF06B6D4).withValues(alpha: 0.28)
                        : const Color(0xFF10B981).withValues(alpha: 0.28),
                  ),
                ),
                Positioned(
                  bottom: 140 + dx1,
                  right: 30 - dy2,
                  child: _GlowOrb(
                    size: 200,
                    color: isDark
                        ? const Color(0xFFEC4899).withValues(alpha: 0.16)
                        : const Color(0xFFF472B6).withValues(alpha: 0.20),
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

/// iOS 26 Liquid Glass 核心容器：
/// 1. 高饱和提亮折射 BackdropFilter（不发灰、晶莹透亮）
/// 2. 极低不透明度液态玻璃主体 + 顶部曲面反光高光带
/// 3. 对角镜面折射双高光边框（Specular Fresnel Rim）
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
    final fillAlpha = opacity ?? (isDark ? 0.22 : 0.36);
    final baseTint = tintColor ?? (isDark ? const Color(0xFF141E33) : Colors.white);

    final shadowColor = isDark
        ? Colors.black.withValues(alpha: 0.34)
        : const Color(0xFF0F295C).withValues(alpha: 0.09);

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
            stops: const [0.0, 0.45, 1.0],
            colors: isDark
                ? [
                    Colors.white.withValues(alpha: 0.14),
                    baseTint.withValues(alpha: fillAlpha),
                    baseTint.withValues(alpha: (fillAlpha + 0.10).clamp(0.0, 0.9)),
                  ]
                : [
                    Colors.white.withValues(alpha: (fillAlpha + 0.32).clamp(0.0, 0.85)),
                    baseTint.withValues(alpha: fillAlpha),
                    Colors.white.withValues(alpha: (fillAlpha + 0.14).clamp(0.0, 0.72)),
                  ],
          ),
        ),
        child: Stack(
          children: [
            // 顶部极细曲面透镜反光带
            if (showTopGloss)
              Positioned(
                top: 0,
                left: borderRadius * 0.6,
                right: borderRadius * 0.6,
                height: 24,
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
                          Colors.white.withValues(alpha: isDark ? 0.14 : 0.48),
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
            blurRadius: 24,
            spreadRadius: -4,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.18)
                : Colors.white.withValues(alpha: 0.35),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: glassBody,
    );
  }
}

/// 绘制 Liquid Glass 标志性的非对称镜面折射边缘光（左上亮弧 + 右下折射微光）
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
      rect.deflate(0.6),
      Radius.circular(borderRadius),
    );

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        stops: const [0.0, 0.28, 0.52, 0.78, 1.0],
        colors: isDark
            ? [
                Colors.white.withValues(alpha: 0.42),
                Colors.white.withValues(alpha: 0.10),
                Colors.white.withValues(alpha: 0.04),
                Colors.white.withValues(alpha: 0.12),
                Colors.white.withValues(alpha: 0.28),
              ]
            : [
                Colors.white.withValues(alpha: 0.95),
                Colors.white.withValues(alpha: 0.48),
                Colors.white.withValues(alpha: 0.18),
                Colors.white.withValues(alpha: 0.42),
                Colors.white.withValues(alpha: 0.82),
              ],
      ).createShader(rect);

    canvas.drawRRect(rrect, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _LiquidSpecularRimPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius || oldDelegate.isDark != isDark;
}

/// 沉浸式全屏穿透液态玻璃顶部栏（列表内容在其背后流动折射）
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
        filter: _liquidBackdropFilter(sigma: 28, isDark: isDark),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      const Color(0xFF0B1325).withValues(alpha: 0.52),
                      const Color(0xFF0B1325).withValues(alpha: 0.26),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.55),
                      Colors.white.withValues(alpha: 0.28),
                    ],
            ),
            border: Border(
              bottom: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.white.withValues(alpha: 0.72),
                width: 0.7,
              ),
            ),
          ),
          child: AppBar(
            title: Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 19,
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

/// iOS 26 标志性悬浮液态玻璃胶囊底栏（含弹性滑移的水滴高光透镜 + 触感反馈）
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, bottomInset > 0 ? bottomInset : 14),
      child: GlassContainer(
        borderRadius: 34,
        blurSigma: 32,
        opacity: isDark ? 0.30 : 0.40,
        padding: const EdgeInsets.all(5),
        child: SizedBox(
          height: 56,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth / items.length;
              return Stack(
                children: [
                  // 弹性滑移的液态玻璃水滴透镜指示器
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
                          borderRadius: BorderRadius.circular(28),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isDark
                                ? [
                                    Colors.white.withValues(alpha: 0.22),
                                    theme.colorScheme.primary.withValues(alpha: 0.24),
                                  ]
                                : [
                                    Colors.white.withValues(alpha: 0.90),
                                    Colors.white.withValues(alpha: 0.52),
                                  ],
                          ),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.28)
                                : Colors.white.withValues(alpha: 0.95),
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: isDark
                                  ? theme.colorScheme.primary.withValues(alpha: 0.25)
                                  : const Color(0xFF2563EB).withValues(alpha: 0.14),
                              blurRadius: 12,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Tab 按钮行
                  Row(
                    children: List.generate(items.length, (index) {
                      final item = items[index];
                      final selected = index == currentIndex;
                      final activeColor = isDark
                          ? Colors.white
                          : theme.colorScheme.primary;
                      final inactiveColor = isDark
                          ? Colors.white.withValues(alpha: 0.62)
                          : const Color(0xFF334155).withValues(alpha: 0.72);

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
                            duration: const Duration(milliseconds: 200),
                            scale: selected ? 1.04 : 0.96,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  selected ? item.activeIcon : item.icon,
                                  size: 22,
                                  color: selected ? activeColor : inactiveColor,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.label,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight:
                                        selected ? FontWeight.w700 : FontWeight.w500,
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

/// 液态玻璃胶囊筛选标签（替代生硬的 Material FilterChip）
class LiquidPillChip extends StatelessWidget {
  const LiquidPillChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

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
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: selected
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    theme.colorScheme.primary.withValues(alpha: 0.92),
                    theme.colorScheme.primary.withValues(alpha: 0.72),
                  ],
                )
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? [
                          Colors.white.withValues(alpha: 0.14),
                          Colors.white.withValues(alpha: 0.06),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.68),
                          Colors.white.withValues(alpha: 0.36),
                        ],
                ),
          border: Border.all(
            color: selected
                ? Colors.white.withValues(alpha: 0.45)
                : (isDark
                    ? Colors.white.withValues(alpha: 0.18)
                    : Colors.white.withValues(alpha: 0.85)),
            width: 1.0,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: 0.30),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? Colors.white
                : theme.colorScheme.onSurface.withValues(alpha: 0.86),
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

/// 液态玻璃分段切换条（iOS 分段胶囊控制器）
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
            ? Colors.black.withValues(alpha: 0.26)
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
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? [
                              Colors.white.withValues(alpha: 0.22),
                              Colors.white.withValues(alpha: 0.12),
                            ]
                          : [
                              Colors.white.withValues(alpha: 0.95),
                              Colors.white.withValues(alpha: 0.72),
                            ],
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: isDark ? 0.28 : 0.95),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                        blurRadius: 8,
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
                                  ? theme.colorScheme.primary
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
                                    ? theme.colorScheme.onSurface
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

/// 液态玻璃按钮（微按压缩放 + 晶莹反光表面）
class LiquidButton extends StatefulWidget {
  const LiquidButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.primary = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    this.borderRadius = 16,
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
          opacity: disabled ? 0.52 : 1.0,
          child: Container(
            padding: widget.padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.borderRadius),
              gradient: widget.primary
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        theme.colorScheme.primary.withValues(alpha: 0.92),
                        theme.colorScheme.primary.withValues(alpha: 0.72),
                      ],
                    )
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? [
                              Colors.white.withValues(alpha: 0.14),
                              Colors.white.withValues(alpha: 0.06),
                            ]
                          : [
                              Colors.white.withValues(alpha: 0.74),
                              Colors.white.withValues(alpha: 0.42),
                            ],
                    ),
              border: Border.all(
                color: widget.primary
                    ? Colors.white.withValues(alpha: 0.42)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.18)
                        : Colors.white.withValues(alpha: 0.85)),
                width: 0.9,
              ),
              boxShadow: widget.primary
                  ? [
                      BoxShadow(
                        color: theme.colorScheme.primary.withValues(alpha: 0.28),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: widget.primary ? Colors.white : theme.colorScheme.onSurface,
              ),
              child: IconTheme.merge(
                data: IconThemeData(
                  size: 15,
                  color: widget.primary ? Colors.white : theme.colorScheme.primary,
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
    barrierColor: Colors.black.withValues(alpha: 0.30),
    builder: (ctx) {
      final isDark = Theme.of(ctx).brightness == Brightness.dark;
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: BackdropFilter(
          filter: _liquidBackdropFilter(sigma: 32, isDark: isDark),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: isDark
                    ? [
                        const Color(0xFF162038).withValues(alpha: 0.76),
                        const Color(0xFF0D1528).withValues(alpha: 0.86),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.78),
                        Colors.white.withValues(alpha: 0.66),
                      ],
              ),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.22)
                    : Colors.white.withValues(alpha: 0.90),
                width: 1.1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4.5,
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

/// iOS 风格弹窗与导航图标快捷别名
class LiquidIcons {
  static const search = CupertinoIcons.search;
  static const searchFill = CupertinoIcons.search;
  static const bookmark = CupertinoIcons.bookmark;
  static const bookmarkFill = CupertinoIcons.bookmark_fill;
  static const transfer = CupertinoIcons.cloud_download;
  static const transferFill = CupertinoIcons.cloud_download_fill;
  static const settings = CupertinoIcons.gear_alt;
  static const settingsFill = CupertinoIcons.gear_alt_fill;
}
