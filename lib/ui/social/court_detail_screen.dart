import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../core/services/table_availability.dart';
import '../../data/models/court_model.dart';

import '../../data/models/match_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/match_provider.dart';

// ─── Data classes ────────────────────────────────────────────────────────────

/// Represents one available service of a court from court_services table
class _Service {
  final String id;
  final String name;
  final double price;
  final String unit;
  bool selected = false;

  _Service({
    required this.id,
    required this.name,
    required this.price,
    required this.unit,
  });
}

// ─── Screen ──────────────────────────────────────────────────────────────────

class CourtDetailScreen extends StatefulWidget {
  final Court court;
  const CourtDetailScreen({super.key, required this.court});
  @override
  State<CourtDetailScreen> createState() => _CourtDetailScreenState();
}

class _CourtDetailScreenState extends State<CourtDetailScreen> {
  List<MatchModel> _courtMatches = [];
  bool _loadingMatches = true;
  double _avgRating = 0;
  int _reviewCount = 0;

  // ── Active booking detection ──────────────────────────────────────
  /// non-null = user has an active booking at this court
  Map<String, dynamic>? _activeBooking;
  bool _checkingBooking = false;

  // ── Race-condition guard cho "Mua thêm dịch vụ" ──────────────────
  /// true khi đang ghi Supabase → block mọi tap thứ hai
  bool _isMerging = false;

  @override
  void initState() {
    super.initState();
    _loadMatches();
    _loadRating();
    _checkActiveBooking();
  }

