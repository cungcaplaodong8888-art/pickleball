import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../core/services/table_availability.dart';
import '../../logic/auth_provider.dart';
import '../../logic/court_provider.dart';
import '../../data/models/user_model.dart';
import '../../logic/match_provider.dart';
import '../../data/models/court_model.dart';
import '../../data/models/court_service_model.dart';
import '../../data/models/match_model.dart';
import '../../data/models/notification_model.dart';
import '../../logic/revenue_provider.dart';
import '../../logic/notification_provider.dart';
import 'package:pickleball_app/l10n/app_localizations.dart';
import 'package:pickleball_app/ui/owner/add_court_screen.dart';
import 'package:pickleball_app/ui/owner/edit_court_screen.dart';
import 'package:pickleball_app/ui/inventory/inventory_screen.dart';
import 'package:pickleball_app/ui/matches/matches_screen.dart';
import 'package:pickleball_app/ui/owner/owner_staff_management_screen.dart';
import '../../logic/inventory_provider.dart';
import 'staff_revenue_screen.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:latlong2/latlong.dart';
import '../widgets/ripple_marker.dart';
import '../widgets/map_hud_overlay.dart';
import '../widgets/notification_badge.dart';
import '../widgets/court_metadata_widgets.dart';
import 'matches_screen.dart';
import '../matches/widgets/match_preview_card.dart';
import 'dart:async';
import 'dart:ui' show ImageFilter;

// ─── Runtime sanitize helper ─────────────────────────────────────────────────
/// Sanitize text từ API/DB, fallback về [fallback] nếu rỗng hoặc mojibake.
String _s(String? raw, {String fallback = 'Dữ liệu đang cập nhật'}) {
  if (raw == null) return fallback;
  final text = sanitizeText(raw).trim();
  if (text.isEmpty) return fallback;
  // Detect mojibake patterns (minimal safe set)
  if (text.contains('Ã') ||
      text.contains('Ä') ||
      text.contains('â€') ||
      text.contains('Â') ||
      text.contains('\uFFFD')) {
    return fallback;
  }
  return text;
}

class _OwnerUiText {
  static const dashboardTitle = 'Bảng điều khiển';
  static const overview = 'Tổng quan';
  static const courtMap = 'Sơ đồ sân';
  static const matchLog = 'Nhật ký trận';

  static const recentActivity = 'Hoạt động gần đây';
  static const actionPanel = 'Bảng xử lý trận đấu';
  static const totalRevenue = 'Tổng doanh thu';
  static const quickActions = 'Thao tác nhanh';
  static const dailySummary = 'Báo cáo cuối ngày';

  static const stockAlert = 'Cảnh báo tồn kho';
  static const replenish = 'Nhập thêm';
  static const emptyStock = 'Hết hàng';

  static const noRecentEvents =
      'Chưa có hoạt động mới từ đặt sân hoặc trận đấu.';
  static const noActionableRooms =
      'Không có phòng nào cần xác nhận hoặc bắt đầu.';

  static const openRoom = 'Mở phòng';
  static const startMatch = 'Bắt đầu trận';
  static const ownerLabel = 'Chủ sân';
}

String _periodLabelVi(RevenuePeriod period) {
  switch (period) {
    case RevenuePeriod.today:
      return 'Hôm nay';
    case RevenuePeriod.week:
      return 'Tuần';
    case RevenuePeriod.month:
      return 'Tháng';
  }
}

class OwnerDashboardScreen extends StatefulWidget {
  const OwnerDashboardScreen({super.key});
  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen>
    with TickerProviderStateMixin {
  late TabController _tab;
  final _courtsTabKey = GlobalKey<_CourtsTabState>();
  late final MapController _mapController = MapController();
  late final ScrollController _courtScrollController = ScrollController();
  Position? _currentPosition;
  StreamSubscription<Position>? _positionStreamSub;
  RealtimeChannel? _ownerBookingsChannel;
  RealtimeChannel? _ownerMatchesChannel;
  RealtimeChannel? _ownerMatchPlayersChannel;
  Timer? _ownerRefreshTimer;

  String? _lastCourtsIdList; // To track if court list actually changed
  String? _lastLoadedDashboardUserId;
  int _totalMatchesThisWeek = 0;
  int _totalPlayersThisWeek = 0;
  bool _loadingStats = true;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    // Clear court selection when user leaves the courts tab (index 1)
    _tab.addListener(_onTabChanged);
    _initLocationStream();
    Future.microtask(() async {
      if (!mounted) return;
      final courtProvider = context.read<CourtProvider>();
      final uid = authProvider.user?.id;
      await courtProvider.loadCourts(ownerId: uid);
      if (uid != null) {
        await _refreshOwnerData(uid, reloadCourts: false);
        revenueProvider.startRealtimeRevenue(uid);
        inventoryProvider.loadProducts(uid);
        inventoryProvider.loadTransactions(uid);
      }
      await _loadStats();
    });
  }

  void _animatedMapMove(LatLng destLocation, double destZoom) {
    final latTween = Tween<double>(
        begin: _mapController.camera.center.latitude,
        end: destLocation.latitude);
    final lngTween = Tween<double>(
        begin: _mapController.camera.center.longitude,
        end: destLocation.longitude);
    final zoomTween =
        Tween<double>(begin: _mapController.camera.zoom, end: destZoom);

    final controller = AnimationController(
        duration: const Duration(milliseconds: 800), vsync: this);
    final animation =
        CurvedAnimation(parent: controller, curve: Curves.fastOutSlowIn);

    controller.addListener(() {
      _mapController.move(
          LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
          zoomTween.evaluate(animation));
    });

    animation.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        controller.dispose();
      } else if (status == AnimationStatus.dismissed) {
        controller.dispose();
      }
    });

    controller.forward();
  }

  void _initLocationStream() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        // Fetch current position once quickly
        final pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 10),
        );
        if (mounted) setState(() => _currentPosition = pos);

        // Then listen to streams
        _positionStreamSub = Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 10,
        )).listen((Position position) {
          if (mounted) setState(() => _currentPosition = position);
        });
      }
    } catch (e) {
      debugPrint('GPS Stream error: $e');
    }
  }

  Future<void> _loadStats() async {
    try {
      final weekAgo =
          DateTime.now().subtract(const Duration(days: 7)).toIso8601String();
      final matchRes = await Supabase.instance.client
          .from('matches')
          .select('id')
          .gte('created_at', weekAgo);
      dynamic playerRes = const [];
      if (!TableAvailability.isDisabled('match_players')) {
        try {
          playerRes = await Supabase.instance.client
              .from('match_players')
              .select('user_id')
              .gte('joined_at', weekAgo);
        } catch (e) {
          TableAvailability.markMissingIfNeeded(e, 'match_players');
          playerRes = const [];
        }
      }
      if (mounted) {
        setState(() {
          _totalMatchesThisWeek = (matchRes as List).length;
          _totalPlayersThisWeek = (playerRes as List).length;
          _loadingStats = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadingStats = false);
    }
  }

  Future<void> _refreshOwnerData(
    String ownerId, {
    bool reloadCourts = true,
  }) async {
    if (!mounted) return;
    final matchProvider = context.read<MatchProvider>();
    final notifProvider = context.read<NotificationProvider>();
    if (reloadCourts) {
      await context.read<CourtProvider>().loadCourts(ownerId: ownerId);
    }
    await matchProvider.loadMyMatches(ownerId);
    await matchProvider.loadOpenMatches(ownerId: ownerId);
    await notifProvider.loadNotifications(ownerId);
  }

  void _startOwnerRefreshLoop(String ownerId) {
    _ownerRefreshTimer?.cancel();
    _ownerRefreshTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted) return;
      _refreshOwnerData(ownerId, reloadCourts: false);
    });
  }

  void _subscribeOwnerRealtime(String ownerId) {
    _ownerBookingsChannel?.unsubscribe();
    _ownerMatchesChannel?.unsubscribe();
    _ownerMatchPlayersChannel?.unsubscribe();

    _ownerBookingsChannel = Supabase.instance.client
        .channel('owner-dashboard:bookings:$ownerId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'bookings',
          callback: (_) {
            if (!mounted) return;
            _loadStats();
          },
        )
        .subscribe();

    _ownerMatchesChannel = Supabase.instance.client
        .channel('owner-dashboard:matches:$ownerId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'matches',
          callback: (_) {
            if (!mounted) return;
            final matchProvider = context.read<MatchProvider>();
            matchProvider.loadMyMatches(ownerId);
            matchProvider.loadOpenMatches(ownerId: ownerId);
          },
        )
        .subscribe();

    _ownerMatchPlayersChannel = Supabase.instance.client
        .channel('owner-dashboard:match_players:$ownerId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'match_players',
          callback: (_) {
            if (!mounted) return;
            debugPrint(
                '[OwnerDashboard] realtime match_players -> reload owner matches');
            final matchProvider = context.read<MatchProvider>();
            matchProvider.loadMyMatches(ownerId);
            matchProvider.loadOpenMatches(ownerId: ownerId);
          },
        )
        .subscribe();
  }

  void _onTabChanged() {
    // When leaving the courts tab (index 1), clear any selected court
    if (!_tab.indexIsChanging) return;
    if (_tab.previousIndex == 1) {
      _courtsTabKey.currentState?.clearSelection();
    }
  }

  @override
  void dispose() {
    _tab.removeListener(_onTabChanged);
    _positionStreamSub?.cancel();
    _ownerBookingsChannel?.unsubscribe();
    _ownerMatchesChannel?.unsubscribe();
    _ownerMatchPlayersChannel?.unsubscribe();
    _ownerRefreshTimer?.cancel();
    _tab.dispose();
    _courtScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final courts = context.watch<CourtProvider>().courts;
    final openMatches = context.watch<MatchProvider>().openMatches;
    final auth = context.watch<AuthProvider>();
    final ownerId = auth.user?.id;
    final ownerManagedMatches = context
        .watch<MatchProvider>()
        .openMatches
        .where((m) => const {
              'open',
              'full',
              'in_progress',
              'disputed',
              'pending_confirmation',
            }.contains(m.status))
        .toList()
      ..sort((a, b) {
        final aTime = a.matchTime ?? a.createdAt;
        final bTime = b.matchTime ?? b.createdAt;
        return aTime.compareTo(bTime);
      });
    final l10n = AppLocalizations.of(context)!;
    debugPrint(
      '[OwnerDashboard] ownerId=$ownerId managedMatches=${ownerManagedMatches.length} hostedMatches=${context.read<MatchProvider>().myMatches.length}',
    );

    if (ownerId != null && ownerId != _lastLoadedDashboardUserId) {
      _lastLoadedDashboardUserId = ownerId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<MatchProvider>().loadMyMatches(ownerId);
        context.read<MatchProvider>().loadOpenMatches(ownerId: ownerId);
        context.read<MatchProvider>().subscribeToMatches(ownerId: ownerId);
        context.read<NotificationProvider>().loadNotifications(ownerId);
        _subscribeOwnerRealtime(ownerId);
        _startOwnerRefreshLoop(ownerId);
      });
    }

    // Detect if courts changed and auto-sync map
    final courtsIdStr =
        courts.map((c) => "${c.id}:${c.latitude}:${c.longitude}").join(',');
    if (courts.isNotEmpty && _lastCourtsIdList != courtsIdStr) {
      _lastCourtsIdList = courtsIdStr;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (mounted &&
              _mapController.camera.center !=
                  LatLng(courts.first.latitude, courts.first.longitude)) {
            _mapController.move(
                LatLng(courts.first.latitude, courts.first.longitude), 13);
          }
        } catch (_) {}
      });
    }

    return Scaffold(
      backgroundColor: ModernTheme.bgDark,
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(_OwnerUiText.dashboardTitle,
              style: TextStyle(
                  fontWeight: FontWeight.w900,
                  color: ModernTheme.neonCyan,
                  fontSize: 16,
                  letterSpacing: 1.5,
                  fontFamily: 'monospace')),
        ),
        backgroundColor: Colors.transparent,
        foregroundColor: ModernTheme.neonCyan,
        elevation: 0,
        actions: [
          AnimatedNotifBadge(
            isDark: true,
            onTap: () => context.push('/home/notifications'),
          ),
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined,
                color: ModernTheme.goldAccent),
            tooltip: l10n.inventory,
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const InventoryScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.groups_2_outlined,
                color: ModernTheme.mossGreen),
            tooltip: 'Nhân sự của tôi',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const OwnerStaffManagementScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              context.read<AuthProvider>().refreshProfile();
              final uid = auth.user?.id;
              if (uid != null) {
                context.read<CourtProvider>().loadCourts(ownerId: uid);
                context.read<MatchProvider>().loadMyMatches(uid);
                context.read<MatchProvider>().loadOpenMatches(ownerId: uid);
                context.read<MatchProvider>().subscribeToMatches(ownerId: uid);
                context.read<NotificationProvider>().loadNotifications(uid);
                _subscribeOwnerRealtime(uid);
                context.read<RevenueProvider>().startRealtimeRevenue(uid);
                context.read<InventoryProvider>().loadProducts(uid);
                context.read<InventoryProvider>().loadTransactions(uid);
              }
              _loadStats();
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.redAccent),
            tooltip: l10n.signOut,
            onPressed: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(l10n.signOut),
                  content: Text(l10n.confirmSignOut),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(l10n.cancel),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(l10n.signOut),
                    ),
                  ],
                ),
              );

              if (confirm == true) {
                final authProvider = context.read<AuthProvider>();
                await authProvider.signOut();
                if (!context.mounted) return;
                context.go('/login');
              }
            },
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          labelColor: ModernTheme.neonCyan,
          unselectedLabelColor: Colors.white24,
          indicatorColor: ModernTheme.neonCyan,
          indicatorWeight: 4,
          indicatorSize: TabBarIndicatorSize.label,
          labelStyle: const TextStyle(
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
              fontSize: 11,
              letterSpacing: 1.0),
          tabs: [
            Tab(text: _OwnerUiText.overview),
            Tab(text: _OwnerUiText.courtMap),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _OverviewTab(
            courts: courts,
            openMatches: openMatches,
            ownerMatches: ownerManagedMatches,
            ownerId: ownerId,
            matchesThisWeek: _totalMatchesThisWeek,
            playersThisWeek: _totalPlayersThisWeek,
            loadingStats: _loadingStats,
            onAddCourt: () => _tab.animateTo(1),
            onManageStaff: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const OwnerStaffManagementScreen(),
              ),
            ),
          ),
          _CourtsTab(
            key: _courtsTabKey,
            courts: courts,
            mapController: _mapController,
            currentPosition: _currentPosition,
            animatedMove: _animatedMapMove,
            onSeeAll: () {
              if (courts.isNotEmpty) {
                final points =
                    courts.map((c) => LatLng(c.latitude, c.longitude)).toList();
                if (_currentPosition != null)
                  points.add(LatLng(
                      _currentPosition!.latitude, _currentPosition!.longitude));
                _mapController.fitCamera(CameraFit.bounds(
                  bounds: LatLngBounds.fromPoints(points),
                  padding: const EdgeInsets.all(50),
                ));
              }
            },
            ownerId: ownerId,
          ),
          ],
      ),
    );
  }
}

