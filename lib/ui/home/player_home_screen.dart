import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/modern_theme.dart';
import '../../data/models/user_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/feed_provider.dart';
import '../../logic/friend_provider.dart';
import '../../logic/messages_provider.dart';
import '../../logic/notification_provider.dart';
import '../matches/matches_screen.dart';
import '../notifications/notifications_screen.dart';
import '../owner/owner_dashboard_screen.dart';
import '../profile/profile_screen.dart';
import '../search/search_screen.dart';
import '../social/friends_screen.dart';
import '../social/messages_inbox_screen.dart';
import 'home_with_newsfeed.dart';
import '../map/map_screen.dart';
import '../../logic/match_invitation_provider.dart';
import '../../core/push_notification_service.dart';

class PlayerHomeScreen extends StatefulWidget {
  const PlayerHomeScreen({super.key});

  @override
  State<PlayerHomeScreen> createState() => _PlayerHomeScreenState();
}

class _PlayerHomeScreenState extends State<PlayerHomeScreen> {
  static const bool _bypassAuthGuardInMockMode = HomeWithNewsfeed.useMockFeed;

  int _index = 0;
  bool _allowGuestMode = false;
  bool _authIsLoading = true;
  Timer? _authFallbackTimer;
  StreamSubscription<AuthState>? _authSub;
  String? _lastLoadedUid;
  String? _currentUserId;

  // 5 tabs — created once per userId to preserve IndexedStack state
  List<Widget>? _tabs;

  bool _isUsableUserId(String? value) {
    final String normalized = (value ?? '').trim().toLowerCase();
    return normalized.isNotEmpty && normalized != 'null';
  }

  void _buildTabs(String uid) {
    _tabs = [
      HomeWithNewsfeed(key: ValueKey('feed_$uid')),
      const MapScreen(),
      const MatchesScreen(),
      const FriendsScreen(),
      const ProfileScreen(),
    ];
  }

  void _handleUserId(String? uid) {
    if (!_isUsableUserId(uid)) return;
    if (uid == _currentUserId) return;
    _currentUserId = uid;

    setState(() {
      _index = 0;
      _buildTabs(uid!);
    });

    if (_lastLoadedUid == uid) return;
    _lastLoadedUid = uid;
    final String safeUid = uid!;
    Future<void>.microtask(() async {
      if (!mounted) return;
      try {
        await Future.wait<void>([
          context.read<NotificationProvider>().loadNotifications(safeUid),
          context.read<MessagesProvider>().loadInbox(safeUid),
          context.read<FriendProvider>().loadAll(safeUid),
          context.read<MatchInvitationProvider>().loadInvitations(safeUid),
        ]);

        // 🚀 Initialize Foreground Tactical HUD
        if (mounted) {
          PushNotificationService.setupHandlers(
            context: context,
            notifProvider: context.read<NotificationProvider>(),
          );
        }
      } catch (_) {}
    });
  }

