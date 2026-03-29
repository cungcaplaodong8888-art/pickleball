import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/modern_theme.dart';

// ================================================================
// smooth_interactions.dart  v2
// ✅ Haptic đúng chuẩn mọi gesture
// ✅ SlideInItem chỉ animate index < 12 (tránh lag list dài)
// ✅ ShimmerBox gradient nhẹ, không gắt mắt
// ================================================================

// ── 1. PressableCard ─────────────────────────────────────────────
// Thay InkWell/GestureDetector bọc ngoài Card
// Scale 0.97 + shadow mờ khi nhấn, lightImpact khi tap
class PressableCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final Color? color;

  const PressableCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.margin,
    this.radius = 16,
    this.color,
  });

  @override
  State<PressableCard> createState() => _PressableCardState();
}

class _PressableCardState extends State<PressableCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 110));
    _scale = Tween(begin: 1.0, end: 0.97)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTapDown: (_) {
        _ctrl.forward();
        setState(() => _pressed = true);
        HapticFeedback.lightImpact(); // ✅ lightImpact khi bắt đầu nhấn
      },
      onTapUp: (_) async {
        setState(() => _pressed = false);
        await _ctrl.reverse();
        widget.onTap?.call();
      },
      onTapCancel: () {
        setState(() => _pressed = false);
        _ctrl.reverse();
      },
      onLongPress: () {
        HapticFeedback.mediumImpact(); // ✅ mediumImpact cho longPress
        widget.onLongPress?.call();
      },
      child: ScaleTransition(
        scale: _scale,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: widget.margin,
          decoration: BoxDecoration(
            color: widget.color ??
                (isDark ? ModernTheme.surfaceD1 : Colors.white),
            borderRadius: BorderRadius.circular(widget.radius),
            boxShadow: _pressed
                ? []
                : (isDark ? [] : ModernTheme.cardShadow),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.radius),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

// ── 2. TapScaleButton ────────────────────────────────────────────
// Bọc bất kỳ widget nào để có scale + haptic
class TapScaleButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleTo;
  final Duration duration;

  const TapScaleButton({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleTo = 0.94,
    this.duration = const Duration(milliseconds: 100),
  });

  @override
  State<TapScaleButton> createState() => _TapScaleButtonState();
}

class _TapScaleButtonState extends State<TapScaleButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: widget.duration);
    _scale = Tween(begin: 1.0, end: widget.scaleTo)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) {
          _ctrl.forward();
          HapticFeedback.lightImpact(); // ✅ mọi tapDown đều có haptic
        },
        onTapUp: (_) async {
          await _ctrl.reverse();
          widget.onTap?.call();
        },
        onTapCancel: () => _ctrl.reverse(),
        onLongPress: () {
          HapticFeedback.mediumImpact(); // ✅ longPress = mediumImpact
          widget.onLongPress?.call();
        },
        child: ScaleTransition(scale: _scale, child: widget.child),
      );
}

// ── 3. SmoothNavItem ─────────────────────────────────────────────
// Thay GestureDetector + AnimatedContainer trong bottom nav
// Dùng trong home_screen_updated.dart _buildNavBar
class SmoothNavItem extends StatefulWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;
  final int badgeCount;

  const SmoothNavItem({
    super.key,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  State<SmoothNavItem> createState() => _SmoothNavItemState();
}

class _SmoothNavItemState extends State<SmoothNavItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 130));
    _scale = Tween(begin: 1.0, end: 0.85)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
    if (widget.selected) _ctrl.forward();
  }

  @override
  void didUpdateWidget(SmoothNavItem old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _ctrl.forward();
    if (!widget.selected && old.selected) _ctrl.reverse();
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick(); // ✅ selectionClick cho nav
        widget.onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: widget.selected
              ? ModernTheme.brand.withValues(alpha: 0.1)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: widget.selected
                    ? ModernTheme.brand.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: Icon(
                  widget.selected ? widget.selectedIcon : widget.icon,
                  key: ValueKey(widget.selected),
                  color: widget.selected
                      ? ModernTheme.brand
                      : widget.isDark ? Colors.white38 : Colors.grey,
                  size: 20,
                ),
              ),
            ),
            if (widget.badgeCount > 0)
              Positioned(
                right: -4, top: -4,
                child: _NavBadge(count: widget.badgeCount, isDark: widget.isDark),
              ),
          ]),
          const SizedBox(height: 2),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              fontSize: 10,
              fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w400,
              color: widget.selected
                  ? ModernTheme.brand
                  : widget.isDark ? Colors.white38 : Colors.grey,
            ),
            child: Text(widget.label),
          ),
        ]),
      ),
    );
  }
}

class _NavBadge extends StatefulWidget {
  final int count;
  final bool isDark;
  const _NavBadge({required this.count, required this.isDark});
  @override
  State<_NavBadge> createState() => _NavBadgeState();
}

class _NavBadgeState extends State<_NavBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
    _ctrl.forward();
  }

  @override
  void didUpdateWidget(_NavBadge old) {
    super.didUpdateWidget(old);
    if (widget.count > old.count) {
      _ctrl.forward(from: 0);
      HapticFeedback.lightImpact(); // ✅ pulse khi badge tăng
    }
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: _scale,
        child: Container(
          constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
          padding: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [Color(0xFFEF4444), Color(0xFFB91C1C)]),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: widget.isDark ? ModernTheme.surfaceD1 : Colors.white,
              width: 1.5,
            ),
          ),
          child: Text(
            widget.count > 9 ? '9+' : '${widget.count}',
            style: const TextStyle(
                color: Colors.white, fontSize: 7.5,
                fontWeight: FontWeight.w800, height: 1.6),
          ),
        ),
      );
}