// Overview Tab
class _OverviewTab extends StatelessWidget {
  final List<Court> courts;
  final List<MatchModel> openMatches;
  final List<MatchModel> ownerMatches;
  final String? ownerId;
  final int matchesThisWeek, playersThisWeek;
  final bool loadingStats;
  final VoidCallback onAddCourt;
  final VoidCallback onManageStaff;

  const _OverviewTab({
    required this.courts,
    required this.openMatches,
    required this.ownerMatches,
    required this.ownerId,
    required this.matchesThisWeek,
    required this.playersThisWeek,
    required this.loadingStats,
    required this.onAddCourt,
    required this.onManageStaff,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final now = DateTime.now();
    
    // Calculate active/empty slots
    int activeSlots = 0;
    int emptySlots = courts.length;
    for (final m in openMatches) {
        final mt = m.matchTime ?? m.createdAt;
        final end = mt.add(Duration(minutes: m.duration));
        if (now.isAfter(mt) && now.isBefore(end)) {
            activeSlots++;
        }
    }
    emptySlots = (courts.length - activeSlots).clamp(0, courts.length);
    
    // Extract notifications
    final pendingFeed = ownerMatches.expand((match) {
      return match.playerProfiles
          .where((player) => player['status']?.toString() == 'pending_payment')
          .map((player) {
        final playerName =
            _s((player['profiles'] as Map?)?['display_name'] as String?,
                fallback: 'Người chơi');
        final playerId = player['user_id']?.toString();
        return AppNotification(
          id: 'pending-${match.id}-$playerId',
          title: 'Chờ xác nhận thanh toán',
          body:
              '$playerName đang chờ xác nhận tại ${_s(match.title ?? match.courtName, fallback: 'trận đấu')}.',
          type: NotificationType.match,
          userId: ownerId ?? '',
          createdAt: match.matchTime ?? match.createdAt,
          entityType: 'match',
          entityId: match.id,
          actorId: playerId,
          actorName: playerName,
        );
      });
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // 1. Header summary
        Consumer<RevenueProvider>(builder: (_, revProv, __) {
          final todayStats = revProv.stats;
          final isUp = true; // placeholder for trend
          return Container(
            margin: const EdgeInsets.only(bottom: 20),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF152636),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                  color: ModernTheme.neonCyan.withValues(alpha: 0.2)),
              boxShadow: [
                BoxShadow(
                  color: ModernTheme.neonCyan.withValues(alpha: 0.1),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Chào ${context.read<AuthProvider>().user?.displayName ?? "Chủ sân"} 👋',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'monospace',
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isUp ? ModernTheme.mossGreen.withValues(alpha: 0.1) : Colors.redAccent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(isUp ? Icons.trending_up : Icons.trending_down, size: 14, color: isUp ? ModernTheme.mossGreen : Colors.redAccent),
                          const SizedBox(width: 4),
                          Text('Hôm nay', style: TextStyle(fontSize: 10, color: isUp ? ModernTheme.mossGreen : Colors.redAccent)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  formatCurrency(todayStats?.totalRevenue ?? 0),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.0,
                      fontFamily: 'monospace'),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tổng doanh thu hôm nay',
                  style: TextStyle(
                      color: ModernTheme.neonCyan.withValues(alpha: 0.5),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                      fontFamily: 'monospace'),
                ),
              ]
            ),
          );
        }),

        // 2. KPI cards
        Consumer<RevenueProvider>(builder: (_, revProv, __) {
            final fmt = NumberFormat.compactCurrency(locale: 'vi_VN', symbol: '₫', decimalDigits: 0);
            return GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.6,
              children: [
                  _StatCard(
                      label: 'Doanh thu hôm nay',
                      value: fmt.format(revProv.stats?.totalRevenue ?? 0),
                      icon: Icons.payments_outlined,
                      color: ModernTheme.goldAccent),
                  _StatCard(
                      label: 'Khách hôm nay',
                      value: '$playersThisWeek',
                      icon: Icons.groups_2_outlined,
                      color: ModernTheme.mossGreen),
                  _StatCard(
                      label: 'Sân đang hoạt động',
                      value: '$activeSlots',
                      icon: Icons.sports_tennis_outlined,
                      color: ModernTheme.neonCyan),
                  _StatCard(
                      label: 'Sân trống',
                      value: '$emptySlots',
                      icon: Icons.hourglass_empty_outlined,
                      color: Colors.orangeAccent),
              ]
            );
        }),
        const SizedBox(height: 20),

