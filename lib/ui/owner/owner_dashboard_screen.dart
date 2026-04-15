import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/services/table_availability.dart';
import '../../logic/auth_provider.dart';
import '../../logic/court_provider.dart';
import '../../data/models/user_model.dart';
import '../../logic/match_provider.dart';
import '../../data/models/court_model.dart';
import '../../data/models/court_service_model.dart';
import '../../data/models/match_model.dart';
import '../../logic/revenue_provider.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import 'package:pickleball_app/ui/widgets/empty_state.dart';
import 'package:pickleball_app/ui/owner/add_court_screen.dart';
import 'package:pickleball_app/ui/owner/edit_court_screen.dart';
import 'package:pickleball_app/ui/inventory/inventory_screen.dart';
import 'package:pickleball_app/ui/owner/owner_staff_management_screen.dart';
import '../../logic/inventory_provider.dart';
import 'staff_revenue_screen.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_cancellable_tile_provider/flutter_map_cancellable_tile_provider.dart';
import 'package:latlong2/latlong.dart';
import '../widgets/ripple_marker.dart';
import '../widgets/map_hud_overlay.dart';
import 'matches_screen.dart';
import '../matches/widgets/match_preview_card.dart';


import 'dart:async';
import 'dart:ui' show ImageFilter;

class OwnerDashboardScreen extends StatefulWidget {
  const OwnerDashboardScreen({super.key});
  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen>
    with TickerProviderStateMixin {
  late TabController _tab;
  late final MapController _mapController = MapController();
  late final ScrollController _courtScrollController = ScrollController();
  Position? _currentPosition;
  StreamSubscription<Position>? _positionStreamSub;

  String? _lastCourtsIdList; // To track if court list actually changed
  String? _lastLoadedDashboardUserId;
  int _totalMatchesThisWeek = 0;
  int _totalPlayersThisWeek = 0;
  bool _loadingStats = true;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
    _initLocationStream();
    Future.microtask(() async {
      if (!mounted) return;
      context.read<CourtProvider>().loadCourts();
      final uid = context.read<AuthProvider>().user?.id;
      if (uid != null) {
        await context.read<MatchProvider>().loadMyMatches(uid);
        await context.read<MatchProvider>().loadOpenMatches(ownerId: uid);
        context.read<RevenueProvider>().startRealtimeRevenue(uid);
        context.read<InventoryProvider>().loadProducts(uid);
        context.read<InventoryProvider>().loadTransactions(uid);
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
          )
        ).listen((Position position) {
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

  @override
  void dispose() {
    _positionStreamSub?.cancel();
    _tab.dispose();
    _courtScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final courts = context.watch<CourtProvider>().courts;
    final openMatches = context.watch<MatchProvider>().openMatches;
    final ownerActiveMatches = context
        .watch<MatchProvider>()
        .myMatches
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
    final auth = context.watch<AuthProvider>();
    final ownerId = auth.user?.id;
    final l10n = AppLocalizations.of(context)!;

    if (ownerId != null && ownerId != _lastLoadedDashboardUserId) {
      _lastLoadedDashboardUserId = ownerId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<MatchProvider>().loadMyMatches(ownerId);
        context.read<MatchProvider>().loadOpenMatches(ownerId: ownerId);
      });
    }

    // Detect if courts changed and auto-sync map
    final courtsIdStr = courts.map((c) => "${c.id}:${c.latitude}:${c.longitude}").join(',');
    if (courts.isNotEmpty && _lastCourtsIdList != courtsIdStr) {
      _lastCourtsIdList = courtsIdStr;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (mounted && _mapController.camera.center != LatLng(courts.first.latitude, courts.first.longitude)) {
             _mapController.move(LatLng(courts.first.latitude, courts.first.longitude), 13);
          }
        } catch (_) {}
      });
    }

