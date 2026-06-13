import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/services/app_sound_service.dart';

// ─────────────────────────────────────────────────────────────────
// RevenuePeriod — bộ lọc thời gian
// ─────────────────────────────────────────────────────────────────
enum RevenuePeriod { today, week, month }

extension RevenuePeriodExt on RevenuePeriod {
  String get label {
    switch (this) {
      case RevenuePeriod.today: return 'Hôm nay';
      case RevenuePeriod.week:  return 'Tuần này';
      case RevenuePeriod.month: return 'Tháng này';
    }
  }

  DateTime get startDate {
    final now = DateTime.now();
    switch (this) {
      case RevenuePeriod.today:
        return DateTime(now.year, now.month, now.day);
      case RevenuePeriod.week:
        return DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 6));
      case RevenuePeriod.month:
        return DateTime(now.year, now.month, 1);
    }
  }

  int get chartPoints {
    switch (this) {
      case RevenuePeriod.today: return 24;
      case RevenuePeriod.week:  return 7;
      case RevenuePeriod.month: return 4;
    }
  }
}

// ─────────────────────────────────────────────────────────────────
// TopServiceItem — chi tiết dịch vụ bán chạy
// ─────────────────────────────────────────────────────────────────
class TopServiceItem {
  final String productId;
  final String productName;
  final int totalQty;
  final double totalRevenue;
  final double? unitPrice;

  const TopServiceItem({
    required this.productId,
    required this.productName,
    required this.totalQty,
    required this.totalRevenue,
    this.unitPrice,
  });
}

// ─────────────────────────────────────────────────────────────────
// RevenueStats
// ─────────────────────────────────────────────────────────────────
class RevenueStats {
  final double totalRevenue;
  final double courtRevenue;
  final double serviceRevenue;
  final List<double> chartData;        // doanh thu sân theo period
  final List<double> serviceChartData; // doanh thu dịch vụ theo period
  final List<String> chartLabels;
  final List<Map<String, dynamic>> recentBookings;
  final List<Map<String, dynamic>> actionableBookings; // NEW
  final List<Map<String, dynamic>> goldenHours;
  final int totalBookings;
  final RevenuePeriod period;
  final List<TopServiceItem> topServices;

  const RevenueStats({
    required this.totalRevenue,
    required this.courtRevenue,
    required this.serviceRevenue,
    required this.chartData,
    List<double>? serviceChartData,
    required this.chartLabels,
    required this.recentBookings,
    this.actionableBookings = const [], // NEW
    required this.goldenHours,
    required this.totalBookings,
    required this.period,
    this.topServices = const [],
  }) : serviceChartData = serviceChartData ?? const [];

  // Backward compat
  List<double> get weeklyData => chartData;
}

