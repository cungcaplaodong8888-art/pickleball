import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../owner/add_court_screen.dart';
import '../owner/edit_court_screen.dart';
import '../../data/models/court_model.dart';

class OwnerProfileTab extends StatefulWidget {
  const OwnerProfileTab({super.key});

  @override
  State<OwnerProfileTab> createState() => _OwnerProfileTabState();
}

class _OwnerProfileTabState extends State<OwnerProfileTab> {
  final _supabase = Supabase.instance.client;
  final List<Map<String, dynamic>> _courts = [];
  int _todayBookings = 0;
  double _todayRevenue = 0.0;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) return;

    setState(() => _loading = true);

    try {
      // Load courts
      final courtsRaw = await _supabase
          .from('courts')
          .select('id, name, latitude, longitude, address, city, image_url, created_at, owner_id, sub_court_count, price_per_hour')
          .eq('owner_id', uid)
          .order('created_at', ascending: false);

      _courts.clear();
      for (int i = 0; i < (courtsRaw as List).length; i++) {
        final item = courtsRaw[i];
        _courts.add(Map<String, dynamic>.from(item as Map));
      }

      // Load today bookings
      final courtIds = <String>[];
      for (final c in _courts) {
        final id = c['id'];
        if (id != null) courtIds.add(id.toString());
      }

      _todayBookings = 0;
      _todayRevenue = 0.0;

      if (courtIds.isNotEmpty) {
        try {
          final now = DateTime.now();
          final y = now.year.toString();
          final m = now.month.toString().padLeft(2, '0');
          final d = now.day.toString().padLeft(2, '0');
          final todayStr = '$y-$m-$d';

          final bookingsRaw = await _supabase
              .from('bookings')
              .select('price, booking_time')
              .inFilter('court_id', courtIds);

          for (int i = 0; i < (bookingsRaw as List).length; i++) {
            final item = bookingsRaw[i];
            final b = Map<String, dynamic>.from(item as Map);
            final btStr = b['booking_time'];
            if (btStr == null) continue;
            final bt = DateTime.tryParse(btStr.toString());
            if (bt == null) continue;
            final by = bt.year.toString();
            final bm = bt.month.toString().padLeft(2, '0');
            final bd = bt.day.toString().padLeft(2, '0');
            if ('$by-$bm-$bd' == todayStr) {
              _todayBookings++;
              final p = b['price'];
              if (p is num) _todayRevenue += p.toDouble();
            }
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[OwnerTab] $e');
    }

    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Stats
          Row(children: [
            Expanded(child: _StatCard(
              icon: Icons.calendar_today_rounded,
              label: 'Đặt sân hôm nay',
              value: '$_todayBookings',
              color: ModernTheme.accentGreen,
            )),
            const SizedBox(width: 10),
            Expanded(child: _StatCard(
              icon: Icons.attach_money_rounded,
              label: 'Doanh thu hôm nay',
              value: _fmt(_todayRevenue),
              color: Colors.amber,
            )),
          ]),
          const SizedBox(height: 16),

          // Header
          Row(children: [
            const Text('Sân của tôi',
                style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: ModernTheme.textPremiumDark)),
            const Spacer(),
            TextButton.icon(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const AddCourtScreen()))
                  .then((res) { if (res == true) _load(); }),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Thêm sân'),
              style: TextButton.styleFrom(
                  foregroundColor: ModernTheme.accentGreen),
            ),
          ]),
          const SizedBox(height: 8),

          // Courts list
          if (_courts.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: ModernTheme.ivory,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: ModernTheme.goldAccent.withValues(alpha: 0.2)),
              ),
              child: Column(children: [
                const Icon(Icons.sports_tennis_outlined,
                    size: 48, color: Colors.grey),
                const SizedBox(height: 8),
                const Text('Chưa có sân nào',
                    style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(
                          builder: (_) => const AddCourtScreen()))
                          .then((res) { if (res == true) _load(); }),
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm sân đầu tiên'),
                ),
              ]),
            )
          else
            for (final c in _courts)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: c['image_url'] != null
                        ? Image.network(
                            c['image_url'].toString(),
                            width: 52,
                            height: 52,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _courtIcon(),
                          )
                        : _courtIcon(),
                  ),
                  title: Text(c['name']?.toString() ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    [c['address'], c['city']]
                        .where((s) =>
                            s != null && s.toString().isNotEmpty)
                        .join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.edit_outlined,
                        color: ModernTheme.accentGreen),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => EditCourtScreen(
                                court: Court.fromJson(c)))),
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _courtIcon() => Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          color: ModernTheme.accentGreen.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(Icons.sports_tennis,
            color: ModernTheme.accentGreen),
      );

  String _fmt(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M₫';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}K₫';
    return '${v.toStringAsFixed(0)}₫';
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w900,
                  fontSize: 18)),
          Text(label,
              style:
                  const TextStyle(color: Colors.grey, fontSize: 11)),
        ],
      ),
    );
  }
}