  // ─────────────────────────────────────────────────────────────────
  // Check if current user has an active booking at this court
  // ─────────────────────────────────────────────────────────────────
  Future<void> _checkActiveBooking() async {
    final userId = context.read<AuthProvider>().user?.id;
    if (userId == null) return;
    if (mounted) setState(() => _checkingBooking = true);

    try {
      final data = await Supabase.instance.client
          .from('bookings')
          .select('id, court_id, user_id, total_price, services_selected, status, created_at')
          .eq('court_id', widget.court.id)
          .eq('user_id', userId)
          .inFilter('status', ['confirmed', 'active', 'pending'])
          .order('created_at', ascending: false)
          .limit(1);

      if (mounted) {
        setState(() {
          _activeBooking = (data as List).isNotEmpty ? data.first : null;
          _checkingBooking = false;
        });
      }
    } catch (e) {
      debugPrint('[CourtDetail] _checkActiveBooking error: $e');
      if (mounted) setState(() => _checkingBooking = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // Merge newly chosen services into the existing booking
  // ─────────────────────────────────────────────────────────────────
  Future<bool> _mergeServicesIntoBooking({
    required String bookingId,
    required List<_Service> newServices,
    required double addedAmount,
  }) async {
    // ✅ Guard: chặn gọi đồng thời (double-tap, spam bấm)
    if (_isMerging) return false;
    if (mounted) setState(() => _isMerging = true);

    try {
      // 1. Fetch current booking để lấy services + total hiện tại
      final row = await Supabase.instance.client
          .from('bookings')
          .select('services_selected, total_price')
          .eq('id', bookingId)
          .single();

      // ✅ Kiểm tra widget còn sống sau await đầu tiên
      if (!mounted) return false;

      // 2. Decode existing services list
      final existingServicesJson = row['services_selected'] as String?;
      final existingServices = existingServicesJson != null && existingServicesJson.isNotEmpty
          ? (jsonDecode(existingServicesJson) as List).cast<Map<String, dynamic>>()
          : <Map<String, dynamic>>[];

      // 3. Append new services
      final updatedServices = [
        ...existingServices,
        ...newServices.map((s) => {
              'id': s.id,
              'name': s.name,
              'price': s.price,
              'unit': s.unit,
              'added_at': DateTime.now().toIso8601String(),
            }),
      ];

      // 4. New total
      final currentTotal = (row['total_price'] as num?)?.toDouble() ?? 0.0;
      final newTotal = currentTotal + addedAmount;

      // 5. ✅ Ghi DB TRƯỚC — await hoàn toàn trước khi update UI
      await Supabase.instance.client.from('bookings').update({
        'services_selected': jsonEncode(updatedServices),
        'total_price': newTotal,
      }).eq('id', bookingId);

      // ✅ Kiểm tra mounted sau DB write
      if (!mounted) return true; // DB đã ghi thành công dù UI đã dispose

      // 6. Refresh local booking state CHỈ sau khi DB xác nhận
      await _checkActiveBooking();
      return true;
    } catch (e) {
      debugPrint('[CourtDetail] _mergeServices error: $e');
      return false;
    } finally {
      // ✅ Luôn reset flag dù thành công hay thất bại
      if (mounted) setState(() => _isMerging = false);
    }
  }

  // ─────────────────────────────────────────────────────────────────
  // Show Add-on services bottom sheet
  // ─────────────────────────────────────────────────────────────────
  void _showAddServicesSheet(BuildContext context) {
    // ✅ Guard: không mở sheet khi đang xử lý DB
    if (_isMerging) return;

    final userName = context.read<AuthProvider>().user?.displayName ?? 'Bạn';
    final userId = context.read<AuthProvider>().user?.id;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddServicesSheet(
        court: widget.court,
        bookingId: _activeBooking!['id'] as String,
        userName: userName,
        onConfirm: (services, total) async {
          final ok = await _mergeServicesIntoBooking(
            bookingId: _activeBooking!['id'] as String,
            newServices: services,
            addedAmount: total,
          );
          // ✅ Kiểm tra mounted TRƯỚC khi dùng context sau await
          if (!context.mounted) return ok;

          if (ok) {
            // Tích điểm loyalty — non-fatal nếu RPC lỗi
            if (userId != null) {
              try {
                final pointsEarned = (total / 10000).floor().clamp(1, 50);
                final newTotalPts = await Supabase.instance.client
                    .rpc('add_loyalty_points', params: {
                  'p_user_id': userId,
                  'p_points': pointsEarned,
                });
                // ✅ Kiểm tra mounted sau RPC await
                if (!context.mounted) return ok;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(
                      '✅ Đã thêm dịch vụ! +$pointsEarned điểm tích luỹ (Tổng: $newTotalPts ⭐)'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: Colors.green.shade700,
                  duration: const Duration(seconds: 3),
                ));
              } catch (e) {
                debugPrint('[Loyalty] RPC error: $e');
                // ✅ Kiểm tra mounted trong catch
                if (!context.mounted) return ok;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: const Text('✅ Đã thêm dịch vụ vào hoá đơn!'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: Colors.green.shade700,
                ));
              }
            } else {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: const Text('✅ Đã thêm dịch vụ vào hoá đơn!'),
                behavior: SnackBarBehavior.floating,
                backgroundColor: Colors.green.shade700,
              ));
            }
          } else {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: const Text('❌ Lỗi kết nối. Vui lòng thử lại.'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: Colors.red.shade700,
            ));
          }
          return ok;
        },
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────
  // Rating helpers (unchanged)
  // ─────────────────────────────────────────────────────────────────
  Future<void> _loadRating() async {
    try {
      final prefix = '[REVIEW:${widget.court.id}]';
      final data = await Supabase.instance.client
          .from('feed_posts')
          .select('content')
          .like('content', '$prefix%');
      final reviews = (data as List);
      if (reviews.isEmpty) return;
      double total = 0;
      for (final r in reviews) {
        final m =
            RegExp(r'\[RATING:(\d)\]').firstMatch(r['content'] as String? ?? '');
        if (m != null) total += int.parse(m.group(1)!);
      }
      if (mounted) {
        setState(() {
          _avgRating = total / reviews.length;
          _reviewCount = reviews.length;
        });
      }
    } catch (e) {
      debugPrint('loadRating: $e');
    }
  }

