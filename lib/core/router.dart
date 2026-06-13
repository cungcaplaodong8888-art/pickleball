import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/auth_notifier.dart';
import '../logic/auth_provider.dart';
import '../data/models/user_model.dart';
import '../ui/auth/login_screen.dart';
import '../ui/auth/register_screen.dart';
import '../ui/auth/forgot_password_screen.dart';
import '../ui/auth/pending_approval_screen.dart';
import '../ui/auth/account_disabled_screen.dart';
import '../ui/splash/splash_screen.dart';
import '../ui/splash/onboarding_screen.dart';
import '../ui/home/player_home_screen.dart';
import '../ui/notifications/notifications_screen.dart';
import '../ui/admin/admin_dashboard_screen.dart';
import '../ui/admin/admin_approval_screen.dart';
import '../ui/owner/owner_dashboard_screen.dart';
import '../ui/owner/owner_staff_management_screen.dart';
import '../ui/owner/staff_revenue_screen.dart';
import '../ui/owner/add_court_screen.dart';
import '../ui/inventory/inventory_screen.dart';
import '../ui/staff/staff_dashboard_screen.dart';
import '../ui/community/leaderboard_screen.dart';
import '../ui/community/player_profile_screen.dart';
import '../ui/community/elo_history_screen.dart';
import '../ui/community/players_screen.dart';
import '../ui/social/messages_inbox_screen.dart';
import '../ui/social/friends_screen.dart';
import '../ui/search/search_screen.dart';
import '../ui/settings/settings_screen.dart';
import '../ui/match/social_match_screen.dart';
import '../ui/matches/match_chat_screen.dart';
import '../ui/matches/match_invite_screen.dart';
import '../ui/community/find_friends_screen.dart';
import '../ui/profile/activity_screen.dart';

class AppRouter {
  static final _key = GlobalKey<NavigatorState>();
  static GlobalKey<NavigatorState> get navigatorKey => _key;

