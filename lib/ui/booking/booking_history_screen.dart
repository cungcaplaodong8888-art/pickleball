import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';

class BookingHistoryScreen extends StatefulWidget {
  final String userId;
  const BookingHistoryScreen({super.key, required this.userId});

  @override
  State<BookingHistoryScreen> createState() => _BookingHistoryScreenState();
}

class _BookingHistoryScreenState extends State<BookingHistoryScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _bookings = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await _supabase
          .from('bookings')
          .select('*, courts(name, address)')
          .eq('owner_id', widget.userId)
          .order('booking_time', ascending: false)
          .limit(50);
      if (mounted) {
        setState(() {
          _bookings = List<Map<String, dynamic>>.from(data);
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('[BookingHistory] $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancel(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hủy đặt sân?'),
        content: const Text('Bạn có chắc muốn hủy lịch đặt này?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Không')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child:
                  const Text('Hủy đặt', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true) return;
    await _supabase
        .from('bookings')
        .update({'status': 'cancelled'}).eq('id', id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Lịch sử đặt sân',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _bookings.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.calendar_today_outlined,
                          size: 56, color: Colors.grey),
                      SizedBox(height: 12),
                      Text('Chưa có lịch đặt sân nào',
                          style: TextStyle(color: Colors.grey, fontSize: 15)),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _bookings.length,
                    itemBuilder: (_, i) {
                      final b = _bookings[i];
                      final court = b['courts'] as Map<String, dynamic>?;
                      final courtName = court?['name'] as String? ??
                          b['court_name'] as String? ??
                          'Sân';
                      final bt =
                          DateTime.tryParse(b['booking_time'] as String? ?? '');
                      final price = (b['price'] as num?)?.toDouble() ?? 0;
                      final status = b['status'] as String? ?? 'pending';
                      final isPending = status == 'pending';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color:
                                    _statusColor(status).withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(_statusIcon(status),
                                  color: _statusColor(status), size: 24),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(courtName,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14),
                                    overflow: TextOverflow.ellipsis),
                                if (bt != null)
                                  Text(
                                    DateFormat('dd/MM/yyyy HH:mm').format(bt),
                                    style: const TextStyle(
                                        color: Colors.grey, fontSize: 12),
                                  ),
                                Row(children: [
                                  Container(
                                    margin: const EdgeInsets.only(top: 4),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: _statusColor(status)
                                          .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(_statusLabel(status),
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: _statusColor(status),
                                            fontWeight: FontWeight.bold)),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _formatMoney(price),
                                    style: const TextStyle(
                                        color: ModernTheme.accentGreen,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13),
                                  ),
                                ]),
                              ],
                            )),
                            if (isPending)
                              TextButton(
                                onPressed: () => _cancel(b['id'] as String),
                                style: TextButton.styleFrom(
                                    foregroundColor: Colors.red),
                                child: const Text('Hủy',
                                    style: TextStyle(fontSize: 12)),
                              ),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
    );
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'confirmed':
      case 'payment_confirmed':
        return Colors.green;
      case 'cancelled':
      case 'payment_rejected':
        return Colors.red;
      case 'payment_submitted':
        return Colors.blue;
      default:
        return Colors.orange;
    }
  }

  IconData _statusIcon(String s) {
    switch (s) {
      case 'confirmed':
      case 'payment_confirmed':
        return Icons.check_circle_outline_rounded;
      case 'cancelled':
      case 'payment_rejected':
        return Icons.cancel_outlined;
      case 'payment_submitted':
        return Icons.hourglass_top_rounded;
      default:
        return Icons.access_time_rounded;
    }
  }

  String _statusLabel(String s) {
    switch (s) {
      case 'confirmed':
      case 'payment_confirmed':
        return 'Đã xác nhận';
      case 'cancelled':
        return 'Đã hủy';
      case 'payment_rejected':
        return 'Bị từ chối';
      case 'payment_submitted':
        return 'Đang đối soát';
      default:
        return 'Chờ thanh toán';
    }
  }

  String _formatMoney(double v) {
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M₫';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(0)}K₫';
    return '${v.toStringAsFixed(0)}₫';
  }
}
