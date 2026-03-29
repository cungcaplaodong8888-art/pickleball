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

  bool get _canSeeBookingsTab => _canManageBookings || _canCheckIn;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadPermissions();
      final ownerId = _ownerId;
      if (ownerId != null) {
        await context.read<InventoryProvider>().loadProducts(ownerId);
        await context.read<InventoryProvider>().loadTransactions(ownerId);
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
    await _loadPermissions();
    final ownerId = _ownerId;
    if (ownerId != null) {
      await context.read<InventoryProvider>().loadProducts(ownerId);
      await context.read<InventoryProvider>().loadTransactions(ownerId);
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
            text: 'Lich dat san',
          ),
          view: OwnerBookingsScreen(
            ownerId: ownerId,
            title: 'Lich dat san',
            subtitle: _canCheckIn
                ? 'Xem booking va thuc hien check-in tai cum san dang quan ly'
                : 'Xem booking tai cum san dang quan ly',
            canCheckIn: _canCheckIn,
          ),
        ),
      _StaffTabItem(
        tab: const Tab(
          icon: Icon(Icons.point_of_sale_outlined),
          text: 'Ban dich vu',
        ),
        view: _StaffSalesTab(ownerId: ownerId ?? ''),
      ),
    ];

    return Scaffold(
      backgroundColor: ModernTheme.ivory,
      appBar: AppBar(
        title: const Text('Staff Dashboard'),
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
              child: Text('Khong tim thay thong tin chu san quan ly.'),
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

  const _PermissionsSummary({
    required this.canManageBookings,
    required this.canCheckIn,
    required this.canManageCourts,
    required this.canViewRevenue,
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
            label: 'Quan ly lich',
            enabled: canManageBookings,
            icon: Icons.event_available_outlined,
          ),
          _PermissionChip(
            label: 'Check-in',
            enabled: canCheckIn,
            icon: Icons.qr_code_scanner_outlined,
          ),
          _PermissionChip(
            label: 'Quan ly san',
            enabled: canManageCourts,
            icon: Icons.sports_tennis_outlined,
          ),
          _PermissionChip(
            label: 'Xem doanh thu',
            enabled: canViewRevenue,
            icon: Icons.insights_outlined,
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
              'Tai khoan nay chua duoc cap quyen thao tac.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 8),
            Text(
              'Hay lien he chu san de duoc cap quyen quan ly lich hoac check-in.',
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

  const _StaffSalesTab({required this.ownerId});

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
        title: Text('Ban ${product['name'] ?? 'dich vu'}'),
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
                    labelText: 'So luong',
                    prefixIcon: Icon(Icons.confirmation_number_outlined),
                  ),
                  validator: (v) {
                    final qty = int.tryParse(v ?? '');
                    if (qty == null || qty <= 0) {
                      return 'Nhap so luong hop le';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chu',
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
            child: const Text('Huy'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final qty = int.parse(qtyCtrl.text);
              final err = await context.read<InventoryProvider>().exportProduct(
                    productId: product['id'] as String,
                    qty: qty,
                    ownerId: ownerId,
                    reason: 'Ban hang',
                    userName: auth.user?.displayName,
                    note:
                        noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
                  );
              if (!context.mounted) return;
              if (err != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err)),
                );
                return;
              }
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Da ghi nhan giao dich ban dich vu.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            child: const Text('Xac nhan'),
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
                        'Dich vu dang ban',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (products.isEmpty)
                        const Text(
                          'Chua co dich vu nao trong kho.',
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
                              product['name'] as String? ?? 'Dich vu',
                            ),
                            subtitle: Text(
                              'Ton: $stock • Gia: ${price.toStringAsFixed(0)}d',
                            ),
                            trailing: FilledButton(
                              onPressed: stock <= 0
                                  ? null
                                  : () => _sellProduct(context, product),
                              child: const Text('Ban'),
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
                        'Giao dich gan day',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (sales.isEmpty)
                        const Text(
                          'Chua co giao dich ban dich vu.',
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
                              '${tx.qty} san pham • ${tx.userName ?? 'Staff'}',
                            ),
                            trailing: Text(
                              '${tx.price.toStringAsFixed(0)}d',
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
