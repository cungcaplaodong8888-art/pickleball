import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/notification_provider.dart';
import '../../logic/auth_provider.dart';
import '../../logic/match_invitation_provider.dart';
import '../../data/models/notification_model.dart';
import '../../data/models/match_invitation_model.dart';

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
    ModernTheme.neonCyan,
    ModernTheme.info,
    Color(0xFF8B5CF6),
    ModernTheme.neonLime,
  ];

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!mounted) return;
      final userId = context.read<AuthProvider>().user?.id;
      if (userId != null) {
        await Future.wait([
          context.read<NotificationProvider>().loadNotifications(userId),
          context.read<MatchInvitationProvider>().loadInvitations(userId),
        ]);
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
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _buildAppBar(),
      body: Stack(
        children: [
          // Background Glows
          Positioned(
            top: -100,
            right: -50,
            child: _GlowBlur(color: ModernTheme.neonCyan.withValues(alpha: 0.15)),
          ),
          Positioned(
            bottom: -50,
            left: -50,
            child: _GlowBlur(color: ModernTheme.neonLime.withValues(alpha: 0.1)),
          ),
          
          SafeArea(
            child: Column(children: [
              _buildTabs(),
              Expanded(child: _buildBody()),
            ]),
          ),
        ],
      ),
    );
  }

  AppBar _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
        onPressed: () => context.pop(),
      ),
      title: Text(
        'TRUNG TÂM THÔNG BÁO',
        style: TextStyle(
          letterSpacing: 2,
          fontSize: 14,
          fontWeight: FontWeight.w900,
          color: Colors.white.withValues(alpha: 0.9),
        ),
      ),
      actions: [
        Consumer<NotificationProvider>(
          builder: (ctx, p, _) {
            if (p.notifications.isEmpty) return const SizedBox.shrink();
            return IconButton(
              icon: const Icon(Icons.done_all_rounded, color: ModernTheme.neonCyan),
              onPressed: () {
                final uid = ctx.read<AuthProvider>().user?.id;
                if (uid != null) p.markAllAsRead(uid);
              },
            );
          },
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildTabs() {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _tabs.length,
        itemBuilder: (context, i) {
          final sel = _tabIndex == i;
          final color = _tabColors[i];
          return Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              onTap: () => setState(() => _tabIndex = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: sel ? color.withValues(alpha: 0.1) : Colors.white.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: sel ? color : Colors.white.withValues(alpha: 0.1),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(_tabs[i].icon, size: 16, color: sel ? color : Colors.white54),
                    const SizedBox(width: 8),
                    Text(
                      _tabs[i].label.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: sel ? color : Colors.white54,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBody() {
    return Consumer2<NotificationProvider, MatchInvitationProvider>(
      builder: (context, provider, inviteProvider, _) {
        if (provider.isLoading && provider.notifications.isEmpty) {
          return const Center(child: CircularProgressIndicator(color: ModernTheme.neonCyan));
        }

        final filtered = _filtered(provider.notifications);
        final pendingInvites = inviteProvider.invitations.where((i) => i.status == 'pending').toList();

        if (filtered.isEmpty && pendingInvites.isEmpty) {
          return _EmptyState(tabIndex: _tabIndex);
        }

        return RefreshIndicator(
          color: ModernTheme.neonCyan,
          onRefresh: () async {
            final uid = context.read<AuthProvider>().user?.id;
            if (uid != null) {
              await Future.wait([
                provider.loadNotifications(uid),
                inviteProvider.loadInvitations(uid),
              ]);
            }
          },
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: [
              if (_tabIndex == 0 || _tabIndex == 1 || _tabIndex == 2) ...[
                if (pendingInvites.isNotEmpty) ...[
                  const _SectionHeader(label: 'LỜI MỜI ĐANG CHỜ', color: ModernTheme.neonCyan),
                  ...pendingInvites.map((inv) => _InviteGlassCard(inv: inv)),
                  const SizedBox(height: 24),
                ],
              ],
              const _SectionHeader(label: 'CẬP NHẬT GẦN ĐÂY', color: Colors.white54),
              ...filtered.map((n) => _NotifGlassTile(
                    notification: n,
                    onTap: () => _handleTap(context, n, provider),
                  )),
            ],
          ),
        );
      },
    );
  }

  void _handleTap(
    BuildContext context,
    AppNotification n,
    NotificationProvider provider,
  ) {
    if (!n.isRead) provider.markAsRead(n.id);
    if (n.entityType != null && n.entityId != null) {
      final id = n.entityId!;
      switch (n.entityType) {
        case 'profile': context.push('/home/player/$id'); return;
        case 'match': context.push('/home/match/$id/room'); return;
        case 'message': context.push('/home/messages'); return;
      }
    }
    context.go('/home');
  }
}

class _TabInfo {
  final String label;
  final IconData icon;
  final NotificationType? type;
  const _TabInfo(this.label, this.icon, this.type);
}

class _GlowBlur extends StatelessWidget {
  final Color color;
  const _GlowBlur({required this.color});
  @override
  Widget build(BuildContext context) => Container(
    width: 300,
    height: 300,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: color, blurRadius: 100, spreadRadius: 50)],
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  final String label;
  final Color color;
  const _SectionHeader({required this.label, required this.color});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12, left: 4),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w900,
        letterSpacing: 1.5,
        color: color,
      ),
    ),
  );
}

