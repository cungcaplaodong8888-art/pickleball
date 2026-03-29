import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/notification_provider.dart';
import '../../logic/auth_provider.dart';
import '../../data/models/notification_model.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  int _tabIndex = 0;

  static const _tabs = [
    _TabInfo('Tất cả', Icons.notifications_outlined, null),
    _TabInfo('Trận đấu', Icons.sports_tennis, NotificationType.match),
    _TabInfo('Bạn bè', Icons.people_outline, NotificationType.friend),
    _TabInfo('Thành tích', Icons.emoji_events_outlined,
        NotificationType.achievement),
  ];

  static const _tabColors = [
    ModernTheme.brand,
    ModernTheme.info,
    Color(0xFF8B5CF6),
    ModernTheme.warning,
  ];

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!mounted) return;
      final userId = context.read<AuthProvider>().user?.id;
      if (userId != null) {
        await context.read<NotificationProvider>().loadNotifications(userId);
      }
    });
  }

  List<AppNotification> _filtered(List<AppNotification> all) {
    final type = _tabs[_tabIndex].type;
    if (type == null) return all;
    return all.where((n) => n.type == type).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? ModernTheme.bgDark : ModernTheme.bg,
      appBar: _buildAppBar(isDark),
      body: Column(children: [
        _buildTabs(isDark),
        Expanded(child: _buildBody(isDark)),
      ]),
    );
  }

  AppBar _buildAppBar(bool isDark) {
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
        onPressed: () => context.pop(),
      ),
      title: const Text('Thông báo'),
      actions: [
        Consumer<NotificationProvider>(
          builder: (ctx, p, _) {
            if (p.notifications.isEmpty) return const SizedBox.shrink();
            return PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              onSelected: (v) async {
                final uid = ctx.read<AuthProvider>().user?.id;
                if (uid == null) return;
                if (v == 'mark_all') {
                  await p.markAllAsRead(uid);
                } else if (v == 'clear_all') {
                  if (!context.mounted) return;
                  await _confirmClearAll(context, p, uid);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'mark_all',
                  child: Row(children: [
                    Icon(Icons.done_all_rounded,
                        size: 18, color: ModernTheme.brand),
                    SizedBox(width: 10),
                    Text('Đánh dấu tất cả đã đọc',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w500)),
                  ]),
                ),
                PopupMenuItem(
                  value: 'clear_all',
                  child: Row(children: [
                    Icon(Icons.delete_sweep_outlined,
                        size: 18, color: ModernTheme.error),
                    const SizedBox(width: 10),
                    Text('Xoá tất cả',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: ModernTheme.error)),
                  ]),
                ),
              ],
            );
          },
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildTabs(bool isDark) {
    return Container(
      color: isDark ? ModernTheme.surfaceD1 : Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(_tabs.length, (i) {
            final sel = _tabIndex == i;
            final color = _tabColors[i];
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => setState(() => _tabIndex = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: sel
                        ? color.withValues(alpha: 0.12)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: sel
                          ? color.withValues(alpha: 0.5)
                          : (isDark ? Colors.white12 : Colors.grey.shade200),
                    ),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_tabs[i].icon,
                        size: 14,
                        color: sel
                            ? color
                            : (isDark ? Colors.white38 : Colors.grey)),
                    const SizedBox(width: 5),
                    Text(
                      _tabs[i].label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                        color: sel
                            ? color
                            : (isDark ? Colors.white38 : Colors.grey),
                      ),
                    ),
                  ]),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildBody(bool isDark) {
    return Consumer<NotificationProvider>(
      builder: (context, provider, _) {
        if (provider.isLoading && provider.notifications.isEmpty) {
          return _LoadingSkeleton(isDark: isDark);
        }

        final filtered = _filtered(provider.notifications);

        if (filtered.isEmpty) {
          return _EmptyState(tabIndex: _tabIndex, isDark: isDark);
        }

        final now = DateTime.now();
        final today = filtered
            .where((n) => now.difference(n.createdAt).inHours < 24)
            .toList();
        final thisWeek = filtered
            .where((n) =>
                now.difference(n.createdAt).inHours >= 24 &&
                now.difference(n.createdAt).inDays < 7)
            .toList();
        final older = filtered
            .where((n) => now.difference(n.createdAt).inDays >= 7)
            .toList();

        return RefreshIndicator(
          color: ModernTheme.brand,
          onRefresh: () async {
            final uid = context.read<AuthProvider>().user?.id;
            if (uid != null) await provider.loadNotifications(uid);
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              if (today.isNotEmpty) ...[
                _SectionHeader('Hôm nay', isDark),
                ...today.map((n) => _NotifTile(
                      key: ValueKey('notif_${n.id}'),
                      notification: n,
                      isDark: isDark,
                      onTap: () => _handleTap(context, n, provider),
                      onMarkRead: () => provider.markAsRead(n.id),
                      onDelete: () => provider.deleteNotification(n.id),
                    )),
              ],
              if (thisWeek.isNotEmpty) ...[
                _SectionHeader('Tuần này', isDark),
                ...thisWeek.map((n) => _NotifTile(
                      key: ValueKey('notif_${n.id}'),
                      notification: n,
                      isDark: isDark,
                      onTap: () => _handleTap(context, n, provider),
                      onMarkRead: () => provider.markAsRead(n.id),
                      onDelete: () => provider.deleteNotification(n.id),
                    )),
              ],
              if (older.isNotEmpty) ...[
                _SectionHeader('Cũ hơn', isDark),
                ...older.map((n) => _NotifTile(
                      key: ValueKey('notif_${n.id}'),
                      notification: n,
                      isDark: isDark,
                      onTap: () => _handleTap(context, n, provider),
                      onMarkRead: () => provider.markAsRead(n.id),
                      onDelete: () => provider.deleteNotification(n.id),
                    )),
              ],
            ],
          ),
        );
      },
    );
  }

  // ── Deep linking ──────────────────────────────────────────────

  void _handleTap(
    BuildContext context,
    AppNotification n,
    NotificationProvider provider,
  ) {
    // Mark as read ngay khi tap
    if (!n.isRead) provider.markAsRead(n.id);

    // 1. Deep link theo entity_type + entity_id (ưu tiên)
    if (n.entityType != null && n.entityId != null) {
      final id = n.entityId!;
      switch (n.entityType) {
        case 'post':
          // PostDetailScreen nhận FeedItem object, không thể push thẳng bằng id.
          // Navigate đến home tab newsfeed để user tìm post, hoặc implement route riêng.
          // Nếu bạn thêm route /home/post/:id sau này, đổi thành:
          // context.push('/home/post/$id');
          context.go('/home'); // fallback về home feed
          return;
        case 'profile':
          context.push('/home/player/$id');
          return;
        case 'match':
          context.push('/home/match/$id/chat', extra: {'title': n.title});
          return;
        case 'court':
          context.go('/home'); // fallback
          return;
        case 'message':
          context.push('/home/messages'); // inbox
          return;
      }
    }

    // 2. Fallback theo type
    switch (n.type) {
      case NotificationType.message:
        context.push('/home/messages');
        break;
      case NotificationType.friend:
        context.push('/home/friends');
        break;
      case NotificationType.match:
        context.go('/home'); // home tab 2 = matches
        break;
      case NotificationType.booking:
        context.go('/home');
        break;
      case NotificationType.achievement:
      case NotificationType.system:
        break;
      case NotificationType.like:
      case NotificationType.comment:
        // Cả 2 đều trỏ tới post cụ thể nếu có entityId
        if (n.entityId != null) {
          // Fallback về home feed hoặc navigate chi tiết nếu có route
          context.go('/home');
        }
        break;
    }
  }

  Future<void> _confirmClearAll(
    BuildContext context,
    NotificationProvider p,
    String uid,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá tất cả thông báo?'),
        content: const Text('Hành động này không thể hoàn tác.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ModernTheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá tất cả'),
          ),
        ],
      ),
    );
    if (confirm == true) await p.deleteAllNotifications(uid);
  }
}

