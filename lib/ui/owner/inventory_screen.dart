import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/inventory_provider.dart';
import '../../logic/common/provider_listener_mixin.dart';

// â”€â”€ Category icons & colors â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
const _catMeta = {
  'Äá»“ uá»‘ng':     {'icon': Icons.local_drink_outlined,   'color': Color(0xFF2196F3)},
  'ThuÃª dá»¥ng cá»¥':{'icon': Icons.sports_tennis,           'color': Color(0xFF4CAF50)},
  'Äá»“ Äƒn nháº¹':  {'icon': Icons.fastfood_outlined,       'color': Color(0xFFFF9800)},
  'Phá»¥ kiá»‡n':   {'icon': Icons.category_outlined,        'color': Color(0xFF9C27B0)},
  'KhÃ¡c':        {'icon': Icons.inventory_2_outlined,    'color': Color(0xFF607D8B)},
};

Color _catColor(String cat) =>
    (_catMeta[cat]?['color'] as Color?) ?? const Color(0xFF607D8B);
IconData _catIcon(String cat) =>
    (_catMeta[cat]?['icon'] as IconData?) ?? Icons.inventory_2_outlined;

// â”€â”€ Screen â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});
  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen>
    with SingleTickerProviderStateMixin, ProviderListenerMixin<InventoryProvider> {
  late TabController _tab;
  final TextEditingController _searchCtrl = TextEditingController();
  String _selectedCat = 'Táº¥t cáº£';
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
      final catMatch = _selectedCat == 'Táº¥t cáº£' ||
          (p['category'] as String? ?? 'KhÃ¡c') == _selectedCat;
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
        title: Text('Kho hÃ ng',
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
            tooltip: 'ThÃªm sáº£n pháº©m',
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
              Text('Lá»‹ch sá»­ (${prov.transactions.length})'),
            ])),
          ],
        ),
      ),
      body: buildWithLoading(
        isLoading: prov.isLoading,
        child: Column(children: [
              // â”€â”€ Stats bar â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(children: [
                  _StatPill('${products.length}', 'Sản phẩm', ModernTheme.mossGreen),
                  _StatPill('$totalUnits', 'Tá»•ng ÄV', ModernTheme.goldAccent),
                  _StatPill('${fmt.format(totalVal)}â‚«', 'GiÃ¡ trá»‹', const Color(0xFF9C27B0)),
                  _StatPill('$lowCount', 'Sáº¯p háº¿t',
                      lowCount > 0 ? Colors.red : Colors.grey),
                ]),
              ),

              // â”€â”€ Banner cáº£nh bÃ¡o tá»“n kho tháº¥p â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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
                              text: 'âš ï¸ $criticalCount sáº£n pháº©m tá»“n kho dÆ°á»›i 5 â€” ',
                              style: const TextStyle(
                                  color: Colors.red, fontWeight: FontWeight.w700),
                            ),
                            const TextSpan(
                              text: 'cáº§n nháº­p hÃ ng ngay!',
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
                        '$lowCount sáº£n pháº©m sáº¯p háº¿t hÃ ng â€” cÃ¢n nháº¯c nháº­p thÃªm',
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
                    // Tab 1: Data Table sáº£n pháº©m
                    Column(children: [
                      _SearchAndFilter(
                        searchCtrl: _searchCtrl,
                        selectedCat: _selectedCat,
                        onCatChanged: (c) => setState(() => _selectedCat = c),
                      ),
                      Expanded(
                        child: filtered.isEmpty
                            ? _EmptyProducts(hasSearch: _searchQuery.isNotEmpty || _selectedCat != 'Táº¥t cáº£')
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
                    // Tab 2: Lá»‹ch sá»­ giao dá»‹ch
                    _TransactionLog(transactions: prov.transactions),
                  ],
                ),
              ),
            ]),
      ),
    );
  }

  // â”€â”€ Add product dialog â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  void _showAddProduct(BuildContext context) {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final costCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '0');
    final minCtrl = TextEditingController(text: '3');
    final unitCtrl = TextEditingController(text: 'cÃ¡i');
    final descCtrl = TextEditingController();
    final imageCtrl = TextEditingController();
    String category = 'Äá»“ uá»‘ng';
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
              Text('ThÃªm sáº£n pháº©m má»›i',
                  style: GoogleFonts.playfairDisplay(
                      fontSize: 18, fontWeight: FontWeight.bold,
                      color: ModernTheme.mossGreen)),
              const SizedBox(height: 16),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: 'TÃªn sáº£n pháº©m *',
                  prefixIcon: const Icon(Icons.inventory_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: category,
                decoration: InputDecoration(
                  labelText: 'Danh má»¥c',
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
                onChanged: (v) => setS(() => category = v ?? 'Äá»“ uá»‘ng'),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(
                  controller: costCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'GiÃ¡ vá»‘n (â‚«)',
                    prefixIcon: const Icon(Icons.price_check_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                Expanded(child: TextField(
                  controller: priceCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'GiÃ¡ bÃ¡n (â‚«)',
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
                    labelText: 'SL nháº­p ban Ä‘áº§u',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                Expanded(child: TextField(
                  controller: minCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Tá»“n tá»‘i thiá»ƒu',
                    prefixIcon: const Icon(Icons.warning_amber_outlined),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                SizedBox(width: 80, child: TextField(
                  controller: unitCtrl,
                  decoration: InputDecoration(
                    labelText: 'ÄÆ¡n vá»‹',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
              ]),
              const SizedBox(height: 12),
              // â”€â”€ áº¢nh sáº£n pháº©m â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
              StatefulBuilder(builder: (ctx2, setImg) {
                final url = imageCtrl.text.trim();
                final isValidUrl = url.startsWith('http');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isValidUrl) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          height: 120,
                          width: double.infinity,
                          color: Colors.grey.shade300,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    TextField(
                      controller: imageCtrl,
                      onChanged: (_) => setImg(() {}),
                      decoration: InputDecoration(
                        labelText: 'URL áº£nh sáº£n pháº©m',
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
                        helperText: 'DÃ¡n link áº£nh tá»« internet hoáº·c cloud storage',
                      ),
                    ),
                  ],
                );
              }),
              const SizedBox(height: 12),
              // â”€â”€ MÃ´ táº£ sáº£n pháº©m â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'MÃ´ táº£ sáº£n pháº©m',
                  hintText: 'VD: NÆ°á»›c lá»c Aquafina 500ml, giáº£i khÃ¡t...',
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
                  final inventory = context.read<InventoryProvider>();
                  if (uid != null) {
                    final success = await inventory.addProduct(
                      ownerId: uid,
                      name: nameCtrl.text.trim(),
                      category: category,
                      stock: int.tryParse(qtyCtrl.text) ?? 0,
                      price: double.tryParse(priceCtrl.text) ?? 0,
                      costPrice: double.tryParse(costCtrl.text),
                      minStock: int.tryParse(minCtrl.text) ?? 3,
                      unit: unitCtrl.text.isNotEmpty ? unitCtrl.text : 'cÃ¡i',
                    );
                    if (success && ctx.mounted) Navigator.pop(ctx);
                  }
                  if (mounted) setS(() => saving = false);
                },
                icon: saving
                    ? const SizedBox(width: 16, height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.add),
                label: Text(saving ? 'Äang lÆ°u...' : 'ThÃªm sáº£n pháº©m',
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

  // â”€â”€ Edit product dialog â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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
    String category = product['category'] as String? ?? 'KhÃ¡c';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Chá»‰nh sá»­a sáº£n pháº©m',
              style: GoogleFonts.playfairDisplay(
                  fontWeight: FontWeight.bold, color: ModernTheme.mossGreen)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'TÃªn sáº£n pháº©m')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: kInventoryCategories.contains(category) ? category : 'KhÃ¡c',
                decoration: const InputDecoration(labelText: 'Danh má»¥c'),
                items: kInventoryCategories.map((c) => DropdownMenuItem(
                    value: c, child: Text(c))).toList(),
                onChanged: (v) => setS(() => category = v ?? 'KhÃ¡c'),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: TextField(
                  controller: costCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'GiÃ¡ vá»‘n (â‚«)',
                    prefixIcon: const Icon(Icons.price_check_outlined, size: 18),
                    helperText: 'DÃ¹ng tÃ­nh lá»£i nhuáº­n',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
                const SizedBox(width: 10),
                Expanded(child: TextField(
                  controller: priceCtrl, keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'GiÃ¡ bÃ¡n (â‚«)',
                    prefixIcon: const Icon(Icons.attach_money, size: 18),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                )),
              ]),
              const SizedBox(height: 10),
              TextField(controller: minCtrl, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Tá»“n kho tá»‘i thiá»ƒu',
                    helperText: 'Cáº£nh bÃ¡o mÃ u Ä‘á» khi stock < 5 hoáº·c dÆ°á»›i má»©c nÃ y',
                  )),
              const SizedBox(height: 10),
              // â”€â”€ URL áº£nh â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
              StatefulBuilder(builder: (ctx2, setImg) {
                final url = imageCtrl.text.trim();
                final isValid = url.startsWith('http');
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isValid) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          height: 100,
                          width: double.infinity,
                          color: Colors.grey.shade300,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    TextField(
                      controller: imageCtrl,
                      onChanged: (_) => setImg(() {}),
                      decoration: InputDecoration(
                        labelText: 'URL áº£nh sáº£n pháº©m',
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
              // â”€â”€ MÃ´ táº£ â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'MÃ´ táº£ sáº£n pháº©m',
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
                final inventory = context.read<InventoryProvider>();
                final success =
                    await inventory.deleteProduct(product['id'] as String);
                if (success && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('XoÃ¡'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huá»·')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: ModernTheme.mossGreen),
              onPressed: () async {
                final inventory = context.read<InventoryProvider>();
                final success = await inventory.editProduct(
                  productId: product['id'] as String,
                  name: nameCtrl.text.trim(),
                  price: double.tryParse(priceCtrl.text) ?? (product['price'] as num? ?? 0).toDouble(),
                  costPrice: double.tryParse(costCtrl.text),
                  minStock: int.tryParse(minCtrl.text),
                  category: category,
                );
                if (success && ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('LÆ°u'),
            ),
          ],
        ),
      ),
    );
  }

  // â”€â”€ Stock in/out dialog â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  void _showStockDialog(BuildContext context, Map<String, dynamic> product, bool isIn) {
    final qtyCtrl = TextEditingController(text: '1');
    final noteCtrl = TextEditingController();
    final uid = context.read<AuthProvider>().user?.id ?? '';
    final userName = context.read<AuthProvider>().user?.displayName ?? '';

    final reasons = isIn
        ? ['Nháº­p hÃ ng', 'Tráº£ hÃ ng', 'Äiá»u chá»‰nh']
        : ['BÃ¡n hÃ ng', 'Hao há»¥t', 'Äiá»u chá»‰nh', 'Háº¿t háº¡n'];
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
            Text(isIn ? 'Nháº­p kho' : 'Xuáº¥t kho',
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
                Icon(_catIcon(product['category'] as String? ?? 'KhÃ¡c'),
                    color: _catColor(product['category'] as String? ?? 'KhÃ¡c'), size: 22),
                const SizedBox(width: 10),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(product['name'] as String? ?? '',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  Row(children: [
                    Text('Tá»“n kho: ', style: const TextStyle(fontSize: 12, color: Colors.grey)),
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
                  labelText: 'LÃ½ do',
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
                  labelText: 'Sá»‘ lÆ°á»£ng',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  isDense: true,
                ),
              )),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(
                labelText: 'Ghi chÃº (tuá»³ chá»n)',
                prefixIcon: const Icon(Icons.note_outlined, size: 18),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huá»·')),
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
                  content: Text(err ?? 'âœ… ${isIn ? "Nháº­p kho" : "Xuáº¥t kho"} thÃ nh cÃ´ng â€” Ä‘Ã£ ghi log'),
                  backgroundColor: err != null ? Colors.red : ModernTheme.mossGreen,
                  behavior: SnackBarBehavior.floating,
                ));
              },
              child: Text(isIn ? 'Nháº­p kho' : 'Xuáº¥t kho',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

// â”€â”€ Stock badge: Ä‘á» rá»±c náº¿u < kCriticalStockThreshold â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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

// â”€â”€ Search + Category filter â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _SearchAndFilter extends StatelessWidget {
  final TextEditingController searchCtrl;
  final String selectedCat;
  final ValueChanged<String> onCatChanged;
  const _SearchAndFilter({required this.searchCtrl, required this.selectedCat, required this.onCatChanged});

  @override
  Widget build(BuildContext context) {
    final cats = ['Táº¥t cáº£', ...kInventoryCategories];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(children: [
        TextField(
          controller: searchCtrl,
          decoration: InputDecoration(
            hintText: 'TÃ¬m sáº£n pháº©m...',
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
                    if (c != 'Táº¥t cáº£') ...[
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

// â”€â”€ Data Table sáº£n pháº©m (thay cho ListView dá»c) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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
            // TÃªn
            DataColumn(
              label: Text('TÃªn sáº£n pháº©m',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // Loáº¡i / Danh má»¥c
            DataColumn(
              label: Text('Loáº¡i',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // Tá»“n kho
            DataColumn(
              numeric: true,
              label: Text('Tá»“n kho',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // GiÃ¡ vá»‘n
            DataColumn(
              numeric: true,
              label: Text('GiÃ¡ vá»‘n',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // GiÃ¡ bÃ¡n
            DataColumn(
              numeric: true,
              label: Text('GiÃ¡ bÃ¡n',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
            // HÃ nh Ä‘á»™ng
            DataColumn(
              label: Text('Thao tÃ¡c',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800,
                      color: ModernTheme.mossGreen)),
            ),
          ],
          rows: products.map((p) {
            final stock = p['stock'] as int? ?? 0;
            final critical = isCriticalStock(p);
            final low = isLowStock(p);
            final name = p['name'] as String? ?? 'â€”';
            final category = p['category'] as String? ?? 'KhÃ¡c';
            final costPrice = (p['cost_price'] as num?)?.toDouble() ?? 0.0;
            final sellPrice = (p['price'] as num?)?.toDouble() ?? 0.0;

            return DataRow(
              color: WidgetStateProperty.resolveWith((states) {
                if (critical) return Colors.red.shade50;
                if (low) return Colors.orange.shade50;
                return null;
              }),
              cells: [
                // TÃªn sáº£n pháº©m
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
                      // Thumbnail áº£nh (náº¿u cÃ³)
                      if ((p['image_url'] as String?)?.isNotEmpty == true) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            width: 28,
                            height: 28,
                            color: Colors.grey.shade300,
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
                // Danh má»¥c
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
                // Tá»“n kho â€” Ä‘á» rá»±c + âš ï¸ náº¿u < 5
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
                      p['unit'] as String? ?? 'cÃ¡i',
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ]),
                ),
                // GiÃ¡ vá»‘n + margin %
                DataCell(
                  costPrice > 0
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${fmt.format(costPrice)}â‚«',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                          if (sellPrice > 0)
                            Builder(builder: (_) {
                              final margin = ((sellPrice - costPrice) / sellPrice * 100);
                              return Text(
                                '${margin.toStringAsFixed(0)}% lá»i',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: margin >= 0 ? Colors.green.shade600 : Colors.red,
                                ),
                              );
                            }),
                        ],
                      )
                    : Text('â€”', style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
                ),
                // GiÃ¡ bÃ¡n
                DataCell(
                  Text(
                    '${fmt.format(sellPrice)}â‚«',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700,
                        color: costPrice > 0 && sellPrice > costPrice
                            ? Colors.green.shade700
                            : ModernTheme.mossGreen),
                  ),
                ),
                // Thao tÃ¡c: Nháº­p / Xuáº¥t
                DataCell(
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    _ActionChip(
                      label: 'Nháº­p',
                      icon: Icons.add,
                      color: ModernTheme.mossGreen,
                      onTap: isWriting ? null : () => onStock(context, p, true),
                    ),
                    const SizedBox(width: 6),
                    _ActionChip(
                      label: 'Xuáº¥t',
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

// â”€â”€ Mini chip nÃºt hÃ nh Ä‘á»™ng trong báº£ng â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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

// â”€â”€ Transaction log â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _TransactionLog extends StatelessWidget {
  final List<StockTransaction> transactions;
  const _TransactionLog({required this.transactions});

  @override
  Widget build(BuildContext context) {
    if (transactions.isEmpty) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.receipt_long_outlined, size: 56, color: Colors.grey),
        const SizedBox(height: 12),
        Text('ChÆ°a cÃ³ lá»‹ch sá»­ giao dá»‹ch',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
        const SizedBox(height: 4),
        Text('Nháº­p/Xuáº¥t kho Ä‘á»ƒ ghi láº¡i lá»‹ch sá»­',
            style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
      ]));
    }

    final dateFmt = DateFormat('dd/MM Â· HH:mm');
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
            // Loáº¡i giao dá»‹ch badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: isIn
                    ? ModernTheme.mossGreen.withValues(alpha: 0.1)
                    : Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                isIn ? 'NHáº¬P' : 'XUáº¤T',
                style: TextStyle(
                    fontSize: 9, fontWeight: FontWeight.w800,
                    color: isIn ? ModernTheme.mossGreen : Colors.orange),
              ),
            ),
          ]),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${tx.reason}${tx.note != null ? " Â· ${tx.note}" : ""}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            Text('${dateFmt.format(tx.createdAt)}${tx.userName != null ? " Â· ${tx.userName}" : ""}',
                style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ]),
          trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(
              '${isIn ? "+" : "âˆ’"}${tx.qty}',
              style: TextStyle(
                  fontWeight: FontWeight.w900, fontSize: 18,
                  color: isIn ? ModernTheme.mossGreen : Colors.orange),
            ),
            Text('${tx.stockBefore}â†’${tx.stockAfter}',
                style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ]),
        );
      },
    );
  }
}

// â”€â”€ Empty state â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _EmptyProducts extends StatelessWidget {
  final bool hasSearch;
  const _EmptyProducts({required this.hasSearch});
  @override
  Widget build(BuildContext context) => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(hasSearch ? Icons.search_off_rounded : Icons.inventory_2_outlined,
          size: 56, color: Colors.grey),
      const SizedBox(height: 12),
      Text(hasSearch ? 'KhÃ´ng tÃ¬m tháº¥y sáº£n pháº©m' : 'Kho trá»‘ng',
          style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
      Text(hasSearch ? 'Thá»­ tá»« khoÃ¡ khÃ¡c' : 'Nháº¥n + Ä‘á»ƒ thÃªm sáº£n pháº©m Ä‘áº§u tiÃªn',
          style: TextStyle(color: Colors.grey.shade400, fontSize: 12)),
    ]),
  );
}

// â”€â”€ Stat pill â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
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