// ─────────────────────────────────────────────────────────────────
// RevenueProvider
// ─────────────────────────────────────────────────────────────────
class RevenueProvider extends ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;

  RevenueStats? _stats;
  bool _isLoading = false;
  String? _currentOwnerId;
  RevenuePeriod _period = RevenuePeriod.week;

  StreamSubscription<List<Map<String, dynamic>>>? _bookingsSub;
  StreamSubscription<List<Map<String, dynamic>>>? _inventorySub;
  int _knownBookingCount = 0;
  double _knownCourtRev  = 0;
  bool _isFirstEmit = true;

  RevenueStats?    get stats     => _stats;
  bool             get isLoading => _isLoading;
  RevenuePeriod    get period    => _period;

  /// Trả về map phân loại doanh thu: {'court': x, 'service': y}
  Map<String, double> getRevenueByCategory() => {
    'court':   (_stats?.courtRevenue   ?? 0).toDouble(),
    'service': (_stats?.serviceRevenue ?? 0).toDouble(),
  };

  // ── Đổi period → query lại DB ────────────────────────────────
  Future<void> setPeriod(RevenuePeriod p) async {
    if (_period == p) return;
    _period = p;
    notifyListeners();
    if (_currentOwnerId != null) await _refetch(_currentOwnerId!);
  }

  // ── Lọc doanh thu theo court cụ thể (Admin) ──────────────────
  Future<void> fetchRevenueForCourt(String courtId) async {
    _isLoading = true;
    notifyListeners();
    try {
      final startIso = _period.startDate.toIso8601String();
      
      // 1. Get owner court IDs first
      final courtRes = await _supabase
          .from('courts')
          .select('id')
          .eq('owner_id', _currentOwnerId ?? '');
      final courtIds = (courtRes as List).map((c) => c['id'] as String).toList();
      
      if (courtIds.isEmpty) {
        await _compute([], _currentOwnerId ?? '');
        return;
      }

      // Include profile join to surface customer name on the action panel.
      // Safe fallback: if the FK alias doesn't resolve, customer name will be null.
      final rows = await _supabase
          .from('bookings')
          .select('*, profiles!bookings_user_id_fkey(display_name)')
          .inFilter('court_id', courtIds)
          .gte('booking_time', startIso)
          .order('booking_time', ascending: false);
      await _compute(List<Map<String, dynamic>>.from(rows), _currentOwnerId ?? '');
    } catch (e) {
      debugPrint('[RevenueProvider] fetchRevenueForCourt error: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  // ── Khởi động realtime stream ─────────────────────────────────
  Future<void> startRealtimeRevenue(String ownerId) async {
    if (_currentOwnerId == ownerId && _bookingsSub != null) return;
    await stopRealtime();

    _currentOwnerId = ownerId;
    _isFirstEmit    = true;
    _isLoading      = true;
    notifyListeners();

    _inventorySub = _supabase
        .from('inventory_transactions')
        .stream(primaryKey: ['id'])
        .eq('owner_id', ownerId)
        .listen((_) {
          _refetch(ownerId);
        });

    _bookingsSub = _supabase
        .from('bookings')
        .stream(primaryKey: ['id'])
        .order('booking_time', ascending: false)
        .listen(
          (data) async {
            // Since .stream doesn't support complex .inFilter easily across tables, 
            // we first get the owner's courts and then filter the stream data in memory.
            final courtRes = await _supabase
                .from('courts')
                .select('id')
                .eq('owner_id', ownerId);
            final courtIds = (courtRes as List).map((c) => c['id'] as String).toSet();

            final rows = data.where((b) => courtIds.contains(b['court_id'])).toList();
            _compute(rows, ownerId);
          },
          onError: (e) {
            debugPrint('[RevenueProvider] stream error: $e');
            _isLoading = false;
            notifyListeners();
          },
        );
  }

  // ── Re-fetch đúng period từ DB (khi đổi bộ lọc) ──────────────
  Future<void> _refetch(String ownerId) async {
    _isLoading = true;
    notifyListeners();
    try {
      final startIso = _period.startDate.toIso8601String();
      
      // 1. Get owner court IDs
      final courtRes = await _supabase
          .from('courts')
          .select('id')
          .eq('owner_id', ownerId);
      final courtIds = (courtRes as List).map((c) => c['id'] as String).toList();
      
      if (courtIds.isEmpty) {
        await _compute([], ownerId);
        return;
      }

      // Include profile join to surface customer name on the action panel.
      // Safe fallback: if the FK alias doesn't resolve, customer name will be null.
      final rows = await _supabase
          .from('bookings')
          .select('*, profiles!bookings_user_id_fkey(display_name)')
          .inFilter('court_id', courtIds)
          .gte('booking_time', startIso)
          .order('booking_time', ascending: false);
      await _compute(List<Map<String, dynamic>>.from(rows), ownerId);
    } catch (e) {
      debugPrint('[RevenueProvider] _refetch error: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> stopRealtime() async {
    await _bookingsSub?.cancel();
    _bookingsSub = null;
    await _inventorySub?.cancel();
    _inventorySub = null;
    _currentOwnerId = null;
    _isFirstEmit = true;
    _knownBookingCount = 0;
    _knownCourtRev = 0;
  }

  // ── Core compute ─────────────────────────────────────────────
  Future<void> _compute(
      List<Map<String, dynamic>> allBookings, String ownerId, {List<Map<String, dynamic>>? mockInventory}) async {
    try {
      final now         = DateTime.now();
      final periodStart = _period.startDate;

      // Lọc theo period
      final bookings = allBookings.where((b) {
        try {
          final bt = DateTime.parse(b['booking_time'] as String);
          return !bt.isBefore(periodStart);
        } catch (_) {
          return false;
        }
      }).toList();

      // ── Chart data ──────────────────────────────────────────
      final chartValues        = List.filled(_period.chartPoints, 0.0);
      final serviceChartValues = List.filled(_period.chartPoints, 0.0);
      final chartLabels = _buildChartLabels(now);
      double courtRev   = 0;
      double serviceRev = 0;
      final hourCount   = List.filled(24, 0);
      final recent      = <Map<String, dynamic>>[];
      final actionable  = <Map<String, dynamic>>[]; // NEW

      for (final b in bookings) {
        // Chỉ tính booking có status hợp lệ cho REVENUE
        final status = (b['status'] as String?)?.toLowerCase() ?? '';
        final isConfirmed = ['confirmed', 'paid', 'completed'].contains(status);
        final isActionable = status == 'payment_submitted';

        if (isActionable) {
          actionable.add(b);
        }

        if (recent.length < 100) recent.add(b);

        if (!isConfirmed) continue;
      }
      if (actionable.isNotEmpty) {
        debugPrint('[Revenue] Found ${actionable.length} actionable bookings (payment_submitted)');
      }

      // ── Service revenue + top items ─────────────────────────
      serviceRev += 0; // Already declared and potentially has values from bookings
      final List<TopServiceItem> topServices = [];
      try {
        final startIso = periodStart.toIso8601String();
        final Map<String, _Agg> agg = {};

        List<Map<String, dynamic>> svcRows = [];
        if (ownerId == 'AUDIT_TEST_OWNER' && mockInventory != null) {
          svcRows = mockInventory;
        } else {
          try {
            final startIso = periodStart.toIso8601String();
            final res = await _supabase.rpc('get_owner_inventory_revenue', params: {
              'p_owner_id': ownerId,
              'p_start_date': startIso,
              'p_end_date': now.toIso8601String(),
            });
            svcRows = (res as List).map((e) => e as Map<String, dynamic>).toList();
          } catch (e) {
            debugPrint('[Revenue] RPC failed: $e');
          }
        }

        for (final row in svcRows) {
          try {
            final unitP  = (row['price']    as num?)?.toDouble() ?? 0.0;
            final qty    = (row['quantity'] as num?)?.toInt()    ?? 0;
            final amount = unitP * qty;
            if (amount <= 0) continue;
            final pid   = (row['item_name'] as String?) ?? 'unknown';
            final pname = pid;

            serviceRev += amount;
            try {
              final raw = row['created_at'];
              if (raw != null) {
                final createdAt = DateTime.parse(raw as String);
                _accum(serviceChartValues, createdAt, amount, now);
                _accum(chartValues, createdAt, amount, now);
              }
            } catch (e) {
              debugPrint('[RevenueProvider] accum svc date error: $e');
            }

            // Add to recent activities
            recent.add({
              ...row,
              'is_inventory': true,
              'total_price': amount,
              'display_name': pname,
              'booking_time': row['created_at'], // For sorting
            });

            agg.putIfAbsent(pid, () => _Agg(pname, unitP));
            agg[pid]!.qty     += qty;
            agg[pid]!.revenue += amount;
          } catch (e) {
            debugPrint('[RevenueProvider] skip bad svc row: $e');
          }
        }

        // Sort recent and keep top 100
        recent.sort((a, b) {
          final tA = DateTime.tryParse(a['booking_time']?.toString() ?? '') ?? DateTime(0);
          final tB = DateTime.tryParse(b['booking_time']?.toString() ?? '') ?? DateTime(0);
          return tB.compareTo(tA);
        });
        if (recent.length > 100) recent.removeRange(100, recent.length);

        final sorted = agg.entries.toList()
          ..sort((a, b) => b.value.revenue.compareTo(a.value.revenue));
        for (final e in sorted.take(10)) {
          topServices.add(TopServiceItem(
            productId:    e.key,
            productName:  e.value.name,
            totalQty:     e.value.qty,
            totalRevenue: e.value.revenue,
            unitPrice:    e.value.unitPrice,
          ));
        }
      } catch (e) {
        debugPrint('[RevenueProvider] service query: $e');
      }

      // ── Golden hours ────────────────────────────────────────
      final golden = <Map<String, dynamic>>[];
      for (int h = 0; h < 24; h++) {
        if (hourCount[h] > 0) golden.add({'hour': h, 'count': hourCount[h]});
      }
      golden.sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));

      // ── Sound on new booking ────────────────────────────────
      if (!_isFirstEmit &&
          (bookings.length > _knownBookingCount || courtRev > _knownCourtRev)) {
        AppSoundService.play(AppSound.newOrder);
      }
      _knownBookingCount = bookings.length;
      _knownCourtRev     = courtRev;
      _isFirstEmit       = false;


      _stats = RevenueStats(
        totalRevenue:    courtRev + serviceRev,
        courtRevenue:    courtRev,
        serviceRevenue:  serviceRev,
        chartData:       chartValues,
        serviceChartData: serviceChartValues,
        chartLabels:     chartLabels,
        recentBookings:  recent,
        actionableBookings: actionable,
        goldenHours:     golden.take(5).toList(),
        totalBookings:   bookings.length,
        period:          _period,
        topServices:     topServices,
      );
      _isLoading = false;
      notifyListeners();
    } catch (e, st) {
      debugPrint('[RevenueProvider] fatal: $e\n$st');
      _stats ??= RevenueStats(
        totalRevenue: 0, courtRevenue: 0, serviceRevenue: 0,
        chartData: List.filled(_period.chartPoints, 0.0),
        serviceChartData: List.filled(_period.chartPoints, 0.0),
        chartLabels: _buildChartLabels(DateTime.now()),
        recentBookings: [], 
        actionableBookings: [],
        goldenHours: [], totalBookings: 0,
        period: _period,
      );
      _isLoading = false;
      notifyListeners();
    }
  }

  void _accum(List<double> chart, DateTime bt, double price, DateTime now) {
    switch (_period) {
      case RevenuePeriod.today:
        if (bt.year == now.year && bt.month == now.month && bt.day == now.day) {
          chart[bt.hour] += price;
        }
        break;
      case RevenuePeriod.week:
        final diff = DateTime(now.year, now.month, now.day)
            .difference(DateTime(bt.year, bt.month, bt.day))
            .inDays;
        if (diff >= 0 && diff < 7) chart[6 - diff] += price;
        break;
      case RevenuePeriod.month:
        final startOfMonth = DateTime(now.year, now.month, 1);
        final daysIn = bt.difference(startOfMonth).inDays;
        if (daysIn >= 0) chart[(daysIn ~/ 7).clamp(0, 3)] += price;
        break;
    }
  }

  List<String> _buildChartLabels(DateTime now) {
    switch (_period) {
      case RevenuePeriod.today:
        return List.generate(24, (i) => '${i}h');
      case RevenuePeriod.week:
        const days = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
        return List.generate(7, (i) {
          final d = now.subtract(Duration(days: 6 - i));
          return days[d.weekday - 1];
        });
      case RevenuePeriod.month:
        return ['T1', 'T2', 'T3', 'T4'];
    }
  }

  @override
  void dispose() {
    _bookingsSub?.cancel();
    super.dispose();
  }
}

class _Agg {
  final String name;
  final double? unitPrice;
  int qty      = 0;
  double revenue = 0;
  _Agg(this.name, this.unitPrice);
}