// ── Section Header ─────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String label;
  final bool isDark;
  const _SectionHeader(this.label, this.isDark);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: isDark ? ModernTheme.textOnDark500 : ModernTheme.text500,
          ),
        ),
      );
}

// ── Notification Tile ──────────────────────────────────────────

class _NotifTile extends StatelessWidget {
  final AppNotification notification;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onMarkRead;
  final VoidCallback onDelete;

  const _NotifTile({
    super.key,
    required this.notification,
    required this.isDark,
    required this.onTap,
    required this.onMarkRead,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final unread = !notification.isRead;
    final bgColor = isDark
        ? (unread ? ModernTheme.surfaceD2 : ModernTheme.surfaceD1)
        : (unread ? Colors.white : const Color(0xFFF8FAFC));

    return Dismissible(
      key: Key('dismiss_${notification.id}'),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          onMarkRead();
          return false; // Không xoá, chỉ đánh đọc
        }
        return true; // Xoá
      },
      onDismissed: (_) => onDelete(),
      background: _swipeBg(
        icon: Icons.check_circle_outline_rounded,
        label: 'Đã đọc',
        color: ModernTheme.brand,
        alignment: Alignment.centerLeft,
      ),
      secondaryBackground: _swipeBg(
        icon: Icons.delete_outline_rounded,
        label: 'Xoá',
        color: ModernTheme.error,
        alignment: Alignment.centerRight,
      ),
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: unread
                  ? ModernTheme.brand.withValues(alpha: 0.15)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : Colors.grey.shade100),
            ),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Avatar / Icon
            _buildAvatar(),
            const SizedBox(width: 12),
            // Content
            Expanded(child: _buildContent(isDark)),
            // Unread dot
            if (unread)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: ModernTheme.brand,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _buildAvatar() {
    return Stack(clipBehavior: Clip.none, children: [
      // Avatar hoặc icon placeholder
      Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: _typeColor.withValues(alpha: 0.12),
          shape: BoxShape.circle,
          image: notification.actorAvatar != null
              ? DecorationImage(
                  image: NetworkImage(notification.actorAvatar!),
                  fit: BoxFit.cover,
                )
              : null,
        ),
        child: notification.actorAvatar == null
            ? Icon(_typeIcon, color: _typeColor, size: 22)
            : null,
      ),
      // Type badge nhỏ ở góc dưới phải
      Positioned(
        right: -3,
        bottom: -3,
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: _typeColor,
            shape: BoxShape.circle,
            border: Border.all(
              color: notification.isRead
                  ? (isDark ? ModernTheme.surfaceD1 : const Color(0xFFF8FAFC))
                  : (isDark ? ModernTheme.surfaceD2 : Colors.white),
              width: 2,
            ),
          ),
          child: Icon(_typeIcon, color: Colors.white, size: 10),
        ),
      ),
      // Group count badge
      if (notification.groupCount > 1)
        Positioned(
          left: -4,
          top: -4,
          child: Container(
            padding: const EdgeInsets.all(3),
            constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
            decoration: BoxDecoration(
              color: ModernTheme.info,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: Text(
              '${notification.groupCount}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 9,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
    ]);
  }


  Widget _buildContent(bool isDark) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // Actor name + action text
      RichText(
        text: TextSpan(
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: isDark ? ModernTheme.textOnDark700 : ModernTheme.text700,
          ),
          children: [
            if (notification.actorName != null)
              TextSpan(
                text: '${notification.actorName} ',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : ModernTheme.text900,
                ),
              ),
            TextSpan(
              text: notification.body.isNotEmpty
                  ? notification.body
                  : notification.title,
              style: TextStyle(
                fontWeight:
                    notification.isRead ? FontWeight.w400 : FontWeight.w500,
              ),
            ),
          ],
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 6),
      // Time + type badge
      Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: _typeColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            _typeName,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: _typeColor,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          _timeAgo(notification.createdAt),
          style: TextStyle(
            fontSize: 11,
            color: notification.isRead
                ? (isDark ? Colors.white24 : Colors.grey.shade400)
                : (isDark ? ModernTheme.brand : ModernTheme.brandDark),
            fontWeight: notification.isRead ? FontWeight.w400 : FontWeight.w600,
          ),
        ),
      ]),
    ]);
  }

  Widget _swipeBg({
    required IconData icon,
    required String label,
    required Color color,
    required Alignment alignment,
  }) {
    return Container(
      alignment: alignment,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: alignment == Alignment.centerLeft
            ? [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                        fontSize: 12))
              ]
            : [
                Text(label,
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                        fontSize: 12)),
                const SizedBox(width: 6),
                Icon(icon, color: color, size: 20),
              ],
      ),
    );
  }

  Color get _typeColor {
    switch (notification.type) {
      case NotificationType.match:
        return ModernTheme.info;
      case NotificationType.friend:
        return const Color(0xFF8B5CF6);
      case NotificationType.achievement:
        return ModernTheme.warning;
      case NotificationType.booking:
        return ModernTheme.brand;
      case NotificationType.system:
        return ModernTheme.text500;
      case NotificationType.like:
        return ModernTheme.error;
      case NotificationType.comment:
        return ModernTheme.brand;
      case NotificationType.message:
        return ModernTheme.brand;
    }
  }

  IconData get _typeIcon {
    switch (notification.type) {
      case NotificationType.match:
        return Icons.sports_tennis_rounded;
      case NotificationType.friend:
        return Icons.person_add_rounded;
      case NotificationType.achievement:
        return Icons.emoji_events_rounded;
      case NotificationType.booking:
        return Icons.calendar_month_rounded;
      case NotificationType.system:
        return Icons.info_outline_rounded;
      case NotificationType.like:
        return Icons.favorite_rounded;
      case NotificationType.comment:
        return Icons.chat_bubble_rounded;
      case NotificationType.message:
        return Icons.message_rounded;
    }
  }

  String get _typeName {
    switch (notification.type) {
      case NotificationType.match:
        return 'TRẬN ĐẤU';
      case NotificationType.friend:
        return 'BẠN BÈ';
      case NotificationType.achievement:
        return 'THÀNH TÍCH';
      case NotificationType.booking:
        return 'ĐẶT SÂN';
      case NotificationType.system:
        return 'HỆ THỐNG';
      case NotificationType.like:
        return 'YÊU THÍCH';
      case NotificationType.comment:
        return 'BÌNH LUẬN';
      case NotificationType.message:
        return 'TIN NHẮN';
    }
  }

  String _timeAgo(DateTime dt) {
    final d = DateTime.now().difference(dt);
    if (d.inDays > 30) return '${dt.day}/${dt.month}';
    if (d.inDays > 7) return '${d.inDays ~/ 7} tuần';
    if (d.inDays >= 1) return '${d.inDays} ngày';
    if (d.inHours >= 1) return '${d.inHours} giờ';
    if (d.inMinutes >= 1) return '${d.inMinutes} phút';
    return 'Vừa xong';
  }
}