    return Scaffold(
      backgroundColor: ModernTheme.bgDark,
      appBar: AppBar(
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('COMMAND_CENTER // ALPHA_v1.0',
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
              context.read<CourtProvider>().loadCourts();
              final uid = auth.user?.id;
              if (uid != null) {
                context.read<MatchProvider>().loadMyMatches(uid);
                context.read<MatchProvider>().loadOpenMatches(ownerId: uid);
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
                await context.read<AuthProvider>().signOut();
                if (context.mounted) context.go('/login');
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
          labelStyle: const TextStyle(fontWeight: FontWeight.w900, fontFamily: 'monospace', fontSize: 11, letterSpacing: 1.0),
          tabs: [
            Tab(text: 'OVERVIEW.DAT'),
            Tab(text: 'UNITS.MAP'),
            Tab(text: 'MATCHES.LOG'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _OverviewTab(
            courts: courts,
            openMatches: openMatches,
            matchesThisWeek: _totalMatchesThisWeek,
            playersThisWeek: _totalPlayersThisWeek,
            loadingStats: _loadingStats,
            onAddCourt: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const AddCourtScreen()))
                .then((_) => context.read<CourtProvider>().loadCourts()),
            onManageStaff: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const OwnerStaffManagementScreen(),
              ),
            ),
          ),
          _CourtsTab(
            courts: courts,
            mapController: _mapController,
            currentPosition: _currentPosition,
            animatedMove: _animatedMapMove,
            onSeeAll: () {
               if (courts.isNotEmpty) {
                  final points = courts.map((c) => LatLng(c.latitude, c.longitude)).toList();
                  if (_currentPosition != null) points.add(LatLng(_currentPosition!.latitude, _currentPosition!.longitude));
                  _mapController.fitCamera(CameraFit.bounds(
                    bounds: LatLngBounds.fromPoints(points),
                    padding: const EdgeInsets.all(50),
                  ));
               }
            },
          ),
          _MatchesTab(matches: ownerActiveMatches),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
// Overview Tab
// ════════════════════════════════════════════════════════════════
class _OverviewTab extends StatelessWidget {
  final List<Court> courts;
  final List<MatchModel> openMatches;
  final int matchesThisWeek, playersThisWeek;
  final bool loadingStats;
  final VoidCallback onAddCourt;
  final VoidCallback onManageStaff;

  const _OverviewTab({
    required this.courts,
    required this.openMatches,
    required this.matchesThisWeek,
    required this.playersThisWeek,
    required this.loadingStats,
    required this.onAddCourt,
    required this.onManageStaff,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // ── 1. LOW STOCK ALERTS ───────────────────────────────────
        const _LowStockAlert(),
        const SizedBox(height: 4),

        // ── 2. Revenue Header Card + Period filter ────────────────
        Consumer<RevenueProvider>(builder: (_, rev, __) {
          final stats = rev.stats;
          final fmt = NumberFormat('#,###', 'vi_VN');
          return Container(
            margin: const EdgeInsets.only(bottom: 20),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.2)),
              boxShadow: [
                BoxShadow(
                  color: ModernTheme.neonCyan.withValues(alpha: 0.1),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TOTAL_REVENUE // ${rev.period.label.toUpperCase()}',
                          style: TextStyle(
                              color: ModernTheme.neonCyan.withValues(alpha: 0.5),
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.5,
                              fontFamily: 'monospace'),
                        ),
                        const SizedBox(height: 8),
                        rev.isLoading
                            ? const SizedBox(
                                height: 36,
                                child: Center(
                                    child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      color: ModernTheme.neonCyan, strokeWidth: 2),
                                )))
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  '${fmt.format(stats?.totalRevenue ?? 0)} CR',
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 32,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.0,
                                      fontFamily: 'monospace'),
                                ),
                              ),
                      ]),
                ),
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: ModernTheme.goldAccent.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: ModernTheme.goldAccent.withValues(alpha: 0.5),
                        width: 2),
                  ),
                  child: const Icon(Icons.payments_outlined,
                      color: ModernTheme.goldAccent, size: 26),
                ),
              ]),
              const SizedBox(height: 14),

              // ── Period filter buttons ──────────────────────────
              Row(
                  children: RevenuePeriod.values.map((p) {
                final selected = rev.period == p;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => context.read<RevenueProvider>().setPeriod(p),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: selected
                            ? ModernTheme.neonCyan.withValues(alpha: 0.15)
                            : Colors.black.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: selected
                              ? ModernTheme.neonCyan
                              : Colors.white.withValues(alpha: 0.1),
                        ),
                      ),
                      child: Text(
                        p.label.toUpperCase(),
                        style: TextStyle(
                          color:
                              selected ? ModernTheme.neonCyan : Colors.white24,
                          fontWeight: FontWeight.w900,
                          fontSize: 10,
                          fontFamily: 'monospace',
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList()),

              const SizedBox(height: 14),
              Container(
                height: 1,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    Colors.transparent,
                    ModernTheme.goldAccent.withValues(alpha: 0.4),
                    Colors.transparent,
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                const Icon(Icons.inventory_2_outlined,
                    color: Colors.white60, size: 16),
                const SizedBox(width: 8),
                // ── Tap dịch vụ → bottom sheet top selling ──────
                GestureDetector(
                  onTap: () =>
                      _showTopServicesSheet(context, stats?.topServices ?? []),
                  child: Row(children: [
                    Text(
                      'Dịch vụ: ${fmt.format(stats?.serviceRevenue ?? 0)} ₫',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          fontFamily: 'monospace'),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right,
                        color: ModernTheme.neonCyan, size: 14),
                  ]),
                ),
                const Spacer(),
                Text(
                  '${context.watch<AuthProvider>().user?.displayName ?? "Owner"} · Owner',
                  style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w900,
                      fontSize: 10,
                      fontFamily: 'monospace',
                      fontStyle: FontStyle.italic,
                      letterSpacing: 0.5),
                ),
              ]),
            ]),
          );
        }),

        // ── 3. Stats Grid ─────────────────────────────────────────
        Consumer<RevenueProvider>(builder: (_, rev, __) {
          final stats = rev.stats;
          final fmt = NumberFormat.compactCurrency(
              locale: 'vi_VN', symbol: '₫', decimalDigits: 0);
          return GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: MediaQuery.of(context).size.width < 400 ? 1.5 : 1.9, // 🚀 Adaptive aspect ratio
            children: [
              _StatCard(
                  label: l10n.totalCourts,
                  value: '${courts.length}',
                  icon: Icons.location_on_outlined,
                  color: ModernTheme.mossGreen),
              _StatCard(
                  label: l10n.todaysBookings,
                  value: '${openMatches.length}',
                  icon: Icons.calendar_today_outlined,
                  color: ModernTheme.bordeaux),
              // Tap để xem chi tiết dịch vụ
              GestureDetector(
                onTap: () =>
                    _showTopServicesSheet(context, stats?.topServices ?? []),
                child: _StatCard(
                    label: 'Doanh thu đặt sân',
                    value: stats != null
                        ? fmt.format(stats.courtRevenue)
                        : fmt.format(0),
                    icon: Icons.payments_outlined,
                    color: ModernTheme.mossGreen),
              ),
              GestureDetector(
                onTap: () =>
                    _showTopServicesSheet(context, stats?.topServices ?? []),
                child: _StatCard(
                    label: 'Doanh thu dịch vụ',
                    value: stats != null
                        ? fmt.format(stats.serviceRevenue)
                        : fmt.format(0),
                    icon: Icons.inventory_2_outlined,
                    color: ModernTheme.goldAccent),
              ),
            ],
          );
        }),
        const SizedBox(height: 20),
        Card(
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            leading: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: ModernTheme.mossGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.groups_2_outlined,
                color: ModernTheme.mossGreen,
              ),
            ),
            title: const Text(
              'Nhân sự của tôi',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text(
              'Tạo, tạm dừng và xóa tài khoản staff cho sân của bạn',
              style: TextStyle(color: Colors.white54, fontSize: 11, fontFamily: 'monospace'),
            ),
            trailing: FilledButton.icon(
              onPressed: onManageStaff,
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Mở'),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // ── 4. Revenue Chart (dữ liệu thật + live label) ─────────
        Consumer<RevenueProvider>(builder: (_, rev, __) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('REVENUE_ANALYTICS // LIVE_FEED',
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
                          rev.period.label,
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
                    color: Colors.black.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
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
        const SizedBox(height: 20),

        // ── 5. Quick Actions ──────────────────────────────────────
        Text('QUICK_OPERATIONS',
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
            label: l10n.addCourt,
            color: ModernTheme.mossGreen,
            onTap: onAddCourt,
          )),
          const SizedBox(width: 12),
          Expanded(
              child: _ActionCard(
            icon: Icons.inventory_2_outlined,
            label: l10n.inventory,
            color: ModernTheme.bordeaux,
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const InventoryScreen())),
          )),
          const SizedBox(width: 12),
          Expanded(
              child: _ActionCard(
            icon: Icons.people_alt_outlined,
            label: 'Nhân viên',
            color: ModernTheme.goldAccent,
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const StaffRevenueScreen())),
          )),
        ]),
        const SizedBox(height: 12),

        // ── 6. Daily summary button ───────────────────────────────
        Consumer2<RevenueProvider, InventoryProvider>(
          builder: (context, revProv, invProv, _) => SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _DailySummaryDialog.show(
                context,
                stats: revProv.stats,
                openMatches: openMatches,
                totalProfitToday: invProv.getTotalProfitToday(),
                totalRevenueFromInventory:
                    invProv.getTotalRevenueFromInventoryToday(),
                topSelling: invProv.getTopSellingToday(top: 3),
              ),
              icon: const Icon(Icons.summarize_outlined, size: 18),
              label: const Text('Tổng kết cuối ngày',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, letterSpacing: 0.3)),
              style: OutlinedButton.styleFrom(
                foregroundColor: ModernTheme.mossGreen,
                side: BorderSide(
                    color: ModernTheme.mossGreen.withValues(alpha: 0.5),
                    width: 1.5),
                backgroundColor: ModernTheme.mossGreen.withValues(alpha: 0.05),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // ── 7. Revenue + Profit bar chart ─────────────────────────
        Text('Phân tích doanh thu & lợi nhuận',
            style: GoogleFonts.playfairDisplay(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: ModernTheme.mossGreen)),
        const SizedBox(height: 10),
        const _RevenueProfitBarChart(),
        const SizedBox(height: 20),

        // ── 7b. Pie chart tỷ lệ doanh thu ────────────────────────
        const _RevenuePieChart(),
        const SizedBox(height: 20),

        // ── 8. Booking Heatmap (dữ liệu thật) ────────────────────
        Consumer<RevenueProvider>(
          builder: (ctx, revProv, _) => _BookingHeatmap(stats: revProv.stats),
        ),
        const SizedBox(height: 12),

        // ── 9. Recent matches ─────────────────────────────────────
        if (openMatches.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(l10n.activeMatches,
              style: GoogleFonts.playfairDisplay(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: ModernTheme.mossGreen)),
          const SizedBox(height: 8),
          ...openMatches.take(3).map(
            (m) => MatchPreviewCard(
              match: m,
              currentPosition: null,
              compact: true,
            ),
          ),
        ],
        const SizedBox(height: 32),
      ]),
    );
  }

  /// Bottom sheet: chi tiết mặt hàng bán chạy từ inventory_transactions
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
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                          Icon(Icons.inbox_outlined,
                              size: 48, color: Colors.grey.shade300),
                          const SizedBox(height: 8),
                          Text('Chưa có giao dịch dịch vụ trong kỳ này',
                              style: TextStyle(
                                  color: Colors.grey.shade400, fontSize: 13)),
                        ]))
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
                                    Text(item.productName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14)),
                                    Text(
                                      'SL: ${item.totalQty}'
                                      '${item.unitPrice != null ? '  ·  Đơn giá: ${fmtC.format(item.unitPrice)}' : ''}',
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
                                '${fmt.format(item.totalRevenue)} ₫',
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

// ════════════════════════════════════════════════════════════════
// LOW STOCK ALERT WIDGET
// ════════════════════════════════════════════════════════════════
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
          color: Colors.black.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(16),
          border:
              Border.all(color: Colors.orange.withValues(alpha: 0.3)),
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
                      'LOG_ALERT // INVENTORY_CRITICAL',
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: Colors.orange),
                    ),
                    Text(
                      '${criticalItems.length} UNITS_BELOW_THRESHOLD',
                      style: TextStyle(
                          fontSize: 9, color: Colors.orange.withValues(alpha: 0.7), fontFamily: 'monospace'),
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
              child: const Text('REPLENISH',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, fontFamily: 'monospace')),
            ),
          ]),
          const SizedBox(height: 12),
          // List of critical items
          ...criticalItems.take(5).map((p) {
            final stock = p['stock'] as int? ?? 0;
            final name = p['name'] as String? ?? '—';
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
                            fontSize: 11, fontWeight: FontWeight.w700, fontFamily: 'monospace', color: Colors.white70))),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color:
                        stock == 0 ? Colors.red.withValues(alpha: 0.1) : Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                        color: stock == 0
                            ? Colors.red.withValues(alpha: 0.4)
                            : Colors.orange.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    stock == 0 ? 'STATUS_EMPTY' : 'LOAD: $stock',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      fontFamily: 'monospace',
                      color: stock == 0
                          ? Colors.red
                          : Colors.orange,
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
                '+ ${criticalItems.length - 5} mặt hàng khác...',
                style: TextStyle(fontSize: 11, color: Colors.orange.shade700),
              ),
            ),
        ]),
      );
    });
  }
}

