import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/staff_revenue_provider.dart';

// ─────────────────────────────────────────────────────────────────
// StaffRevenueScreen
// ─────────────────────────────────────────────────────────────────
class StaffRevenueScreen extends StatefulWidget {
  const StaffRevenueScreen({super.key});
  @override
  State<StaffRevenueScreen> createState() => _StaffRevenueScreenState();
}

class _StaffRevenueScreenState extends State<StaffRevenueScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final uid = context.read<AuthProvider>().user?.id;
      if (uid != null) context.read<StaffRevenueProvider>().load(uid);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.ivory,
      appBar: AppBar(
        title: Text(
          'Doanh thu Nhân viên',
          style: GoogleFonts.playfairDisplay(
              fontWeight: FontWeight.bold,
              color: ModernTheme.mossGreen,
              fontSize: 20),
        ),
        backgroundColor: ModernTheme.ivory,
        foregroundColor: ModernTheme.mossGreen,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              final uid = context.read<AuthProvider>().user?.id;
              if (uid != null) context.read<StaffRevenueProvider>().load(uid);
            },
          ),
        ],
      ),
      body: Consumer<StaffRevenueProvider>(
        builder: (context, prov, _) {
          if (prov.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          if (prov.error != null) {
            return Center(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 12),
                Text(prov.error!, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    final uid = context.read<AuthProvider>().user?.id;
                    if (uid != null) prov.load(uid);
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Thử lại'),
                ),
              ]),
            );
          }

          return _Body(prov: prov);
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// Body
// ─────────────────────────────────────────────────────────────────
class _Body extends StatelessWidget {
  final StaffRevenueProvider prov;
  const _Body({required this.prov});

  @override
  Widget build(BuildContext context) {
    final fmt  = NumberFormat('#,###', 'vi_VN');
    final fmtC = NumberFormat.compactCurrency(
        locale: 'vi_VN', symbol: '₫', decimalDigits: 0);

    final staffTotal = prov.staffTotalRevenue;
    final grandTotal = prov.totalRevenue;
    final staffPct   = grandTotal > 0 ? (staffTotal / grandTotal * 100) : 0.0;
    final ownerPct   = grandTotal > 0 ? (prov.ownerSelfRevenue / grandTotal * 100) : 0.0;

    return RefreshIndicator(
      onRefresh: () async {
        final uid = context.read<AuthProvider>().user?.id;
        if (uid != null) await prov.load(uid);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [

          // ── Period filter ─────────────────────────────────────────
          _PeriodFilter(current: prov.period, onChanged: (p) {
            final uid = context.read<AuthProvider>().user?.id;
            if (uid != null) prov.setPeriod(p);
          }),
          const SizedBox(height: 16),

          // ── Summary header card ───────────────────────────────────
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: ModernTheme.indochinaGradient,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: ModernTheme.mossGreen.withValues(alpha: 0.3),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: ModernTheme.goldAccent.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.analytics_outlined,
                      color: ModernTheme.goldAccent, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      'Tổng doanh thu (${prov.period.label})',
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${fmt.format(grandTotal)} ₫',
                      style: GoogleFonts.playfairDisplay(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w900),
                    ),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              // Sub-breakdown
              Row(children: [
                Expanded(
                  child: _SummaryPill(
                    icon: Icons.people_outlined,
                    label: 'Nhân viên',
                    value: '${fmtC.format(staffTotal)} (${staffPct.toStringAsFixed(0)}%)',
                    color: const Color(0xFF4CAF50),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _SummaryPill(
                    icon: Icons.person_outlined,
                    label: 'Chủ sân',
                    value: '${fmtC.format(prov.ownerSelfRevenue)} (${ownerPct.toStringAsFixed(0)}%)',
                    color: ModernTheme.goldAccent,
                  ),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 20),

          // ── Contribution bar ──────────────────────────────────────
          if (grandTotal > 0) ...[
            Row(children: [
              Text('Đóng góp doanh thu',
                  style: GoogleFonts.playfairDisplay(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: ModernTheme.mossGreen)),
            ]),
            const SizedBox(height: 8),
            _ContributionBar(
              staffPct:     staffPct.toDouble(),
              ownerPct:     ownerPct.toDouble(),
              staffRevenue: staffTotal,
              ownerRevenue: prov.ownerSelfRevenue,
              fmt:          fmt,
            ),
            const SizedBox(height: 20),
          ],

          // ── No data state ────────────────────────────────────────
          if (prov.records.isEmpty) ...[
            _EmptyState(period: prov.period.label),
          ] else ...[
            // ── Table header ──────────────────────────────────────
            Text('Chi tiết theo Nhân viên',
                style: GoogleFonts.playfairDisplay(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: ModernTheme.mossGreen)),
            const SizedBox(height: 8),
            ...prov.records.asMap().entries.map((entry) {
              final rank   = entry.key + 1;
              final record = entry.value;
              return _StaffCard(
                rank:    rank,
                record:  record,
                total:   grandTotal,
                fmt:     fmt,
                fmtC:    fmtC,
              );
            }),
          ],
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// Period filter bar
// ─────────────────────────────────────────────────────────────────
class _PeriodFilter extends StatelessWidget {
  final StaffRevenuePeriod current;
  final ValueChanged<StaffRevenuePeriod> onChanged;
  const _PeriodFilter({required this.current, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(children: StaffRevenuePeriod.values.map((p) {
      final sel = p == current;
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: GestureDetector(
            onTap: () => onChanged(p),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: sel ? ModernTheme.mossGreen : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: sel ? ModernTheme.mossGreen : Colors.grey.shade200,
                ),
                boxShadow: sel
                    ? [BoxShadow(
                        color: ModernTheme.mossGreen.withValues(alpha: 0.3),
                        blurRadius: 8, offset: const Offset(0, 3))]
                    : [],
              ),
              child: Text(
                p.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color:      sel ? Colors.white : Colors.grey.shade700,
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  fontSize:   12,
                ),
              ),
            ),
          ),
        ),
      );
    }).toList());
  }
}

// ─────────────────────────────────────────────────────────────────
// Summary pill (inside header card)
// ─────────────────────────────────────────────────────────────────
class _SummaryPill extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color color;
  const _SummaryPill({required this.icon, required this.label,
      required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w600)),
          Text(value,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ])),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// Contribution bar
