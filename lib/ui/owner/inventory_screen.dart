import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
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

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final uid = context.read<AuthProvider>().user?.id;
      if (uid != null) {
        context.read<InventoryProvider>().loadProducts(uid);
        context.read<InventoryProvider>().loadTransactions(uid);
      }
      setupProviderListener(context.read<InventoryProvider>());
    });
    _searchCtrl.addListener(() {
      setState(() => _searchQuery = _searchCtrl.text.toLowerCase().trim());
    });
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
    final products = prov.products;
    final filtered = _filtered(products);

    final fmt = NumberFormat('#,##0', 'vi_VN');
    final totalVal = products.fold<double>(
        0, (s, p) => s + ((p['price'] as num?)?.toDouble() ?? 0) * (p['stock'] as int? ?? 0));
    final lowCount = products.where(prov.isLowStock).length;
    final criticalCount = products.where(prov.isCriticalStock).length;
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

              // ── Banner cảnh báo tồn kho thấp ──────────────────
              if (criticalCount > 0)
                Container(
                  width: double.infinity,
                  color: Colors.red.shade50,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.red.shade100,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.warning_amber_rounded,
                          color: Colors.red, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 12),
                          children: [
                            TextSpan(
                              text: '⚠️ $criticalCount sản phẩm tồn kho dưới 5 — ',
                              style: const TextStyle(
                                  color: Colors.red, fontWeight: FontWeight.w700),
                            ),
                            const TextSpan(
                              text: 'cần nhập hàng ngay!',
                              style: TextStyle(color: Colors.red),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ]),
                )
              else if (lowCount > 0)
                Container(
                  width: double.infinity,
                  color: Colors.orange.shade50,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(children: [
                    const Icon(Icons.info_outline_rounded,
                        color: Colors.orange, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$lowCount sản phẩm sắp hết hàng — cân nhắc nhập thêm',
                        style: const TextStyle(
                            color: Colors.orange, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                ),

              const Divider(height: 1),
              Expanded(
                child: TabBarView(
                  controller: _tab,
                  children: [
                    // Tab 1: Data Table sản phẩm
                    Column(children: [
                      _SearchAndFilter(
                        searchCtrl: _searchCtrl,
                        selectedCat: _selectedCat,
                        onCatChanged: (c) => setState(() => _selectedCat = c),
                      ),
                      Expanded(
                        child: filtered.isEmpty
                            ? _EmptyProducts(hasSearch: _searchQuery.isNotEmpty || _selectedCat != 'Tất cả')
                            : _ProductDataTable(
                                products: filtered,
                                isWriting: prov.isWriting,
                                isLowStock: prov.isLowStock,
                                isCriticalStock: prov.isCriticalStock,
                                onEdit: _editProduct,
                                onStock: _showStockDialog,
                              ),
                      ),
                    ]),
                    // Tab 2: Lịch sử giao dịch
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
    final costCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '0');
    final minCtrl = TextEditingController(text: '3');
    final unitCtrl = TextEditingController(text: 'cái');
    final descCtrl = TextEditingController();
    final imageCtrl = TextEditingController();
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
                  controller: costCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Giá vốn (₫)',
                    prefixIcon: const Icon(Icons.price_check_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                Expanded(child: TextField(
                  controller: priceCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Giá bán (₫)',
                    prefixIcon: const Icon(Icons.attach_money),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(
                  controller: qtyCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'SL nhập ban đầu',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                Expanded(child: TextField(
                  controller: minCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Tồn tối thiểu',
                    prefixIcon: const Icon(Icons.warning_amber_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                SizedBox(width: 80, child: TextField(
                  controller: unitCtrl,
                  decoration: InputDecoration(
                    labelText: 'Đơn vị',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
              ]),
              const SizedBox(height: 12),
              // ── Ảnh sản phẩm ──────────────────────────────────
              StatefulBuilder(builder: (ctx2, setImg) {
                final url = imageCtrl.text.trim();
                final isValidUrl = url.startsWith('http');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isValidUrl) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          url,
                          height: 120,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            height: 80,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Center(
                              child: Text('Không tải được ảnh',
                                  style: TextStyle(color: Colors.grey, fontSize: 12)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextField(
                      controller: imageCtrl,
                      onChanged: (_) => setImg(() {}),
                      decoration: InputDecoration(
                        labelText: 'URL ảnh sản phẩm',
                        hintText: 'https://...',
                        prefixIcon: const Icon(Icons.image_outlined),
                        suffixIcon: url.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  imageCtrl.clear();
                                  setImg(() {});
                                })
                            : null,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        helperText: 'Dán link ảnh từ internet hoặc cloud storage',
                      ),
                    ),
                  ],
                );
              }),
              const SizedBox(height: 12),
              // ── Mô tả sản phẩm ────────────────────────────────
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Mô tả sản phẩm',
                  hintText: 'VD: Nước lọc Aquafina 500ml, giải khát...',
                  prefixIcon: const Icon(Icons.description_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: saving ? null : () async {
                  if (nameCtrl.text.trim().isEmpty) return;
                  setS(() => saving = true);
                  final uid = context.read<AuthProvider>().user?.id;
                  if (uid != null) {
                    final success = await context.read<InventoryProvider>().addProduct(
                      ownerId: uid,
                      name: nameCtrl.text.trim(),
                      category: category,
                      stock: int.tryParse(qtyCtrl.text) ?? 0,
                      price: double.tryParse(priceCtrl.text) ?? 0,
                      costPrice: double.tryParse(costCtrl.text),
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
    final costCtrl = TextEditingController(
        text: (product['cost_price'] as num? ?? 0) > 0
            ? (product['cost_price'] as num).toStringAsFixed(0)
            : '');
    final minCtrl = TextEditingController(
        text: (product['min_stock'] as int? ?? 3).toString());
    final descCtrl = TextEditingController(text: product['description'] as String? ?? '');
    final imageCtrl = TextEditingController(text: product['image_url'] as String? ?? '');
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
              Row(children: [
                Expanded(child: TextField(
                  controller: costCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Giá vốn (₫)',
                    prefixIcon: const Icon(Icons.price_check_outlined, size: 18),
                    helperText: 'Dùng tính lợi nhuận',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                Expanded(child: TextField(
                  controller: priceCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Giá bán (₫)',
                    prefixIcon: const Icon(Icons.attach_money, size: 18),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
              ]),
              const SizedBox(height: 10),
              TextField(controller: minCtrl, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tồn kho tối thiểu',
                    helperText: 'Cảnh báo màu đỏ khi stock < 5 hoặc dưới mức này',
                  )),
              const SizedBox(height: 10),
              // ── URL ảnh ──────────────────────────────────────
              StatefulBuilder(builder: (ctx2, setImg) {
                final url = imageCtrl.text.trim();
                final isValid = url.startsWith('http');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isValid) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          url,
                          height: 100,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            height: 60,
                            color: Colors.grey.shade100,
                            child: const Center(
                              child: Text('Không tải được ảnh',
                                  style: TextStyle(fontSize: 12, color: Colors.grey)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    TextField(
                      controller: imageCtrl,
                      onChanged: (_) => setImg(() {}),
                      decoration: InputDecoration(
                        labelText: 'URL ảnh sản phẩm',
                        hintText: 'https://...',
                        prefixIcon: const Icon(Icons.image_outlined),
                        suffixIcon: url.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () { imageCtrl.clear(); setImg(() {}); })
                            : null,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                );
              }),
              const SizedBox(height: 10),
              // ── Mô tả ────────────────────────────────────────
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Mô tả sản phẩm',
                  prefixIcon: const Icon(Icons.description_outlined),
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () async {
                final success = await context
                    .read<InventoryProvider>().deleteProduct(product['id'] as String);
                if (success && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Xoá'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: ModernTheme.mossGreen),
              onPressed: () async {
                final success = await context.read<InventoryProvider>().editProduct(
                  productId: product['id'] as String,
                  name: nameCtrl.text.trim(),
                  price: double.tryParse(priceCtrl.text) ?? (product['price'] as num? ?? 0).toDouble(),
                  costPrice: double.tryParse(costCtrl.text),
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
                  Row(children: [
                    Text('Tồn kho: ', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    _StockBadge(stock: product['stock'] as int? ?? 0),
                  ]),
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
                final qty = int.tryParse(qtyCtrl.text) ?? 0;
                if (qty <= 0) return;
                Navigator.pop(ctx);

                String? err;
                if (isIn) {
                  err = await context.read<InventoryProvider>().importProduct(
                    productId: product['id'] as String, qty: qty,
                    ownerId: product['owner_id'] as String? ?? uid,
                    reason: selectedReason, userName: userName,
                    note: noteCtrl.text.isEmpty ? null : noteCtrl.text,
                  );
                } else {
                  err = await context.read<InventoryProvider>().exportProduct(
                    productId: product['id'] as String, qty: qty,
                    ownerId: product['owner_id'] as String? ?? uid,
                    reason: selectedReason, userName: userName,
                    note: noteCtrl.text.isEmpty ? null : noteCtrl.text,
                  );
                }
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(err ?? '✅ ${isIn ? "Nhập kho" : "Xuất kho"} thành công — đã ghi log'),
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

// ── Stock badge: đỏ rực nếu < kCriticalStockThreshold ────────────
class _StockBadge extends StatelessWidget {
  final int stock;
  const _StockBadge({required this.stock});

  @override
  Widget build(BuildContext context) {
    final isCritical = stock < kCriticalStockThreshold;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (isCritical) ...[
        const Icon(Icons.warning_amber_rounded, size: 13, color: Colors.red),
        const SizedBox(width: 2),
      ],
      Text(
        '$stock',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w900,
          color: isCritical ? Colors.red.shade700 : ModernTheme.mossGreen,
        ),
      ),
    ]);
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

// ── Data Table sản phẩm (thay cho ListView dọc) ───────────────────
class _ProductDataTable extends StatelessWidget {
  final List<Map<String, dynamic>> products;
  final bool isWriting;
  final bool Function(Map<String, dynamic>) isLowStock;
  final bool Function(Map<String, dynamic>) isCriticalStock;
  final void Function(BuildContext, Map<String, dynamic>) onEdit;
  final void Function(BuildContext, Map<String, dynamic>, bool) onStock;

  const _ProductDataTable({
    required this.products,
    required this.isWriting,
    required this.isLowStock,
    required this.isCriticalStock,
    required this.onEdit,
    required this.onStock,
  });

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat('#,##0', 'vi_VN');

    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 14,
          horizontalMargin: 12,
          headingRowHeight: 44,
          dataRowMinHeight: 52,
          dataRowMaxHeight: 68,
          dividerThickness: 0.5,
          headingRowColor: WidgetStateProperty.all(
              ModernTheme.mossGreen.withValues(alpha: 0.06)),
          border: TableBorder(
            horizontalInside: BorderSide(color: Colors.grey.shade100, width: 1),
          ),
          columns: [
            // Tên
            DataColumn(
              label: Text('Tên sản phẩm',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // Loại / Danh mục
            DataColumn(
              label: Text('Loại',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // Tồn kho
            DataColumn(
              numeric: true,
              label: Text('Tồn kho',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // Giá vốn
            DataColumn(
              numeric: true,
              label: Text('Giá vốn',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // Giá bán
            DataColumn(
              numeric: true,
              label: Text('Giá bán',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // Hành động
            DataColumn(
              label: Text('Thao tác',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
          ],
          rows: products.map((p) {
            final stock = p['stock'] as int? ?? 0;
            final critical = isCriticalStock(p);
            final low = isLowStock(p);
            final name = p['name'] as String? ?? '—';
            final category = p['category'] as String? ?? 'Khác';
            final costPrice = (p['cost_price'] as num?)?.toDouble() ?? 0.0;
            final sellPrice = (p['price'] as num?)?.toDouble() ?? 0.0;

            return DataRow(
              color: WidgetStateProperty.resolveWith((states) {
                if (critical) return Colors.red.shade50;
                if (low) return Colors.orange.shade50;
                return null;
              }),
              cells: [
                // Tên sản phẩm
                DataCell(
                  SizedBox(
                    width: 150,
                    child: Row(children: [
                      GestureDetector(
                        onTap: () => onEdit(context, p),
                        child: const Icon(Icons.edit_outlined,
                            size: 14, color: Colors.grey),
                      ),
                      const SizedBox(width: 6),
                      // Thumbnail ảnh (nếu có)
                      if ((p['image_url'] as String?)?.isNotEmpty == true) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.network(
                            p['image_url'] as String,
                            width: 28, height: 28, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 28, height: 28,
                              decoration: BoxDecoration(
                                color: Colors.grey.shade200,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Icon(Icons.image_not_supported_outlined,
                                  size: 14, color: Colors.grey),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if ((p['description'] as String?)?.isNotEmpty == true)
                              Text(
                                p['description'] as String,
                                style: const TextStyle(
                                    fontSize: 10, color: Colors.grey),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                    ]),
                  ),
                ),
                // Danh mục
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: _catColor(category).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(_catIcon(category), size: 11, color: _catColor(category)),
                      const SizedBox(width: 4),
                      Text(category,
                          style: TextStyle(
                              fontSize: 10, color: _catColor(category),
                              fontWeight: FontWeight.bold)),
                    ]),
                  ),
                ),
                // Tồn kho — đỏ rực + ⚠️ nếu < 5
                DataCell(
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (critical) ...[
                      const Icon(Icons.warning_amber_rounded,
                          size: 15, color: Colors.red),
                      const SizedBox(width: 2),
                    ],
                    Text(
                      '$stock',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: critical
                            ? Colors.red.shade700
                            : low
                                ? Colors.orange.shade700
                                : ModernTheme.mossGreen,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      p['unit'] as String? ?? 'cái',
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ]),
                ),
                // Giá vốn + margin %
                DataCell(
                  costPrice > 0
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${fmt.format(costPrice)}₫',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                          if (sellPrice > 0)
                            Builder(builder: (_) {
                              final margin = ((sellPrice - costPrice) / sellPrice * 100);
                              return Text(
                                '${margin.toStringAsFixed(0)}% lời',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: margin >= 0 ? Colors.green.shade600 : Colors.red,
                                ),
                              );
                            }),
                        ],
                      )
                    : Text('—', style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
                ),
                // Giá bán
                DataCell(
                  Text(
                    '${fmt.format(sellPrice)}₫',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700,
                        color: costPrice > 0 && sellPrice > costPrice
                            ? Colors.green.shade700
                            : ModernTheme.mossGreen),
                  ),
                ),
                // Thao tác: Nhập / Xuất
                DataCell(
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    _ActionChip(
                      label: 'Nhập',
                      icon: Icons.add,
                      color: ModernTheme.mossGreen,
                      onTap: isWriting ? null : () => onStock(context, p, true),
                    ),
                    const SizedBox(width: 6),
                    _ActionChip(
                      label: 'Xuất',
                      icon: Icons.remove,
                      color: Colors.orange,
                      onTap: isWriting ? null : () => onStock(context, p, false),
                    ),
                  ]),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

// ── Mini chip nút hành động trong bảng ───────────────────────────
class _ActionChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  const _ActionChip({required this.label, required this.icon,
      required this.color, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: onTap == null ? Colors.grey.shade100 : color.withValues(alpha: 0.1),
        border: Border.all(
            color: onTap == null ? Colors.grey.shade300 : color.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 12,
            color: onTap == null ? Colors.grey : color),
        const SizedBox(width: 3),
        Text(label,
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600,
                color: onTap == null ? Colors.grey : color)),
      ]),
    ),
  );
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
        Text('Nhập/Xuất kho để ghi lại lịch sử',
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
          title: Row(children: [
            Expanded(
              child: Text(tx.productName,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            ),
            // Loại giao dịch badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: isIn
                    ? ModernTheme.mossGreen.withValues(alpha: 0.1)
                    : Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                isIn ? 'NHẬP' : 'XUẤT',
                style: TextStyle(
                    fontSize: 9, fontWeight: FontWeight.w800,
                    color: isIn ? ModernTheme.mossGreen : Colors.orange),
              ),
            ),
          ]),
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
