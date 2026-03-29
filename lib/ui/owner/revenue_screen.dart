import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/revenue_provider.dart';
import 'dart:convert';
import 'package:intl/intl.dart';

class RevenueScreen extends StatefulWidget {
  const RevenueScreen({super.key});

  @override
  State<RevenueScreen> createState() => _RevenueScreenState();
}

class _RevenueScreenState extends State<RevenueScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ownerId = context.read<AuthProvider>().user?.id;
      if (ownerId != null) {
        context.read<RevenueProvider>().startRealtimeRevenue(ownerId);
      }
    });
  }

  @override
  void dispose() {
    context.read<RevenueProvider>().stopRealtime();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF1EBDA),
      appBar: AppBar(
        title: const Text('Revenue Dashboard',
            style:
                TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black87,
        actions: [
          // 🔴 LIVE badge
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.red.shade400),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PulseDot(),
                  const SizedBox(width: 5),
                  Text(
                    'LIVE',
                    style: TextStyle(
                      color: Colors.red.shade600,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              final ownerId = context.read<AuthProvider>().user?.id;
              if (ownerId != null) {
                context.read<RevenueProvider>().startRealtimeRevenue(ownerId);
              }
            },
          ),
        ],
      ),
      body: Consumer<RevenueProvider>(
        builder: (context, revenueProv, child) {
          if (revenueProv.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (revenueProv.stats == null) {
            return const Center(child: Text('No data available'));
          }

          final stats = revenueProv.stats!;
          final fmt = NumberFormat.currency(
              locale: 'vi_VN', symbol: '₫', decimalDigits: 0);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Bộ lọc kỳ: Hôm nay / Tuần / Tháng ─────────────
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(
                    children: RevenuePeriod.values.map((p) {
                      final isSelected = revenueProv.period == p;
                      final labels = {
                        RevenuePeriod.today: ('Hôm nay', Icons.today_outlined),
                        RevenuePeriod.week:  ('7 ngay',  Icons.date_range_outlined),
                        RevenuePeriod.month: ('Tháng',   Icons.calendar_month_outlined),
                      };
                      final (label, icon) = labels[p]!;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => revenueProv.setPeriod(p),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              gradient: isSelected
                                  ? const LinearGradient(
                                      colors: [Color(0xFFDAA520), Color(0xFFFF8C00)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    )
                                  : null,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(icon,
                                  size: 16,
                                  color: isSelected ? Colors.white : Colors.grey.shade600),
                                const SizedBox(height: 3),
                                Text(label,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                    color: isSelected ? Colors.white : Colors.grey.shade600,
                                  )),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 16),

                // ── 4 thẻ thống kê ──────────────────────────────────
                Row(
                  children: [
                    Expanded(
                      child: _RevenueCard(
                        title: 'Tổng Doanh Thu',
                        amount: fmt.format(stats.totalRevenue),
                        color: const Color(0xFFDAA520),
                        icon: Icons.attach_money,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _RevenueCard(
                        title: 'Doanh Thu Sân',
                        amount: fmt.format(stats.courtRevenue),
                        color: Colors.green.shade600,
                        icon: Icons.stadium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _RevenueCard(
                        title: 'Doanh Thu Dịch Vụ',
                        amount: fmt.format(stats.serviceRevenue),
                        color: const Color(0xFF8B9A46),
                        icon: Icons.local_offer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _RevenueCard(
                        title: 'Tổng Bookings',
                        amount: stats.totalBookings.toString(),
                        color: Colors.purple,
                        icon: Icons.event_available,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // ── Biểu đồ BarChart theo kỳ ──────────────────────────
                Row(
                  children: [
                    Text(
                      revenueProv.period == RevenuePeriod.today
                          ? 'Doanh thu hôm nay (theo giờ)'
                          : revenueProv.period == RevenuePeriod.week
                              ? 'Doanh thu 7 ngày gần nhất'
                              : 'Doanh thu theo tuần trong tháng',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('Realtime',
                          style: TextStyle(
                              fontSize: 11,
                              color: Colors.green,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 220,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: BarChart(
                      BarChartData(
                        alignment: BarChartAlignment.spaceAround,
                        barTouchData: BarTouchData(
                          enabled: true,
                          touchTooltipData: BarTouchTooltipData(
                            getTooltipItem: (group, groupIndex, rod, rodIndex) {
                              final val = rod.toY;
                              if (val == 0) return null;
                              return BarTooltipItem(
                                NumberFormat.compactCurrency(
                                        locale: 'vi_VN',
                                        symbol: '₫',
                                        decimalDigits: 0)
                                    .format(val),
                                const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12),
                              );
                            },
                          ),
                        ),
                        titlesData: FlTitlesData(
                          show: true,
                          rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (value, meta) {
                                final idx = value.toInt();
                                if (idx < 0 || idx >= stats.chartLabels.length) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    stats.chartLabels[idx],
                                    style: const TextStyle(fontSize: 10),
                                  ),
                                );
                              },
                            ),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 42,
                              getTitlesWidget: (value, meta) {
                                if (value == 0) return const SizedBox.shrink();
                                return Text(
                                  NumberFormat.compact(locale: 'vi_VN')
                                      .format(value),
                                  style: const TextStyle(fontSize: 9,
                                      color: Colors.grey),
                                );
                              },
                            ),
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        barGroups: List.generate(stats.chartData.length, (index) {
                          final isLast = index == stats.chartData.length - 1;
                          return BarChartGroupData(
                            x: index,
                            barRods: [
                              BarChartRodData(
                                toY: stats.chartData[index],
                                gradient: isLast
                                    ? const LinearGradient(
                                        colors: [
                                          Color(0xFFDAA520),
                                          Color(0xFFFF8C00)
                                        ],
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                      )
                                    : LinearGradient(
                                        colors: [
                                          const Color(0xFFDAA520)
                                              .withValues(alpha: 0.5),
                                          const Color(0xFFDAA520)
                                              .withValues(alpha: 0.3),
                                        ],
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                      ),
                                width: stats.chartData.length > 10 ? 10 : 22,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ],
                          );
                        }),
                        gridData: const FlGridData(show: true),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // ── Giờ Vàng Analytics ──────────────────────────────
                if (stats.goldenHours.isNotEmpty) ...[
                  Row(
                    children: [
                      const Text('⚡ Giờ Vàng Analytics',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Text('Top ${stats.goldenHours.length} khung giờ',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Khung giờ có nhiều khách check-in nhất',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: stats.goldenHours.asMap().entries.map((entry) {
                        final rank = entry.key;
                        final gh = entry.value;
                        final hour = gh['hour'] as int;
                        final count = gh['count'] as int;
                        final maxCount =
                            (stats.goldenHours.first['count'] as int)
                                .toDouble();
                        final ratio = maxCount > 0 ? count / maxCount : 0.0;

                        // Màu tương ứng rank
                        final rankColors = [
                          const Color(0xFFFFD700), // Gold
                          const Color(0xFFDAA520), // DarkGold
                          const Color(0xFF8B9A46), // Moss
                          Colors.teal,
                          Colors.blueGrey,
                        ];
                        final color = rankColors[rank % rankColors.length];

                        final label =
                            '${hour.toString().padLeft(2, '0')}:00 – ${(hour + 1).toString().padLeft(2, '0')}:00';

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Row(
                            children: [
                              // Rank badge
                              Container(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  '#${rank + 1}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: color,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              // Hour label
                              SizedBox(
                                width: 90,
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              // Progress bar
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 10,
                                    backgroundColor: color.withValues(alpha: 0.1),
                                    valueColor:
                                        AlwaysStoppedAnimation<Color>(color),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              // Count chip
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '$count lượt',
                                  style: TextStyle(
                                    color: color,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // ── Top Dịch Vụ bán chạy ────────────────────────────
                if (stats.topServices.isNotEmpty) ...[
                  Row(children: [
                    const Text('🏆 Top Dịch Vụ Bán Chạy',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const Spacer(),
                    Text(
                      revenueProv.period == RevenuePeriod.today
                          ? 'Hôm nay'
                          : revenueProv.period == RevenuePeriod.week
                              ? '7 ngay'
                              : 'Thang nay',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10, offset: const Offset(0, 4),
                      )],
                    ),
                    child: Column(
                      children: stats.topServices.asMap().entries.map((entry) {
                        final rank = entry.key;
                        final svc  = entry.value;
                        final maxRev = stats.topServices.first.totalRevenue;
                        final ratio  = maxRev > 0 ? svc.totalRevenue / maxRev : 0.0;
                        final rankColors = [
                          const Color(0xFFFFD700), const Color(0xFFC0C0C0),
                          const Color(0xFFCD7F32), const Color(0xFF8B9A46),
                          Colors.teal,
                        ];
                        final color = rank < rankColors.length ? rankColors[rank] : Colors.blueGrey;
                        final fmt2 = NumberFormat.compactCurrency(locale: 'vi_VN', symbol: '₫', decimalDigits: 0);
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          child: Row(children: [
                            Container(
                              width: 32, height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                rank == 0 ? '🥇' : rank == 1 ? '🥈' : rank == 2 ? '🥉' : '#${rank + 1}',
                                style: TextStyle(
                                  fontSize: rank < 3 ? 16 : 11,
                                  fontWeight: FontWeight.bold, color: color,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(svc.productName,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 4),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: ratio, minHeight: 6,
                                    backgroundColor: color.withValues(alpha: 0.12),
                                    valueColor: AlwaysStoppedAnimation<Color>(color),
                                  ),
                                ),
                              ],
                            )),
                            const SizedBox(width: 10),
                            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(fmt2.format(svc.totalRevenue),
                                    style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 11)),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${svc.totalQty} ${svc.unitPrice != null ? "× ${NumberFormat("#,##0", "vi_VN").format(svc.unitPrice)}₫" : "lượt"}',
                                style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                            ]),
                          ]),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                const Text('Giao dịch gần đây',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ...stats.recentBookings
                    .map((booking) => _BookingTile(booking: booking)),
                const SizedBox(height: 20),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ── Pulsing red dot for LIVE badge ────────────────────────────────
class _PulseDot extends StatefulWidget {
  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);
    _anim = Tween(begin: 0.4, end: 1.0).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _anim,
        child: Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: Colors.red.shade600,
            shape: BoxShape.circle,
          ),
        ),
      );
}

// ── Revenue card ───────────────────────────────────────────────────
class _RevenueCard extends StatelessWidget {
  final String title, amount;
  final Color color;
  final IconData icon;

  const _RevenueCard({
    required this.title,
    required this.amount,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.1), color.withValues(alpha: 0.05)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.black87,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            amount,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: color,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Booking tile ───────────────────────────────────────────────────
class _BookingTile extends StatelessWidget {
  final Map<String, dynamic> booking;

  const _BookingTile({required this.booking});

  @override
  Widget build(BuildContext context) {
    final createdAt = DateTime.tryParse(booking['created_at'] as String? ?? '') ??
        DateTime.now();
    final fmt = DateFormat('dd/MM HH:mm');

    final hasServices = booking['services_selected'] != null &&
        booking['services_selected'].toString().isNotEmpty &&
        booking['services_selected'].toString() != '[]';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.grey.shade200)),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: ModernTheme.primaryGradient,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.receipt_long, color: Colors.white, size: 20),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                booking['profiles']?['display_name'] ?? 'Khách',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            if (hasServices)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF8B9A46).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text('+ Dịch Vụ',
                    style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF8B9A46))),
              ),
          ],
        ),
        subtitle: Text(fmt.format(createdAt)),
        trailing: Text(
          NumberFormat.currency(locale: 'vi_VN', symbol: '₫', decimalDigits: 0)
              .format(booking['total_price']),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFFDAA520),
          ),
        ),
        onTap: () {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Chi tiết giao dịch'),
              content: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                        'Tiền sân: ${booking['court_price'] ?? booking['total_price']}đ'),
                    if (hasServices) ...[
                      const SizedBox(height: 8),
                      const Text('Dịch vụ:',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      ...(() {
                        final sd = booking['services_selected'];
                        List services = [];
                        if (sd is String && sd.isNotEmpty && sd != 'null') {
                          services = json.decode(sd) as List;
                        } else if (sd is List) {
                          services = sd;
                        }
                        return services.map((s) => Text('- ${s['name']}: ${s['price']}đ'));
                      })(),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Đóng'))
              ],
            ),
          );
        },
      ),
    );
  }
}