// ─────────────────────────────────────────────────────────────────
class _ContributionBar extends StatelessWidget {
  final double staffPct, ownerPct, staffRevenue, ownerRevenue;
  final NumberFormat fmt;
  const _ContributionBar({required this.staffPct, required this.ownerPct,
      required this.staffRevenue, required this.ownerRevenue, required this.fmt});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 20,
            child: Row(children: [
              Flexible(
                flex: staffPct.round().clamp(0, 100),
                child: Container(color: const Color(0xFF4CAF50)),
              ),
              Flexible(
                flex: (100 - staffPct.round()).clamp(0, 100),
                child: Container(color: ModernTheme.goldAccent),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          _LegendDot(color: const Color(0xFF4CAF50),
              label: 'Nhân viên', revenue: staffRevenue, pct: staffPct, fmt: fmt),
          const SizedBox(width: 16),
          _LegendDot(color: ModernTheme.goldAccent,
              label: 'Chủ sân', revenue: ownerRevenue, pct: ownerPct, fmt: fmt),
        ]),
      ]),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  final double revenue, pct;
  final NumberFormat fmt;
  const _LegendDot({required this.color, required this.label,
      required this.revenue, required this.pct, required this.fmt});

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      Container(width: 12, height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
        Text('${fmt.format(revenue)} ₫  (${pct.toStringAsFixed(0)}%)',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                color: ModernTheme.mossGreen)),
      ]),
    ]);
  }
}

// ─────────────────────────────────────────────────────────────────
// Staff Card — từng nhân viên
// ─────────────────────────────────────────────────────────────────
class _StaffCard extends StatefulWidget {
  final int rank;
  final StaffSalesRecord record;
  final double total;
  final NumberFormat fmt, fmtC;

  const _StaffCard({
    required this.rank, required this.record,
    required this.total, required this.fmt, required this.fmtC,
  });

  @override
  State<_StaffCard> createState() => _StaffCardState();
}