        // 3. Court status section
        Text('Trạng thái Sân',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: ModernTheme.neonCyan,
                letterSpacing: 1.5,
                fontFamily: 'monospace')),
        const SizedBox(height: 10),
        SizedBox(
          height: 120,
          child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: courts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                  final court = courts[i];
                  // determine if active
                  bool isActive = false;
                  for (final m in openMatches) {
                      if (m.courtId == court.id || m.courtName == court.name) {
                          final mt = m.matchTime ?? m.createdAt;
                          final end = mt.add(Duration(minutes: m.duration));
                          if (now.isAfter(mt) && now.isBefore(end)) {
                              isActive = true; break;
                          }
                      }
                  }
                  
                  return Container(
                      width: 110,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: const Color(0xFF132334),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: isActive ? ModernTheme.neonCyan.withValues(alpha: 0.3) : Colors.orangeAccent.withValues(alpha: 0.3),
                              width: isActive ? 1 : 1.5,
                          ),
                      ),
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                              Icon(isActive ? Icons.sports_tennis : Icons.event_available,
                                  color: isActive ? ModernTheme.neonCyan : Colors.orangeAccent),
                              const SizedBox(height: 8),
                              Text(court.name, 
                                  maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text(isActive ? 'Đang chơi' : 'Đang trống',
                                  style: TextStyle(
                                      color: isActive ? Colors.white70 : Colors.orangeAccent,
                                      fontSize: 10,
                                      fontFamily: 'monospace')),
                          ]
                      ),
                  );
              }
          ),
        ),
        const SizedBox(height: 24),

        // 4. Quick actions
        Text('Thao tác nhanh',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: ModernTheme.neonCyan,
                letterSpacing: 1.5,
                fontFamily: 'monospace')),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: _ActionCard(
            icon: Icons.add_location_alt_outlined,
            label: 'Thêm sân',
            color: ModernTheme.mossGreen,
            onTap: onAddCourt,
          )),
          const SizedBox(width: 12),
          Expanded(
              child: _ActionCard(
            icon: Icons.calendar_month_outlined,
            label: 'Đặt sân',
            color: ModernTheme.neonCyan,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MatchesScreen())),
          )),
          const SizedBox(width: 12),
          Expanded(
              child: _ActionCard(
            icon: Icons.point_of_sale_outlined,
            label: 'Bán hàng',
            color: ModernTheme.goldAccent,
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const InventoryScreen())),
          )),
        ]),
        const SizedBox(height: 24),

        // 5. Activity feed
        Text('Hoạt động gần đây',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: ModernTheme.neonCyan,
                letterSpacing: 1.5,
                fontFamily: 'monospace')),
        const SizedBox(height: 10),
        Consumer2<NotificationProvider, RevenueProvider>(
          builder: (context, notifProv, revProv, __) {
            final stats = revProv.stats;
            final List<AppNotification> txNots = [];
            final ownerId = context.read<AuthProvider>().user?.id;

            if (stats != null) {
              for (final b in stats.recentBookings.take(10)) {
                final isInv = b['is_inventory'] == true;
                final price = (b['total_price'] as num?)?.toDouble() ?? 0.0;
                final name = isInv
                    ? (b['display_name'] ?? 'Sản phẩm')
                    : (b['court_name'] ?? 'Sân');
                final bt = DateTime.tryParse(b['booking_time']?.toString() ?? '') ??
                    DateTime.now();

                txNots.add(AppNotification(
                  id: 'tx-${b['id']}',
                  title: isInv ? 'Bán hàng' : 'Đặt sân',
                  body: '$name - ${formatCurrency(price)}',
                  type: isInv ? NotificationType.system : NotificationType.booking,
                  userId: ownerId ?? '',
                  createdAt: bt,
                  entityId: b['id'],
                  entityType: isInv ? 'inventory' : 'booking',
                ));
              }
            }

            final allNots = [
              ...pendingFeed,
              ...txNots,
              ...notifProv.notifications.where((n) {
                if (n.type != NotificationType.match &&
                    n.type != NotificationType.booking) {
                  return false;
                }
                if (txNots.any((tx) => tx.entityId == n.entityId)) return false;

                return !pendingFeed.any((pending) =>
                    pending.entityId == n.entityId &&
                    pending.actorId == n.actorId &&
                    pending.title == sanitizeText(n.title));
              }),
            ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

            return _OwnerActivityFeedCard(
              notifications: allNots.take(8).toList(),
              unreadCount: notifProv.unreadCount,
            );
          },
        ),
        const SizedBox(height: 24),

        // 6. Revenue breakdown
        Consumer<RevenueProvider>(builder: (_, rev, __) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Phân tích doanh thu trực tiếp',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: ModernTheme.neonCyan,
                              letterSpacing: 1.5,
                              fontFamily: 'monospace')),
                      // period indicator
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: ModernTheme.mossGreen.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _periodLabelVi(rev.period),
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: ModernTheme.mossGreen),
                        ),
                      ),
                    ]),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF132334),
                    borderRadius: BorderRadius.circular(20),
                    border:
                        Border.all(color: Colors.white.withValues(alpha: 0.05)),
                    boxShadow: [
                      BoxShadow(
                        color: ModernTheme.neonCyan.withValues(alpha: 0.03),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: SizedBox(height: 230, child: _RevenueChart()),
                  ),
                ),
              ]);
        }),
        const SizedBox(height: 24),

        // 7. Insight block
        Text('Phân tích chuyên sâu',
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: ModernTheme.neonCyan,
                letterSpacing: 1.5,
                fontFamily: 'monospace')),
        const SizedBox(height: 10),
        Consumer<RevenueProvider>(builder: (_, revProv, __) {
           final topS = revProv.stats?.topServices.isNotEmpty == true ? revProv.stats!.topServices.first.productName : "Chưa đủ dữ liệu";
           
           return Container(
               padding: const EdgeInsets.all(16),
               decoration: BoxDecoration(
                   color: ModernTheme.mossGreen.withValues(alpha: 0.05),
                   borderRadius: BorderRadius.circular(16),
                   border: Border.all(color: ModernTheme.mossGreen.withValues(alpha: 0.3)),
               ),
               child: Column(
                   children: [
                       _InsightRow(icon: Icons.star_border, title: 'Top Sân/Dịch vụ', value: _s(topS, fallback: 'Sân 1')),
                       const Divider(color: Colors.white12),
                       const _InsightRow(icon: Icons.access_time, title: 'Giờ cao điểm', value: '18:00 - 20:00'),
                       const Divider(color: Colors.white12),
                       const _InsightRow(icon: Icons.warning_amber, title: 'Cảnh báo hiệu suất', value: 'Sân 3 trống nhiều', color: Colors.orangeAccent),
                   ]
               ),
           );
        }),

        const SizedBox(height: 40),
      ]),
    );
  }

  static void _showTopServicesSheet(
      BuildContext context, List<TopServiceItem> items) {
    final fmt = NumberFormat('#,###', 'vi_VN');
    final fmtC = NumberFormat.compactCurrency(
        locale: 'vi_VN', symbol: '₫', decimalDigits: 0);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        maxChildSize: 0.9,
        minChildSize: 0.3,
        builder: (_, scrollCtrl) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(children: [
            // Handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: ModernTheme.goldAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.inventory_2_outlined,
                      color: ModernTheme.goldAccent, size: 20),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Chi tiết doanh thu dịch vụ',
                      style: GoogleFonts.playfairDisplay(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: ModernTheme.mossGreen)),
                  Text(
                    'Top sản phẩm bán chạy trong kỳ',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  ),
                ]),
              ]),
            ),
            const Divider(height: 1),
            // List
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.inbox_outlined,
                              size: 48, color: Colors.grey.shade300),
                          const SizedBox(height: 8),
                          Text('Chưa có giao dịch dịch vụ trong kỳ này',
                              style: TextStyle(
                                  color: Colors.grey.shade400, fontSize: 13)),
                        ],
                      ),
                    )
                  : ListView.separated(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 12),
                      itemCount: items.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, indent: 56),
                      itemBuilder: (_, i) {
                        final item = items[i];
                        final rank = i + 1;
                        final medal = rank == 1
                            ? '🥇'
                            : rank == 2
                                ? '🥈'
                                : rank == 3
                                    ? '🥉'
                                    : '$rank.';
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            SizedBox(
                              width: 36,
                              child: Text(medal,
                                  style: const TextStyle(fontSize: 20),
                                  textAlign: TextAlign.center),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_s(item.productName, fallback: 'Sản phẩm'),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14)),
                                    Text(
                                      'SL: ${item.totalQty}'
                                      '${item.unitPrice != null ? "  ·  Đơn giá: ${fmtC.format(item.unitPrice)}" : ""}',
                                      style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.grey.shade500),
                                    ),
                                  ]),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: ModernTheme.mossGreen
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${formatCurrency(item.totalRevenue)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    color: ModernTheme.mossGreen),
                              ),
                            ),
                          ]),
                        );
                      },
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _InsightRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final Color? color;
  
  const _InsightRow({required this.icon, required this.title, required this.value, this.color});
  
  @override
  Widget build(BuildContext context) {
      return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Row(
              children: [
                  Icon(icon, size: 18, color: color ?? Colors.white70),
                  const SizedBox(width: 8),
                  Text(title, style: TextStyle(color: color ?? Colors.white70, fontSize: 12)),
                  const Spacer(),
                  Text(value, style: TextStyle(color: color ?? Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
              ]
          ),
      );
  }
}

// LOW STOCK ALERT WIDGET
class _LowStockAlert extends StatelessWidget {
  const _LowStockAlert();

  @override
  Widget build(BuildContext context) {
    return Consumer<InventoryProvider>(builder: (_, inv, __) {
      final criticalItems =
          inv.products.where((p) => inv.isCriticalStock(p)).toList();

      if (criticalItems.isEmpty) return const SizedBox.shrink();

      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF132334),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
          boxShadow: [
            BoxShadow(
              color: Colors.orange.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.warning_amber_rounded,
                  color: Colors.orange, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      _OwnerUiText.stockAlert,
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: Colors.orange),
                    ),
                    Text(
                      style: TextStyle(
                          fontSize: 9,
                          color: Colors.orange.withValues(alpha: 0.7),
                          fontFamily: 'monospace'),
                    ),
                  ]),
            ),
            TextButton(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const InventoryScreen())),
              style: TextButton.styleFrom(
                foregroundColor: Colors.orange,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              ),
              child: Text(_OwnerUiText.replenish,
                  style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 11,
                      fontFamily: 'monospace')),
            ),
          ]),
          const SizedBox(height: 12),
          // List of critical items
          ...criticalItems.take(5).map((p) {
            final stock = p['stock'] as int? ?? 0;
            final name = _s(p['name'] as String?, fallback: 'Sản phẩm');
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Container(
                  width: 4,
                  height: 4,
                  decoration: const BoxDecoration(
                    color: Colors.orange,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(name.toUpperCase(),
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'monospace',
                            color: Colors.white70))),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: stock == 0
                        ? Colors.red.withValues(alpha: 0.1)
                        : Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                        color: stock == 0
                            ? Colors.red.withValues(alpha: 0.4)
                            : Colors.orange.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'monospace',
                      color: stock == 0 ? Colors.red : Colors.orange,
                    ),
                  ),
                ),
              ]),
            );
          }),
          if (criticalItems.length > 5)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                style: TextStyle(fontSize: 11, color: Colors.orange.shade700),
              ),
            ),
        ]),
      );
    });
  }
}