// ════════════════════════════════════════════════════════════════
// Revenue LineChart — dùng chartData & chartLabels từ Provider
// ════════════════════════════════════════════════════════════════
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
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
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
            _LegendDot(color: ModernTheme.mossGreen, label: 'Tiền Sân'),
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
                  // Đường Tiền Sân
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
                  // Đường Dịch vụ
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
                      final label = s.barIndex == 0 ? '🏟 Sân: ' : '🛒 DV: ';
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

// ════════════════════════════════════════════════════════════════
// Revenue + Profit BarChart — dùng weeklyData từ Provider
// ════════════════════════════════════════════════════════════════
class _RevenueProfitBarChart extends StatelessWidget {
  const _RevenueProfitBarChart();

  @override
  Widget build(BuildContext context) {
    return Consumer2<RevenueProvider, InventoryProvider>(
        builder: (_, revProv, invProv, __) {
      final courtData = revProv.stats?.chartData ?? List.filled(7, 0.0);
      final profitData = invProv.getDailyRevenueProfitLast7Days();
      final profits = profitData.map((d) => d['profit'] as double).toList();

      final maxVal =
          [...courtData, ...profits].fold<double>(1, (m, v) => v > m ? v : m) *
              1.25;
      final hasData = courtData.any((v) => v > 0) || profits.any((v) => v > 0);
      final dayFmt = DateFormat('dd/MM');
      final barCount = courtData.length.clamp(4, 7);

      return Container(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.3),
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
                color: ModernTheme.goldAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.bar_chart_rounded,
                  color: ModernTheme.goldAccent, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('FISCAL_ANALYTICS // WEEKLY_RECAP',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: ModernTheme.neonCyan,
                          fontFamily: 'monospace',
                          overflow: TextOverflow.ellipsis),
                      maxLines: 1),
                  const Text('LAST_7_CYCLES',
                      style: TextStyle(
                        fontSize: 9,
                        color: Colors.white24,
                        fontFamily: 'monospace',
                        overflow: TextOverflow.ellipsis,
                      ),
                      maxLines: 1),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LegendDot(color: ModernTheme.goldAccent, label: 'Sân'),
                    const SizedBox(width: 8),
                    _LegendDot(color: ModernTheme.mossGreen, label: 'Lợi nhuận'),
                  ],
                ),
              ),
            ),
          ]),
          const SizedBox(height: 16),
          if (!hasData)
            SizedBox(
              height: 120,
              child: Center(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.bar_chart_outlined,
                          size: 36, color: Colors.grey.shade300),
                      const SizedBox(height: 6),
                      Text('Chưa có dữ liệu',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade400)),
                    ]),
              ),
            )
          else
            SizedBox(
              height: 150,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  maxY: maxVal,
                  barTouchData: BarTouchData(
                    enabled: true,
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) =>
                          ModernTheme.mossGreen.withValues(alpha: 0.92),
                      getTooltipItem: (group, _, rod, rodIdx) {
                        final fmt = NumberFormat.compactCurrency(
                            locale: 'vi_VN', symbol: '₫', decimalDigits: 0);
                        final label = rodIdx == 0 ? 'Sân: ' : 'Lời: ';
                        return BarTooltipItem(
                          '$label${fmt.format(rod.toY)}',
                          const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    show: true,
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 22,
                        getTitlesWidget: (val, _) {
                          final idx = val.toInt();
                          if (idx < 0 || idx >= profitData.length) {
                            return const SizedBox();
                          }
                          return Text(
                            dayFmt.format(profitData[idx]['date'] as DateTime),
                            style: const TextStyle(
                                fontSize: 9, color: Colors.grey),
                          );
                        },
                      ),
                    ),
                    leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                  ),
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: maxVal / 4,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: Colors.grey.shade100, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups: List.generate(barCount, (i) {
                    final cr = i < courtData.length ? courtData[i] : 0.0;
                    final pr = i < profits.length ? profits[i] : 0.0;
                    return BarChartGroupData(
                      x: i,
                      barsSpace: 3,
                      barRods: [
                        BarChartRodData(
                          toY: cr,
                          color: ModernTheme.goldAccent,
                          width: 8,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4)),
                        ),
                        BarChartRodData(
                          toY: pr,
                          color: ModernTheme.mossGreen,
                          width: 8,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4)),
                        ),
                      ],
                    );
                  }),
                ),
                swapAnimationDuration: const Duration(milliseconds: 300),
              ),
            ),
        ]),
      );
    });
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
            child: Text(label.toUpperCase(),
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

// ════════════════════════════════════════════════════════════════
// Revenue Pie Chart — tỷ lệ Tiền Sân vs Dịch vụ
// ════════════════════════════════════════════════════════════════
class _RevenuePieChart extends StatefulWidget {
  const _RevenuePieChart();
  @override
  State<_RevenuePieChart> createState() => _RevenuePieChartState();
}

class _RevenuePieChartState extends State<_RevenuePieChart> {
  int _touched = -1;

  @override
  Widget build(BuildContext context) {
    return Consumer2<RevenueProvider, CourtProvider>(
      builder: (_, revProv, courtProv, __) {
        final cat = revProv.getRevenueByCategory();
        final courtRev = cat['court'] ?? 0;
        final svcRev = cat['service'] ?? 0;
        final total = courtRev + svcRev;
        final fmt = NumberFormat.compactCurrency(
            locale: 'vi_VN', symbol: '₫', decimalDigits: 0);

        final isAdmin =
            context.read<AuthProvider>().user?.role == 'admin';
        final courts = courtProv.courts;

        return Container(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.1)),
            boxShadow: [
              BoxShadow(
                  color: ModernTheme.neonCyan.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 4)),
            ],
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Header
            Row(children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFF9C27B0).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.pie_chart_rounded,
                    color: Color(0xFF9C27B0), size: 18),
              ),
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('REVENUE_DISTRIBUTION // BY_CATEGORY',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: ModernTheme.neonCyan,
                        fontFamily: 'monospace')),
                const Text('UNIT_SERVICES vs BASE_COURTS',
                    style: TextStyle(fontSize: 9, color: Colors.white24, fontFamily: 'monospace')),
              ]),
            ]),

            // Admin: court filter dropdown
            if (isAdmin && courts.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                decoration: InputDecoration(
                  labelText: 'Lọc theo sân',
                  isDense: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: [
                  const DropdownMenuItem(
                      value: null, child: Text('Tất cả sân')),
                  ...courts.map((c) => DropdownMenuItem(
                        value: c.id,
                        child: Text(c.name, overflow: TextOverflow.ellipsis),
                      )),
                ],
                onChanged: (courtId) {
                  if (courtId != null) {
                    revProv.fetchRevenueForCourt(courtId);
                  } else {
                    final uid = context.read<AuthProvider>().user?.id;
                    if (uid != null) revProv.startRealtimeRevenue(uid);
                  }
                },
              ),
            ],

            const SizedBox(height: 16),

            // No data state
            if (total == 0)
              SizedBox(
                height: 140,
                child: Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.pie_chart_outline,
                            size: 40, color: Colors.grey.shade300),
                        const SizedBox(height: 8),
                        Text('Chưa có dữ liệu doanh thu',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade400)),
                      ]),
                ),
              )
            else
              Row(children: [
                // Pie chart
                SizedBox(
                  height: 140,
                  width: 140,
                  child: PieChart(
                    PieChartData(
                      pieTouchData: PieTouchData(
                        touchCallback: (event, response) {
                          setState(() {
                            if (!event.isInterestedForInteractions ||
                                response == null ||
                                response.touchedSection == null) {
                              _touched = -1;
                            } else {
                              _touched =
                                  response.touchedSection!.touchedSectionIndex;
                            }
                          });
                        },
                      ),
                      sectionsSpace: 3,
                      centerSpaceRadius: 32,
                      sections: _buildSections(courtRev, svcRev, total),
                    ),
                    swapAnimationDuration: const Duration(milliseconds: 300),
                  ),
                ),
                const SizedBox(width: 20),
                // Legend + values
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _PieLegendRow(
                        color: ModernTheme.mossGreen,
                        label: 'Tiền sân',
                        value: fmt.format(courtRev),
                        percent: total > 0 ? (courtRev / total * 100) : 0,
                      ),
                      const SizedBox(height: 12),
                      _PieLegendRow(
                        color: ModernTheme.goldAccent,
                        label: 'Dịch vụ',
                        value: fmt.format(svcRev),
                        percent: total > 0 ? (svcRev / total * 100) : 0,
                      ),
                      const Divider(height: 20),
                      Row(children: [
                        const Text('Tổng: ',
                            style: TextStyle(fontSize: 11, color: Colors.grey)),
                        Text(fmt.format(total),
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.bold)),
                      ]),
                    ],
                  ),
                ),
              ]),
          ]),
        );
      },
    );
  }

  List<PieChartSectionData> _buildSections(
      double courtRev, double svcRev, double total) {
    final courtPct = total > 0 ? (courtRev / total * 100).toDouble() : 0.0;
    final svcPct = total > 0 ? (svcRev / total * 100).toDouble() : 0.0;

    return [
      if (courtRev > 0)
        PieChartSectionData(
          value: courtPct,
          color: ModernTheme.mossGreen,
          radius: _touched == 0 ? 52.0 : 44.0,
          title: courtPct >= 10 ? '${courtPct.toStringAsFixed(0)}%' : '',
          titleStyle: const TextStyle(
              fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
        ),
      if (svcRev > 0)
        PieChartSectionData(
          value: svcPct,
          color: ModernTheme.goldAccent,
          radius: _touched == 1 ? 52.0 : 44.0,
          title: svcPct >= 10 ? '${svcPct.toStringAsFixed(0)}%' : '',
          titleStyle: const TextStyle(
              fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
        ),
    ];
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
            Text(label.toUpperCase(),
                style: const TextStyle(fontSize: 10, color: Colors.white24, fontFamily: 'monospace', fontWeight: FontWeight.bold)),
            Text(value,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white, fontFamily: 'monospace')),
          ]),
        ),
        Text('${percent.toStringAsFixed(1)}%',
            style: TextStyle(
                fontSize: 10, color: color, fontWeight: FontWeight.w900, fontFamily: 'monospace')),
      ]);
}

