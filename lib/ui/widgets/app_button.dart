import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/modern_theme.dart';

/// A unified gradient primary button used throughout the app.
class AppButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool loading;
  final bool disabled;
  final VoidCallback? onTap;
  final double? width;
  final double height;
  final Color? gradientStart;
  final Color? gradientEnd;
  final bool outlined;

  const AppButton({
    super.key,
    required this.label,
    this.icon,
    this.loading = false,
    this.disabled = false,
    this.onTap,
    this.width,
    this.height = 52,
    this.gradientStart,
    this.gradientEnd,
    this.outlined = false,
  });

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _pressCtrl;
  late Animation<double> _pressScale;

  @override
  void initState() {
    super.initState();
    _pressCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 120));
    _pressScale = Tween(begin: 1.0, end: 0.96).animate(
        CurvedAnimation(parent: _pressCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _pressCtrl.dispose();
    super.dispose();
  }

  bool get _active => !widget.loading && !widget.disabled && widget.onTap != null;

  @override
  Widget build(BuildContext context) {
    final start = widget.gradientStart ?? ModernTheme.brand;
    final end   = widget.gradientEnd   ?? ModernTheme.teal;

    return GestureDetector(
      onTapDown: _active ? (_) => _pressCtrl.forward() : null,
      onTapUp: _active ? (_) async {
        await _pressCtrl.reverse();
        HapticFeedback.lightImpact();
        widget.onTap?.call();
      } : null,
      onTapCancel: () => _pressCtrl.reverse(),
      child: ScaleTransition(
        scale: _pressScale,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: widget.width ?? double.infinity,
          height: widget.height,
          decoration: widget.outlined
              ? BoxDecoration(
                  border: Border.all(color: start, width: 1.5),
                  borderRadius: BorderRadius.circular(14),
                  color: Colors.transparent,
                )
              : BoxDecoration(
                  gradient: (_active)
                      ? LinearGradient(colors: [start, end],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight)
                      : LinearGradient(
                          colors: [Colors.grey.shade400, Colors.grey.shade400]),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: _active
                      ? ModernTheme.glowShadow(start, intensity: 0.3)
                      : [],
                ),
          child: widget.loading
              ? const Center(child: SizedBox(width: 22, height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: Colors.white)))
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon!,
                        color: widget.outlined ? start : Colors.white,
                        size: 18),
                    const SizedBox(width: 8),
                  ],
                  Text(widget.label,
                      style: TextStyle(
                          color: widget.outlined ? start : Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          letterSpacing: 0.3)),
                ]),
        ),
      ),
    );
  }
}

/// Small icon-only circular button with optional badge
class AppIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? bgColor;
  final double size;
  final int badge;
  final String? tooltip;

  const AppIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.iconColor,
    this.bgColor,
    this.size = 40,
    this.badge = 0,
    this.tooltip,
  });

  @override
  State<AppIconButton> createState() => _AppIconButtonState();
}

class _AppIconButtonState extends State<AppIconButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 100));
    _scale = Tween(begin: 1.0, end: 0.88).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = widget.bgColor ??
        (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade100);
    final fg = widget.iconColor ??
        (isDark ? Colors.white : ModernTheme.text700);

    Widget btn = GestureDetector(
      onTapDown: (_) => _ctrl.forward(),
      onTapUp: (_) async {
        await _ctrl.reverse();
        HapticFeedback.selectionClick();
        widget.onTap?.call();
      },
      onTapCancel: () => _ctrl.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          width: widget.size, height: widget.size,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Icon(widget.icon, size: widget.size * 0.48, color: fg),
        ),
      ),
    );

    if (widget.badge > 0) {
      btn = Stack(clipBehavior: Clip.none, children: [
        btn,
        Positioned(
          right: -2, top: -2,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.elasticOut,
            padding: const EdgeInsets.all(2),
            constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                  colors: [Color(0xFFEF4444), Color(0xFFDC2626)]),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(widget.badge > 9 ? '9+' : '${widget.badge}',
                  style: const TextStyle(color: Colors.white,
                      fontSize: 8.5, fontWeight: FontWeight.w800)),
            ),
          ),
        ),
      ]);
    }

    return widget.tooltip != null
        ? Tooltip(message: widget.tooltip!, child: btn)
        : btn;
  }
}

/// Pill-shaped chip button
class AppChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final Color? selectedColor;
  final VoidCallback? onTap;

  const AppChip({
    super.key,
    required this.label,
    this.icon,
    this.selected = false,
    this.selectedColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = selectedColor ?? ModernTheme.brand;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap?.call();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  colors: [color.withValues(alpha: 0.18),
                      color.withValues(alpha: 0.08)])
              : null,
          color: selected ? null
              : isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color.withValues(alpha: 0.5) : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon!, size: 14,
                color: selected ? color : ModernTheme.textGray(context)),
            const SizedBox(width: 5),
          ],
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? color : ModernTheme.textGray(context))),
        ]),
      ),
    );
  }
}

/// Animated like button with heart bounce
class LikeButton extends StatefulWidget {
  final bool liked;
  final int count;
  final VoidCallback? onTap;

  const LikeButton({super.key, required this.liked,
      required this.count, this.onTap});

  @override
  State<LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends State<LikeButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _bounce;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 400));
    _bounce = TweenSequence([
      TweenSequenceItem(
          tween: Tween(begin: 1.0, end: 1.4).chain(
              CurveTween(curve: Curves.easeOut)),
          weight: 40),
      TweenSequenceItem(
          tween: Tween(begin: 1.4, end: 0.9).chain(
              CurveTween(curve: Curves.easeIn)),
          weight: 30),
      TweenSequenceItem(
          tween: Tween(begin: 0.9, end: 1.0).chain(
              CurveTween(curve: Curves.elasticOut)),
          weight: 30),
    ]).animate(_ctrl);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        _ctrl.forward(from: 0);
        HapticFeedback.lightImpact();
        widget.onTap?.call();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ScaleTransition(
            scale: _bounce,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Icon(
                widget.liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                key: ValueKey(widget.liked),
                size: 21,
                color: widget.liked ? const Color(0xFFEF4444) : ModernTheme.textGray(context),
              ),
            ),
          ),
          if (widget.count > 0) ...[
            const SizedBox(width: 5),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (c, a) => SlideTransition(
                position: Tween(begin: const Offset(0, -0.5), end: Offset.zero)
                    .animate(a),
                child: FadeTransition(opacity: a, child: c),
              ),
              child: Text('${widget.count}',
                  key: ValueKey(widget.count),
                  style: TextStyle(
                      color: widget.liked
                          ? const Color(0xFFEF4444)
                          : ModernTheme.textGray(context),
                      fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ],
        ]),
      ),
    );
  }
}