  Future<void> _loadMatches() async {
    try {
      final includePlayers = !TableAvailability.isDisabled('match_players');
      final select = includePlayers
          ? '*, profiles!matches_host_id_fkey(display_name), courts(name), match_players(user_id)'
          : '*, profiles!matches_host_id_fkey(display_name), courts(name)';

      dynamic data;
      try {
        data = await Supabase.instance.client
            .from('matches')
            .select(select)
            .eq('court_id', widget.court.id)
            .inFilter('status', ['open', 'full'])
            .order('match_time', ascending: true)
            .limit(10);
      } catch (e) {
        if (includePlayers &&
            TableAvailability.markMissingIfNeeded(e, 'match_players')) {
          data = await Supabase.instance.client
              .from('matches')
              .select(
                  '*, profiles!matches_host_id_fkey(display_name), courts(name)')
              .eq('court_id', widget.court.id)
              .inFilter('status', ['open', 'full'])
              .order('match_time', ascending: true)
              .limit(10);
        } else {
          rethrow;
        }
      }
      if (mounted) {
        setState(() {
          _courtMatches =
              (data as List).map((j) => MatchModel.fromJson(j)).toList();
          _loadingMatches = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadingMatches = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final hasActiveBooking = _activeBooking != null;

    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadMatches();
          await _checkActiveBooking();
        },
        child: CustomScrollView(
          slivers: [
            // Hero AppBar
            SliverAppBar(
              expandedHeight: 240,
              pinned: true,
              backgroundColor: ModernTheme.textPremiumDark,
              foregroundColor: Colors.white,
              flexibleSpace: FlexibleSpaceBar(
                background: _CourtHeroImage(court: widget.court),
                title: Text(sanitizeText(widget.court.name),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        shadows: [Shadow(blurRadius: 8)])),
                titlePadding: const EdgeInsets.fromLTRB(56, 0, 16, 14),
              ),
              leading: IconButton(
                icon: const CircleAvatar(
                  backgroundColor: Colors.white,
                  radius: 18,
                  child: Icon(Icons.arrow_back,
                      color: ModernTheme.textPremiumDark, size: 20),
                ),
                onPressed: () => Navigator.pop(context),
              ),
              actions: [
                if (_avgRating > 0)
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(right: 4),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.star_rounded,
                            color: Color(0xFFFFD700), size: 14),
                        const SizedBox(width: 4),
                        Text(
                            '${_avgRating.toStringAsFixed(1)} ($_reviewCount)',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(
                        text:
                            '${sanitizeText(widget.court.name)} — ${sanitizeText(widget.court.address)}'));
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('📋 Đã sao chép thông tin sân!'),
                            duration: Duration(seconds: 2),
                            behavior: SnackBarBehavior.floating));
                  },
                ),
              ],
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Location card ───────────────────────────────
                      _Card(children: [
                        _InfoRow(Icons.location_on_outlined, 'Địa chỉ',
                            widget.court.address.isNotEmpty
                                ? sanitizeText(widget.court.address)
                                : 'N/A'),
                        if (widget.court.city != null &&
                            widget.court.city!.isNotEmpty) ...[
                          const Divider(height: 1, indent: 44),
                          _InfoRow(Icons.location_city_outlined, 'Thành phố',
                              widget.court.city!),
                        ],
                        const Divider(height: 1, indent: 44),
                        _InfoRow(
                            Icons.gps_fixed,
                            'Tọa độ',
                            '${widget.court.latitude.toStringAsFixed(5)}, ${widget.court.longitude.toStringAsFixed(5)}'),
                      ]),
                      const SizedBox(height: 14),

                      // ── Active booking banner ───────────────────────
                      if (hasActiveBooking) ...[
                        _ActiveBookingBanner(booking: _activeBooking!),
                        const SizedBox(height: 14),
                      ],

                      // ── Action buttons ──────────────────────────────
                      Row(children: [
                        Expanded(
                          child: _ActionBtn(
                            icon: Icons.directions_outlined,
                            label: 'Chỉ đường',
                            color: ModernTheme.accentGreen,
                            onTap: () => _openMaps(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _checkingBooking
                              ? Container(
                                  height: 50,
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Center(
                                      child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )),
                                )
                              : hasActiveBooking
                                  // ── "Mua thêm dịch vụ" ───────────
                                  ? _ActionBtn(
                                      icon: Icons.add_shopping_cart_rounded,
                                      label: _isMerging
                                          ? 'Đang xử lý...'
                                          : 'Mua Thêm Dịch Vụ',
                                      color: _isMerging
                                          ? Colors.grey
                                          : const Color(0xFFDAA520),
                                      onTap: _isMerging
                                          ? () {} // no-op khi đang ghi DB
                                          : () => _showAddServicesSheet(context),
                                    )
                                  // ── "Create Match" (default) ──────
                                  : (context.read<AuthProvider>().user?.role == 'player')
                                    ? const SizedBox.shrink()
                                    : _ActionBtn(
                                        icon: Icons.add_circle_outline,
                                        label: 'Tạo trận đấu',
                                        color: Colors.blue,
                                        onTap: () =>
                                            _showCreateMatch(context, auth),
                                      ),
                        ),
                      ]),
                      const SizedBox(height: 22),

                      // ── Matches at this court ───────────────────────
                      Row(children: [
                        const Text('Các trận tại đây',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: ModernTheme.textPremiumDark)),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.refresh,
                              size: 18, color: Colors.grey),
                          onPressed: _loadMatches,
                        ),
                      ]),
                      const SizedBox(height: 8),

                      if (_loadingMatches)
                        const Center(
                            child: Padding(
                          padding: EdgeInsets.all(24),
                          child: CircularProgressIndicator(),
                        ))
                      else if (_courtMatches.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 6)
                            ],
                          ),
                          child: Column(children: [
                            Icon(Icons.sports_tennis,
                                size: 42, color: Colors.grey.shade300),
                            const SizedBox(height: 8),
                            const Text('Không có trận nào đang mở tại sân này.',
                                style: TextStyle(color: Colors.grey)),
                            const SizedBox(height: 8),
                            if (context.read<AuthProvider>().user?.role != 'player')
                               TextButton.icon(
                                 onPressed: () =>
                                     _showCreateMatch(context, auth),
                                 icon: const Icon(Icons.add, size: 16),
                                 label: const Text('Tạo trận ngay'),
                               ),
                          ]),
                        )
                      else
                        ..._courtMatches.map((m) => _MatchCard(
                                match: m,
                                currentUserId: auth.user?.id,
                                onJoin: () async {
                                  final userId = auth.user?.id;
                                  if (userId == null) return;
                                  
                                  final ok = await context
                                      .read<MatchProvider>()
                                      .joinMatch(m.id, userId);
                                      
                                  if (context.mounted) {
                                    final provider = context.read<MatchProvider>();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                            content: Text(ok
                                                ? '🎉 Tham gia thành công!'
                                                : (provider.error ?? 'Không thể tham gia.'))));
                                    if (ok) {
                                      _loadMatches();
                                      provider.loadMyMatches(userId);
                                    }
                                  }
                                },
                              )),
                      const SizedBox(height: 32),
                    ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMaps() async {
    final uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=${widget.court.latitude},${widget.court.longitude}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Không thể mở Bản đồ.')));
    }
  }

  void _showCreateMatch(BuildContext context, AuthProvider auth) {
    if (auth.user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đăng nhập để tạo trận đấu.')));
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _CreateMatchHere(
        court: widget.court,
        userId: auth.user!.id,
        onCreated: () {
          _loadMatches();
          context.read<MatchProvider>().loadMyMatches(auth.user!.id);
        },
      ),
    );
  }
}

