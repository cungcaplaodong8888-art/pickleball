import '../../core/theme/modern_theme.dart';
import 'package:flutter/material.dart';

/// Animated shimmer skeleton — no external package needed
class SkeletonBox extends StatefulWidget {
  final double width;
  final double height;
  final double borderRadius;
  const SkeletonBox({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.borderRadius = 8,
  });
  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1100))
      ..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          color: isDark
              ? Color.lerp(const Color(0xFF1E293B), const Color(0xFF334155), _anim.value)
              : Color.lerp(Colors.grey.shade200, Colors.grey.shade100, _anim.value),
        ),
      ),
    );
  }
}

/// Skeleton card for leaderboard row
class SkeletonLeaderRow extends StatelessWidget {
  const SkeletonLeaderRow({super.key});
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(children: [
            const SkeletonBox(width: 30, height: 14),
            const SizedBox(width: 10),
            const SkeletonBox(width: 36, height: 36, borderRadius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SkeletonBox(height: 13),
                const SizedBox(height: 5),
                SkeletonBox(width: 80, height: 11),
              ]),
            ),
            const SizedBox(width: 8),
            const SkeletonBox(width: 48, height: 18),
          ]),
        ),
      );
}

/// Skeleton card for friend tile
class SkeletonFriendTile extends StatelessWidget {
  const SkeletonFriendTile({super.key});
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            const SkeletonBox(width: 44, height: 44, borderRadius: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SkeletonBox(height: 14),
                const SizedBox(height: 6),
                SkeletonBox(width: 100, height: 11),
              ]),
            ),
            const SkeletonBox(width: 64, height: 32, borderRadius: 8),
          ]),
        ),
      );
}

/// Skeleton for feed card
class SkeletonFeedCard extends StatelessWidget {
  const SkeletonFeedCard({super.key});
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const SkeletonBox(width: 40, height: 40, borderRadius: 20),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SkeletonBox(height: 13),
                const SizedBox(height: 5),
                SkeletonBox(width: 80, height: 10),
              ])),
            ]),
            const SizedBox(height: 12),
            const SkeletonBox(height: 14),
            const SizedBox(height: 5),
            SkeletonBox(width: 200, height: 14),
            const SizedBox(height: 12),
            const SkeletonBox(height: 160, borderRadius: 10),
          ]),
        ),
      );
}

/// Skeleton list builder helper
class SkeletonList extends StatelessWidget {
  final int count;
  final Widget Function() builder;
  const SkeletonList({super.key, this.count = 6, required this.builder});
  @override
  Widget build(BuildContext context) => ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        itemCount: count,
        itemBuilder: (_, __) => builder(),
      );
}



/// Wraps a list item with staggered fade+slide-in animation
class _StaggerItem extends StatefulWidget {
  final Widget child;
  final int index;
  const _StaggerItem({required this.child, required this.index});
  @override State<_StaggerItem> createState() => _StaggerItemState();
}
class _StaggerItemState extends State<_StaggerItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade;
  late Animation<Offset> _slide;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 350));
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    Future.delayed(Duration(milliseconds: 50 + widget.index * 45), () {
      if (mounted) _ctrl.forward();
    });
  }
  @override void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _fade,
        child: SlideTransition(position: _slide, child: widget.child),
      );
}

/// Use this to wrap a ListView itemBuilder for staggered entrance
Widget staggerItem(Widget child, int index) =>
    _StaggerItem(child: child, index: index);