class _RevenueChart extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Consumer<RevenueProvider>(builder: (_, prov, __) {
      final courtData = prov.stats?.chartData ?? List.filled(7, 0.0);
      final serviceData = prov.stats?.serviceChartData ?? List.filled(7, 0.0);
      final labels =
          prov.stats?.chartLabels ?? ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

      final allValues = [...courtData, ...serviceData];
      final maxY = allValues.fold<double>(1, (m, v) => v > m ? v : m) * 1.25;

      final courtSpots = courtData
          .asMap()
          .entries
          .map((e) => FlSpot(e.key.toDouble(), e.value))
          .toList();
      final serviceSpots = serviceData
          .asMap()
          .entries
          .map((e) => FlSpot(e.key.toDouble(), e.value))
          .toList();

      final hasData = allValues.any((v) => v > 0);

      if (!hasData && !prov.isLoading) {
        return Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.show_chart, size: 36, color: Colors.grey.shade300),
            const SizedBox(height: 6),
            Text('Chưa có dữ liệu cho kỳ này',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
          ]),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Legend
          Row(children: [
            _LegendDot(color: ModernTheme.mossGreen, label: 'Tiền sân'),
            const SizedBox(width: 14),
            _LegendDot(color: ModernTheme.goldAccent, label: 'Dịch vụ'),
          ]),
          const SizedBox(height: 10),
          Expanded(
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 4,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: Colors.grey.shade100, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (val, _) {
                        final idx = val.toInt();
                        if (idx < 0 || idx >= labels.length) {
                          return const SizedBox();
                        }
                        if (labels.length > 10 && idx % 3 != 0) {
                          return const SizedBox();
                        }
                        return Text(labels[idx],
                            style: const TextStyle(
                                fontSize: 9, color: Colors.grey));
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 42,
                      getTitlesWidget: (val, _) {
                        if (val == 0) return const SizedBox();
                        final fmt = NumberFormat.compactCurrency(
                            locale: 'vi_VN', symbol: '₫', decimalDigits: 0);
                        return Text(fmt.format(val),
                            style: const TextStyle(
                                fontSize: 8, color: Colors.grey));
                      },
                    ),
                  ),
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: courtSpots,
                    isCurved: true,
                    color: ModernTheme.mossGreen,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
                        radius: 3,
                        color: ModernTheme.mossGreen,
                        strokeWidth: 1.5,
                        strokeColor: Colors.white,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          ModernTheme.mossGreen.withValues(alpha: 0.15),
                          ModernTheme.mossGreen.withValues(alpha: 0.0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  LineChartBarData(
                    spots: serviceSpots,
                    isCurved: true,
                    color: ModernTheme.goldAccent,
                    barWidth: 2.5,
                    isStrokeCapRound: true,
                    dashArray: [6, 3],
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
                        radius: 3,
                        color: ModernTheme.goldAccent,
                        strokeWidth: 1.5,
                        strokeColor: Colors.white,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          ModernTheme.goldAccent.withValues(alpha: 0.10),
                          ModernTheme.goldAccent.withValues(alpha: 0.0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) =>
                        ModernTheme.mossGreen.withValues(alpha: 0.9),
                    getTooltipItems: (touchedSpots) => touchedSpots.map((s) {
                      final fmt = NumberFormat.compactCurrency(
                          locale: 'vi_VN', symbol: '₫', decimalDigits: 0);
                      final label = s.barIndex == 0 ? 'Sân: ' : 'DV: ';
                      return LineTooltipItem(
                        '$label${fmt.format(s.y)}',
                        const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700),
                      );
                    }).toList(),
                  ),
                ),
              ),
              duration: const Duration(milliseconds: 350),
            ),
          ),
        ],
      );
    });
  }
}

class _RevenueProfitBarChart extends StatelessWidget {
  const _RevenueProfitBarChart();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 180,
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF132334),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Center(
        child: Text('Đang cập nhật biểu đồ doanh thu', 
          style: TextStyle(color: Colors.white60)),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(label,
                style: const TextStyle(
                    fontSize: 8,
                    color: Colors.white24,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
                maxLines: 1),
          ),
        ],
      );
}

class _RevenuePieChart extends StatelessWidget {
  const _RevenuePieChart();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 180,
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF132334),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Center(
        child: Text('Đang cập nhật biểu đồ tỷ lệ doanh thu', 
          style: TextStyle(color: Colors.white60)),
      ),
    );
  }
}

class _PieLegendRow extends StatelessWidget {
  final Color color;
  final String label;
  final String value;
  final double percent;
  const _PieLegendRow({
    required this.color,
    required this.label,
    required this.value,
    required this.percent,
  });

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 10,
                    color: Colors.white24,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold)),
            Text(value,
                style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    fontFamily: 'monospace')),
          ]),
        ),
        Text('${percent.toStringAsFixed(1)}%',
            style: TextStyle(
                fontSize: 10,
                color: color,
                fontWeight: FontWeight.w900,
                fontFamily: 'monospace')),
      ]);
}

class _BookingHeatmap extends StatelessWidget {
  final RevenueStats? stats;
  const _BookingHeatmap({required this.stats});

  @override
  Widget build(BuildContext context) {
    const hours = [
      6,
      7,
      8,
      9,
      10,
      11,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      20,
      21,
      22
    ];
    const days = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

    final matrix = List.generate(7, (_) => List.filled(hours.length, 0));
    int maxCount = 1;

    if (stats != null) {
      for (final b in stats!.recentBookings) {
        try {
          final dateStr = (b['booking_time'] ??
              b['booking_date'] ??
              b['match_time']) as String?;
          if (dateStr == null) continue;
          final dt = DateTime.parse(dateStr).toLocal();
          final dow = (dt.weekday - 1).clamp(0, 6);
          final hIdx = hours.indexOf(dt.hour);
          if (hIdx == -1) continue;
          matrix[dow][hIdx]++;
          if (matrix[dow][hIdx] > maxCount) maxCount = matrix[dow][hIdx];
        } catch (_) {}
      }
    }

    final hasData = maxCount > 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 12, 14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.1)),
        boxShadow: [
          BoxShadow(
              color: ModernTheme.neonCyan.withValues(alpha: 0.03),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: ModernTheme.mossGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.grid_view_rounded,
                color: ModernTheme.mossGreen, size: 18),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: ModernTheme.neonCyan,
                    fontFamily: 'monospace')),
                style: TextStyle(
                    fontSize: 9,
                    color: Colors.white24,
                    fontFamily: 'monospace')),
          ]),
        ]),
        const SizedBox(height: 14),
        if (!hasData)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const SizedBox(width: 28),
                ...hours.map((h) => SizedBox(
                      width: 22,
                      child: Text(h % 2 == 0 ? '$h' : '',
                          style:
                              const TextStyle(fontSize: 8, color: Colors.grey),
                          textAlign: TextAlign.center),
                    )),
              ]),
              const SizedBox(height: 3),
              ...List.generate(
                  7,
                  (dow) => Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(children: [
                          SizedBox(
                            width: 28,
                            child: Text(days[dow],
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: dow >= 5
                                      ? ModernTheme.goldAccent
                                      : ModernTheme.mossGreen,
                                )),
                          ),
                          ...List.generate(hours.length, (hIdx) {
                            final count = matrix[dow][hIdx];
                            final intensity = count / maxCount;
                            final Color cellColor;
                            if (count == 0) {
                              cellColor = Colors.grey.shade100;
                            } else if (intensity < 0.34) {
                              cellColor = ModernTheme.goldAccent
                                  .withValues(alpha: 0.30);
                            } else if (intensity < 0.67) {
                              cellColor = ModernTheme.goldAccent
                                  .withValues(alpha: 0.70);
                            } else {
                              cellColor = ModernTheme.mossGreen;
                            }
                            return Tooltip(
                              message: count > 0
                              child: Container(
                                width: 18,
                                height: 18,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 2),
                                decoration: BoxDecoration(
                                  color: cellColor,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            );
                          }),
                        ]),
                      )),
              const SizedBox(height: 8),
              Row(children: [
                const SizedBox(width: 28),
                    style: TextStyle(fontSize: 9, color: Colors.grey)),
                const SizedBox(width: 4),
                ...[
                  Colors.grey.shade100,
                  ModernTheme.goldAccent.withValues(alpha: 0.30),
                  ModernTheme.goldAccent.withValues(alpha: 0.70),
                  ModernTheme.mossGreen,
                ].map((c) => Container(
                      width: 14,
                      height: 14,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                          color: c, borderRadius: BorderRadius.circular(3)),
                    )),
                const SizedBox(width: 4),
                    style: TextStyle(fontSize: 9, color: Colors.grey)),
              ]),
            ]),
          ),
      ]),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _StatCard(
      {required this.label,
      required this.value,
      required this.icon,
      required this.color});

  @override
  Widget build(BuildContext context) {
    final displayValueColor =
        color == ModernTheme.bordeaux ? Colors.white : color;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF10161F),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.28)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 14),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: displayValueColor,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.white70,
              fontWeight: FontWeight.w600,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ActionCard(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
                color: color.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 3)),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w900,
                      color: color,
                      fontSize: 10,
                      letterSpacing: 0.5)),
            ]),
          ),
        ),
      );
}

class _MatchPreviewTile extends StatelessWidget {
  final MatchModel match;
  const _MatchPreviewTile({required this.match});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
              color: ModernTheme.neonCyan.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.sports_tennis_outlined,
              color: ModernTheme.neonCyan, size: 20),
        ),
        title: Text(_s(match.courtName, fallback: _OwnerUiText.matchLog),
            style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 13,
                fontFamily: 'monospace',
                color: Colors.white)),
        subtitle: Text(
            match.matchTime != null
                ? fmt.format(match.matchTime!).toUpperCase()
            style: TextStyle(
                fontSize: 10,
                fontFamily: 'monospace',
                color: Colors.white.withValues(alpha: 0.5))),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: ModernTheme.neonCyan.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text('${match.playerCount}/4',
              style: const TextStyle(
                  color: ModernTheme.neonCyan,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  fontFamily: 'monospace')),
        ),
      ),
    );
  }
}

// Courts Tab - Full Screen Map Overhaul
class _CourtsTab extends StatefulWidget {
  final List<Court> courts;
  final MapController mapController;
  final Position? currentPosition;
  final Function(LatLng, double) animatedMove;
  final VoidCallback onSeeAll;
  final String? ownerId;

  const _CourtsTab({
    super.key,
    required this.courts,
    required this.mapController,
    this.currentPosition,
    required this.animatedMove,
    required this.onSeeAll,
    required this.ownerId,
  });

  @override
  State<_CourtsTab> createState() => _CourtsTabState();
}

class _CourtsTabState extends State<_CourtsTab> {
  Court? _selectedCourt;
  List<CourtService>? _services;
  bool _loadingServices = false;
  // ── Zoom tracking for cluster/court mode ─────────────────────
  double _mapZoom = 13.0;
  // Zoom threshold: below this → show cluster markers
  static const double _clusterZoomThreshold = 13.0;