// ════════════════════════════════════════════════════════════════
// Booking Heatmap — dùng recentBookings từ RevenueStats
// ════════════════════════════════════════════════════════════════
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
          // Dùng booking_time — KHÔNG dùng created_at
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
            Text('BOOKING_HEATMAP // RELATIVE_DENSITY',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: ModernTheme.neonCyan,
                    fontFamily: 'monospace')),
            const Text('SATURATION = BOOKING_INTENSITY',
                style: TextStyle(fontSize: 9, color: Colors.white24, fontFamily: 'monospace')),
          ]),
        ]),
        const SizedBox(height: 14),
        if (!hasData)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text('Chưa đủ dữ liệu booking để vẽ heatmap',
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
                                  ? '${days[dow]} ${hours[hIdx]}:00 · $count booking'
                                  : '${days[dow]} ${hours[hIdx]}:00 · trống',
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
                const Text('Ít',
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
                const Text('Nhiều',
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
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.2)),
          boxShadow: [
            BoxShadow(
                color: color.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 3)),
          ],
        ),
        clipBehavior: Clip.none,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(), // 🚀 Standard scroll physics to prevent rigid overflow
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  const Spacer(),
                ],
              ),
              const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w900, color: color, fontFamily: 'monospace')),
            ),
              Text(label.toUpperCase(),
                style: TextStyle(
                    fontSize: 9,
                    color: Colors.white.withValues(alpha: 0.4),
                    fontFamily: 'monospace',
                    overflow: TextOverflow.ellipsis,
                    fontWeight: FontWeight.bold),
                maxLines: 1),
          ],
        ),
      ),
    );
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
              Text(label.toUpperCase(),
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
    final fmt = DateFormat('d MMM · h:mm a');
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
        title: Text(match.courtName?.toUpperCase() ?? 'MATCH_LOG_ENTRY',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, fontFamily: 'monospace', color: Colors.white)),
        subtitle: Text(
            match.matchTime != null
                ? fmt.format(match.matchTime!).toUpperCase()
                : 'TIME_PENDING',
            style: TextStyle(fontSize: 10, fontFamily: 'monospace', color: Colors.white.withValues(alpha: 0.5))),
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