// ─── Active Booking Banner ────────────────────────────────────────────────────
class _ActiveBookingBanner extends StatelessWidget {
  final Map<String, dynamic> booking;
  const _ActiveBookingBanner({required this.booking});

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(
        locale: 'vi_VN', symbol: '₫', decimalDigits: 0);
    final total = (booking['total_price'] as num?)?.toDouble() ?? 0.0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFDAA520), Color(0xFFFF8C00)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFFDAA520).withValues(alpha: 0.3),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Row(children: [
        const Icon(Icons.event_available_rounded, color: Colors.white, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('✅ Bạn đang có booking tại đây',
                  style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
              const SizedBox(height: 2),
              Text('Hoá đơn hiện tại: ${fmt.format(total)}',
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 12)),
            ],
          ),
        ),
      ]),
    );
  }
}

// ─── Add Services Bottom Sheet ────────────────────────────────────────────────
class _AddServicesSheet extends StatefulWidget {
  final Court court;
  final String bookingId;
  final String userName;
  final Future<bool> Function(List<_Service>, double) onConfirm;

  const _AddServicesSheet({
    required this.court,
    required this.bookingId,
    required this.userName,
    required this.onConfirm,
  });

  @override
  State<_AddServicesSheet> createState() => _AddServicesSheetState();
}

