import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../data/models/user_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/inventory_provider.dart';
import '../../logic/common/provider_listener_mixin.dart';

// ── Category icons & colors ───────────────────────────────────────
const _catMeta = {
  'Đồ uống':     {'icon': Icons.local_drink_outlined,   'color': Color(0xFF2196F3)},
  'Thuê dụng cụ':{'icon': Icons.sports_tennis,           'color': Color(0xFF4CAF50)},
  'Đồ ăn nhẹ':  {'icon': Icons.fastfood_outlined,       'color': Color(0xFFFF9800)},
  'Phụ kiện':   {'icon': Icons.category_outlined,        'color': Color(0xFF9C27B0)},
  'Khác':        {'icon': Icons.inventory_2_outlined,    'color': Color(0xFF607D8B)},
};

Color _catColor(String cat) =>
    (_catMeta[cat]?['color'] as Color?) ?? const Color(0xFF607D8B);
IconData _catIcon(String cat) =>
    (_catMeta[cat]?['icon'] as IconData?) ?? Icons.inventory_2_outlined;

// ── Screen ────────────────────────────────────────────────────────
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen>
    with SingleTickerProviderStateMixin, ProviderListenerMixin<InventoryProvider> {
  late TabController _tab;
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedCat = 'Tất cả';
  String _searchQuery = '';
  Set<String> _staffPermissions = <String>{};

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final authData = context.read<AuthProvider>().user;
      final uid = authData?.id;
      final ownerId = authData?.managedById ?? uid;

      if (ownerId != null) {
        context.read<InventoryProvider>().loadProducts(ownerId);
        context.read<InventoryProvider>().loadTransactions(ownerId);
      }
      if (authData?.role == 'staff') {
        _loadStaffPermissions();
      }
      setupProviderListener(context.read<InventoryProvider>());
    });
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.toLowerCase().trim());
    });
  }

  Future<void> _loadStaffPermissions() async {
    final staffId = context.read<AuthProvider>().user?.id;
    if (staffId == null) return;
    try {
      final rows = await Supabase.instance.client
          .from('staff_permissions')
          .select('permission_type, is_granted')
          .eq('staff_id', staffId);
      final granted = <String>{};
      for (final row in rows) {
        if (row['is_granted'] == true) {
          granted.add(row['permission_type'] as String);
        }
      }
      if (mounted) setState(() => _staffPermissions = granted);
    } catch (_) {
    }
  }

  @override
  void dispose() {
    _tab.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _filtered(List<Map<String, dynamic>> all) {
    return all.where((p) {
      final catMatch = _selectedCat == 'Tất cả' ||
          (p['category'] as String? ?? 'Khác') == _selectedCat;
      final searchMatch = _searchQuery.isEmpty ||
          (p['name'] as String? ?? '').toLowerCase().contains(_searchQuery);
      return catMatch && searchMatch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<InventoryProvider>();
    final authData = context.watch<AuthProvider>().user;
    final isStaff = authData?.role == 'staff';
    final canSellServices = isStaff ? _staffPermissions.contains('can_sell_services') : true;

    final products = prov.products;
    final filtered = _filtered(products);

    final fmt = NumberFormat('#,##0', 'vi_VN');
    final totalVal = products.fold<double>(
        0, (s, p) => s + ((p['price'] as num?)?.toDouble() ?? 0) * (p['stock'] as int? ?? 0));
    final lowCount = products.where(prov.isLowStock).length;
    final totalUnits = products.fold<int>(0, (s, p) => s + (p['stock'] as int? ?? 0));

    return Scaffold(
      backgroundColor: ModernTheme.ivory,
      appBar: AppBar(
        title: Text('Kho hàng',
            style: GoogleFonts.playfairDisplay(
                fontWeight: FontWeight.bold,
                color: ModernTheme.mossGreen, fontSize: 20)),
        backgroundColor: ModernTheme.ivory,
        foregroundColor: ModernTheme.mossGreen,
        elevation: 0,
        actions: [
          if (canSellServices)
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              color: ModernTheme.goldAccent,
              tooltip: 'Thêm sản phẩm',
              onPressed: () => _showAddProduct(context),
            ),
        ],
        bottom: TabBar(
          controller: _tab,
          labelColor: ModernTheme.mossGreen,
          unselectedLabelColor: ModernTheme.text500,
          indicatorColor: ModernTheme.goldAccent,
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          tabs: [
            Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.inventory_2_outlined, size: 16),
              const SizedBox(width: 6),
              Text('Kho (${products.length})'),
            ])),
            Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.receipt_long_outlined, size: 16),
              const SizedBox(width: 6),
              Text('Lịch sử (${prov.transactions.length})'),
            ])),
          ],
        ),
      ),
      body: buildWithLoading(
        isLoading: prov.isLoading,
        child: Column(children: [
              // ── Stats bar ──────────────────────────────────────
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(children: [
                  _StatPill('${products.length}', 'SKUs', ModernTheme.mossGreen),
                  _StatPill('$totalUnits', 'Tổng ĐV', ModernTheme.goldAccent),
                  _StatPill('${fmt.format(totalVal)}₫', 'Giá trị', const Color(0xFF9C27B0)),
                  _StatPill('$lowCount', 'Sắp hết',
                      lowCount > 0 ? Colors.red : Colors.grey),
                ]),
              ),
              if (lowCount > 0)
                Container(
                  width: double.infinity,
                  color: Colors.red.shade50,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '⚠️ $lowCount sản phẩm sắp hết hàng — cần nhập thêm!',
                        style: const TextStyle(
                            color: Colors.red, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                ),
              const Divider(height: 1),
              Expanded(
                child: TabBarView(
                  controller: _tab,
                  children: [
                    // Tab 1: Products
                    Column(children: [
                      // Search + Category filter
                      _SearchAndFilter(
                        searchCtrl: _searchCtrl,
                        selectedCat: _selectedCat,
                        onCatChanged: (c) => setState(() => _selectedCat = c),
                      ),
                      Expanded(
                        child: filtered.isEmpty
                            ? _EmptyProducts(hasSearch: _searchQuery.isNotEmpty || _selectedCat != 'Tất cả')
                            : _ProductList(
                                products: filtered,
                                isWriting: prov.isWriting,
                                isLowStock: prov.isLowStock,
                                onEdit: canSellServices ? _editProduct : (ctx, p) {},
                                onStock: canSellServices ? _showStockDialog : (ctx, p, isIn) {},
                                canEdit: canSellServices,
                              ),
                      ),
                    ]),
                    // Tab 2: Transaction logs
                    _TransactionLog(transactions: prov.transactions),
                  ],
                ),
              ),
            ]),
      ),
    );
  }

  // ── Add product dialog ────────────────────────────────────────
  void _showAddProduct(BuildContext context) {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '0');
    final minCtrl = TextEditingController(text: '3');
    final unitCtrl = TextEditingController(text: 'cái');
    String category = 'Đồ uống';
    bool saving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.fromLTRB(24, 24, 24,
              MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Handle
              Center(child: Container(
                  width: 40, height: 4,
                  decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              Text('Thêm sản phẩm mới',
                  style: GoogleFonts.playfairDisplay(
                      fontSize: 18, fontWeight: FontWeight.bold,
                      color: ModernTheme.mossGreen)),
              const SizedBox(height: 16),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Tên sản phẩm *',
                  prefixIcon: const Icon(Icons.inventory_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: category,
                decoration: InputDecoration(
                  labelText: 'Danh mục',
                  prefixIcon: Icon(_catIcon(category), color: _catColor(category)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: kInventoryCategories.map((c) => DropdownMenuItem(
                  value: c,
                  child: Row(children: [
                    Icon(_catIcon(c), size: 16, color: _catColor(c)),
                    const SizedBox(width: 8), Text(c),
                  ]),
                )).toList(),
                onChanged: (v) => setS(() => category = v ?? 'Đồ uống'),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(
                  controller: priceCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Giá (₫)',
                    prefixIcon: const Icon(Icons.attach_money),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                SizedBox(width: 90, child: TextField(
                  controller: qtyCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'SL nhập',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(
                  controller: minCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Tồn kho tối thiểu',
                    prefixIcon: const Icon(Icons.warning_amber_outlined),
                    helperText: 'Cảnh báo khi dưới mức này',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                SizedBox(width: 90, child: TextField(
                  controller: unitCtrl,
                  decoration: InputDecoration(
                    labelText: 'Đơn vị',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
              ]),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: saving ? null : () async {
                  if (nameCtrl.text.trim().isEmpty) return;
                  setS(() => saving = true);
                  final uid = context.read<AuthProvider>().user?.id;
                  final inventory = context.read<InventoryProvider>();
                  if (uid != null) {
                    final success = await inventory.addProduct(
                      ownerId: uid,
                      name: nameCtrl.text.trim(),
                      category: category,
                      stock: int.tryParse(qtyCtrl.text) ?? 0,
                      price: double.tryParse(priceCtrl.text) ?? 0,
                      minStock: int.tryParse(minCtrl.text) ?? 3,
                      unit: unitCtrl.text.isNotEmpty ? unitCtrl.text : 'cái',
                    );
                    if (success && ctx.mounted) Navigator.pop(ctx);
                  }
                  if (mounted) setS(() => saving = false);
                },
                icon: saving
                    ? const SizedBox(width: 16, height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.add),
                label: Text(saving ? 'Đang lưu...' : 'Thêm sản phẩm',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                style: FilledButton.styleFrom(
                  backgroundColor: ModernTheme.mossGreen,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Edit product dialog ───────────────────────────────────────
  void _editProduct(BuildContext context, Map<String, dynamic> product) {
    final nameCtrl = TextEditingController(text: product['name'] as String? ?? '');
    final priceCtrl = TextEditingController(
        text: (product['price'] as num? ?? 0).toStringAsFixed(0));
    final minCtrl = TextEditingController(
        text: (product['min_stock'] as int? ?? 3).toString());
    String category = product['category'] as String? ?? 'Khác';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Chỉnh sửa sản phẩm',
              style: GoogleFonts.playfairDisplay(
                  fontWeight: FontWeight.bold, color: ModernTheme.mossGreen)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Tên sản phẩm')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: kInventoryCategories.contains(category) ? category : 'Khác',
                decoration: const InputDecoration(labelText: 'Danh mục'),
                items: kInventoryCategories.map((c) => DropdownMenuItem(
                    value: c, child: Text(c))).toList(),
                onChanged: (v) => setS(() => category = v ?? 'Khác'),
              ),
              const SizedBox(height: 10),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Giá (₫)')),
              const SizedBox(height: 10),
              TextField(controller: minCtrl, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tồn kho tối thiểu',
                    helperText: 'Cảnh báo màu đỏ khi dưới mức này',
                  )),
            ]),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () async {
                final inventory = context.read<InventoryProvider>();
                final success =
                    await inventory.deleteProduct(product['id'] as String);
                if (success && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Xoá'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: ModernTheme.mossGreen),
              onPressed: () async {
                final inventory = context.read<InventoryProvider>();
                final success = await inventory.editProduct(
                  productId: product['id'] as String,
                  name: nameCtrl.text.trim(),
                  price: double.tryParse(priceCtrl.text) ?? (product['price'] as num? ?? 0).toDouble(),
                  minStock: int.tryParse(minCtrl.text),
                  category: category,
                );
                if (success && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
  }

  // ── Stock in/out dialog ───────────────────────────────────────
  void _showStockDialog(BuildContext context, Map<String, dynamic> product, bool isIn) {
    final qtyCtrl = TextEditingController(text: '1');
    final noteCtrl = TextEditingController();
    final uid = context.read<AuthProvider>().user?.id ?? '';
    final userName = context.read<AuthProvider>().user?.displayName ?? '';

    final reasons = isIn
        ? ['Nhập hàng', 'Trả hàng', 'Điều chỉnh']
        : ['Bán hàng', 'Hao hụt', 'Điều chỉnh', 'Hết hạn'];
    String selectedReason = reasons.first;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: (isIn ? ModernTheme.mossGreen : Colors.orange).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isIn ? Icons.add_circle_outline : Icons.remove_circle_outline,
                color: isIn ? ModernTheme.mossGreen : Colors.orange,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            Text(isIn ? 'Nhập kho' : 'Xuất kho',
                style: GoogleFonts.playfairDisplay(
                    fontWeight: FontWeight.bold,
                    color: ModernTheme.mossGreen, fontSize: 18)),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            // Product info
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: ModernTheme.mossGreen.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                Icon(_catIcon(product['category'] as String? ?? 'Khác'),
                    color: _catColor(product['category'] as String? ?? 'Khác'), size: 22),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(product['name'] as String? ?? '',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('Tồn kho hiện tại: ${product['stock'] ?? 0}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ])),
              ]),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: DropdownButtonFormField<String>(
                value: selectedReason,
                decoration: InputDecoration(
                  labelText: 'Lý do',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  isDense: true,
                ),
                items: reasons.map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 13)))).toList(),
                onChanged: (v) => setS(() => selectedReason = v ?? reasons.first),
              )),
              const SizedBox(width: 10),
              SizedBox(width: 80, child: TextField(
                controller: qtyCtrl, keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Số lượng',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  isDense: true,
                ),
              )),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(
                labelText: 'Ghi chú (tuỳ chọn)',
                prefixIcon: const Icon(Icons.note_outlined, size: 18),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: isIn ? ModernTheme.mossGreen : Colors.orange),
              onPressed: () async {
                final inventory = context.read<InventoryProvider>();
                final qty = int.tryParse(qtyCtrl.text) ?? 0;
                if (qty <= 0) return;
                Navigator.pop(ctx);

                String? err;
                if (isIn) {
                  err = await inventory.importProduct(
                    productId: product['id'] as String, qty: qty,
                    ownerId: product['owner_id'] as String? ?? uid,
                    reason: selectedReason, userName: userName,
                    note: noteCtrl.text.isEmpty ? null : noteCtrl.text,
                  );
                } else {
                  err = await inventory.exportProduct(
                    productId: product['id'] as String, qty: qty,
                    ownerId: product['owner_id'] as String? ?? uid,
                    reason: selectedReason, userName: userName,
                    note: noteCtrl.text.isEmpty ? null : noteCtrl.text,
                  );
                }
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(err ?? '✅ ${isIn ? "Nhập kho" : "Xuất kho"} thành công'),
                  backgroundColor: err != null ? Colors.red : ModernTheme.mossGreen,
                  behavior: SnackBarBehavior.floating,
                ));
              },
              child: Text(isIn ? 'Nhập kho' : 'Xuất kho',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Search + Category filter ──────────────────────────────────────
class _SearchAndFilter extends StatelessWidget {
  final TextEditingController searchCtrl;
  final String selectedCat;
  final ValueChanged<String> onCatChanged;
  const _SearchAndFilter({required this.searchCtrl, required this.selectedCat, required this.onCatChanged});

  @override
  Widget build(BuildContext context) {
    final cats = ['Tất cả', ...kInventoryCategories];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(children: [
        TextField(
          controller: searchCtrl,
          decoration: InputDecoration(
            hintText: 'Tìm sản phẩm...',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: searchCtrl.text.isNotEmpty
                ? IconButton(icon: const Icon(Icons.clear, size: 18), onPressed: searchCtrl.clear)
                : null,
            filled: true, fillColor: Colors.grey.shade50,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
            contentPadding: const EdgeInsets.symmetric(vertical: 8),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cats.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final c = cats[i];
              final sel = c == selectedCat;
              return GestureDetector(
                onTap: () => onCatChanged(c),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: sel ? ModernTheme.mossGreen : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (c != 'Tất cả') ...[
                      Icon(_catIcon(c), size: 13,
                          color: sel ? Colors.white : _catColor(c)),
                      const SizedBox(width: 4),
                    ],
                    Text(c, style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600,
                        color: sel ? Colors.white : Colors.grey.shade700)),
                  ]),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
      ]),
    );
  }
}

// ── Product list ──────────────────────────────────────────────────
class _ProductList extends StatelessWidget {
  final List<Map<String, dynamic>> products;
  final bool isWriting;
  final bool Function(Map<String, dynamic>) isLowStock;
  final void Function(BuildContext, Map<String, dynamic>) onEdit;
  final void Function(BuildContext, Map<String, dynamic>, bool) onStock;
  final bool canEdit;

  const _ProductList({required this.products, required this.isWriting,
      required this.isLowStock, required this.onEdit, required this.onStock, this.canEdit = true});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0', 'vi_VN');
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: products.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final p = products[i];
        final low = isLowStock(p);
        final price = (p['price'] as num?)?.toDouble() ?? 0.0;
        final name = p['name'] as String? ?? 'Unknown';
        final category = p['category'] as String? ?? 'Khác';
        final stock = p['stock'] as int? ?? 0;
        final minStock = p['min_stock'] as int? ?? 3;

        return Card(
          elevation: low ? 2 : 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: low
                ? BorderSide(color: Colors.red.shade200, width: 1.5)
                : BorderSide.none,
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                // Category badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _catColor(category).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_catIcon(category), size: 11, color: _catColor(category)),
                    const SizedBox(width: 4),
                    Text(category, style: TextStyle(
                        fontSize: 10, color: _catColor(category), fontWeight: FontWeight.bold)),
                  ]),
                ),
                const Spacer(),
                if (low)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.warning_amber_rounded, size: 11, color: Colors.red),
                      const SizedBox(width: 3),
                      const Text('SẮP HẾT',
                          style: TextStyle(fontSize: 10, color: Colors.red, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                const SizedBox(width: 4),
                if (canEdit)
                  GestureDetector(
                    onTap: () => onEdit(ctx, p),
                    child: const Icon(Icons.edit_outlined, size: 18, color: Colors.grey),
                  ),
              ]),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(name,
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15,
                        color: ModernTheme.mossGreen))),
                const SizedBox(width: 12),
                // Stock number — RED if low
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('$stock',
                      style: TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 26,
                          color: low ? Colors.red : ModernTheme.mossGreen,
                          height: 1)),
                  Text(p['unit'] as String? ?? 'cái',
                      style: const TextStyle(fontSize: 10, color: Colors.grey)),
                ]),
              ]),
              Row(children: [
                Text('${fmt.format(price)}₫',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                const SizedBox(width: 8),
                Text('Min: $minStock',
                    style: TextStyle(
                        fontSize: 11,
                        color: low ? Colors.red.shade400 : Colors.grey.shade400)),
              ]),
              if (canEdit) ...[
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: OutlinedButton.icon(
                    onPressed: isWriting ? null : () => onStock(ctx, p, true),
                    icon: const Icon(Icons.add, size: 14),
                    label: const Text('Nhập', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ModernTheme.mossGreen,
                      side: const BorderSide(color: ModernTheme.mossGreen),
                      minimumSize: const Size(0, 34),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton.icon(
                    onPressed: isWriting ? null : () => onStock(ctx, p, false),
                    icon: const Icon(Icons.remove, size: 14),
                    label: const Text('Xuất', style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orange,
                      side: const BorderSide(color: Colors.orange),
                      minimumSize: const Size(0, 34),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  )),
                ]),
              ],
            ]),
          ),
        );
      },
    );
  }
}