// ════════════════════════════════════════════════════════════════
// Courts Tab - Full Screen Map Overhaul
// ════════════════════════════════════════════════════════════════
class _CourtsTab extends StatefulWidget {
  final List<Court> courts;
  final MapController mapController;
  final Position? currentPosition;
  final Function(LatLng, double) animatedMove;
  final VoidCallback onSeeAll;

  const _CourtsTab({
    required this.courts,
    required this.mapController,
    this.currentPosition,
    required this.animatedMove,
    required this.onSeeAll,
  });

  @override
  State<_CourtsTab> createState() => _CourtsTabState();
}

class _CourtsTabState extends State<_CourtsTab> {
  Court? _selectedCourt;
  List<CourtService>? _services;
  bool _loadingServices = false;

  Future<void> _handleMarkerTap(Court court) async {
    widget.animatedMove(LatLng(court.latitude, court.longitude), 15.0);
    setState(() {
      _selectedCourt = court;
      _services = null;
      _loadingServices = true;
    });

    try {
      final services = await context.read<CourtProvider>().loadCourtServices(court.id);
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

  @override
  Widget build(BuildContext context) {
    if (widget.courts.isEmpty) {
      final l10n = AppLocalizations.of(context)!;
      return EmptyState(
        icon: Icons.add_location_alt_rounded,
        title: l10n.noCourtsYet,
        subtitle: l10n.addFirstCourt,
        actionLabel: l10n.addCourt,
        onAction: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddCourtScreen()),
        ).then((_) => context.read<CourtProvider>().loadCourts()),
      );
    }

    return Stack(
      children: [
          ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              1.8, 0,    0,    0, -30,
              0,    1.8, 0,    0, -30,
              0,    0,    1.8, 0, -30,
              0,    0,    0,    1, 0,
            ]),
            child: MapHudOverlay(
              child: FlutterMap(
                mapController: widget.mapController,
                options: MapOptions(
                  initialCenter: LatLng(widget.courts.first.latitude, widget.courts.first.longitude),
                  initialZoom: 13,
                  onTap: (_, __) => setState(() => _selectedCourt = null),
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_nolabels/{z}/{x}/{y}{r}.png',
                    subdomains: const ['a', 'b', 'c', 'd'],
                    userAgentPackageName: 'com.pickleball.app',
                    retinaMode: RetinaMode.isHighDensity(context),
                    tileProvider: CancellableNetworkTileProvider(),
                  ),
                  MarkerLayer(
                    markers: [
                      // User Position Blue Dot
                      if (widget.currentPosition != null)
                        Marker(
                          point: LatLng(widget.currentPosition!.latitude, widget.currentPosition!.longitude),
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
                                decoration: const BoxDecoration(color: Colors.blue, shape: BoxShape.circle),
                              ),
                            ),
                          ),
                        ),
                      // Court Markers using RippleMarker
                      ...widget.courts.map((court) => Marker(
                            point: LatLng(court.latitude, court.longitude),
                            width: 80,
                            height: 80,
                            child: RippleMarker(
                              count: court.units.length,
                              onTap: () => _handleMarkerTap(court),
                              isSelected: _selectedCourt?.id == court.id,
                            ),
                          )),
                    ],
                  ),
                  // ── 03. Ultra-Slim & Deep Grey Label Stack ────────
                  // Layer A: Ghostly Cyan Halo Glow (sigma 1.0, opacity 0.1)
                  TileLayer(
                    urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_only_labels/{z}/{x}/{y}{r}.png',
                    subdomains: const ['a', 'b', 'c', 'd'],
                    userAgentPackageName: 'com.pickleball.app',
                    retinaMode: RetinaMode.isHighDensity(context),
                    tileBuilder: (context, tileWidget, tile) {
                      return ColorFiltered(
                        colorFilter: ColorFilter.mode(const Color(0xFF00E5FF).withValues(alpha: 0.1), BlendMode.srcIn),
                        child: ImageFiltered(
                          imageFilter: ImageFilter.blur(sigmaX: 1.0, sigmaY: 1.0),
                          child: tileWidget,
                        ),
                      );
                    },
                  ),
                  // Layer B: Single Sharp Neutral Grey Layer (0xFF808080)
                  TileLayer(
                    urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_only_labels/{z}/{x}/{y}{r}.png',
                    subdomains: const ['a', 'b', 'c', 'd'],
                    userAgentPackageName: 'com.pickleball.app',
                    retinaMode: RetinaMode.isHighDensity(context),
                    tileBuilder: (context, tileWidget, tile) {
                      return ColorFiltered(
                        colorFilter: const ColorFilter.mode(Color(0xFF808080), BlendMode.srcIn),
                        child: tileWidget,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          // ── Float Controls ────────────────────────────────────────
          Positioned(
            right: 16,
            bottom: 140, // Avoid overlapping with _CourtDetailPopup
            child: Column(
              children: [
                _MapFab(
                  icon: Icons.my_location,
                  onPressed: () {
                    if (widget.currentPosition != null) {
                      widget.animatedMove(
                        LatLng(widget.currentPosition!.latitude, widget.currentPosition!.longitude),
                        15.0,
                      );
                    }
                  },
                ),
                const SizedBox(height: 8),
                _MapFab(icon: Icons.zoom_out_map, onPressed: widget.onSeeAll),
                const SizedBox(height: 16),
                FloatingActionButton(
                  heroTag: 'add_new_court',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddCourtScreen()),
                  ).then((_) => context.read<CourtProvider>().loadCourts()),
                  backgroundColor: ModernTheme.mossGreen,
                  foregroundColor: Colors.white,
                  elevation: 6,
                  child: const Icon(Icons.add_location_alt_rounded),
                ),
              ],
            ),
          ),

          // ── Detail InfoWindow Blur ───────────────────────────────
          if (_selectedCourt != null)
            Positioned(
              bottom: 20,
              left: 16,
              right: 16,
              child: _CourtDetailPopup(
                court: _selectedCourt!,
                services: _services,
                loading: _loadingServices,
                onEdit: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => EditCourtScreen(court: _selectedCourt!)),
                ).then((_) {
                  setState(() => _selectedCourt = null);
                  context.read<CourtProvider>().loadCourts();
                }),
              ),
            ),
        ],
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
      backgroundColor: Colors.black.withValues(alpha: 0.7),
      foregroundColor: ModernTheme.neonCyan,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: ModernTheme.neonCyan.withValues(alpha: 0.3)),
      ),
      child: Icon(icon, size: 18),
    );
  }
}