// ── Empty State ────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final int tabIndex;
  final bool isDark;
  const _EmptyState({required this.tabIndex, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final messages = [
      (
        '🔔',
        'Chưa có thông báo',
        'Các cập nhật về trận đấu, bạn bè\nvà thành tích sẽ xuất hiện ở đây.'
      ),
      (
        '🎾',
        'Không có thông báo trận đấu',
        'Tham gia trận đấu để nhận thông báo.'
      ),
      (
        '👥',
        'Không có thông báo bạn bè',
        'Kết bạn để nhận lời mời và tin nhắn.'
      ),
      (
        '🏆',
        'Chưa có thành tích',
        'Chơi nhiều trận hơn để mở khoá thành tích.'
      ),
    ];
    final (emoji, title, subtitle) = messages[tabIndex.clamp(0, 3)];

    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(emoji, style: const TextStyle(fontSize: 48)),
        const SizedBox(height: 16),
        Text(title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : ModernTheme.text900,
            )),
        const SizedBox(height: 8),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? ModernTheme.textOnDark500 : ModernTheme.text500,
            height: 1.5,
          ),
        ),
      ]),
    );
  }
}

// ── Loading Skeleton ───────────────────────────────────────────

class _LoadingSkeleton extends StatelessWidget {
  final bool isDark;
  const _LoadingSkeleton({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
      itemCount: 6,
      itemBuilder: (_, i) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? ModernTheme.surfaceD1 : Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          _ShimmerBox(width: 48, height: 48, radius: 24, isDark: isDark),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _ShimmerBox(
                  width: double.infinity,
                  height: 12,
                  radius: 6,
                  isDark: isDark),
              const SizedBox(height: 6),
              _ShimmerBox(width: 140, height: 10, radius: 5, isDark: isDark),
              const SizedBox(height: 6),
              _ShimmerBox(width: 80, height: 8, radius: 4, isDark: isDark),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _ShimmerBox extends StatefulWidget {
  final double width, height, radius;
  final bool isDark;
  const _ShimmerBox(
      {required this.width,
      required this.height,
      required this.radius,
      required this.isDark});

  @override
  State<_ShimmerBox> createState() => _ShimmerBoxState();
}

class _ShimmerBoxState extends State<_ShimmerBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1200))
      ..repeat(reverse: true);
    _anim = Tween(begin: 0.3, end: 0.7).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _anim,
        builder: (_, __) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: (widget.isDark ? Colors.white : Colors.black)
                .withValues(alpha: _anim.value * 0.15),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      );
}

// ── Internal helpers ───────────────────────────────────────────

class _TabInfo {
  final String label;
  final IconData icon;
  final NotificationType? type;
  const _TabInfo(this.label, this.icon, this.type);
}
