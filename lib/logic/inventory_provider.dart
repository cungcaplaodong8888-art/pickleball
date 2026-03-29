import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// â”€â”€ Transaction log model â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class StockTransaction {
  final String id;
  final String productId;
  final String productName;
  final String type; // 'in' | 'out'
  final String reason; // 'BÃ¡n hÃ ng' | 'Nháº­p hÃ ng' | 'Hao há»¥t'
  final int qty;
  final int stockBefore;
  final int stockAfter;
  final double price; // giÃ¡ bÃ¡n táº¡i thá»i Ä‘iá»ƒm giao dá»‹ch
  final String? userName;
  final String? note;
  final DateTime createdAt;

  StockTransaction({
    required this.id, required this.productId, required this.productName,
    required this.type, required this.reason, required this.qty,
    required this.stockBefore, required this.stockAfter,
    this.price = 0.0, this.userName, this.note, required this.createdAt,
  });

  factory StockTransaction.fromJson(Map<String, dynamic> j) => StockTransaction(
    id:          (j['id']           as String?) ?? '',
    productId:   (j['product_id']   as String?) ?? '',
    productName: (j['item_name']    as String?) ?? (j['product_name'] as String?) ?? 'KhÃ´ng tÃªn',
    type:        (j['type']         as String?) ?? 'out',
    reason:      (j['reason']       as String?) ?? '',
    qty:         (j['quantity']     as num?)?.toInt() ?? (j['qty'] as num?)?.toInt() ?? 0,
    stockBefore: (j['stock_before'] as num?)?.toInt()    ?? 0,
    stockAfter:  (j['stock_after']  as num?)?.toInt()    ?? 0,
    price:       (j['price']        as num?)?.toDouble() ?? 0.0,
    userName:    j['user_name'] as String?,
    note:        j['note']     as String?,
    createdAt:   DateTime.tryParse(j['created_at'] as String? ?? '') ?? DateTime.now(),
  );
}

// â”€â”€ Top selling product model â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class TopSellingProduct {
  final String productId;
  final String productName;
  final int totalQty;
  /// Lá»£i nhuáº­n = (giÃ¡ bÃ¡n - giÃ¡ vá»‘n) Ã— tá»•ng sá»‘ lÆ°á»£ng xuáº¥t hÃ´m nay
  final double? profitToday;

  const TopSellingProduct({
    required this.productId,
    required this.productName,
    required this.totalQty,
    this.profitToday,
  });
}

const kInventoryCategories = ['Äá»“ uá»‘ng', 'ThuÃª dá»¥ng cá»¥', 'Äá»“ Äƒn nháº¹', 'Phá»¥ kiá»‡n', 'KhÃ¡c'];

/// NgÆ°á»¡ng cá»©ng: stock < 5 â†’ mÃ u Ä‘á» + âš ï¸
const kCriticalStockThreshold = 5;