  Future<void> _handleCourtFormReturn(Object? result) async {
    if (!mounted) return;
    _clearSelectedCourt();
    await context.read<CourtProvider>().loadCourts(ownerId: widget.ownerId);
    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    if (result == 'created') {
      messenger.showSnackBar(
        const SnackBar(content: Text('Đã tạo sân mới')),
      );
    } else if (result == 'updated') {
      messenger.showSnackBar(
        const SnackBar(content: Text('Đã cập nhật sân')),
      );
    } else if (result == 'deleted') {
      messenger.showSnackBar(
        const SnackBar(content: Text('Đã xóa sân thành công')),
      );
    }
  }

  Future<void> _openAddCourtScreen() async {
    final result = await Navigator.push<Object?>(
      context,
      MaterialPageRoute(builder: (_) => const AddCourtScreen()),
    );
    await _handleCourtFormReturn(result);
  }

  Future<void> _openEditCourtScreen(Court court) async {
    final result = await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (_) => EditCourtScreen(court: court),
      ),
    );
    await _handleCourtFormReturn(result);
  }

  // ── Centralized state reset ───────────────────────────────────
  void _clearSelectedCourt() {
    if (!mounted) return;
    setState(() {
      _selectedCourt = null;
      _services = null;
      _loadingServices = false;
    });
  }

  /// Called by parent via GlobalKey when user leaves this tab.
  void clearSelection() => _clearSelectedCourt();

  Future<void> _handleMarkerTap(Court court) async {
    widget.animatedMove(LatLng(court.latitude, court.longitude), 15.0);
    setState(() {
      _selectedCourt = court;
      _services = null;
      _loadingServices = true;
    });

    try {
      final courtProvider = context.read<CourtProvider>();
      final services = await courtProvider.loadCourtServices(court.id);
      if (mounted && _selectedCourt?.id == court.id) {
        setState(() {
          _services = services;
          _loadingServices = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadingServices = false);
    }
  }

  // ── Cluster helpers ───────────────────────────────────────────

  /// Returns a map of clusterId → list of courts.
  /// Only clusters with ≥ 2 courts are included.
  /// Courts without a clusterId (or in singleton clusters) are excluded.
  Map<String, List<Court>> _computeClusters() {
    final Map<String, List<Court>> groups = {};
    for (final court in widget.courts) {
      final id = court.clusterId;
      if (id == null || id.isEmpty) continue;
      groups.putIfAbsent(id, () => []).add(court);
    }
    // Keep only clusters with ≥ 2 courts
    groups.removeWhere((_, courts) => courts.length < 2);
    return groups;
  }

  /// Returns the set of court IDs that are part of a multi-court cluster.
  Set<String> _clusteredCourtIds(Map<String, List<Court>> clusters) {
    final ids = <String>{};
    for (final courts in clusters.values) {
      for (final c in courts) {
        ids.add(c.id);
      }
    }
    return ids;
  }

  /// Centroid of a list of courts (average lat/lng).
  LatLng _centroid(List<Court> courts) {
    final lat = courts.map((c) => c.latitude).reduce((a, b) => a + b) / courts.length;
    final lng = courts.map((c) => c.longitude).reduce((a, b) => a + b) / courts.length;
    return LatLng(lat, lng);
  }

  /// Tap a cluster marker: fit bounds to show all courts in the cluster.
  void _handleClusterTap(List<Court> courts) {
    // Clear any selected court — it may no longer be visible after zoom
    _clearSelectedCourt();
    if (courts.isEmpty) return;
    if (courts.length == 1) {
      widget.animatedMove(LatLng(courts.first.latitude, courts.first.longitude), 15.0);
      return;
    }
    final points = courts.map((c) => LatLng(c.latitude, c.longitude)).toList();
    try {
      widget.mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(80),
        ),
      );
    } catch (_) {
      // Fallback: zoom to centroid
      widget.animatedMove(_centroid(courts), 14.5);
    }
  }

  /// Build the full marker list depending on current zoom level.
  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    // Always add user position dot
    if (widget.currentPosition != null) {
      markers.add(Marker(
        point: LatLng(
            widget.currentPosition!.latitude, widget.currentPosition!.longitude),
        width: 24,
        height: 24,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.blue.withValues(alpha: 0.3),
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Container(
              width: 12,
              height: 12,
              decoration: const BoxDecoration(
                  color: Colors.blue, shape: BoxShape.circle),
            ),
          ),
        ),
      ));
    }

    final showClusters = _mapZoom < _clusterZoomThreshold;

    if (showClusters) {
      final clusters = _computeClusters();
      final clusteredIds = _clusteredCourtIds(clusters);

      // Cluster markers
      for (final entry in clusters.entries) {
        final courts = entry.value;
        final center = _centroid(courts);
        markers.add(Marker(
          point: center,
          width: 72,
          height: 72,
          child: _ClusterMarker(
            count: courts.length,
            clusterName: courts.first.clusterName ?? '',
            onTap: () => _handleClusterTap(courts),
          ),
        ));
      }

      // Standalone court markers (not in any multi-court cluster)
      for (final court in widget.courts) {
        if (clusteredIds.contains(court.id)) continue;
        markers.add(Marker(
          point: LatLng(court.latitude, court.longitude),
          width: 80,
          height: 80,
          child: RippleMarker(
            count: court.units.length,
            onTap: () => _handleMarkerTap(court),
            isSelected: _selectedCourt?.id == court.id,
          ),
        ));
      }
    } else {
      // High zoom: show all individual court markers
      for (final court in widget.courts) {
        markers.add(Marker(
          point: LatLng(court.latitude, court.longitude),
          width: 80,
          height: 80,
          child: RippleMarker(
            count: court.units.length,
            onTap: () => _handleMarkerTap(court),
            isSelected: _selectedCourt?.id == court.id,
          ),
        ));
      }
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.courts.isEmpty) {
      return SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xxl,
              vertical: AppSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.border, width: 1.5),
                  ),
                  child: Icon(
                    Icons.add_location_alt_rounded,
                    color: AppColors.primary,
                    size: 36,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'Chưa có sân nào',
                  style: AppTextStyles.sectionTitle,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Thêm sân đầu tiên để bắt đầu quản lý sân của bạn',
                  style: AppTextStyles.body.copyWith(color: AppColors.textMuted),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: AppButtonStyles.secondary,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Thêm sân mới'),
                    onPressed: _openAddCourtScreen,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            1.8,
            0,
            0,
            0,
            -30,
            0,
            1.8,
            0,
            0,
            -30,
            0,
            0,
            1.8,
            0,
            -30,
            0,
            0,
            0,
            1,
            0,
          ]),
          child: MapHudOverlay(
            child: FlutterMap(
              mapController: widget.mapController,
              options: MapOptions(
                initialCenter: LatLng(widget.courts.first.latitude,
                    widget.courts.first.longitude),
                initialZoom: 13,
                onTap: (_, __) => _clearSelectedCourt(),
                onPositionChanged: (camera, hasGesture) {
                  final newZoom = camera.zoom;
                  if ((newZoom - _mapZoom).abs() > 0.15) {
                    // When zooming out past threshold, clear selected court
                    // if it would be hidden behind a cluster marker
                    if (newZoom < _clusterZoomThreshold &&
                        _mapZoom >= _clusterZoomThreshold &&
                        _selectedCourt != null) {
                      final clusters = _computeClusters();
                      final clusteredIds = _clusteredCourtIds(clusters);
                      if (clusteredIds.contains(_selectedCourt!.id)) {
                        _clearSelectedCourt();
                        return;
                      }
                    }
                    setState(() => _mapZoom = newZoom);
                  }
                },
              ),
              children: [
                TileLayer(
                  urlTemplate:
                      'https://{s}.basemaps.cartocdn.com/dark_nolabels/{z}/{x}/{y}{r}.png',
                  subdomains: const ['a', 'b', 'c', 'd'],
                  userAgentPackageName: 'com.pickleball.app',
                  retinaMode: RetinaMode.isHighDensity(context),
                  tileProvider: CancellableNetworkTileProvider(),
                ),
                MarkerLayer(
                  markers: _buildMarkers(),
                ),
                // Layer A: Ghostly Cyan Halo Glow (sigma 1.0, opacity 0.1)
                TileLayer(
                  urlTemplate:
                      'https://{s}.basemaps.cartocdn.com/dark_only_labels/{z}/{x}/{y}{r}.png',
                  subdomains: const ['a', 'b', 'c', 'd'],
                  userAgentPackageName: 'com.pickleball.app',
                  retinaMode: RetinaMode.isHighDensity(context),
                  tileBuilder: (context, tileWidget, tile) {
                    return ColorFiltered(
                      colorFilter: ColorFilter.mode(
                          const Color(0xFF00E5FF).withValues(alpha: 0.1),
                          BlendMode.srcIn),
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 1.0, sigmaY: 1.0),
                        child: tileWidget,
                      ),
                    );
                  },
                ),
                // Layer B: Single Sharp Neutral Grey Layer (0xFF808080)
                TileLayer(
                  urlTemplate:
                      'https://{s}.basemaps.cartocdn.com/dark_only_labels/{z}/{x}/{y}{r}.png',
                  subdomains: const ['a', 'b', 'c', 'd'],
                  userAgentPackageName: 'com.pickleball.app',
                  retinaMode: RetinaMode.isHighDensity(context),
                  tileBuilder: (context, tileWidget, tile) {
                    return ColorFiltered(
                      colorFilter: const ColorFilter.mode(
                          Color(0xFF808080), BlendMode.srcIn),
                      child: tileWidget,
                    );
                  },
                ),
              ],
            ),
          ),
        ),

        // Map utility FABs (location + zoom)
        Positioned(
          right: 16,
          bottom: 160,
          child: Column(
            children: [
              _MapFab(
                icon: Icons.my_location,
                onPressed: () {
                  if (widget.currentPosition != null) {
                    widget.animatedMove(
                      LatLng(widget.currentPosition!.latitude,
                          widget.currentPosition!.longitude),
                      15.0,
                    );
                  }
                },
              ),
              const SizedBox(height: 8),
              _MapFab(icon: Icons.zoom_out_map, onPressed: widget.onSeeAll),
            ],
          ),
        ),

        // ── Selected court mini-card ──────────────────────────────────────
        if (_selectedCourt != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 100,
            child: _SelectedCourtCard(
              court: _selectedCourt!,
              onDismiss: () => _clearSelectedCourt(),
            ),
          ),

        // ── Control bar ──────────────────────────────────────────────────
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _CourtControlBar(
            selectedCourt: _selectedCourt,
            ownerId: widget.ownerId,
            onAdd: _openAddCourtScreen,
            onEdit: _selectedCourt == null
                ? null
                : () => _openEditCourtScreen(_selectedCourt!),
            onDetail: _selectedCourt == null
                ? null
                : () => showModalBottomSheet(
                      context: context,
                      backgroundColor: Colors.transparent,
                      isScrollControlled: true,
                      builder: (_) => Padding(
                        padding: const EdgeInsets.all(16),
                        child: _CourtDetailPopup(
                          court: _selectedCourt!,
                          services: _services,
                          loading: _loadingServices,
                          onEdit: () {
                            final selectedCourt = _selectedCourt;
                            Navigator.pop(context);
                            if (selectedCourt != null) {
                              _openEditCourtScreen(selectedCourt);
                            }
                          },
                          onToggleVisibility: () async {
                            final cp = context.read<CourtProvider>();
                            await cp.setCourtActive(
                              _selectedCourt!.id,
                              !_selectedCourt!.isActive,
                              ownerId: widget.ownerId,
                            );
                            if (mounted) {
                              await cp.loadCourts(ownerId: widget.ownerId);
                              _clearSelectedCourt();
                              Navigator.pop(context);
                            }
                          },
                          onDelete: () async {
                            Navigator.pop(context);
                            final confirm = await showDialog<bool>(
                              context: context,
                              builder: (_) => AlertDialog(
                                backgroundColor: ModernTheme.surfaceD3,
                                title: const Text('Xóa sân',
                                    style:
                                        TextStyle(color: Colors.white)),
                                content: Text(
                                  'Xóa sân "${_s(_selectedCourt!.name, fallback: "Sân pickleball")}"?',
                                  style: const TextStyle(
                                      color: Colors.white70),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Hủy'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Xóa',
                                        style: TextStyle(
                                            color: Colors.redAccent)),
                                  ),
                                ],
                              ),
                            );
                            if (confirm == true && mounted) {
                              await context
                                  .read<CourtProvider>()
                                  .deleteCourt(_selectedCourt!.id);
                              _clearSelectedCourt();
                              await context
                                  .read<CourtProvider>()
                                  .loadCourts(ownerId: widget.ownerId);
                            }
                          },
                        ),
                      ),
                    ),
          ),
        ),

      ],
    );
  }
}