  // â”€â”€ Page transitions â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  static Page<T> _fadePage<T>(Widget child) => CustomTransitionPage<T>(
        child: child,
        transitionsBuilder: (_, anim, __, c) => FadeTransition(
            opacity: CurvedAnimation(parent: anim, curve: Curves.easeIn),
            child: c),
        transitionDuration: const Duration(milliseconds: 250),
      );

  static Page<T> _slidePage<T>(Widget child) => CustomTransitionPage<T>(
        child: child,
        transitionsBuilder: (_, anim, __, c) => SlideTransition(
          position: Tween(begin: const Offset(0, 0.06), end: Offset.zero)
              .animate(
                  CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: FadeTransition(
              opacity:
                  CurvedAnimation(parent: anim, curve: const Interval(0, 0.7)),
              child: c),
        ),
        transitionDuration: const Duration(milliseconds: 320),
      );

  // ——— Router factory — nhận AuthProvider để refreshListenable ———
  static GoRouter createRouter(AuthProvider authProvider, [AuthNotifier? authNotifier]) => GoRouter(
        navigatorKey: _key,
        initialLocation: '/',
        // Khi AuthProvider notifyListeners() (signOut, signIn, profile load)
        // GoRouter tự re-evaluate redirect → tự về /login khi session null
        refreshListenable: authNotifier != null ? Listenable.merge([authProvider, authNotifier]) : authProvider,
        redirect: (context, state) {
          final loc = state.matchedLocation;
          const publicRoutes = [
            '/splash',
            '/onboarding',
            '/login',
            '/register',
            '/forgot-password',
            '/account-disabled',
          ];

          final auth = Provider.of<AuthProvider>(context, listen: false);
          final hasSession =
              Supabase.instance.client.auth.currentSession != null;

          // KEY FIX: Supabase has a valid session but AuthProvider hasn't
          // finished loading the profile yet (user == null during async load).
          // Do NOT redirect to /login during this window — wait for the next
          // notifyListeners() call when the profile is ready. Without this,
          // the router fires between the two notifyListeners() calls and
          // sends the user back to /login, causing the stuck-on-login bug.
          final isProfileLoading = hasSession && !auth.isAuthenticated;

          if (!auth.isAuthenticated && !hasSession) {
            if (publicRoutes.contains(loc)) return null;
            if (loc == '/pending-approval' && auth.justRegisteredAsOwner) {
              return null;
            }
            if (auth.justRegisteredAsOwner) return '/pending-approval';
            return '/login';
          }

          final user = auth.user;
          // Profile still loading — session is valid but user obj not ready yet.
          // Stay put and wait for the next notifyListeners() from AuthProvider.
          if (user == null) {
            if (isProfileLoading) return null;
            return '/login';
          }
          if (!user.isActive) {
            return loc == '/account-disabled' ? null : '/account-disabled';
          }

          final role = user.role;
          // Owner chưa được admin duyệt → luôn giữ ở /pending-approval.
          // roleHome của họ là /pending-approval, không phải /home, tránh
          // bị "đá" vào PlayerHomeScreen rồi bị redirect loop.
          final shouldStayPending = role == 'owner' && !user.isVerified;
          final roleHome = role == 'admin'
              ? '/home/admin'
              : role == 'staff'
                  ? '/home/staff'
                  : role == 'owner' && user.isVerified
                      ? '/home/owner-dashboard'
                      : role == 'owner' && !user.isVerified
                          ? '/pending-approval'
                          : '/home';

          if (publicRoutes.contains(loc)) {
            if (loc == '/account-disabled') return null;
            return shouldStayPending ? '/pending-approval' : roleHome;
          }

          // Owner chưa duyệt: chặn mọi route ngoại trừ /pending-approval
          if (shouldStayPending && loc != '/pending-approval') {
            return '/pending-approval';
          }

          // Owner đã được duyệt nhưng vẫn ở /pending-approval → về dashboard
          if (!shouldStayPending && loc == '/pending-approval') {
            return roleHome;
          }

          // â”€â”€ Äá»‹nh nghÄ©a vÃ¹ng route theo role â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          final isAdminRoute = loc.startsWith('/home/admin');
          final isOwnerRoute = loc.startsWith('/home/owner-dashboard');
          final isStaffRoute = loc.startsWith('/home/staff');
          // Player routes: /home vÃ  cÃ¡c sub-route khÃ´ng pháº£i admin/owner
          final isPlayerRoute = loc.startsWith('/home') &&
              !isAdminRoute &&
              !isOwnerRoute &&
              !isStaffRoute;

          // â”€â”€ Redirect vá» Ä‘Ãºng home theo role â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          if (loc == '/home') {
            if (roleHome != '/home') return roleHome;
            return null;
          }

          // ——— Chặn truy cập sai role ——————————————————————————————
          // Admin cố vào player routes → về admin dashboard
          if (role == 'admin' && isPlayerRoute) return '/home/admin';

          // Owner cố vào player routes hoặc admin routes → về owner dashboard
          if (role == 'owner' &&
              user.isVerified &&
              (isPlayerRoute || isAdminRoute)) {
            return '/home/owner-dashboard';
          }

          if (role == 'staff' &&
              (isPlayerRoute || isAdminRoute || isOwnerRoute)) {
            return '/home/staff';
          }

          // Player cố vào admin/owner routes → về /home
          if (role == 'player' &&
              (isAdminRoute || isOwnerRoute || isStaffRoute)) {
            return '/home';
          }

          // Shared routes (settings, search, notifications, player profiles) — cho phép tất cả
          return null;
        },
        routes: [
          // â”€â”€ Public â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          GoRoute(
              path: '/splash',
              pageBuilder: (_, __) => _fadePage(const SplashScreen())),
          GoRoute(
              path: '/onboarding',
              pageBuilder: (_, __) => _fadePage(const OnboardingScreen())),
          GoRoute(
              path: '/login',
              pageBuilder: (_, __) => _slidePage(const LoginScreen())),
          GoRoute(
              path: '/register',
              pageBuilder: (_, __) => _slidePage(const RegisterScreen())),
          GoRoute(
              path: '/forgot-password',
              pageBuilder: (_, __) => _slidePage(const ForgotPasswordScreen())),
          GoRoute(
              path: '/pending-approval',
              pageBuilder: (_, __) => _fadePage(const PendingApprovalScreen())),
          GoRoute(
              path: '/account-disabled',
              pageBuilder: (_, __) => _fadePage(const AccountDisabledScreen())),

          // â”€â”€ Home â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          GoRoute(
              path: '/home',
              pageBuilder: (_, __) => _fadePage(const PlayerHomeScreen())),
          GoRoute(
              path: '/home/notifications',
              pageBuilder: (_, __) => _slidePage(const NotificationsScreen())),
          GoRoute(
              path: '/home/search',
              pageBuilder: (_, __) => _slidePage(const SearchScreen())),
          GoRoute(
              path: '/home/settings',
              pageBuilder: (_, __) => _slidePage(const SettingsScreen())),

          // â”€â”€ Community â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          GoRoute(
              path: '/home/leaderboard',
              pageBuilder: (_, __) => _slidePage(const LeaderboardScreen())),
          GoRoute(
              path: '/home/players',
              pageBuilder: (_, __) => _slidePage(const PlayersScreen())),
          GoRoute(
              path: '/home/player/:id',
              pageBuilder: (_, state) => _slidePage(
                  PlayerProfileScreen(playerId: state.pathParameters['id']!))),
          GoRoute(
              path: '/home/player/:id/elo',
              pageBuilder: (_, state) => _slidePage(EloHistoryScreen(
                  userId: state.pathParameters['id']!,
                  displayName: state.uri.queryParameters['name'] ?? 'Player'))),

          // â”€â”€ Social â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          GoRoute(
              path: '/home/messages',
              pageBuilder: (_, __) => _slidePage(const MessagesInboxScreen())),
          GoRoute(
              path: '/home/friends',
              pageBuilder: (_, __) => _slidePage(const FriendsScreen())),
          GoRoute(
              path: '/home/friends/find',
              pageBuilder: (_, __) => _slidePage(const FindFriendsScreen())),
          GoRoute(
              path: '/home/activity',
              pageBuilder: (_, __) => _slidePage(const ActivityScreen())),

          // â”€â”€ Matches â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          GoRoute(
              path: '/home/match/:id/room',
              pageBuilder: (_, state) => _slidePage(
                  SocialMatchScreen(matchId: state.pathParameters['id']!))),
          GoRoute(
              path: '/home/match/:id/chat',
              pageBuilder: (_, state) => _slidePage(MatchChatScreen(
                  matchId: state.pathParameters['id']!,
                  matchTitle:
                      state.uri.queryParameters['title'] ?? 'Match Chat'))),
          GoRoute(
              path: '/home/match/:id/invite',
              pageBuilder: (_, state) => _slidePage(MatchInviteScreen(
                  matchId: state.pathParameters['id']!,
                  matchTitle: state.uri.queryParameters['title'] ?? 'Match'))),

          // â”€â”€ Admin / Owner â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          GoRoute(
              path: '/home/admin',
              pageBuilder: (_, __) => _slidePage(const AdminDashboardScreen())),
          GoRoute(
              path: '/home/admin/approval',
              pageBuilder: (_, __) => _slidePage(const AdminApprovalScreen())),
          GoRoute(
              path: '/home/owner-dashboard',
              pageBuilder: (_, __) => _slidePage(const OwnerDashboardScreen())),
          GoRoute(
              path: '/home/owner-dashboard/staff',
              pageBuilder: (_, __) =>
                  _slidePage(const OwnerStaffManagementScreen())),
          GoRoute(
              path: '/home/owner-dashboard/inventory',
              pageBuilder: (_, __) => _slidePage(const InventoryScreen())),
          GoRoute(
              path: '/home/owner-dashboard/add-court',
              pageBuilder: (_, __) => _slidePage(const AddCourtScreen())),
          GoRoute(
              path: '/home/owner-dashboard/revenue',
              pageBuilder: (_, __) => _slidePage(const StaffRevenueScreen())),
          GoRoute(
              path: '/home/staff',
              pageBuilder: (_, __) => _slidePage(const StaffDashboardScreen())),
        ],
      );

  // Backward compat â€” dÃ¹ng trong main.dart náº¿u chÆ°a migrate
  static GoRouter get router => createRouter(AuthProvider());
}