class InventoryProvider extends ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _products = [];
  List<StockTransaction> _transactions = [];
  bool _isLoading = false;
  bool _isWriting = false;
  String? _errorMessage;
  String? _successMessage;

  List<Map<String, dynamic>> get products => _products;
  List<StockTransaction> get transactions => _transactions;
  bool get isLoading => _isLoading;
  bool get isWriting => _isWriting;
  String? get errorMessage => _errorMessage;
  String? get successMessage => _successMessage;

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void clearSuccess() {
    _successMessage = null;
    notifyListeners();
  }

  Future<void> loadProducts(String ownerId) async {
    _isLoading = true; notifyListeners();
    try {
      debugPrint('[Inventory] loadProducts â†’ user: `$ownerId');
      final data = await _supabase
          .from('court_services').select()
          .eq('owner_id', ownerId)
          .order('category').order('name');
      _products = List<Map<String, dynamic>>.from(data);
      debugPrint('[Inventory] loadProducts â†’ ${_products.length} sáº£n pháº©m');
      if (_products.isNotEmpty) debugPrint('[Inventory] sample row: ${_products.first}');
    } catch (e) {
      debugPrint('[Inventory] loadProducts ERROR: $e');
    }
    _isLoading = false; notifyListeners();
  }

  Future<void> loadTransactions(String ownerId) async {
    try {
      debugPrint('[Inventory] loadTransactions â†’ user: `$ownerId');
      final data = await _supabase
          .from('inventory_transactions')
          .select()
          .eq('owner_id', ownerId)
          .order('created_at', ascending: false)
          .limit(200);
      debugPrint('[Inventory] loadTransactions â†’ ${(data as List).length} rows thÃ´');
      if (data.isNotEmpty) debugPrint('[Inventory] sample tx row: ${data.first}');
      final list = <StockTransaction>[];
      for (final j in data) {
        try {
          list.add(StockTransaction.fromJson(j as Map<String, dynamic>));
        } catch (e) {
          debugPrint('[Inventory] skip bad row: $e | data: $j');
        }
      }
      _transactions = list;
      debugPrint('[Inventory] loadTransactions â†’ parse OK: ${_transactions.length} giao dá»‹ch');
      notifyListeners();
    } catch (e) {
      debugPrint('[Inventory] loadTransactions ERROR: $e');
    }
  }

  // â”€â”€ Top N sáº£n pháº©m bÃ¡n cháº¡y nháº¥t HÃ”M NAY (type='out') â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  List<TopSellingProduct> getTopSellingToday({int top = 3}) {
    final now = DateTime.now();
    final Map<String, int> qtyByProduct = {};
    final Map<String, String> nameByProduct = {};
    final Map<String, double> revenueByProduct = {};

    for (final tx in _transactions) {
      if (tx.type != 'out') continue;
      if (tx.price <= 0) continue;
      final isToday = tx.createdAt.year == now.year &&
          tx.createdAt.month == now.month &&
          tx.createdAt.day == now.day;
      if (!isToday) continue;

      qtyByProduct[tx.productId] = (qtyByProduct[tx.productId] ?? 0) + tx.qty;
      nameByProduct[tx.productId] = tx.productName;
      revenueByProduct[tx.productId] =
          (revenueByProduct[tx.productId] ?? 0) + tx.price * tx.qty;
    }

    final sorted = qtyByProduct.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return sorted.take(top).map((e) {
      return TopSellingProduct(
        productId: e.key,
        productName: nameByProduct[e.key] ?? e.key,
        totalQty: e.value,
        profitToday: revenueByProduct[e.key],
      );
    }).toList();
  }

  /// Tá»•ng doanh thu hÃ ng hoÃ¡ hÃ´m nay (price Ã— qty xuáº¥t)
  double getTotalRevenueFromInventoryToday() {
    final now = DateTime.now();
    double totalRev = 0;
    for (final tx in _transactions) {
      if (tx.type != 'out') continue;
      if (tx.price <= 0) continue;
      final isToday = tx.createdAt.year == now.year &&
          tx.createdAt.month == now.month &&
          tx.createdAt.day == now.day;
      if (!isToday) continue;
      totalRev += tx.price * tx.qty;
    }
    return totalRev;
  }

  /// Doanh thu + lá»£i nhuáº­n theo tá»«ng ngÃ y (7 ngÃ y gáº§n nháº¥t)
  List<Map<String, dynamic>> getDailyRevenueProfitLast7Days() {
    final now = DateTime.now();
    final result = <Map<String, dynamic>>[];
    for (int i = 6; i >= 0; i--) {
      final day = DateTime(now.year, now.month, now.day).subtract(Duration(days: i));
      double rev = 0;
      for (final tx in _transactions) {
        if (tx.type != 'out') continue;
        if (tx.price <= 0) continue;
        final txDay = DateTime(tx.createdAt.year, tx.createdAt.month, tx.createdAt.day);
        if (txDay != day) continue;
        rev += tx.price * tx.qty;
      }
      result.add({'date': day, 'revenue': rev, 'profit': rev});
    }
    return result;
  }

  /// Tá»•ng lá»£i nhuáº­n hÃ´m nay tá»« táº¥t cáº£ giao dá»‹ch xuáº¥t kho
  double getTotalProfitToday() {
    return getTotalRevenueFromInventoryToday();
  }

  /// isLowStock: dÃ¹ng min_stock (cáº£nh bÃ¡o vÃ ng/cam)
  bool isLowStock(Map<String, dynamic> product) {
    final stock = product['stock'] as int? ?? 0;
    final min = product['min_stock'] as int? ?? 3;
    return stock < kCriticalStockThreshold || stock <= min;
  }

  /// isCriticalStock: stock < 5 â†’ mÃ u Ä‘á» rá»±c + âš ï¸
  bool isCriticalStock(Map<String, dynamic> product) {
    final stock = product['stock'] as int? ?? 0;
    return stock < kCriticalStockThreshold;
  }

  // â”€â”€ Core write: ghi Supabase â†’ log â†’ cáº­p nháº­t UI â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  Future<String?> _writeStock({
    required String productId, required int newStock,
    required String type, required String reason,
    required int qty, required int stockBefore,
    required String ownerId, required String productName,
    String? userName, String? note,
  }) async {
    if (_isWriting) return 'Äang xá»­ lÃ½, vui lÃ²ng chá»...';
    _isWriting = true; notifyListeners();
    try {
      // 1. Cáº­p nháº­t stock trong court_services
      await _supabase.from('court_services')
          .update({'stock': newStock}).eq('id', productId);

      // 2. Ghi log vÃ o inventory_transactions
      try {
        final productData = _products.firstWhere(
          (p) => p['id'] == productId, orElse: () => {});
        final price = (productData['price'] as num?)?.toDouble() ?? 0.0;
        await _supabase.from('inventory_transactions').insert({
          'product_id':   productId,
          'item_name':    productName,
          'owner_id':     ownerId,
          'type':         type,
          'reason':       reason,
          'quantity':     qty,
          'stock_before': stockBefore,
          'stock_after':  newStock,
          'price':        price,
          'user_name':    userName,
          'note':         note,
        });
      } catch (logErr) {
        debugPrint('[Inventory] transaction insert error: $logErr');
      }

      // 3. Cáº­p nháº­t danh sÃ¡ch sáº£n pháº©m trong bá»™ nhá»›
      final idx = _products.indexWhere((p) => p['id'] == productId);
      if (idx != -1) {
        _products[idx] = Map<String, dynamic>.from(_products[idx])..['stock'] = newStock;
      }

      // 4. ThÃªm vÃ o Ä‘áº§u danh sÃ¡ch transactions (hiá»ƒn thá»‹ ngay)
      final productData = _products.firstWhere(
        (p) => p['id'] == productId, orElse: () => {});
      final price = (productData['price'] as num?)?.toDouble() ?? 0.0;
      _transactions.insert(0, StockTransaction(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        productId: productId, productName: productName,
        type: type, reason: reason, qty: qty,
        stockBefore: stockBefore, stockAfter: newStock,
        price: price, userName: userName, note: note,
        createdAt: DateTime.now(),
      ));
      return null;
    } catch (e) {
      debugPrint('[Inventory] write error: $e');
      return 'Lá»—i káº¿t ná»‘i, vui lÃ²ng thá»­ láº¡i';
    } finally {
      _isWriting = false; notifyListeners();
    }
  }

  Future<String?> exportProduct({
    required String productId, required int qty, required String ownerId,
    String reason = 'BÃ¡n hÃ ng', String? userName, String? note,
  }) async {
    final idx = _products.indexWhere((p) => p['id'] == productId);
    if (idx == -1) return 'KhÃ´ng tÃ¬m tháº¥y sáº£n pháº©m';
    final p = _products[idx];
    final cur = p['stock'] as int? ?? 0;
    if (cur < qty) return 'Tá»“n kho khÃ´ng Ä‘á»§ (cÃ²n $cur)';
    return _writeStock(
      productId: productId, newStock: cur - qty, type: 'out', reason: reason,
      qty: qty, stockBefore: cur, ownerId: ownerId,
      productName: p['name'] as String? ?? '',
      userName: userName, note: note,
    );
  }

  Future<String?> importProduct({
    required String productId, required int qty, required String ownerId,
    String reason = 'Nháº­p hÃ ng', String? userName, String? note,
  }) async {
    final idx = _products.indexWhere((p) => p['id'] == productId);
    if (idx == -1) return 'KhÃ´ng tÃ¬m tháº¥y sáº£n pháº©m';
    final p = _products[idx];
    final cur = p['stock'] as int? ?? 0;
    return _writeStock(
      productId: productId, newStock: cur + qty, type: 'in', reason: reason,
      qty: qty, stockBefore: cur, ownerId: ownerId,
      productName: p['name'] as String? ?? '',
      userName: userName, note: note,
    );
  }

  Future<bool> deleteProduct(String productId) async {
    _isLoading = true; notifyListeners();
    try {
      debugPrint('[Inventory] deleteProduct â†’ id: $productId');
      await _supabase.from('court_services').delete().eq('id', productId);
      _products.removeWhere((p) => p['id'] == productId);
      debugPrint('[Inventory] deleteProduct Success: $productId');
      _successMessage = 'ÄÃ£ xoÃ¡ sáº£n pháº©m thÃ nh cÃ´ng.';
      return true;
    } catch (e) {
      _errorMessage = _handleSupabaseError(e, 'xÃ³a sáº£n pháº©m');
      return false;
    } finally {
      _isLoading = false; notifyListeners();
    }
  }

  Future<bool> addProduct({
    required String ownerId, required String name, required String category,
    required int stock, required double price, double? costPrice,
    int minStock = 3, String? unit,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      debugPrint('[Inventory] addProduct â†’ name: $name, user: `$ownerId, price: $price');
      final resp = await _supabase.from('court_services').insert({
        'owner_id': ownerId, 'name': name, 'category': category,
        'stock': stock, 'price': price, 'min_stock': minStock,
        'unit': unit ?? 'cÃ¡i', 'is_active': true,
        if (costPrice != null && costPrice > 0) 'cost_price': costPrice,
      }).select().single();
      debugPrint('[Inventory] addProduct Success: $name â†’ id: ${resp['id']}');
      _products.add(resp);
      _successMessage = 'ThÃªm sáº£n pháº©m "$name" thÃ nh cÃ´ng!';
      return true;
    } catch (e) {
      _errorMessage = _handleSupabaseError(e, 'thÃªm sáº£n pháº©m');
      return false;
    } finally {
      _isLoading = false; notifyListeners();
    }
  }

  Future<bool> editProduct({
    required String productId, required String name,
    required double price, double? costPrice, int? minStock, String? category,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      debugPrint('[Inventory] editProduct â†’ id: $productId, name: $name');
      final updates = <String, dynamic>{'name': name, 'price': price};
      if (costPrice != null) updates['cost_price'] = costPrice;
      if (minStock != null) updates['min_stock'] = minStock;
      if (category != null) updates['category'] = category;
      await _supabase.from('court_services').update(updates).eq('id', productId);
      final idx = _products.indexWhere((p) => p['id'] == productId);
      if (idx != -1) {
        _products[idx] = Map<String, dynamic>.from(_products[idx])..addAll(updates);
      }
      debugPrint('[Inventory] editProduct Success: $name');
      _successMessage = 'Cáº­p nháº­t "$name" thÃ nh cÃ´ng!';
      return true;
    } catch (e) {
      _errorMessage = _handleSupabaseError(e, 'cáº­p nháº­t sáº£n pháº©m');
      return false;
    } finally {
      _isLoading = false; notifyListeners();
    }
  }

  // â”€â”€ Helper: xá»­ lÃ½ lá»—i Supabase â†’ tráº£ vá» message thÃ¢n thiá»‡n â”€â”€â”€â”€â”€â”€
  String _handleSupabaseError(dynamic error, String action) {
    debugPrint('[Inventory Error] $action: $error');
    if (error is PostgrestException) {
      switch (error.code) {
        case '23505': return 'Dá»¯ liá»‡u Ä‘Ã£ tá»“n táº¡i (TrÃ¹ng mÃ£ hoáº·c tÃªn).';
        case '42P01': return 'Lá»—i há»‡ thá»‘ng: KhÃ´ng tÃ¬m tháº¥y báº£ng dá»¯ liá»‡u.';
        case 'PGRST116': return 'KhÃ´ng tÃ¬m tháº¥y dá»¯ liá»‡u yÃªu cáº§u.';
        case '42703': return 'Lá»—i cáº¥u trÃºc: Cá»™t dá»¯ liá»‡u khÃ´ng tá»“n táº¡i trong DB.';
        case '23503': return 'KhÃ´ng thá»ƒ xÃ³a do dá»¯ liá»‡u nÃ y Ä‘ang Ä‘Æ°á»£c sá»­ dá»¥ng á»Ÿ má»¥c khÃ¡c.';
        default: return 'Lá»—i tá»« há»‡ thá»‘ng (${error.code}): ${error.message}';
      }
    }
    return 'Lá»—i khÃ´ng xÃ¡c Ä‘á»‹nh khi $action. Vui lÃ²ng kiá»ƒm tra káº¿t ná»‘i.';
  }
}