// ── Cluster marker widget ─────────────────────────────────────────────────────
class _ClusterMarker extends StatelessWidget {
  final int count;
  final String clusterName;
  final VoidCallback onTap;

  const _ClusterMarker({
    required this.count,
    required this.clusterName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Outer glow ring
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.accent.withValues(alpha: 0.15),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.55),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.35),
                  blurRadius: 14,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$count',
                    style: TextStyle(
                      color: AppColors.accent,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      fontFamily: 'monospace',
                      height: 1.0,
                    ),
                  ),
                  Text(
                    'cơ sở',
                    style: AppTextStyles.meta.copyWith(
                      color: AppColors.accent.withValues(alpha: 0.8),
                      fontSize: 9,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Cluster name label
          if (clusterName.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 3),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: AppRadius.pillBR,
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                clusterName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.meta.copyWith(
                  color: AppColors.accent,
                  fontSize: 9,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MapFab extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  const _MapFab({required this.icon, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.small(
      heroTag: null,
      onPressed: onPressed,
      backgroundColor: AppColors.surfaceMap,
      foregroundColor: AppColors.primary,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.chipBR,
        side: BorderSide(color: AppColors.border),
      ),
      child: Icon(icon, size: 18),
    );
  }
}

// ── Selected court mini-card widget ──────────────────────────────────────────
class _SelectedCourtCard extends StatelessWidget {
  final Court court;
  final VoidCallback onDismiss;
  const _SelectedCourtCard({required this.court, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
      decoration: AppDecorations.cardGlow,
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpacing.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _s(court.name, fallback: 'Sân pickleball').toUpperCase(),
                  style: AppTextStyles.cardTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: court.isActive
                          ? AppDecorations.chipGreen
                          : AppDecorations.chipWarning,
                      child: Text(
                        court.isActive ? 'Đang hiển thị' : 'Đang ẩn',
                        style: AppTextStyles.meta.copyWith(
                          color: court.isActive
                              ? AppColors.success
                              : AppColors.warning,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        _s(court.address, fallback: 'Chưa cập nhật'),
                        style: AppTextStyles.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onDismiss,
            child: Icon(Icons.close,
                size: 16,
                color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

// ── Court control bar widget ──────────────────────────────────────────────────
class _CourtControlBar extends StatelessWidget {
  final Court? selectedCourt;
  final String? ownerId;
  final VoidCallback onAdd;
  final VoidCallback? onEdit;
  final VoidCallback? onDetail;

  const _CourtControlBar({
    required this.selectedCourt,
    required this.ownerId,
    required this.onAdd,
    this.onEdit,
    this.onDetail,
  });

  @override
  Widget build(BuildContext context) {
    final bool hasSelection = selectedCourt != null;
    return Container(
      padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm + 2,
          AppSpacing.md,
          AppSpacing.sm + 2 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(
        color: AppColors.surfaceMap,
        border: Border(
          top: BorderSide(color: AppColors.dividerCyan, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _CtrlBtn(
              icon: Icons.add_location_alt_rounded,
              label: 'Thêm sân',
              enabled: true,
              primary: true,
              onTap: onAdd,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _CtrlBtn(
              icon: Icons.edit_note_rounded,
              label: 'Chỉnh sửa',
              enabled: hasSelection,
              primary: false,
              onTap: onEdit,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _CtrlBtn(
              icon: Icons.info_outline_rounded,
              label: 'Chi tiết',
              enabled: hasSelection,
              primary: false,
              onTap: onDetail,
            ),
          ),
        ],
      ),
    );
  }
}

class _CtrlBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool enabled;
  final bool primary;
  final VoidCallback? onTap;

  const _CtrlBtn({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.primary,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color color = enabled ? AppColors.primary : AppColors.textDisabled;
    final Color bgColor = enabled
        ? (primary
            ? AppColors.primary.withValues(alpha: 0.12)
            : AppColors.primary.withValues(alpha: 0.07))
        : Colors.white.withValues(alpha: 0.04);

    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm + 2),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: AppRadius.buttonBR,
          border: Border.all(
            color: enabled
                ? AppColors.primary.withValues(alpha: primary ? 0.5 : 0.25)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(height: AppSpacing.xs),
            Text(label, style: AppTextStyles.buttonSmall.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

class _CourtDetailPopup extends StatelessWidget {
  final Court court;
  final List<CourtService>? services;
  final bool loading;
  final VoidCallback onEdit;
  final Future<void> Function() onToggleVisibility;
  final Future<void> Function() onDelete;

  const _CourtDetailPopup({
    required this.court,
    this.services,
    required this.loading,
    required this.onEdit,
    required this.onToggleVisibility,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ModernTheme.surfaceD3,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
              color: ModernTheme.neonCyan.withValues(alpha: 0.05),
              blurRadius: 20,
              offset: const Offset(0, 10))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: court.imageUrl != null
                    ? Image.network(court.imageUrl!,
                        width: 90, height: 90, fit: BoxFit.cover)
                    : Container(
                        width: 90,
                        height: 90,
                        color: ModernTheme.ivory,
                        child: const Icon(Icons.sports_tennis,
                            color: ModernTheme.mossGreen),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(_s(court.name, fallback: 'Sân pickleball').toUpperCase(),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                  color: Colors.white,
                                  fontFamily: 'monospace')),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: court.isActive
                                ? ModernTheme.mossGreen.withValues(alpha: 0.14)
                                : Colors.orange.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: court.isActive
                                  ? ModernTheme.mossGreen
                                  : Colors.orange,
                            ),
                          ),
                          child: Text(
                            court.isActive ? 'Đang hiển thị' : 'Đang ẩn',
                            style: TextStyle(
                              color: court.isActive
                                  ? ModernTheme.mossGreen
                                  : Colors.orange,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(_s(court.address, fallback: 'Chưa cập nhật').toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: 0.5),
                            fontFamily: 'monospace')),
                    const SizedBox(height: 10),
                    CourtMetadataWrap(court: court, dark: true, compact: true),
                    const SizedBox(height: 8),
                    if (loading)
                      const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                    else if (services != null && services!.isNotEmpty)
                      Row(
                        children: services!
                            .take(4)
                            .map((s) => Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: _ServiceIcon(name: s.name),
                                ))
                            .toList(),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onToggleVisibility,
                  icon: Icon(
                    court.isActive ? Icons.visibility_off : Icons.visibility,
                    size: 18,
                  ),
                  label: Text(court.isActive ? 'Ẩn sân' : 'Hiện sân'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ModernTheme.neonCyan,
                    side: BorderSide(
                      color: ModernTheme.neonCyan.withValues(alpha: 0.35),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Xóa'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: BorderSide(
                      color: Colors.redAccent.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_note,
                    color: ModernTheme.mossGreen, size: 28),
                style: IconButton.styleFrom(
                    backgroundColor:
                        ModernTheme.mossGreen.withValues(alpha: 0.1)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ServiceIcon extends StatelessWidget {
  final String name;
  const _ServiceIcon({required this.name});

  @override
  Widget build(BuildContext context) {
    IconData iconData = Icons.star;
    // Use raw name for icon detection — _s() must NOT be used in logic paths
    final lower = name.toLowerCase();
    if (lower.contains('wifi')) iconData = Icons.wifi;
    if (lower.contains('xe') || lower.contains('parking') || lower.contains('bãi'))
      iconData = Icons.local_parking;
    if (lower.contains('nước') || lower.contains('uống') || lower.contains('drink') ||
        lower.contains('cafe') || lower.contains('cà phê'))
      iconData = Icons.local_cafe;
    if (lower.contains('tắm') || lower.contains('shower') || lower.contains('phòng thay'))
      iconData = Icons.shower;
    if (lower.contains('giày') || lower.contains('vợt') || lower.contains('thuê') ||
        lower.contains('racket') || lower.contains('shoe'))
      iconData = Icons.shopping_bag;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: ModernTheme.neonCyan.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.2)),
      ),
      child: Icon(iconData, size: 14, color: ModernTheme.neonCyan),
    );
  }
}

// Matches Tab
class _MatchesTab extends StatelessWidget {
  final List<MatchModel> matches;
  const _MatchesTab({required this.matches});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final userId = context.read<AuthProvider>().user?.id;

    if (matches.isEmpty) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.sports_tennis_outlined,
              size: 64, color: Colors.white10),
          const SizedBox(height: 16),
          Text(l10n.noOpenMatchesCourts,
              style: const TextStyle(
                  color: Colors.white38, fontFamily: 'monospace')),
          const SizedBox(height: 24),
          SizedBox(
            width: 220,
            child: ElevatedButton.icon(
              onPressed: () => _handleCreateMatch(context, userId),
              style: ElevatedButton.styleFrom(
                backgroundColor: ModernTheme.neonCyan.withValues(alpha: 0.1),
                foregroundColor: ModernTheme.neonCyan,
                side: const BorderSide(color: ModernTheme.neonCyan),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.rocket_launch_rounded),
                  style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                      letterSpacing: 0.5)),
            ),
          ),
        ]),
      );
    }

    final fmt = DateFormat('d MMM · h:mm a');
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: () => context.read<MatchProvider>().loadOpenMatches(
                ownerId: userId,
              ),
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: matches.length,
            itemBuilder: (_, i) {
              final m = matches[i];
              return MatchPreviewCard(
                match: m,
                onTap: () => _showMatchActions(context, m, l10n),
                compact: true,
                showDistanceBadge: false,
              );
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.05)),
                ),
                child: ListTile(
                  onTap: () => _showMatchActions(context, m, l10n),
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: ModernTheme.neonCyan.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.sports_tennis_outlined,
                        color: ModernTheme.neonCyan, size: 20),
                  ),
                  title: Text(
                      (_s(m.title, fallback: '').isNotEmpty
                          ? _s(m.title!).toUpperCase()
                          : (m.courtName != null
                              ? 'Kèo tại ${_s(m.courtName, fallback: 'sân')}'
                              : 'Trận đấu #${m.id.substring(0, 5)}')),
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontFamily: 'monospace',
                          fontSize: 13,
                          color: ModernTheme.neonCyan)),
                  subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (m.matchTime != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2, bottom: 4),
                            child: Text(fmt.format(m.matchTime!),
                                style: const TextStyle(
                                    fontSize: 10,
                                    fontFamily: 'monospace',
                                    color: Colors.white54)),
                          ),

                        Row(children: [
                          _DashboardBadge(
                              label: _s(m.matchType, fallback: 'Giao lưu'),
                              color: ModernTheme.neonCyan),
                          const SizedBox(width: 6),
                          _DashboardBadge(
                              label: _s(m.skillLevel, fallback: 'Mọi trình độ'),
                              color: ModernTheme.goldAccent),
                        ]),

                        const SizedBox(height: 6),
                        Text(
                            'Chủ trận: ${_s(m.hostName, fallback: 'Chưa rõ')} · ${m.playerCount}/${m.capacity} người',
                            style: const TextStyle(
                                fontSize: 9,
                                color: Colors.white24,
                                fontFamily: 'monospace')),

                        if (m.notes != null && m.notes!.isNotEmpty && _s(m.notes, fallback: '').isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Ghi chú: ${_s(m.notes)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.white38,
                                  fontStyle: FontStyle.italic),
                            ),
                          ),

                        if (m.status == 'in_progress')
                          Container(
                            margin: const EdgeInsets.only(top: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                                color: ModernTheme.accentGreen
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(4)),
                            child: const Text('Đang diễn ra',
                                style: TextStyle(
                                    fontSize: 9,
                                    color: ModernTheme.accentGreen,
                                    fontWeight: FontWeight.w900,
                                    fontFamily: 'monospace')),
                          ),
                      ]),
                  trailing: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: ModernTheme.mossGreen.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(m.status.toUpperCase(),
                        style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: ModernTheme.mossGreen)),
                  ),
                ),
              );
            },
          ),
        ),
        Positioned(
          bottom: 24,
          right: 24,
          child: FloatingActionButton(
            onPressed: () => _handleCreateMatch(context, userId),
            backgroundColor: ModernTheme.neonCyan,
            elevation: 8,
            child: const Icon(Icons.add, color: Colors.black, size: 28),
          ),
        ),
      ],
    );
  }

  void _handleCreateMatch(BuildContext context, String? userId) {
    if (userId == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent, // Let themed sheet handle it
      builder: (_) => CreateMatchSheet(userId: userId),
    );
  }

  void _showMatchActions(
      BuildContext context, MatchModel m, AppLocalizations l10n) {
    showModalBottomSheet(
      context: context,
      backgroundColor: ModernTheme.lightBg,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Quản lý trận đấu',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 8),
          Text(_s(m.courtName, fallback: l10n.matchLabel),
              style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 24),
          if (m.status == 'open' || m.status == 'full')
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await context
                      .read<MatchProvider>()
                      .updateMatchStatus(m.id, 'in_progress');
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Trận đấu đã bắt đầu')));
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ModernTheme.accentGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Bắt đầu trận đấu',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          if (m.status == 'in_progress')
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await context
                      .read<MatchProvider>()
                      .updateMatchStatus(m.id, 'completed');
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Trận đấu đã kết thúc')));
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ModernTheme.bordeaux,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Kết thúc trận đấu',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }
}

// Daily Summary Dialog
class _DailySummaryDialog extends StatelessWidget {
  final RevenueStats? stats;
  final List<MatchModel> openMatches;
  final double totalProfitToday;
  final double totalRevenueFromInventory;
  final List<TopSellingProduct> topSelling;

  const _DailySummaryDialog({
    required this.stats,
    required this.openMatches,
    this.totalProfitToday = 0,
    this.totalRevenueFromInventory = 0,
    this.topSelling = const [],
  });

  static void show(
    BuildContext context, {
    required RevenueStats? stats,
    required List<MatchModel> openMatches,
    double totalProfitToday = 0,
    double totalRevenueFromInventory = 0,
    List<TopSellingProduct> topSelling = const [],
  }) {
    showDialog(
      context: context,
      builder: (_) => _DailySummaryDialog(
        stats: stats,
        openMatches: openMatches,
        totalProfitToday: totalProfitToday,
        totalRevenueFromInventory: totalRevenueFromInventory,
        topSelling: topSelling,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final fmt = NumberFormat('#,###', 'vi_VN');
    final dateFmt = DateFormat('EEEE, dd/MM/yyyy', 'vi_VN');

    double todayRevenue = 0;
    double todayCourtRev = 0;
    double todayServiceRev = 0;
    double todayInventoryRev = 0;
    int todayBookings = 0;
    final todayList = <Map<String, dynamic>>[];

    if (stats != null) {
      for (final b in stats!.recentBookings) {
        try {
          final bt = DateTime.tryParse(b['booking_time'] as String? ?? '') ??
              DateTime.tryParse(b['created_at'] as String? ?? '') ??
              DateTime(0);
          if (bt.year == now.year &&
              bt.month == now.month &&
              bt.day == now.day) {
            final total = (b['total_price'] as num?)?.toDouble() ?? 0.0;
            todayRevenue += total;

            if (b['is_inventory'] == true) {
              todayInventoryRev += total;
            } else {
              todayBookings++;
              double svcInBooking = 0;
              final srv = b['services_selected'];
              if (srv != null) {
                try {
                  List services = srv is List ? srv : [];
                  for (final s in services) {
                    svcInBooking += (s['price'] as num?)?.toDouble() ?? 0.0;
                  }
                } catch (_) {}
              }
              todayServiceRev += svcInBooking;
              todayCourtRev += total - svcInBooking;
            }
            todayList.add(b);
          }
        } catch (_) {}
      }
    }

    final hourCount = <int, int>{};
    for (final b in todayList) {
      try {
        final ds = (b['booking_time'] ?? b['booking_date'] ?? b['match_time'])
            as String?;
        if (ds != null) {
          final dt = DateTime.parse(ds);
          hourCount[dt.hour] = (hourCount[dt.hour] ?? 0) + 1;
        }
      } catch (_) {}
    }
    String peakHour = 'Chưa có dữ liệu';
    if (hourCount.isNotEmpty) {
      final peak =
          hourCount.entries.reduce((a, b) => a.value > b.value ? a : b);
      peakHour = '${peak.key}:00 - ${peak.key + 1}:00 (${peak.value} lượt)';
    }

    String dayRating;
    if (todayBookings == 0) {
      dayRating = 'Vắng. Ngày yên tĩnh.';
    } else if (todayBookings < 5) {
      dayRating = 'Ổn định. Ngày bình thường.';
    } else if (todayBookings < 10) {
      dayRating = 'Tốt. Ngày sôi động.';
    } else {
      dayRating = 'Đỉnh. Ngày xuất sắc!';
    }

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.9),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border:
                Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.3)),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.summarize_outlined,
                  color: ModernTheme.neonCyan, size: 22),
              const SizedBox(width: 10),
              Text(_OwnerUiText.dailySummary,
                  style: TextStyle(
                      color: ModernTheme.neonCyan,
                      fontSize: 16,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w900)),
              const Spacer(),
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const Icon(Icons.close_rounded,
                    color: Colors.white70, size: 22),
              ),
            ]),
            const SizedBox(height: 4),
            Text(dateFmt.format(now),
                style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontStyle: FontStyle.italic)),
          ]),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: ModernTheme.mossGreen.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: ModernTheme.mossGreen.withValues(alpha: 0.2)),
                ),
                child: Text(dayRating,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center),
              ),
              const SizedBox(height: 18),
              _SummarySection(title: 'Doanh thu hôm nay'),
              _SummaryRow(
                  label: 'Tổng doanh thu',
                  value: '${fmt.format(todayRevenue)} ₫',
                  highlight: true),
              _SummaryRow(
                  label: 'Tiền sân',
                  value: '${fmt.format(todayCourtRev)} ₫'),
              _SummaryRow(
                  label: 'Dịch vụ trong sân',
                  value: '${fmt.format(todayServiceRev)} ₫'),
              if (todayInventoryRev > 0)
                _SummaryRow(
                    label: 'Bán lẻ hàng hóa',
                    value: '${fmt.format(todayInventoryRev)} ₫'),
              const SizedBox(height: 14),
              _SummarySection(title: 'Lượt đặt sân'),
              _SummaryRow(
                  label: 'Tổng lượt đặt sân',
                  value: '$todayBookings lượt',
                  highlight: true),
              _SummaryRow(
                  label: 'Trận đang diễn ra',
                  value: '${openMatches.length} trận'),
              _SummaryRow(
                  label: 'Doanh thu TB/lượt đặt',
                  value: todayBookings > 0
                      ? '${fmt.format(todayRevenue / todayBookings)} ₫'
                      : '—'),
              const SizedBox(height: 14),
              _SummarySection(title: 'Khung giờ cao điểm'),
              _SummaryRow(label: 'Giờ có nhiều lượt đặt nhất', value: peakHour),
              if (totalProfitToday > 0) ...[
                const Divider(height: 20, thickness: 0.5),
                _SummarySection(title: 'Lợi nhuận hàng hóa hôm nay'),
                _SummaryRow(
                    label: 'Lợi nhuận gộp',
                    value: '${fmt.format(totalProfitToday)} ₫',
                    highlight: true,
                    valueColor: const Color(0xFF2E7D32)),
                Builder(builder: (_) {
                  final gm = totalRevenueFromInventory > 0
                      ? totalProfitToday / totalRevenueFromInventory * 100
                      : 0.0;
                  final gmColor = gm >= 30
                      ? const Color(0xFF2E7D32)
                      : gm >= 15
                          ? Colors.orange.shade700
                          : Colors.red;
                  final gmLabel = gm >= 30
                      ? ' Tốt'
                      : gm >= 15
                          ? ' Cần chú ý'
                          : ' Thấp';
                  return _SummaryRow(
                    label: 'Biên lợi nhuận gộp',
                    value: '${gm.toStringAsFixed(1)}%$gmLabel',
                    highlight: true,
                    valueColor: gmColor,
                    note: '(Giá bán - Giá vốn) / Giá bán × 100',
                  );
                }),
              ],
              if (topSelling.isNotEmpty) ...[
                const Divider(height: 20, thickness: 0.5),
                _SummarySection(title: 'Top 3 sản phẩm bán chạy hôm nay'),
                ...topSelling.asMap().entries.map((entry) {
                  final rank = entry.key + 1;
                  final item = entry.value;
                  final medal = rank == 1
                      ? '🥇'
                      : rank == 2
                          ? '🥈'
                          : '🥉';
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Text(medal, style: const TextStyle(fontSize: 18)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_s(item.productName, fallback: 'Sản phẩm'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13),
                                  overflow: TextOverflow.ellipsis),
                              if (item.profitToday != null)
                                Text(
                                  'Lời: ${fmt.format(item.profitToday!)} ₫',
                                  style: TextStyle(
                                      fontSize: 11,
                                      color: item.profitToday! >= 0
                                          ? const Color(0xFF2E7D32)
                                          : Colors.red),
                                ),
                            ]),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: ModernTheme.mossGreen.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text('${item.totalQty} cái',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: ModernTheme.mossGreen)),
                      ),
                    ]),
                  );
                }),
              ],
              if (stats != null) ...[
                _SummarySection(title: 'So sánh kỳ hiện tại'),
                _SummaryRow(
                    label: 'Tổng doanh thu',
                    value: '${fmt.format(stats!.totalRevenue)} ₫'),
                _SummaryRow(
                    label: 'Tổng lượt đặt',
                    value: '${stats!.totalBookings} lượt'),
                if (stats!.totalBookings > 0)
                  _SummaryRow(
                      label: 'TB doanh thu/lượt đặt',
                      value:
                          '${fmt.format(stats!.totalRevenue / stats!.totalBookings)} ₫'),
              ],
              const SizedBox(height: 8),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(
                backgroundColor: ModernTheme.mossGreen,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Đóng',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ),
        ),
      ]),
    );
  }
}