class _StaffCardState extends State<_StaffCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final r    = widget.record;
    final pct  = widget.total > 0 ? (r.totalRevenue / widget.total * 100) : 0.0;
    final rank = widget.rank;
    final rankColor = rank == 1 ? const Color(0xFFFFD700)
        : rank == 2 ? const Color(0xFFC0C0C0)
        : rank == 3 ? const Color(0xFFCD7F32)
        : ModernTheme.text500;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(children: [
        // ── Main row ────────────────────────────────────────────
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Row(children: [
                // Rank badge
                Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: rankColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                    border: Border.all(color: rankColor.withValues(alpha: 0.5)),
                  ),
                  child: Center(
                    child: rank <= 3
                        ? Text(['🥇', '🥈', '🥉'][rank - 1],
                            style: const TextStyle(fontSize: 18))
                        : Text('#$rank',
                            style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                color: rankColor)),
                  ),
                ),
                const SizedBox(width: 12),
                // Name & stats
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.staffName,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(
                    '${r.totalOrders} giao dịch  ·  ${r.totalItemsSold} sản phẩm',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                  ),
                ])),
                // Revenue
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${widget.fmt.format(r.totalRevenue)} ₫',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: ModernTheme.mossGreen)),
                  Text('${pct.toStringAsFixed(1)}%',
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
                ]),
                const SizedBox(width: 4),
                AnimatedRotation(
                  turns: _expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.expand_more, size: 20, color: Colors.grey),
                ),
              ]),
              const SizedBox(height: 10),
              // Progress bar
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: widget.total > 0 ? r.totalRevenue / widget.total : 0,
                  backgroundColor: Colors.grey.shade100,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    rank == 1 ? const Color(0xFF4CAF50) : ModernTheme.mossGreen.withValues(alpha: 0.7),
                  ),
                  minHeight: 6,
                ),
              ),
            ]),
          ),
        ),
        // ── Expanded: top products ────────────────────────────────
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          child: _expanded
              ? Container(
                  decoration: BoxDecoration(
                    color: ModernTheme.ivory,
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                  ),
                  child: Column(children: [
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Top sản phẩm bán',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.grey.shade500,
                                letterSpacing: 0.5)),
                        const SizedBox(height: 10),
                        if (r.topProducts.isEmpty)
                          Text('Chưa có dữ liệu',
                              style: TextStyle(color: Colors.grey.shade400, fontSize: 12))
                        else
                          ...r.topProducts.asMap().entries.map((e) {
                            final p = e.value;
                            final i = e.key;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(children: [
                                Container(
                                  width: 22, height: 22,
                                  decoration: BoxDecoration(
                                    color: [
                                      const Color(0xFF4CAF50),
                                      const Color(0xFF2196F3),
                                      const Color(0xFFFF9800),
                                    ][i % 3].withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Icon(Icons.check_circle_outline,
                                      size: 14,
                                      color: [
                                        const Color(0xFF4CAF50),
                                        const Color(0xFF2196F3),
                                        const Color(0xFFFF9800),
                                      ][i % 3]),
                                ),
                                const SizedBox(width: 8),
                                Expanded(child: Text(p.name,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                                Text('×${p.qty}',
                                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                                const SizedBox(width: 8),
                                Text('${widget.fmt.format(p.revenue)} ₫',
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: ModernTheme.mossGreen)),
                              ]),
                            );
                          }),
                      ]),
                    ),
                  ]),
                )
              : const SizedBox.shrink(),
        ),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────
// Empty state
// ─────────────────────────────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  final String period;
  const _EmptyState({required this.period});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 60),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: ModernTheme.mossGreen.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.people_outline,
                size: 52, color: ModernTheme.mossGreen),
          ),
          const SizedBox(height: 16),
          Text('Chưa có doanh thu nhân viên',
              style: GoogleFonts.playfairDisplay(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: ModernTheme.mossGreen)),
          const SizedBox(height: 8),
          Text(
            'Trong kỳ "$period", chưa có nhân viên\nnào thực hiện giao dịch bán hàng.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500, height: 1.5),
          ),
        ]),
      ),
    );
  }
}