// ── Transaction log ───────────────────────────────────────────────
class _TransactionLog extends StatelessWidget {
  final List<StockTransaction> transactions;
  const _TransactionLog({required this.transactions});

  @override
  Widget build(BuildContext context) {
    if (transactions.isEmpty) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.receipt_long_outlined, size: 56, color: Colors.grey),
        const SizedBox(height: 12),
        Text('Chưa có lịch sử giao dịch',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
        const SizedBox(height: 4),
        Text('Nhập/Xuất kho để ghi lại',
            style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
      ]));
    }

    final dateFmt = DateFormat('dd/MM · HH:mm');
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: transactions.length,
      separatorBuilder: (_, __) => const Divider(height: 1, indent: 60),
      itemBuilder: (_, i) {
        final tx = transactions[i];
        final isIn = tx.type == 'in';
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          leading: Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              color: (isIn ? ModernTheme.mossGreen : Colors.orange).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isIn ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
              color: isIn ? ModernTheme.mossGreen : Colors.orange,
              size: 20,
            ),
          ),
          title: Text(tx.productName,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tx.reason}${tx.note != null ? " · ${tx.note}" : ""}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            Text('${dateFmt.format(tx.createdAt)}${tx.userName != null ? " · ${tx.userName}" : ""}',
                style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ]),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(
              '${isIn ? "+" : "−"}${tx.qty}',
              style: TextStyle(
                  fontWeight: FontWeight.w900, fontSize: 18,
                  color: isIn ? ModernTheme.mossGreen : Colors.orange),
            ),
            Text('${tx.stockBefore}→${tx.stockAfter}',
                style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ]),
        );
      },
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────
class _EmptyProducts extends StatelessWidget {
  final bool hasSearch;
  const _EmptyProducts({required this.hasSearch});
  @override
  Widget build(BuildContext context) => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(hasSearch ? Icons.search_off_rounded : Icons.inventory_2_outlined,
          size: 56, color: Colors.grey),
      const SizedBox(height: 12),
      Text(hasSearch ? 'Không tìm thấy sản phẩm' : 'Kho trống',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
      Text(hasSearch ? 'Thử từ khoá khác' : 'Nhấn + để thêm sản phẩm đầu tiên',
          style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
    ]),
  );
}

// ── Stat pill ─────────────────────────────────────────────────────
class _StatPill extends StatelessWidget {
  final String value, label;
  final Color color;
  const _StatPill(this.value, this.label, this.color);
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(children: [
      Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: color),
          maxLines: 1, overflow: TextOverflow.ellipsis),
      Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
    ]),
  );
}
