import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ─────────────────────────────────────────────────────────────────
// StaffRevenuePeriod
// ─────────────────────────────────────────────────────────────────
enum StaffRevenuePeriod { today, week, month }

extension StaffRevenuePeriodExt on StaffRevenuePeriod {
  String get label {
    switch (this) {
      case StaffRevenuePeriod.today: return 'Hôm nay';
      case StaffRevenuePeriod.week:  return 'Tuần này';
      case StaffRevenuePeriod.month: return 'Tháng này';
    }
  }

  DateTime get startDate {
    final now = DateTime.now();
    switch (this) {
      case StaffRevenuePeriod.today:
        return DateTime(now.year, now.month, now.day);
      case StaffRevenuePeriod.week:
        return DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 6));
      case StaffRevenuePeriod.month:
        return DateTime(now.year, now.month, 1);
    }
  }
}

// ─────────────────────────────────────────────────────────────────
// StaffSalesRecord — dữ liệu bán hàng theo từng nhân viên
// ─────────────────────────────────────────────────────────────────
class StaffSalesRecord {
  final String staffName;
  final int    totalOrders;     // số lệnh xuất kho(giao dịch)
  final int    totalItemsSold;  // tổng số lượng mặt hàng bán
  final double totalRevenue;    // tổng doanh thu
  final List<_TopProduct> topProducts; // top 3 mặt hàng

  const StaffSalesRecord({
    required this.staffName,
    required this.totalOrders,
    required this.totalItemsSold,
    required this.totalRevenue,
    required this.topProducts,
  });
}

class _TopProduct {
  final String name;
  final int qty;
  final double revenue;
  const _TopProduct({required this.name, required this.qty, required this.revenue});
}

// ─────────────────────────────────────────────────────────────────
// StaffRevenueProvider
// ─────────────────────────────────────────────────────────────────
class StaffRevenueProvider extends ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;

  List<StaffSalesRecord> _records = [];
  double _ownerSelfRevenue = 0;          // doanh thu do Owner tự thực hiện
  double _totalRevenue     = 0;
  bool _isLoading          = false;
  String? _error;
  StaffRevenuePeriod _period = StaffRevenuePeriod.week;
  String? _currentOwnerId;

  List<StaffSalesRecord> get records          => _records;
  double                 get ownerSelfRevenue => _ownerSelfRevenue;
  double                 get totalRevenue     => _totalRevenue;
  bool                   get isLoading        => _isLoading;
  String?                get error            => _error;
  StaffRevenuePeriod     get period           => _period;

  /// Doanh thu do staff thực hiện (toàn bộ, không tính owner)
  double get staffTotalRevenue =>
      _records.fold(0.0, (s, r) => s + r.totalRevenue);

  Future<void> load(String ownerId) async {
    if (_isLoading) return;
    _currentOwnerId = ownerId;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final startIso = _period.startDate.toIso8601String();

      final raw = await _supabase
          .from('inventory_transactions')
          .select('item_name, quantity, price, user_name, created_at')
          .eq('owner_id', ownerId)
          .eq('type', 'out')
          .gte('created_at', startIso)
          .order('created_at', ascending: false);

      final rows = List<Map<String, dynamic>>.from(raw);

      // Lấy tên chủ sân để phân tách
      final ownerProfile = await _supabase
          .from('profiles')
          .select('display_name')
          .eq('id', ownerId)
          .maybeSingle();
      final ownerName = (ownerProfile?['display_name'] as String?)?.toLowerCase().trim() ?? '';

      // Group by user_name
      final Map<String, _StaffAgg> agg = {};
      double ownerRev = 0;
      double totalRev = 0;

      for (final row in rows) {
        final unitPrice = (row['price']    as num?)?.toDouble() ?? 0.0;
        final qty       = (row['quantity'] as num?)?.toInt()    ?? 0;
        final amount    = unitPrice * qty;
        if (amount <= 0) continue;

        final rawName   = (row['user_name'] as String?)?.trim() ?? '';
        final itemName  = (row['item_name']  as String?)?.trim() ?? 'Không tên';
        totalRev += amount;

        // Phân loại: tên trống hoặc trùng owner → tính vào owner
        if (rawName.isEmpty || rawName.toLowerCase() == ownerName) {
          ownerRev += amount;
          continue;
        }

        agg.putIfAbsent(rawName, () => _StaffAgg(rawName));
        agg[rawName]!.orders += 1;
        agg[rawName]!.itemsSold += qty;
        agg[rawName]!.revenue   += amount;
        agg[rawName]!.productAgg
            .putIfAbsent(itemName, () => _ProdAgg(itemName))
            ..qty     += qty
            ..revenue += amount;
      }

      // Convert to StaffSalesRecord, sorted by revenue desc
      final list = agg.values.map((a) {
        final topP = a.productAgg.values.toList()
          ..sort((x, y) => y.revenue.compareTo(x.revenue));
        return StaffSalesRecord(
          staffName:      a.name,
          totalOrders:    a.orders,
          totalItemsSold: a.itemsSold,
          totalRevenue:   a.revenue,
          topProducts:    topP.take(3).map((p) => _TopProduct(
            name: p.name, qty: p.qty, revenue: p.revenue)).toList(),
        );
      }).toList()
        ..sort((a, b) => b.totalRevenue.compareTo(a.totalRevenue));

      _records          = list;
      _ownerSelfRevenue = ownerRev;
      _totalRevenue     = totalRev;
    } catch (e) {
      debugPrint('[StaffRevenueProvider] load error: $e');
      _error = 'Không tải được dữ liệu doanh thu.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> setPeriod(StaffRevenuePeriod p) async {
    if (_period == p) return;
    _period = p;
    notifyListeners();
    if (_currentOwnerId != null) await load(_currentOwnerId!);
  }
}

// ── Private agg helpers ────────────────────────────────────────────
class _StaffAgg {
  final String name;
  int orders    = 0;
  int itemsSold = 0;
  double revenue = 0;
  final Map<String, _ProdAgg> productAgg = {};
  _StaffAgg(this.name);
}

class _ProdAgg {
  final String name;
  int qty = 0;
  double revenue = 0;
  _ProdAgg(this.name);
}