  @override
  void initState() {
    super.initState();

    final existingUid = Supabase.instance.client.auth.currentUser?.id;
    if (_isUsableUserId(existingUid)) {
      _authIsLoading = false;
      _handleUserId(existingUid);
    }

    Future<void>.microtask(() {
      if (!mounted) return;
      context.read<AuthProvider>().onLoginSuccess = (String uid) {
        if (!mounted) return;
        context.read<FeedProvider>().preloadForUser(uid);
      };
    });

    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (!mounted) return;
      final uid = data.session?.user.id;
      if (uid == null) {
        if (_currentUserId != null) {
          context.read<FeedProvider>().evictCache(_currentUserId!);
        }
        setState(() {
          _authIsLoading = false;
          _currentUserId = null;
          _lastLoadedUid = null;
          _tabs = null;
          _index = 0;
        });
        return;
      }
      setState(() => _authIsLoading = false);
      _handleUserId(uid);
    });

    _authFallbackTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      final String? userId = context.read<AuthProvider>().user?.id;
      if (_isUsableUserId(userId)) {
        setState(() => _authIsLoading = false);
        return;
      }
      setState(() {
        _authIsLoading = false;
        _allowGuestMode = true;
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final String? uid = context.read<AuthProvider>().user?.id
        ?? Supabase.instance.client.auth.currentUser?.id;
    _handleUserId(uid);
  }

  @override
  void dispose() {
    _authFallbackTimer?.cancel();
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AuthProvider auth = context.watch<AuthProvider>();
    final String? authUserId = auth.user?.id;
    final bool hasValidAuthUser = _isUsableUserId(authUserId);

    if (hasValidAuthUser) _authFallbackTimer?.cancel();

    if (_authIsLoading && !_bypassAuthGuardInMockMode && !hasValidAuthUser) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!_bypassAuthGuardInMockMode && !_allowGuestMode && !hasValidAuthUser) {
      Future<void>.microtask(() {
        if (mounted) context.go('/login');
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_tabs == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final notifications = context.watch<NotificationProvider>();
    final messages = context.watch<MessagesProvider>();
    final friends = context.watch<FriendProvider>();
    final invites = context.watch<MatchInvitationProvider>();
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final int safeIndex = _index.clamp(0, _tabs!.length - 1);
    final AppUser? user = auth.user;

    return Scaffold(
      backgroundColor: isDark ? ModernTheme.surfaceD1 : ModernTheme.ivory,
      appBar: safeIndex == 0
          ? _buildAppBar(
              context,
              isDark: isDark,
              hasValidAuthUser: hasValidAuthUser,
              notifications: notifications,
              messages: messages,
              friends: friends,
              user: user,
            )
          : null,
      body: SizedBox.expand(
        child: IndexedStack(
          index: safeIndex,
          children: _tabs!,
        ),
      ),
      bottomNavigationBar: _buildNavBar(
        context,
        isDark: isDark,
        safeIndex: safeIndex,
        notifications: notifications,
        messages: messages,
        friends: friends,
        invites: invites,
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context, {
    required bool isDark,
    required bool hasValidAuthUser,
    required NotificationProvider notifications,
    required MessagesProvider messages,
    required FriendProvider friends,
    required AppUser? user,
  }) {
    return AppBar(
      backgroundColor: isDark ? ModernTheme.surfaceD1 : ModernTheme.ivory,
      foregroundColor: ModernTheme.mossGreen,
      elevation: 0,
      title: const Text(
        'Pickleball Pro',
        style: TextStyle(
          color: ModernTheme.mossGreen,
          fontWeight: FontWeight.w900,
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Tìm kiếm',
          icon: const Icon(Icons.search_rounded),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const SearchScreen())),
        ),
        if (hasValidAuthUser)
          _BadgeIcon(
            icon: Icons.chat_bubble_outline_rounded,
            count: messages.unreadCount,
            tooltip: 'Tin nhắn',
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const MessagesInboxScreen())),
          ),
        _BadgeIcon(
          icon: Icons.notifications_outlined,
          count: notifications.unreadCount,
          tooltip: 'Thông báo',
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const NotificationsScreen())),
        ),
        if (hasValidAuthUser && user?.role == 'owner' && user!.isVerified)
          IconButton(
            tooltip: 'Chuyển sang chế độ Chủ sân',
            icon: const Icon(Icons.storefront_rounded),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const OwnerDashboardScreen()),
            ),
          ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (value) async {
            if (value == 'settings') {
              context.go('/home/settings');
            } else if (value == 'signout') {
              final authProvider = context.read<AuthProvider>();
              await authProvider.signOut();
              if (!mounted) return;
              context.go('/login');
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'settings', child: Text('Cài đặt')),
            PopupMenuItem(value: 'signout', child: Text('Đăng xuất')),
          ],
        ),
      ],
    );
  }

  Widget _buildNavBar(
    BuildContext context, {
    required bool isDark,
    required int safeIndex,
    required NotificationProvider notifications,
    required MessagesProvider messages,
    required FriendProvider friends,
    required MatchInvitationProvider invites,
  }) {
    final bg = isDark ? ModernTheme.surfaceD1 : ModernTheme.ivory;
    final totalSocialBadge = friends.incomingRequests.length + invites.pendingCount.length;
    
    return NavigationBar(
      selectedIndex: safeIndex,
      onDestinationSelected: (i) => setState(() => _index = i),
      backgroundColor: bg,
      indicatorColor: ModernTheme.goldAccent.withValues(alpha: 0.2),
      destinations: [
        NavigationDestination(
          icon: _NavBadge(icon: Icons.dynamic_feed_outlined, count: 0),
          selectedIcon: _NavBadge(icon: Icons.dynamic_feed_rounded, count: 0),
          label: 'Bảng tin',
        ),
        const NavigationDestination(
          icon: Icon(Icons.sports_tennis_outlined),
          selectedIcon: Icon(Icons.sports_tennis_rounded),
          label: 'Sân đấu',
        ),
        const NavigationDestination(
          icon: Icon(Icons.emoji_events_outlined),
          selectedIcon: Icon(Icons.emoji_events_rounded),
          label: 'Kèo đấu',
        ),
        NavigationDestination(
          icon: _NavBadge(
            icon: Icons.group_outlined,
            count: totalSocialBadge,
            activeColor: ModernTheme.neonCyan,
          ),
          selectedIcon: _NavBadge(
            icon: Icons.group_rounded,
            count: totalSocialBadge,
            activeColor: ModernTheme.neonCyan,
          ),
          label: 'Bạn bè',
        ),
        const NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person_rounded),
          label: 'Cá nhân',
        ),
      ],
    );
  }
}

class _BadgeIcon extends StatelessWidget {
  final IconData icon;
  final int count;
  final String tooltip;
  final VoidCallback onTap;

  const _BadgeIcon({
    required this.icon,
    required this.count,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        IconButton(tooltip: tooltip, icon: Icon(icon), onPressed: onTap),
        if (count > 0)
          Positioned(
            right: 8,
            top: 8,
            child: _Dot(count: count),
          ),
      ],
    );
  }
}

class _NavBadge extends StatelessWidget {
  final IconData icon;
  final int count;
  final Color? activeColor;

  const _NavBadge({required this.icon, required this.count, this.activeColor});

  @override
  Widget build(BuildContext context) {
    final baseColor = activeColor ?? ModernTheme.goldAccent;
    if (count <= 0) return Icon(icon, color: activeColor);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, color: activeColor),
        Positioned(
          right: -8,
          top: -6,
          child: _Dot(count: count, color: baseColor),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  final int count;
  final Color? color;
  const _Dot({required this.count, this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color ?? ModernTheme.goldAccent,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.black.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
