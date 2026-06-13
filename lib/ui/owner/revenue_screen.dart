import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/modern_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../logic/auth_provider.dart';
import '../../logic/revenue_provider.dart';
import 'staff_revenue_screen.dart';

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
      backgroundColor: const Color(0xFFF5F2E8),
      appBar: AppBar(
        title: const Text(
          'Báo cáo doanh thu',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black87),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black87,
        actions: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.red.shade300),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _PulseDot(),
                  const SizedBox(width: 5),
                  Text(
                    'TRỰC TIẾP',
                    style: TextStyle(
                      color: Colors.red.shade600,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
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
        builder: (context, revenueProv, _) {
          if (revenueProv.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final stats = revenueProv.stats;
          if (stats == null) {
            return const Center(
              child: Text('Không có dữ liệu doanh thu.'),
            );
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PeriodSelector(period: revenueProv.period),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _RevenueCard(
                        title: 'Tổng doanh thu',
                        value: formatCurrency(stats.totalRevenue),
                        color: const Color(0xFFD2A429),
                        icon: Icons.paid_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _RevenueCard(
                        title: 'Doanh thu sân',
                        value: formatCurrency(stats.courtRevenue),
                        color: const Color(0xFF2E8B57),
                        icon: Icons.stadium_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _RevenueCard(
                        title: 'Doanh thu dịch vụ',
                        value: formatCurrency(stats.serviceRevenue),
                        color: const Color(0xFF6B8E23),
                        icon: Icons.local_offer_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _RevenueCard(
                        title: 'Tổng lượt đặt',
                        value: '${stats.totalBookings}',
                        color: const Color(0xFF7B61FF),
                        icon: Icons.event_available_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _StaffReportCard(),
                const SizedBox(height: 24),
                _SectionHeader(
                  title: _chartTitle(revenueProv.period),
                  trailing: const _RealtimeBadge(),
                ),
                const SizedBox(height: 12),
                _RevenueChart(stats: stats),
                if (stats.goldenHours.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  const _SectionHeader(title: 'Khung giờ nổi bật'),
                  const SizedBox(height: 12),
                  _GoldenHoursCard(stats: stats),
                ],
                if (stats.topServices.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  _SectionHeader(
                    title: 'Dịch vụ bán chạy',
                    trailing: Text(
                      _periodLabel(stats.period),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _TopServicesCard(stats: stats),
                ],
                const SizedBox(height: 24),
                const _SectionHeader(title: 'Giao dịch gần đây'),
                const SizedBox(height: 12),
                if (stats.recentBookings.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: const Text(
                      'Chưa có giao dịch nào trong giai đoạn này.',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  )
                else
                  ...stats.recentBookings.map(
                    (booking) => _BookingTile(booking: booking),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  final RevenuePeriod period;

  const _PeriodSelector({required this.period});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: RevenuePeriod.values.map((value) {
          final selected = value == period;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => context.read<RevenueProvider>().setPeriod(value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: selected
                      ? const LinearGradient(
                          colors: [Color(0xFFDAA520), Color(0xFFFF8C00)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                ),
                child: Center(
                  child: Text(
                    _periodLabel(value),
                    style: TextStyle(
                      color: selected ? Colors.white : Colors.black54,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _RevenueCard extends StatelessWidget {
  final String title;
  final String value;
  final Color color;
  final IconData icon;

  const _RevenueCard({
    required this.title,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.22),
            color.withValues(alpha: 0.10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.20)),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.10),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.black87,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: color,
              height: 1.0,
            ),
          ),
        ],
      ),
    );
  }
}

class _StaffReportCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F8E9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.green.withValues(alpha: 0.20)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.green.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.people_alt_outlined, color: Colors.green),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Báo cáo nhân viên',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 4),
                Text(
                  'Xem chi tiết doanh thu theo từng nhân sự.',
                  style: TextStyle(color: Colors.black54, fontSize: 12),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const StaffRevenueScreen()),
            ),
            child: const Text('Xem ngay'),
          ),
        ],
      ),
    );
  }
}

class _RevenueChart extends StatelessWidget {
  final RevenueStats stats;

  const _RevenueChart({required this.stats});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 240,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceAround,
          borderData: FlBorderData(show: false),
          gridData: const FlGridData(show: true),
          barTouchData: BarTouchData(
            enabled: true,
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                if (rod.toY == 0) return null;
                return BarTooltipItem(
                  formatCurrency(rod.toY),
                  const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= stats.chartLabels.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      stats.chartLabels[index],
                      style: const TextStyle(fontSize: 10),
                    ),
                  );
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (value, meta) {
                  if (value == 0) return const SizedBox.shrink();
                  return Text(
                    NumberFormat.compact(locale: 'vi_VN').format(value),
                    style: const TextStyle(fontSize: 9, color: Colors.grey),
                  );
                },
              ),
            ),
          ),
          barGroups: List.generate(stats.chartData.length, (index) {
            final isLast = index == stats.chartData.length - 1;
            return BarChartGroupData(
              x: index,
              barRods: [
                BarChartRodData(
                  toY: stats.chartData[index],
                  width: stats.chartData.length > 10 ? 10 : 20,
                  borderRadius: BorderRadius.circular(6),
                  gradient: isLast
                      ? const LinearGradient(
                          colors: [Color(0xFFDAA520), Color(0xFFFF8C00)],
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        )
                      : LinearGradient(
                          colors: [
                            const Color(0xFFDAA520).withValues(alpha: 0.55),
                            const Color(0xFFDAA520).withValues(alpha: 0.30),
                          ],
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _GoldenHoursCard extends StatelessWidget {
  final RevenueStats stats;

  const _GoldenHoursCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    final maxCount = stats.goldenHours.fold<int>(
      0,
      (max, item) => (item['count'] as int? ?? 0) > max ? (item['count'] as int? ?? 0) : max,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: stats.goldenHours.asMap().entries.map((entry) {
          final rank = entry.key;
          final item = entry.value;
          final count = item['count'] as int? ?? 0;
          final hour = item['hour'] as int? ?? 0;
          final ratio = maxCount == 0 ? 0.0 : count / maxCount;
          final label = '${hour.toString().padLeft(2, '0')}:00';
          final color = rank == 0
              ? const Color(0xFFDAA520)
              : rank == 1
                  ? const Color(0xFF8B9A46)
                  : Colors.teal;

          return Padding(
            padding: EdgeInsets.only(bottom: rank == stats.goldenHours.length - 1 ? 0 : 12),
            child: Row(
              children: [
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
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 76,
                  child: Text(
                    label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 10,
                      backgroundColor: color.withValues(alpha: 0.10),
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$count lượt',
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _TopServicesCard extends StatelessWidget {
  final RevenueStats stats;

  const _TopServicesCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    final maxRevenue = stats.topServices.first.totalRevenue;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: stats.topServices.asMap().entries.map((entry) {
          final index = entry.key;
          final service = entry.value;
          final ratio = maxRevenue == 0 ? 0.0 : service.totalRevenue / maxRevenue;
          final color = index == 0
              ? const Color(0xFFDAA520)
              : index == 1
                  ? const Color(0xFF8B9A46)
                  : Colors.teal;

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '#${index + 1}',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sanitizeText(service.productName),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 6,
                          backgroundColor: color.withValues(alpha: 0.10),
                          valueColor: AlwaysStoppedAnimation<Color>(color),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatCurrency(service.totalRevenue),
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      service.unitPrice != null
                          ? '${service.totalQty} x ${formatCurrency(service.unitPrice)}'
                          : '${service.totalQty} lượt',
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                  ],
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _BookingTile extends StatelessWidget {
  final Map<String, dynamic> booking;

  const _BookingTile({required this.booking});

  @override
  Widget build(BuildContext context) {
    final createdAt =
        DateTime.tryParse(booking['created_at'] as String? ?? '') ?? DateTime.now();
    final fmt = DateFormat('dd/MM HH:mm');
    final hasServices = booking['services_selected'] != null &&
        booking['services_selected'].toString().isNotEmpty &&
        booking['services_selected'].toString() != '[]';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: ModernTheme.primaryGradient,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.receipt_long_rounded, color: Colors.white),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                sanitizeText(booking['profiles']?['display_name']?.toString()).isEmpty
                    ? 'Khách'
                    : sanitizeText(booking['profiles']?['display_name']?.toString()),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (hasServices)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF8B9A46).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '+ Dịch vụ',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF8B9A46),
                  ),
                ),
              ),
          ],
        ),
        subtitle: Text(fmt.format(createdAt)),
        trailing: Text(
          formatCurrency((booking['total_price'] as num?)?.toDouble() ?? 0),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Color(0xFFDAA520),
          ),
        ),
        onTap: () => _showBookingDialog(context, booking, hasServices),
      ),
    );
  }

  void _showBookingDialog(
    BuildContext context,
    Map<String, dynamic> booking,
    bool hasServices,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Chi tiết giao dịch'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Tiền sân: ${formatCurrency((booking['court_price'] as num?)?.toDouble() ?? (booking['total_price'] as num?)?.toDouble() ?? 0)}',
              ),
              if (hasServices) ...[
                const SizedBox(height: 10),
                const Text(
                  'Dịch vụ:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                ..._services(booking).map(
                  (service) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '- ${sanitizeText(service['name']?.toString())}: ${formatCurrency((service['price'] as num?)?.toDouble() ?? 0)}',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _services(Map<String, dynamic> booking) {
    final raw = booking['services_selected'];
    if (raw is List) {
      return raw.cast<Map<String, dynamic>>();
    }
    if (raw is String && raw.isNotEmpty && raw != 'null') {
      final decoded = json.decode(raw);
      if (decoded is List) {
        return decoded.cast<Map<String, dynamic>>();
      }
    }
    return const [];
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const _SectionHeader({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _RealtimeBadge extends StatelessWidget {
  const _RealtimeBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        'Thời gian thực',
        style: TextStyle(
          fontSize: 11,
          color: Colors.green,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _animation,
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
}

String _periodLabel(RevenuePeriod period) {
  switch (period) {
    case RevenuePeriod.today:
      return 'Hôm nay';
    case RevenuePeriod.week:
      return 'Tuần';
    case RevenuePeriod.month:
      return 'Tháng';
  }
}

String _chartTitle(RevenuePeriod period) {
  switch (period) {
    case RevenuePeriod.today:
      return 'Doanh thu hôm nay';
    case RevenuePeriod.week:
      return 'Doanh thu 7 ngày gần nhất';
    case RevenuePeriod.month:
      return 'Doanh thu theo tuần trong tháng';
  }
}