class _SummarySection extends StatelessWidget {
  final String title;
  const _SummarySection({required this.title});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: ModernTheme.mossGreen,
                letterSpacing: 0.3)),
      );
}

class _SummaryRow extends StatelessWidget {
  final String label, value;
  final bool highlight;
  final Color? valueColor;
  final String? note;

  const _SummaryRow({
    required this.label,
    required this.value,
    this.highlight = false,
    this.valueColor,
    this.note,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      color: highlight
                          ? ModernTheme.mossGreen
                          : Colors.grey.shade700,
                      fontWeight:
                          highlight ? FontWeight.w700 : FontWeight.w400)),
              if (note != null)
                Text(note!,
                    style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey.shade400,
                        fontStyle: FontStyle.italic)),
            ]),
          ),
          const SizedBox(width: 8),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                  color: valueColor ??
                      (highlight
                          ? ModernTheme.mossGreen
                          : Colors.grey.shade800))),
        ]),
      );
}

class _DashboardBadge extends StatelessWidget {
  final String label;
  final Color color;
  const _DashboardBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.2), width: 0.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 8,
          fontWeight: FontWeight.w900,
          fontFamily: 'monospace',
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _OwnerActivityFeedCard extends StatelessWidget {
  final List<AppNotification> notifications;
  final int unreadCount;

  const _OwnerActivityFeedCard({
    required this.notifications,
    required this.unreadCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF132334),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: ModernTheme.neonCyan.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.notifications_active_outlined,
                color: ModernTheme.neonCyan,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  _OwnerUiText.recentActivity,
                  style: TextStyle(
                    color: ModernTheme.neonCyan,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'monospace',
                    letterSpacing: 1,
                  ),
                ),
              ),
              if (unreadCount > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$unreadCount mới',
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (notifications.isEmpty)
            const Text(
              _OwnerUiText.noRecentEvents,
              style: TextStyle(color: Colors.white60),
            )
          else
            ...notifications.map(
              (n) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: (n.type == NotificationType.booking
                            ? ModernTheme.goldAccent
                            : ModernTheme.neonCyan)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    n.type == NotificationType.booking
                        ? Icons.calendar_month_outlined
                        : Icons.sports_tennis_outlined,
                    color: n.type == NotificationType.booking
                        ? ModernTheme.goldAccent
                        : ModernTheme.neonCyan,
                    size: 18,
                  ),
                ),
                title: Text(
                  _s(n.title, fallback: 'Thông báo'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  _s(n.body, fallback: 'Dữ liệu đang cập nhật'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70),
                ),
                trailing: Text(
                  DateFormat('HH:mm').format(n.createdAt),
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
                onTap: () {
                  if (n.entityType == 'match' && n.entityId != null) {
                    context.push('/home/match/${n.entityId}/room');
                    return;
                  }
                  context.push('/home/notifications');
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _OwnerActionPanel extends StatelessWidget {
  final List<MatchModel> ownerMatches;
  final String? ownerId;

  const _OwnerActionPanel({
    required this.ownerMatches,
    required this.ownerId,
  });

  @override
  Widget build(BuildContext context) {
    final actionable = ownerMatches.where((match) {
      final hasPending = match.playerProfiles.any(
        (player) => player['status']?.toString() == 'pending_payment',
      );
      return hasPending || context.read<MatchProvider>().canStartMatch(match);
    }).toList();
    debugPrint(
      '[OwnerActionPanel] ownerId=$ownerId ownerMatches=${ownerMatches.length} actionable=${actionable.length} pendingPlayers=${ownerMatches.fold<int>(0, (sum, match) => sum + match.playerProfiles.where((player) => player['status']?.toString() == 'pending_payment').length)}',
    );

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF132334),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: ModernTheme.goldAccent.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.task_alt_outlined,
                color: ModernTheme.goldAccent,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  _OwnerUiText.actionPanel,
                  style: TextStyle(
                    color: ModernTheme.goldAccent,
                    fontWeight: FontWeight.w900,
                    fontFamily: 'monospace',
                    letterSpacing: 1,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: ModernTheme.goldAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${actionable.length} cần xử lý',
                  style: const TextStyle(
                    color: ModernTheme.goldAccent,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (actionable.isEmpty)
            const Text(
              _OwnerUiText.noActionableRooms,
              style: TextStyle(color: Colors.white60),
            )
          else
            ...actionable.take(4).map(
                  (match) => _OwnerMatchActionTile(match: match),
                ),
        ],
      ),
    );
  }
}

class _OwnerMatchActionTile extends StatelessWidget {
  final MatchModel match;

  const _OwnerMatchActionTile({required this.match});

  @override
  Widget build(BuildContext context) {
    final matchProvider = context.read<MatchProvider>();
    final pendingPlayers = match.playerProfiles
        .where((player) => player['status']?.toString() == 'pending_payment')
        .toList();
    final canStart = matchProvider.canStartMatch(match);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _s(match.title ?? match.courtName, fallback: 'Trận đấu'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (pendingPlayers.isNotEmpty)
                _DashboardBadge(
                  label: '${pendingPlayers.length} chờ xác nhận',
                  color: Colors.orangeAccent,
                ),
              if (canStart) ...[
                const SizedBox(width: 6),
                _DashboardBadge(
                  label: 'Sẵn sàng bắt đầu',
                  color: ModernTheme.accentGreen,
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Đã xác nhận: ${match.playerProfiles.where((p) => p['status']?.toString() == 'confirmed').length}/${match.minRequiredPlayers}',
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 10),
          if (pendingPlayers.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: pendingPlayers.map((player) {
                final playerName = _s(
                    (player['profiles'] as Map?)?['display_name'] as String?,
                    fallback: 'Người chơi');
                final playerId = player['user_id']?.toString();
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton(
                      onPressed: playerId == null
                          ? null
                          : () async {
                              final ok = await matchProvider.confirmSlotPayment(
                                match.id,
                                playerId,
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Đã xác nhận thanh toán cho $playerName.'
                                        : 'Không thể xác nhận thanh toán.',
                                  ),
                                ),
                              );
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.orangeAccent,
                        side: const BorderSide(color: Colors.orangeAccent),
                      ),
                      child: Text('Xác nhận $playerName'),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      onPressed: playerId == null
                          ? null
                          : () async {
                              debugPrint(
                                '[OwnerActionPanel] reject tapped matchId=${match.id} playerId=$playerId',
                              );
                              final ok = await matchProvider.rejectSlotPayment(
                                match.id,
                                playerId,
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Đã trả $playerName về trạng thái giữ chỗ.'
                                        : 'Không thể từ chối thanh toán.',
                                  ),
                                ),
                              );
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                      ),
                      child: const Text('Từ chối'),
                    ),
                  ],
                );
              }).toList(),
            ),
          if (canStart) ...[
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () async {
                final ok = await matchProvider.startMatch(match.id);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok ? 'Phòng đã được bắt đầu.' : 'Chưa thể bắt đầu phòng.',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text(_OwnerUiText.startMatch),
            ),
          ],
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => context.push('/home/match/${match.id}/room'),
            child: const Text(_OwnerUiText.openRoom),
          ),
        ],
      ),
    );
  }
}