// ── 4. SmoothTabBar ──────────────────────────────────────────────
// Thay TabBar mặc định — indicator bo tròn, slot badge
class SmoothTabBar extends StatelessWidget {
  final TabController controller;
  final List<String> tabs;
  final List<int>? badges;

  const SmoothTabBar({
    super.key,
    required this.controller,
    required this.tabs,
    this.badges,
  });

  @override
  Widget build(BuildContext context) => TabBar(
        controller: controller,
        indicator: BoxDecoration(
          color: ModernTheme.brand.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        indicatorPadding:
            const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        splashBorderRadius: BorderRadius.circular(20),
        dividerColor: Colors.transparent,
        tabs: List.generate(tabs.length, (i) {
          final badge = (badges != null && i < badges!.length) ? badges![i] : 0;
          return Tab(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(tabs[i]),
              if (badge > 0) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badge > 9 ? '9+' : '$badge',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 9,
                        fontWeight: FontWeight.w800, height: 1.2),
                  ),
                ),
              ],
            ]),
          );
        }),
      );
}

// ── 5. SlideInItem ───────────────────────────────────────────────
// Stagger animation cho ListView items
// ✅ Chỉ animate index < 12 — tránh lag list dài (100+ items)
class SlideInItem extends StatefulWidget {
  final Widget child;
  final int index;
  final double offsetY;

  const SlideInItem({
    super.key,
    required this.child,
    this.index = 0,
    this.offsetY = 20,
  });

  @override
  State<SlideInItem> createState() => _SlideInItemState();
}

class _SlideInItemState extends State<SlideInItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade;
  late Animation<Offset> _slide;

  // ✅ threshold: chỉ animate 12 item đầu tiên
  static const int _animThreshold = 12;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 300));

    if (widget.index >= _animThreshold) {
      // Item xa → skip animation, hiển thị ngay
      _fade = const AlwaysStoppedAnimation(1.0);
      _slide = AlwaysStoppedAnimation(Offset.zero);
      _ctrl.value = 1.0;
    } else {
      _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
      _slide = Tween(
        begin: Offset(0, widget.offsetY / 400),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
      // Stagger 35ms per item
      Future.delayed(Duration(milliseconds: 35 * widget.index), () {
        if (mounted) _ctrl.forward();
      });
    }
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _fade,
        child: SlideTransition(position: _slide, child: widget.child),
      );
}

// ── 6. SmoothFAB ─────────────────────────────────────────────────
// FAB với gradient + glow + scale + haptic
class SmoothFAB extends StatefulWidget {
  final IconData icon;
  final String? label;
  final VoidCallback onTap;
  final Color? color;

  const SmoothFAB({
    super.key,
    required this.icon,
    this.label,
    required this.onTap,
    this.color,
  });

  @override
  State<SmoothFAB> createState() => _SmoothFABState();
}

class _SmoothFABState extends State<SmoothFAB>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 120));
    _scale = Tween(begin: 1.0, end: 0.91)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? ModernTheme.brand;
    return GestureDetector(
      onTapDown: (_) {
        _ctrl.forward();
        HapticFeedback.lightImpact(); // ✅ lightImpact
      },
      onTapUp: (_) async {
        await _ctrl.reverse();
        widget.onTap();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          height: widget.label != null ? 48 : 56,
          padding: EdgeInsets.symmetric(
              horizontal: widget.label != null ? 20 : 0),
          constraints: widget.label == null
              ? const BoxConstraints.tightFor(width: 56, height: 56)
              : const BoxConstraints(minWidth: 56),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [color, color == ModernTheme.brand
                  ? ModernTheme.teal : color.withValues(alpha: 0.75)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius:
                BorderRadius.circular(widget.label != null ? 16 : 28),
            boxShadow: ModernTheme.glowShadow(color),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, color: Colors.white,
                  size: widget.label != null ? 20 : 24),
              if (widget.label != null) ...[
                const SizedBox(width: 8),
                Text(widget.label!,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── 7. AnimatedCounter ───────────────────────────────────────────
// Số đếm slide từ trên xuống khi thay đổi
// Dùng: AnimatedCounter(value: post.likeCount)
class AnimatedCounter extends StatelessWidget {
  final int value;
  final TextStyle? style;
  final bool showZero;

  const AnimatedCounter({
    super.key,
    required this.value,
    this.style,
    this.showZero = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!showZero && value == 0) return const SizedBox.shrink();
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween(
            begin: const Offset(0, -0.5), end: Offset.zero)
            .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: Text(
        _format(value),
        key: ValueKey(value),
        style: style,
      ),
    );
  }

  String _format(int v) {
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
    return '$v';
  }
}

// ── 8. ShimmerBox ────────────────────────────────────────────────
// Skeleton placeholder — gradient nhẹ, không gắt
// Màu: xám nhạt ↔ xám nhạt hơn một chút (không tương phản cao)
class ShimmerBox extends StatefulWidget {
  final double width;
  final double height;
  final double radius;

  const ShimmerBox({
    super.key,
    required this.width,
    required this.height,
    this.radius = 6,
  });

  @override
  State<ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<ShimmerBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    // 1100ms = đồng bộ với SkeletonBox hiện có
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1100))
      ..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          // ✅ gradient nhẹ: chênh lệch nhỏ, không gắt mắt
          color: isDark
              ? Color.lerp(
                  const Color(0xFF1E293B), // dark base
                  const Color(0xFF2D3F55), // dark shimmer (nhẹ hơn)
                  _anim.value)
              : Color.lerp(
                  const Color(0xFFEEF0F3), // light base
                  const Color(0xFFF8F9FA), // light shimmer (nhẹ hơn)
                  _anim.value),
        ),
      ),
    );
  }
}