class _InviteGlassCard extends StatelessWidget {
  final MatchInvitation inv;
  const _InviteGlassCard({required this.inv});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: ModernTheme.glassStyle(opacity: 0.15),
          child: Column(
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 20,
                  backgroundImage: inv.hostAvatarUrl != null ? NetworkImage(inv.hostAvatarUrl!) : null,
                  backgroundColor: ModernTheme.neonCyan.withValues(alpha: 0.2),
                  child: inv.hostAvatarUrl == null ? const Icon(Icons.person, color: ModernTheme.neonCyan) : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${inv.hostName ?? "Người chơi"} đã thách đấu bạn!',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        inv.matchTitle ?? 'Trận đấu Pickleball',
                        style: TextStyle(color: ModernTheme.neonCyan.withValues(alpha: 0.8), fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => context.read<MatchInvitationProvider>().respondToInvitation(inv.id, 'declined'),
                    child: const Text('TỪ CHỐI', style: TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: ModernTheme.brandGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ElevatedButton(
                      onPressed: () => context.read<MatchInvitationProvider>().respondToInvitation(inv.id, 'accepted'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        minimumSize: const Size(0, 36),
                      ),
                      child: const Text('CHẤP NHẬN', style: TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w900)),
                    ),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotifGlassTile extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onTap;

  const _NotifGlassTile({required this.notification, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: notification.isRead ? Colors.white.withValues(alpha: 0.03) : ModernTheme.neonCyan.withValues(alpha: 0.07),
        border: Border.all(
          color: notification.isRead ? Colors.white.withValues(alpha: 0.05) : ModernTheme.neonCyan.withValues(alpha: 0.2),
        ),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            shape: BoxShape.circle,
          ),
          child: Icon(_getIcon(), size: 18, color: notification.isRead ? Colors.white38 : ModernTheme.neonCyan),
        ),
        title: Text(
          notification.title,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.9),
            fontSize: 13,
            fontWeight: notification.isRead ? FontWeight.w500 : FontWeight.w700,
          ),
        ),
        subtitle: Text(
          notification.body,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white54, fontSize: 11),
        ),
        trailing: !notification.isRead 
          ? Container(width: 6, height: 6, decoration: const BoxDecoration(color: ModernTheme.neonCyan, shape: BoxShape.circle))
          : null,
      ),
    );
  }

  IconData _getIcon() {
    switch (notification.type) {
      case NotificationType.match: return Icons.sports_tennis;
      case NotificationType.friend: return Icons.person_add;
      case NotificationType.achievement: return Icons.emoji_events;
      case NotificationType.message: return Icons.chat_bubble;
      default: return Icons.notifications;
    }
  }
}

class _EmptyState extends StatelessWidget {
  final int tabIndex;
  const _EmptyState({required this.tabIndex});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.notifications_none_rounded, size: 64, color: Colors.white12),
          const SizedBox(height: 16),
          const Text('KHÔNG CÓ THÔNG BÁO', style: TextStyle(color: Colors.white38, fontWeight: FontWeight.w900, letterSpacing: 2)),
          const SizedBox(height: 8),
          const Text('Hiện chưa có thông báo nào trong khu vực này.', style: TextStyle(color: Colors.white24, fontSize: 12)),
        ],
      ),
    );
  }
}
