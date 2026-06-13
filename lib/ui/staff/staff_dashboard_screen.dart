import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/inventory_provider.dart';
import '../owner/owner_bookings_screen.dart';

class StaffDashboardScreen extends StatefulWidget {
  const StaffDashboardScreen({super.key});

  @override
  State<StaffDashboardScreen> createState() => _StaffDashboardScreenState();
}

class _StaffDashboardScreenState extends State<StaffDashboardScreen> {
  final _supabase = Supabase.instance.client;

  bool _loadingPermissions = true;
  Set<String> _permissions = <String>{};

  String? get _ownerId {
    final user = context.read<AuthProvider>().user;
    return user?.managedById ?? user?.id;
  }

  bool get _canManageBookings => _permissions.contains('can_manage_bookings');
  bool get _canCheckIn => _permissions.contains('can_check_in');
  bool get _canViewRevenue => _permissions.contains('can_view_revenue');
  bool get _canManageCourts => _permissions.contains('can_manage_courts');
  bool get _canSellServices => _permissions.contains('can_sell_services');

  bool get _canSeeBookingsTab => _canManageBookings || _canCheckIn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final inventory = context.read<InventoryProvider>();
      await _loadPermissions();
      if (!mounted) return;
      final ownerId = _ownerId;
      if (ownerId != null) {
        await inventory.loadProducts(ownerId);
        await inventory.loadTransactions(ownerId);
      }
    });
  }

  Future<void> _loadPermissions() async {
    final staffId = context.read<AuthProvider>().user?.id;
    if (staffId == null) {
      if (!mounted) return;
      setState(() {
        _permissions = <String>{};
        _loadingPermissions = false;
      });
      return;
    }

    try {
      final rows = await _supabase
          .from('staff_permissions')
          .select('permission_type, is_granted')
          .eq('staff_id', staffId);

      final granted = <String>{};
      for (final row in rows) {
        final isGranted = row['is_granted'] as bool? ?? true;
        final type = (row['permission_type'] as String?)?.trim();
        if (isGranted && type != null && type.isNotEmpty) {
          granted.add(type);
        }
      }

      if (!mounted) return;
      setState(() {
        _permissions = granted;
        _loadingPermissions = false;
      });
    } catch (e) {
      debugPrint('[StaffDashboard] load permissions error: $e');
      if (!mounted) return;
      setState(() {
        _permissions = <String>{};
        _loadingPermissions = false;
      });
    }
  }

  Future<void> _refreshData() async {
    final inventory = context.read<InventoryProvider>();
    await _loadPermissions();
    if (!mounted) return;
    final ownerId = _ownerId;
    if (ownerId != null) {
      await inventory.loadProducts(ownerId);
      await inventory.loadTransactions(ownerId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final ownerId = auth.user?.managedById;
    final tabs = <_StaffTabItem>[
      if (_canSeeBookingsTab)
        _StaffTabItem(
          tab: const Tab(
            icon: Icon(Icons.calendar_today_outlined),
            text: 'Lịch đặt sân',
          ),
          view: OwnerBookingsScreen(
            ownerId: ownerId,
            title: 'Lịch đặt sân',
            subtitle: _canCheckIn
                ? 'Xem booking và thực hiện check-in tại cụm sân đang quản lý'
                : 'Xem booking tại cụm sân đang quản lý',
            canCheckIn: _canCheckIn,
          ),
        ),
      _StaffTabItem(
        tab: const Tab(
          icon: Icon(Icons.point_of_sale_outlined),
          text: 'Bán dịch vụ',
        ),
        view: _StaffSalesTab(ownerId: ownerId ?? '', canSell: _canSellServices),
      ),
    ];

    return Scaffold(
      backgroundColor: ModernTheme.ivory,
      appBar: AppBar(
        title: const Text('Bảng điều khiển nhân viên'),
        backgroundColor: ModernTheme.ivory,
        foregroundColor: ModernTheme.mossGreen,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _refreshData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ownerId == null
          ? const Center(
              child: Text('Không tìm thấy thông tin chủ sân quản lý.'),
            )
          : _loadingPermissions
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    _PermissionsSummary(
                      canManageBookings: _canManageBookings,
                      canCheckIn: _canCheckIn,
                      canManageCourts: _canManageCourts,
                      canViewRevenue: _canViewRevenue,
                      canSellServices: _canSellServices,
                    ),
                    Expanded(
                      child: tabs.isEmpty
                          ? const _NoPermissionView()
                          : DefaultTabController(
                              length: tabs.length,
                              child: Column(
                                children: [
                                  Material(
                                    color: ModernTheme.ivory,
                                    child: TabBar(
                                      labelColor: ModernTheme.mossGreen,
                                      unselectedLabelColor: Colors.grey,
                                      indicatorColor: ModernTheme.goldAccent,
                                      tabs: tabs.map((item) => item.tab).toList(),
                                    ),
                                  ),
                                  Expanded(
                                    child: TabBarView(
                                      children:
                                          tabs.map((item) => item.view).toList(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ],
                ),
    );
  }
}

class _StaffTabItem {
  final Tab tab;
  final Widget view;

  const _StaffTabItem({
    required this.tab,
    required this.view,
  });
}

class _PermissionsSummary extends StatelessWidget {
  final bool canManageBookings;
  final bool canCheckIn;
  final bool canManageCourts;
  final bool canViewRevenue;
  final bool canSellServices;

  const _PermissionsSummary({
    required this.canManageBookings,
    required this.canCheckIn,
    required this.canManageCourts,
    required this.canViewRevenue,
    required this.canSellServices,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _PermissionChip(
            label: 'Quản lý lịch',
            enabled: canManageBookings,
            icon: Icons.event_available_outlined,
          ),
          _PermissionChip(
            label: 'Check-in',
            enabled: canCheckIn,
            icon: Icons.qr_code_scanner_outlined,
          ),
          _PermissionChip(
            label: 'Quản lý sân',
            enabled: canManageCourts,
            icon: Icons.sports_tennis_outlined,
          ),
          _PermissionChip(
            label: 'Xem doanh thu',
            enabled: canViewRevenue,
            icon: Icons.insights_outlined,
          ),
          _PermissionChip(
            label: 'Bán dịch vụ',
            enabled: canSellServices,
            icon: Icons.point_of_sale_outlined,
          ),
        ],
      ),
    );
  }
}

class _PermissionChip extends StatelessWidget {
  final String label;
  final bool enabled;
  final IconData icon;

  const _PermissionChip({
    required this.label,
    required this.enabled,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final color = enabled ? ModernTheme.mossGreen : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _NoPermissionView extends StatelessWidget {
  const _NoPermissionView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.lock_outline, size: 48, color: Colors.grey),
            SizedBox(height: 12),
            Text(
              'Tài khoản này chưa được cấp quyền thao tác.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 8),
            Text(
              'Hãy liên hệ chủ sân để được cấp quyền quản lý lịch hoặc check-in.',
              style: TextStyle(color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffSalesTab extends StatelessWidget {
  final String ownerId;
  final bool canSell;

  const _StaffSalesTab({required this.ownerId, required this.canSell});

  Future<void> _sellProduct(
    BuildContext context,
    Map<String, dynamic> product,
  ) async {
    final qtyCtrl = TextEditingController(text: '1');
    final noteCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final auth = context.read<AuthProvider>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Bán ${product['name'] ?? 'dịch vụ'}'),
        content: Form(
          key: formKey,
          child: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: qtyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Số lượng',
                    prefixIcon: Icon(Icons.confirmation_number_outlined),
                  ),
                  validator: (v) {
                    final qty = int.tryParse(v ?? '');
                    if (qty == null || qty <= 0) {
                      return 'Nhập số lượng hợp lệ';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú',
                    prefixIcon: Icon(Icons.note_alt_outlined),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final qty = int.parse(qtyCtrl.text);
              final inventory = context.read<InventoryProvider>();
              final err = await inventory.exportProduct(
                    productId: product['id'] as String,
                    qty: qty,
                    ownerId: ownerId,
                    reason: 'Bán hàng',
                    userName: auth.user?.displayName,
                    note:
                        noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
                  );
              if (!context.mounted || !ctx.mounted) return;
              if (err != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err)),
                );
                return;
              }
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Đã ghi nhận giao dịch bán dịch vụ.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<InventoryProvider>(
      builder: (context, inv, _) {
        final products = inv.products.where((p) {
          final active = p['is_active'] as bool? ?? true;
          return active;
        }).toList();
        final sales = inv.transactions.where((t) => t.type == 'out').take(20).toList();

        if (inv.isLoading && products.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }

        return RefreshIndicator(
          onRefresh: () async {
            await inv.loadProducts(ownerId);
            await inv.loadTransactions(ownerId);
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Dịch vụ đang bán',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (products.isEmpty)
                        const Text(
                          'Chưa có dịch vụ nào trong kho.',
                          style: TextStyle(color: Colors.grey),
                        )
                      else
                        ...products.map((product) {
                          final stock = product['stock'] as int? ?? 0;
                          final price =
                              (product['price'] as num?)?.toDouble() ?? 0.0;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor:
                                  ModernTheme.goldAccent.withValues(alpha: 0.14),
                              child: const Icon(Icons.shopping_bag_outlined),
                            ),
                            title: Text(
                              product['name'] as String? ?? 'Dịch vụ',
                            ),
                            subtitle: Text(
                              'Tồn: $stock • Giá: ${price.toStringAsFixed(0)}đ',
                            ),
                            trailing: FilledButton(
                              onPressed: (stock <= 0 || !canSell)
                                  ? null
                                  : () => _sellProduct(context, product),
                              child: Text(canSell ? 'Bán' : 'Khóa'),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Giao dịch gần đây',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (sales.isEmpty)
                        const Text(
                          'Chưa có giao dịch bán dịch vụ.',
                          style: TextStyle(color: Colors.grey),
                        )
                      else
                        ...sales.map(
                          (tx) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.receipt_long_outlined,
                              color: ModernTheme.mossGreen,
                            ),
                            title: Text(tx.productName),
                            subtitle: Text(
                              '${tx.qty} sản phẩm • ${tx.userName ?? 'Staff'}',
                            ),
                            trailing: Text(
                              '${tx.price.toStringAsFixed(0)}đ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