class _AddServicesSheetState extends State<_AddServicesSheet> {
  List<_Service> _services = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _fetchServices();
  }

  Future<void> _fetchServices() async {
    try {
      final data = await Supabase.instance.client
          .from('court_services')
          .select('id, name, price, unit')
          .eq('court_id', widget.court.id)
          .eq('is_active', true)
          .order('name');

      if (mounted) {
        setState(() {
          _services = (data as List)
              .map((s) => _Service(
                    id: s['id'] as String,
                    name: s['name'] as String,
                    price: (s['price'] as num).toDouble(),
                    unit: s['unit'] as String? ?? 'lần',
                  ))
              .toList();
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('[AddServices] fetch error: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  double get _selectedTotal =>
      _services.where((s) => s.selected).fold(0.0, (sum, s) => sum + s.price);

  List<_Service> get _selectedServices =>
      _services.where((s) => s.selected).toList();

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.currency(
        locale: 'vi_VN', symbol: '₫', decimalDigits: 0);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFDAA520).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.add_shopping_cart_rounded,
                  color: Color(0xFFDAA520), size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Mua Thêm Dịch Vụ',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: ModernTheme.textPremiumDark)),
                    Text(widget.court.name,
                        style: const TextStyle(
                            fontSize: 12, color: Colors.grey)),
                  ]),
            ),
            IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Colors.grey)),
          ]),
          const SizedBox(height: 4),

          // Greeting popup
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFFDAA520).withValues(alpha: 0.08),
                  Colors.orange.withValues(alpha: 0.05),
                ],
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: const Color(0xFFDAA520).withValues(alpha: 0.2)),
            ),
            child: Row(children: [
              const Text('👋', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Chào ${widget.userName}, bạn đang chơi tại sân!',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: Color(0xFF5A3D00)),
                      ),
                      const Text(
                        'Bạn muốn order thêm gì không?',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ]),
              ),
            ]),
          ),
          const SizedBox(height: 10),

          // Loyalty info chip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.purple.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.stars_rounded,
                  size: 16, color: Colors.purple),
              const SizedBox(width: 6),
              const Text(
                'Mỗi đơn tích điểm đổi giờ chơi miễn phí!',
                style: TextStyle(
                    fontSize: 11,
                    color: Colors.purple,
                    fontWeight: FontWeight.w600),
              ),
            ]),
          ),
          const SizedBox(height: 12),

          // Service list
          if (_loading)
            const Center(
                child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ))
          else if (_services.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  Icon(Icons.local_offer_outlined,
                      size: 40, color: Colors.grey.shade300),
                  const SizedBox(height: 8),
                  const Text('Sân này chưa có dịch vụ nào.',
                      style: TextStyle(color: Colors.grey)),
                ]),
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.4),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _services.length,
                itemBuilder: (ctx, i) {
                  final s = _services[i];
                  return CheckboxListTile(
                    value: s.selected,
                    activeColor: const Color(0xFFDAA520),
                    contentPadding: EdgeInsets.zero,
                    onChanged: (_) =>
                        setState(() => s.selected = !s.selected),
                    title: Text(s.name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${fmt.format(s.price)} / ${s.unit}',
                        style: const TextStyle(fontSize: 12)),
                    secondary: Container(
                      width: 36,
                      height: 36,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: s.selected
                            ? const Color(0xFFDAA520).withValues(alpha: 0.12)
                            : Colors.grey.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(Icons.local_offer,
                          size: 18,
                          color: s.selected
                              ? const Color(0xFFDAA520)
                              : Colors.grey),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 12),

          // Total + Confirm
          if (_selectedServices.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFDAA520).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: const Color(0xFFDAA520).withValues(alpha: 0.3)),
              ),
              child: Row(children: [
                const Icon(Icons.shopping_bag_outlined,
                    color: Color(0xFFDAA520), size: 18),
                const SizedBox(width: 8),
                const Text('Thêm vào hoá đơn:',
                    style: TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 13)),
                const Spacer(),
                Text(
                  fmt.format(_selectedTotal),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Color(0xFFDAA520)),
                ),
              ]),
            ),
            const SizedBox(height: 12),
          ],

          ElevatedButton.icon(
            onPressed: (_selectedServices.isEmpty || _saving || _loading)
                ? null
                : () async {
                    setState(() => _saving = true);
                    final ok = await widget.onConfirm(
                        _selectedServices, _selectedTotal);
                    setState(() => _saving = false);
                    if (ok && context.mounted) Navigator.pop(context);
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDAA520),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_circle_outline),
            label: Text(
              _saving
                  ? 'Đang cập nhật...'
                  : _selectedServices.isEmpty
                      ? 'Chọn ít nhất 1 dịch vụ'
                      : 'Xác nhận Mua Thêm (${_selectedServices.length} dịch vụ)',
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Create match bottom sheet ─────────────────────────────────────
class _CreateMatchHere extends StatefulWidget {
  final Court court;
  final String userId;
  final VoidCallback onCreated;
  const _CreateMatchHere(
      {required this.court, required this.userId, required this.onCreated});
  @override
  State<_CreateMatchHere> createState() => _CreateMatchHereState();
}

class _CreateMatchHereState extends State<_CreateMatchHere> {
  DateTime _dt = DateTime.now().add(const Duration(hours: 1));
  final TextEditingController _titleCtrl = TextEditingController(text: 'Kèo mới');
  String _matchType = 'Giao lưu';
  String _skillLevel = 'Nghiệp dư';
  bool _loading = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }


  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('EEE, d MMM · h:mm a');
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Icon(Icons.add_circle, color: ModernTheme.accentGreen),
              const SizedBox(width: 8),
              const Text('Create Match',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: ModernTheme.textPremiumDark)),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              const Icon(Icons.location_on, size: 14, color: Colors.grey),
              const SizedBox(width: 4),
              Text(widget.court.name,
                  style:
                      const TextStyle(color: Colors.grey, fontSize: 13)),
            ]),
            const SizedBox(height: 16),
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: 'Tên kèo',
                prefixIcon: const Icon(Icons.title),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _matchType,
                  items: ['Giao lưu', 'Luyện tập', 'Đấu giải']
                      .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (v) => setState(() => _matchType = v ?? 'Giao lưu'),
                  decoration: InputDecoration(
                    labelText: 'Thể loại',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _skillLevel,
                  items: ['Nghiệp dư', 'Trung bình', 'Khá']
                      .map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
                  onChanged: (v) => setState(() => _skillLevel = v ?? 'Nghiệp dư'),
                  decoration: InputDecoration(
                    labelText: 'Trình độ',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 12),

            InkWell(
              onTap: () async {
                final d = await showDatePicker(
                    context: context,
                    initialDate: _dt,
                    firstDate: DateTime.now(),
                    lastDate:
                        DateTime.now().add(const Duration(days: 30)));
                if (d == null || !mounted) return;
                final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay.fromDateTime(_dt));
                if (t == null) return;
                setState(() => _dt = DateTime(
                    d.year, d.month, d.day, t.hour, t.minute));
              },
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(children: [
                  const Icon(Icons.calendar_today,
                      color: ModernTheme.accentGreen, size: 18),
                  const SizedBox(width: 10),
                  Text(fmt.format(_dt),
                      style:
                          const TextStyle(fontWeight: FontWeight.w500)),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loading
                  ? null
                  : () async {
                      setState(() => _loading = true);
                      final ok = await context
                          .read<MatchProvider>()
                          .createMatch(
                              hostId: widget.userId,
                              courtId: widget.court.id,
                              matchTime: _dt,
                              title: _titleCtrl.text,
                              matchType: _matchType,
                              skillLevel: _skillLevel,
                              capacity: 4,
                          );

                      setState(() => _loading = false);
                      if (mounted) {
                        Navigator.pop(context);
                        widget.onCreated();
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(ok
                                ? '✅ Match created at ${widget.court.name}!'
                                : 'Failed.')));
                      }
                    },
              child: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('CREATE MATCH',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, letterSpacing: 1)),
            ),
          ]),
    );
  }
}

