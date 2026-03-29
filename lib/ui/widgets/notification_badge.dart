import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/notification_provider.dart';

/// AnimatedNotifBadge
/// ─────────────────────────────────────────────────────────────
/// ✅ Selector → chỉ rebuild badge, không rebuild AppBar
/// ✅ Guard _isAnimating → không spam animation khi realtime liên tục
/// ✅ Chỉ pulse khi: 0→có, hoặc batch mới đến
///
/// Dùng trong home_screen_updated.dart:
/// ```dart
/// AnimatedNotifBadge(isDark: isDark, onTap: () => ...)
/// ```
class AnimatedNotifBadge extends StatefulWidget {
  final bool isDark;
  final VoidCallback? onTap;

  const AnimatedNotifBadge({
    super.key,
    required this.isDark,
    this.onTap,
  });

  @override
  State<AnimatedNotifBadge> createState() => _AnimatedNotifBadgeState();
}

class _AnimatedNotifBadgeState extends State<AnimatedNotifBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late Animation<double> _scaleAnim;
  bool _isAnimating = false; // ← Guard: tránh spam

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _scaleAnim = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.4), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.4, end: 0.92), weight: 30),
      TweenSequenceItem(tween: Tween(begin: 0.92, end: 1.0), weight: 30),
    ]).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    _pulseCtrl.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _isAnimating = false; // Reset guard sau khi animation xong
      }
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  /// Chỉ chạy khi không đang animate — tránh "giật liên hồi"
  void _triggerPulse() {
    if (_isAnimating) return;
    _isAnimating = true;
    _pulseCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Stack(clipBehavior: Clip.none, children: [
        // Bell icon — không dùng Selector vì cần onTap
        IconButton(
          icon: Selector<NotificationProvider, bool>(
            // ✅ Selector: chỉ rebuild icon khi hasUnread thay đổi
            selector: (_, p) => p.unreadCount > 0,
            builder: (_, hasUnread, __) => AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: Icon(
                hasUnread
                    ? Icons.notifications_rounded
                    : Icons.notifications_outlined,
                key: ValueKey(hasUnread),
                color: widget.isDark ? Colors.white70 : ModernTheme.text700,
              ),
            ),
          ),
          onPressed: widget.onTap,
          splashRadius: 20,
        ),

        // Badge — Selector chỉ rebuild khi count thay đổi
        Selector<NotificationProvider, _BadgeData>(
          selector: (_, p) => _BadgeData(p.unreadCount, p.hasNewRealtime),
          shouldRebuild: (prev, next) =>
              prev.count != next.count || next.hasNew,
          builder: (_, data, __) {
            // Trigger pulse chỉ khi có notification mới
            if (data.hasNew) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _triggerPulse();
                  context.read<NotificationProvider>().clearNewRealtimeFlag();
                }
              });
            }

            if (data.count == 0) return const SizedBox.shrink();

            return Positioned(
              right: 6,
              top: 6,
              child: ScaleTransition(
                scale: _scaleAnim,
                child: _BadgeChip(
                  count: data.count,
                  isDark: widget.isDark,
                ),
              ),
            );
          },
        ),
      ]),
    );
  }
}

/// AnimatedNavBadge
/// ─────────────────────────────────────────────────────────────
/// Badge trong bottom navigation bar.
/// ✅ Scale in/out animation
/// ✅ Không animate spam
///
/// Thay thế `_buildBadge(notifs.unreadCount, isDark)` trong nav bar:
/// ```dart
/// AnimatedNavBadge(count: notifs.unreadCount, isDark: isDark)
/// ```
class AnimatedNavBadge extends StatefulWidget {
  final int count;
  final bool isDark;

  const AnimatedNavBadge({
    super.key,
    required this.count,
    required this.isDark,
  });

  @override
  State<AnimatedNavBadge> createState() => _AnimatedNavBadgeState();
}

class _AnimatedNavBadgeState extends State<AnimatedNavBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 350));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
    if (widget.count > 0) _ctrl.forward();
  }

  @override
  void didUpdateWidget(AnimatedNavBadge old) {
    super.didUpdateWidget(old);
    if (widget.count > 0 && old.count == 0) {
      _ctrl.forward(from: 0); // Chỉ animate khi từ 0 → có
    } else if (widget.count == 0 && old.count > 0) {
      _ctrl.reverse(); // Ẩn đi mượt
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.count == 0 && !_ctrl.isAnimating) return const SizedBox.shrink();
    return Positioned(
      right: -4,
      top: -4,
      child: ScaleTransition(
        scale: _scale,
        child: _BadgeChip(
          count: widget.count,
          isDark: widget.isDark,
          size: BadgeSize.small,
        ),
      ),
    );
  }
}

// ── Shared badge chip ──────────────────────────────────────────

enum BadgeSize { normal, small }

class _BadgeChip extends StatelessWidget {
  final int count;
  final bool isDark;
  final BadgeSize size;

  const _BadgeChip({
    required this.count,
    required this.isDark,
    this.size = BadgeSize.normal,
  });

  @override
  Widget build(BuildContext context) {
    final isSmall = size == BadgeSize.small;
    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: isSmall ? 3 : 4, vertical: isSmall ? 1 : 2),
      constraints: BoxConstraints(
          minWidth: isSmall ? 15 : 17, minHeight: isSmall ? 15 : 17),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEF4444), Color(0xFFB91C1C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? ModernTheme.surfaceD1 : Colors.white,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEF4444).withValues(alpha: 0.35),
            blurRadius: isSmall ? 3 : 6,
            spreadRadius: 0,
          ),
        ],
      ),
      child: Text(
        count > 99 ? '99+' : count > 9 ? '9+' : '$count',
        style: TextStyle(
          color: Colors.white,
          fontSize: isSmall ? 7 : 8,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

// ── Internal Selector data class ──────────────────────────────

class _BadgeData {
  final int count;
  final bool hasNew;
  const _BadgeData(this.count, this.hasNew);

  @override
  bool operator ==(Object other) =>
      other is _BadgeData && other.count == count && other.hasNew == hasNew;

  @override
  int get hashCode => Object.hash(count, hasNew);
}