class _CourtDetailPopup extends StatelessWidget {
  final Court court;
  final List<CourtService>? services;
  final bool loading;
  final VoidCallback onEdit;

  const _CourtDetailPopup({
    required this.court,
    this.services,
    required this.loading,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.2)),
        boxShadow: [BoxShadow(color: ModernTheme.neonCyan.withValues(alpha: 0.05), blurRadius: 20, offset: const Offset(0, 10))],
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: court.imageUrl != null
                ? Image.network(court.imageUrl!, width: 90, height: 90, fit: BoxFit.cover)
                : Container(
                    width: 90,
                    height: 90,
                    color: ModernTheme.ivory,
                    child: const Icon(Icons.sports_tennis, color: ModernTheme.mossGreen),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(court.name.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: Colors.white, fontFamily: 'monospace')),
                Text(court.address.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.5), fontFamily: 'monospace')),
                const SizedBox(height: 8),
                if (loading)
                  const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                else if (services != null)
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
          IconButton(
            onPressed: onEdit,
            icon: const Icon(Icons.edit_note, color: ModernTheme.mossGreen, size: 28),
            style: IconButton.styleFrom(backgroundColor: ModernTheme.mossGreen.withValues(alpha: 0.1)),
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
    final lower = name.toLowerCase();
    if (lower.contains('wifi')) iconData = Icons.wifi;
    if (lower.contains('xe') || lower.contains('parking')) iconData = Icons.local_parking;
    if (lower.contains('nước') || lower.contains('uống') || lower.contains('cafe')) iconData = Icons.local_cafe;
    if (lower.contains('tắm') || lower.contains('shower')) iconData = Icons.shower;
    if (lower.contains('giày') || lower.contains('vợt')) iconData = Icons.shopping_bag;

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

// ════════════════════════════════════════════════════════════════
// Matches Tab
// ════════════════════════════════════════════════════════════════
class _MatchesTab extends StatelessWidget {
  final List<MatchModel> matches;
  const _MatchesTab({required this.matches});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final userId = context.read<AuthProvider>().user?.id;

    if (matches.isEmpty) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.sports_tennis_outlined, size: 64, color: Colors.white10),
          const SizedBox(height: 16),
          Text(l10n.noOpenMatchesCourts,
              style: const TextStyle(color: Colors.white38, fontFamily: 'monospace')),
          const SizedBox(height: 24),
          // ── Empty State CTA ──────────────────────────────────────────
          SizedBox(
            width: 220,
            child: ElevatedButton.icon(
              onPressed: () => _handleCreateMatch(context, userId),
              style: ElevatedButton.styleFrom(
                backgroundColor: ModernTheme.neonCyan.withValues(alpha: 0.1),
                foregroundColor: ModernTheme.neonCyan,
                side: const BorderSide(color: ModernTheme.neonCyan),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.rocket_launch_rounded),
              label: const Text('TẠO PHÒNG GAME MỚI', 
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 0.5)),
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
                  border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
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
                      m.title?.toUpperCase() ?? 
                      (m.courtName != null ? 'KÈO TẠI ${m.courtName!.toUpperCase()}' : 'MATCH_LOG_ENTRY #${m.id.substring(0, 5)}'),
                      style: const TextStyle(fontWeight: FontWeight.w900, fontFamily: 'monospace', fontSize: 13, color: ModernTheme.neonCyan)),
                  subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (m.matchTime != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2, bottom: 4),
                            child: Text(fmt.format(m.matchTime!).toUpperCase(),
                                style: const TextStyle(fontSize: 10, fontFamily: 'monospace', color: Colors.white54)),
                          ),
                        
                        // ── Badges ──────────────────────────────────────────
                        Row(children: [
                          _DashboardBadge(
                              label: m.matchType?.toUpperCase() ?? 'GIAO LƯU',
                              color: ModernTheme.neonCyan),
                          const SizedBox(width: 6),
                          _DashboardBadge(
                              label: m.skillLevel?.toUpperCase() ?? 'OPEN',
                              color: ModernTheme.goldAccent),
                        ]),
                        
                        const SizedBox(height: 6),
                        Text(
                            'HOST: ${m.hostName?.toUpperCase() ?? "UNKNOWN"} · ${m.playerCount}/${m.capacity} UNITS',
                            style:
                                const TextStyle(fontSize: 9, color: Colors.white24, fontFamily: 'monospace')),
                        
                        if (m.notes != null && m.notes!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '“${m.notes}”',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10, color: Colors.white38, fontStyle: FontStyle.italic),
                            ),
                          ),

                        if (m.status == 'in_progress')
                          Container(
                            margin: const EdgeInsets.only(top: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                                color:
                                    ModernTheme.accentGreen.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(4)),
                            child: const Text('ĐANG DIỄN RA',
                                style: TextStyle(
                                    fontSize: 9,
                                    color: ModernTheme.accentGreen,
                                    fontWeight: FontWeight.w900,
                                    fontFamily: 'monospace')),
                          ),
                      ]),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
        // ── Persistent FAB ──────────────────────────────────────────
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
          Text('Quản lý Trận đấu',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 8),
          Text(m.courtName ?? l10n.matchLabel,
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
                        content: Text('▶️ Trận đấu đã bắt đầu')));
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ModernTheme.accentGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Bắt đầu Trận đấu',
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
                        content: Text('✅ Trận đấu đã kết thúc')));
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ModernTheme.bordeaux,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Kết thúc Trận đấu',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════
// Daily Summary Dialog
// ════════════════════════════════════════════════════════════════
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
            todayBookings++;
            double svcRev = 0;
            final srv = b['services_selected'];
            if (srv != null) {
              try {
                List services = srv is String
                    ? (srv.isNotEmpty ? List.from(srv as dynamic) : [])
                    : (srv as List);
                for (final s in services) {
                  svcRev += (s['price'] as num?)?.toDouble() ?? 0.0;
                }
              } catch (_) {}
            }
            todayServiceRev += svcRev;
            todayCourtRev += total - svcRev;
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
    String peakHour = '—';
    if (hourCount.isNotEmpty) {
      final peak =
          hourCount.entries.reduce((a, b) => a.value > b.value ? a : b);
      peakHour = '${peak.key}:00 – ${peak.key + 1}:00 (${peak.value} lượt)';
    }

    String dayRating;
    if (todayBookings == 0) {
      dayRating = '😴 Ngày yên tĩnh';
    } else if (todayBookings < 5) {
      dayRating = '🌱 Ngày bình thường';
    } else if (todayBookings < 10) {
      dayRating = '🔥 Ngày sôi động';
    } else {
      dayRating = '🏆 Ngày xuất sắc!';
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
            border: Border.all(color: ModernTheme.neonCyan.withValues(alpha: 0.3)),
          ),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.summarize_outlined,
                  color: ModernTheme.neonCyan, size: 22),
              const SizedBox(width: 10),
              const Text('STATUS_SUMMARY_REPORT',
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
              _SummarySection(title: '💰 Doanh thu hôm nay'),
              _SummaryRow(
                  label: 'Tổng doanh thu',
                  value: '${fmt.format(todayRevenue)} ₫',
                  highlight: true),
              _SummaryRow(
                  label: '  ├ Tiền sân',
                  value: '${fmt.format(todayCourtRev)} ₫'),
              _SummaryRow(
                  label: '  └ Dịch vụ đi kèm',
                  value: '${fmt.format(todayServiceRev)} ₫'),
              const SizedBox(height: 14),
              _SummarySection(title: '📋 Lượt đặt sân'),
              _SummaryRow(
                  label: 'Tổng số booking',
                  value: '$todayBookings lượt',
                  highlight: true),
              _SummaryRow(
                  label: 'Trận đang diễn ra',
                  value: '${openMatches.length} trận'),
              _SummaryRow(
                  label: 'Doanh thu TB/booking',
                  value: todayBookings > 0
                      ? '${fmt.format(todayRevenue / todayBookings)} ₫'
                      : '—'),
              const SizedBox(height: 14),
              _SummarySection(title: '⏰ Khung giờ cao điểm'),
              _SummaryRow(label: 'Giờ nhiều booking nhất', value: peakHour),
              if (totalProfitToday > 0) ...[
                const Divider(height: 20, thickness: 0.5),
                _SummarySection(title: '💹 Lợi nhuận hàng hoá hôm nay'),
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
                      ? ' ✅'
                      : gm >= 15
                          ? ' ⚠️'
                          : ' 🔴';
                  return _SummaryRow(
                    label: 'Biên lợi nhuận gộp',
                    value: '${gm.toStringAsFixed(1)}%$gmLabel',
                    highlight: true,
                    valueColor: gmColor,
                    note: '(Giá bán − Giá vốn) ÷ Giá bán × 100',
                  );
                }),
              ],
              if (topSelling.isNotEmpty) ...[
                const Divider(height: 20, thickness: 0.5),
                _SummarySection(title: '🏅 Top 3 sản phẩm bán chạy hôm nay'),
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
                              Text(item.productName,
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
                _SummarySection(title: '📈 So sánh kỳ hiện tại'),
                _SummaryRow(
                    label: 'Tổng doanh thu',
                    value: '${fmt.format(stats!.totalRevenue)} ₫'),
                _SummaryRow(
                    label: 'Tổng booking',
                    value: '${stats!.totalBookings} lượt'),
                if (stats!.totalBookings > 0)
                  _SummaryRow(
                      label: 'TB doanh thu/booking',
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