// ── Match card inside court detail ───────────────────────────────
class _MatchCard extends StatelessWidget {
  final MatchModel match;
  final String? currentUserId;
  final VoidCallback onJoin;
  const _MatchCard(
      {required this.match, this.currentUserId, required this.onJoin});

  @override
  Widget build(BuildContext context) {
    final joined = match.playerIds.contains(currentUserId);
    final fmt = DateFormat('EEE, d MMM · h:mm a');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.04), blurRadius: 6)
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: match.isOpen
                  ? ModernTheme.accentGreen.withValues(alpha: 0.12)
                  : Colors.orange.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(match.status.toUpperCase(),
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: match.isOpen
                        ? ModernTheme.accentGreen
                        : Colors.orange)),
          ),
          const Spacer(),
          const Icon(Icons.people_outline, size: 14, color: Colors.grey),
          const SizedBox(width: 4),
          Text('${match.playerCount}/${match.capacity}',
              style: const TextStyle(color: Colors.grey, fontSize: 12)),

        ]),
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.person, size: 14, color: ModernTheme.accentGreen),
          const SizedBox(width: 4),
          Text('Host: ${match.hostName ?? "?"}',
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 13)),
        ]),
        if (match.matchTime != null) ...[
          const SizedBox(height: 4),
          Row(children: [
            const Icon(Icons.schedule, size: 14, color: Colors.grey),
            const SizedBox(width: 4),
            Text(fmt.format(match.matchTime!),
                style:
                    const TextStyle(color: Colors.grey, fontSize: 12)),
          ]),
        ],
        const SizedBox(height: 8),
        Row(
            children: List.generate(
                4,
                (i) => Container(
                      width: 24,
                      height: 6,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: i < match.playerCount
                            ? ModernTheme.accentGreen
                            : Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ))),
        const SizedBox(height: 10),
        if (joined)
          Row(children: [
            const Icon(Icons.check_circle,
                color: ModernTheme.accentGreen, size: 16),
            const SizedBox(width: 6),
            const Text("You're in!",
                style: TextStyle(
                    color: ModernTheme.accentGreen,
                    fontWeight: FontWeight.bold,
                    fontSize: 13)),
          ])
        else if (currentUserId != null && currentUserId != match.hostId)
          Builder(builder: (ctx) {
            final (canJoin, reason) = ctx.watch<MatchProvider>().canJoinMatch(
              match,
              playerElo: ctx.watch<AuthProvider>().user?.eloRating,
              userId: currentUserId,
            );
            return SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: canJoin ? onJoin : null,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  backgroundColor: canJoin ? null : Colors.grey.shade300,
                ),
                child: Text(canJoin ? 'Join Match' : reason,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            );
          }),

      ]),
    );
  }
}

