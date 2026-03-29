import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/app_snackbar.dart';
import '../../core/network_service.dart';
import '../widgets/app_button.dart';
import '../../logic/auth_provider.dart';
import '../../logic/notification_provider.dart';
import '../../logic/user_provider.dart';
import '../../logic/messages_provider.dart';
import '../../logic/friend_provider.dart';
import '../../data/models/user_model.dart';
import '../widgets/achievement_overlay.dart';
import '../notifications/notifications_screen.dart';
import '../widgets/notification_badge.dart';
import '../widgets/smooth_interactions.dart';
import '../profile/profile_screen.dart';
import '../map/map_screen.dart';
import '../matches/matches_screen.dart';
import '../owner/owner_dashboard_screen.dart';
import '../admin/admin_dashboard_screen.dart';
import '../social/friends_screen.dart';
import '../social/messages_inbox_screen.dart';
import '../social/leaderboard_screen.dart';
import '../community/players_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';
import '../owner/my_courts_screen.dart';
import '../owner/owner_bookings_screen.dart';
import 'home_with_newsfeed.dart' show HomeWithNewsfeed;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  int _currentIndex = 0;
  StreamSubscription? _syncSub;

  @override
  void initState() {
    super.initState();
    // Listen for offline sync success
    // Comment out network listener to fix compile
    // final network = context.read<NetworkService>();
    // _syncSub = network.syncStatusStream.listen((success) {
    //   if (success && mounted) {
    //     AppSnackbar.success(
    //         context, '🎉 Đã đồng bộ hóa dữ liệu ngoại tuyến thành công!');
    //   }
    // });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    super.dispose();
  }

  @override
  bool _hasLoadedHome = false;

  void didChangeDependencies() {
    super.didChangeDependencies();
    final userId = context.read<AuthProvider>().user?.id;
    if (userId != null && !_hasLoadedHome) {
      _hasLoadedHome = true;

      Future.microtask(() async {
        if (!mounted) return;
        try {
          await Future.wait([
            context.read<NotificationProvider>().loadNotifications(userId),
            context.read<UserProvider>().loadCurrentUser(userId),
            context.read<MessagesProvider>().loadInbox(userId),
          ]);
          debugPrint('[HomeScreen] ✅ All providers loaded (once)');
        } catch (e) {
          debugPrint('[HomeScreen] Load error: $e');
        }
      });
    }
  }

  void _triggerAchievement(String name) {
    late OverlayEntry entry;
    entry = OverlayEntry(
        builder: (_) => AchievementOverlay(
              badgeName: name,
              onDismiss: () => entry.remove(),
            ));
    Overlay.of(context).insert(entry);
    HapticFeedback.heavyImpact();
  }


  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final notifs = context.watch<NotificationProvider>();
    final messages = context.watch<MessagesProvider>();
    final friends = context.watch<FriendProvider>();
    final pendingCount = friends.incomingRequests.length;
    final user = auth.user;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final isAdmin = user?.role == UserRole.admin ||
        (user?.email.toLowerCase().contains('admin') ?? false);
    final isOwner = user?.role == UserRole.owner ||
        (user?.email.toLowerCase().contains('owner') ?? false);

    // ── Screen sets ──────────────────────────────────────────────
    final List<Widget> screens;
    final List<_NavItem> navItems;

    if (isAdmin) {
      screens = [
        const AdminDashboardScreen(),
        const OwnerDashboardScreen(),
        const NotificationsScreen()
      ];
      navItems = [
        _NavItem(Icons.admin_panel_settings_outlined,
            Icons.admin_panel_settings, 'Admin'),
        _NavItem(Icons.verified_outlined, Icons.verified, AppLocalizations.of(context)!.tabCourts),
        _NavItem(Icons.notifications_outlined, Icons.notifications, 'Alerts'),
      ];
    } else if (isOwner) {
      screens = [
        const OwnerDashboardScreen(),
        const MyCourtsScreen(),
        const OwnerBookingsScreen(),
      ];
      navItems = [
        _NavItem(Icons.dashboard_outlined, Icons.dashboard, 'Dashboard'),
        _NavItem(Icons.location_on_outlined, Icons.location_on, 'My Courts'),
        _NavItem(Icons.calendar_today_outlined, Icons.calendar_today, 'Bookings'),
      ];
    } else {
      screens = const [
        HomeWithNewsfeed(),
        MapScreen(),
        MatchesScreen(),
        FriendsScreen(),
        ProfileScreen(),
      ];
      navItems = [
        _NavItem(Icons.home_outlined, Icons.home_rounded, AppLocalizations.of(context)!.tabFeed),
        _NavItem(Icons.location_on_outlined, Icons.location_on, AppLocalizations.of(context)!.tabCourts),
        _NavItem(Icons.sports_tennis_outlined, Icons.sports_tennis, AppLocalizations.of(context)!.tabMatches),
        _NavItem(Icons.people_outline, Icons.people, AppLocalizations.of(context)!.tabFriends),
        _NavItem(Icons.person_outline, Icons.person, AppLocalizations.of(context)!.tabProfile),
      ];
    }

    final safeIndex = _currentIndex.clamp(0, screens.length - 1);

    return Scaffold(
      backgroundColor: ModernTheme.bg_(context),
      appBar: _buildAppBar(
          context, user, notifs, messages, isAdmin, isOwner, isDark),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: IndexedStack(
            key: ValueKey(safeIndex), index: safeIndex, children: screens),
      ),
      bottomNavigationBar: _buildNavBar(context, safeIndex, navItems, notifs,
          messages, pendingCount, isDark, isAdmin, isOwner),
    );
  }

  PreferredSizeWidget _buildAppBar(
      BuildContext ctx,
      AppUser? user,
      NotificationProvider notifs,
      MessagesProvider messages,
      bool isAdmin,
      bool isOwner,
      bool isDark) {
    return AppBar(
      backgroundColor: isDark ? ModernTheme.surfaceDark : Colors.white,
      foregroundColor: isDark ? Colors.white : ModernTheme.textPremiumDark,
      elevation: 0,
      titleSpacing: 16,
      title: Row(children: [
        // Logo
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            gradient: ModernTheme.primaryGradient,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.sports_tennis, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 10),
        Text('Pickleball Pro',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : ModernTheme.textPremiumDark,
              fontSize: 17,
              letterSpacing: -0.3,
            )),
      ]),
      actions: [
        // Search
        _AppBarBtn(
          icon: Icons.search_rounded,
          isDark: isDark,
          onTap: () => Navigator.push(ctx, _slideRoute(const SearchScreen())),
        ),

        // Messages badge
        if (!isAdmin && !isOwner && user != null)
          _BadgedBtn(
            icon: Icons.chat_bubble_outline_rounded,
            count: messages.unreadCount,
            isDark: isDark,
            onTap: () {
              ctx.read<MessagesProvider>().clearUnread();
              Navigator.push(ctx, _slideRoute(const MessagesInboxScreen()));
            },
          ),

        // Notifications badge (animated pulse)
        AnimatedNotifBadge(
          isDark: isDark,
          onTap: () =>
              Navigator.push(ctx, _slideRoute(const NotificationsScreen())),
        ),

        // Overflow menu — clean single button
        PopupMenuButton<String>(
          icon: Icon(Icons.more_vert_rounded,
              color: isDark ? Colors.white70 : ModernTheme.textPremiumGray),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          onSelected: (v) {
            switch (v) {
              case 'leaderboard':
                Navigator.push(ctx, _slideRoute(const LeaderboardScreen()));
                break;
              case 'players':
                Navigator.push(ctx, _slideRoute(const PlayersScreen()));
                break;
              case 'settings':
                Navigator.push(ctx, _slideRoute(const SettingsScreen()));
                break;
              case 'signout':
                ctx.read<AuthProvider>().signOut();
                break;
              case 'signin':
                ctx.go('/login');
                break;
            }
          },
          itemBuilder: (_) => [
            if (!isAdmin && !isOwner) ...[
              _menuItem(Icons.emoji_events_outlined, AppLocalizations.of(context)!.leaderboard,
                  'leaderboard', Colors.amber),
              _menuItem(Icons.people_alt_outlined, AppLocalizations.of(context)!.browsePlayers, 'players',
                  Colors.blue),
              const PopupMenuDivider(),
            ],
            _menuItem(
                Icons.settings_outlined, AppLocalizations.of(context)!.settings, 'settings', Colors.grey),
            if (user != null)
              _menuItem(
                  Icons.logout_rounded, AppLocalizations.of(context)!.signOut, 'signout', Colors.red),
            if (user == null)
              _menuItem(Icons.login_rounded, 'Sign In', 'signin',
                  ModernTheme.accentGreen),
          ],
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  PopupMenuItem<String> _menuItem(
          IconData icon, String label, String val, Color color) =>
      PopupMenuItem(
        value: val,
        child: Row(children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Text(label,
              style: TextStyle(
                  fontWeight: FontWeight.w500,
                  color: color == Colors.red ? Colors.red : null)),
        ]),
      );

  Widget _buildNavBar(
      BuildContext ctx,
      int selected,
      List<_NavItem> items,
      NotificationProvider notifs,
      MessagesProvider messages,
      int pendingCount,
      bool isDark,
      bool isAdmin,
      bool isOwner) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? ModernTheme.surfaceDark : Colors.white,
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
              blurRadius: 12,
              offset: const Offset(0, -2))
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: items.asMap().entries.map((e) {
              final i = e.key;
              final item = e.value;
              final isSelected = selected == i;
              return Expanded(
                child: SmoothNavItem(
                  icon: item.icon,
                  selectedIcon: item.selectedIcon,
                  label: item.label,
                  selected: isSelected,
                  isDark: isDark,
                  onTap: () => setState(() => _currentIndex = i),
                  badgeCount: (!isAdmin && !isOwner && i == 3)
                      ? pendingCount
                      : ((isAdmin || isOwner) && i == 2)
                          ? notifs.unreadCount
                          : 0,
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  PageRoute _slideRoute(Widget page) => PageRouteBuilder(
        pageBuilder: (_, __, ___) => page,
        transitionsBuilder: (_, anim, __, child) => SlideTransition(
          position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(
              CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
        transitionDuration: const Duration(milliseconds: 280),
      );
}

class _NavItem {
  final IconData icon, selectedIcon;
  final String label;
  const _NavItem(this.icon, this.selectedIcon, this.label);
}

class _AppBarBtn extends StatelessWidget {
  final IconData icon;
  final bool isDark;
  final VoidCallback onTap;
  const _AppBarBtn(
      {required this.icon, required this.isDark, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 4),
        child: AppIconButton(
          icon: icon,
          onTap: onTap,
          size: 36,
          iconColor: isDark ? Colors.white70 : ModernTheme.text700,
          bgColor: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.grey.shade100,
        ),
      );
}

class _BadgedBtn extends StatelessWidget {
  final IconData icon;
  final int count;
  final bool isDark;
  final VoidCallback onTap;
  const _BadgedBtn(
      {required this.icon,
      required this.count,
      required this.isDark,
      required this.onTap});
  @override
  Widget build(BuildContext context) =>
      Stack(clipBehavior: Clip.none, children: [
        IconButton(
          icon: Icon(icon,
              color: isDark ? Colors.white70 : ModernTheme.textPremiumGray),
          onPressed: onTap,
          splashRadius: 20,
        ),
        if (count > 0)
          Positioned(
              right: 6,
              top: 6,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.all(2),
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFFEF4444), Color(0xFFDC2626)]),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(
                  count > 9 ? '9+' : '$count',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8,
                      fontWeight: FontWeight.w800),
                  textAlign: TextAlign.center,
                ),
              )),
      ]);
}