// ── Reusable widgets ─────────────────────────────────────────────
class _Card extends StatelessWidget {
  final List<Widget> children;
  const _Card({required this.children});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)
          ],
        ),
        child: Column(children: children),
      );
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow(this.icon, this.label, this.value);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Icon(icon, size: 18, color: ModernTheme.accentGreen),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(label,
                    style:
                        const TextStyle(fontSize: 11, color: Colors.grey)),
                const SizedBox(height: 1),
                Text(value,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: ModernTheme.textPremiumDark)),
              ])),
        ]),
      );
}

class _CourtHeroImage extends StatelessWidget {
  final Court court;
  const _CourtHeroImage({required this.court});

  @override
  Widget build(BuildContext context) {
    final imageUrl = court.imageUrl;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      return Stack(fit: StackFit.expand, children: [
        Container(color: Colors.grey.shade300),
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.transparent, Colors.black54],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
      ]);
    }
    return _Fallback();
  }
}

class _Fallback extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF0F2027),
              Color(0xFF203A43),
              Color(0xFF2C5364)
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
            child: Icon(Icons.sports_tennis,
                size: 90,
                color:
                    ModernTheme.accentGreen.withValues(alpha: 0.7))),
      );
}

class _ActionBtn extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ActionBtn(
      {required this.icon,
      required this.label,
      required this.color,
      required this.onTap});
  @override
  State<_ActionBtn> createState() => _ActionBtnState();
}

class _ActionBtnState extends State<_ActionBtn>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 110));
    _scale = Tween(begin: 1.0, end: 0.95).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) => _ctrl.forward(),
        onTapUp: (_) async {
          await _ctrl.reverse();
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        onTapCancel: () => _ctrl.reverse(),
        child: ScaleTransition(
          scale: _scale,
          child: Container(
            padding:
                const EdgeInsets.symmetric(vertical: 13, horizontal: 0),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: [
                    widget.color,
                    widget.color.withValues(alpha: 0.75)
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                    color: widget.color.withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4)),
              ],
            ),
            child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(widget.icon, size: 18, color: Colors.white),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(widget.label,
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13),
                        overflow: TextOverflow.ellipsis),
                  ),
                ]),
          ),
        ),
      );
}
