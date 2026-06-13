import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/rank_system.dart';
import '../../core/services/table_availability.dart';

// ── Model ─────────────────────────────────────────────────────────
class EloHistoryEntry {
  final DateTime date;
  final int eloBefore;
  final int eloAfter;
  final int delta;
  final bool won;
  final String? matchId;

  const EloHistoryEntry({
    required this.date,
    required this.eloBefore,
    required this.eloAfter,
    required this.delta,
    required this.won,
    this.matchId,
  });
}

// ── Screen ────────────────────────────────────────────────────────
class EloHistoryScreen extends StatefulWidget {
  final String userId;
  final String displayName;
  const EloHistoryScreen(
      {super.key, required this.userId, required this.displayName});

  @override
  State<EloHistoryScreen> createState() => _EloHistoryScreenState();
}

class _EloHistoryScreenState extends State<EloHistoryScreen> {
  final _supabase = Supabase.instance.client;
  List<EloHistoryEntry> _history = [];
  int _currentElo = 1000;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final profile = await _supabase
          .from('profiles')
          .select('elo_rating')
          .eq('id', widget.userId)
          .single();
      _currentElo = (profile['elo_rating'] as int?) ?? 1000;

      dynamic played = const [];
      if (!TableAvailability.isDisabled('match_players')) {
        try {
          played = await _supabase
              .from('match_players')
              .select(
                  'match_id, matches!inner(id, status, created_at, match_time, match_results(winner_id, team_a_score, team_b_score, created_at))')
              .eq('user_id', widget.userId)
              .eq('matches.status', 'completed')
              .order('matches.created_at', ascending: false)
              .limit(20);
        } catch (e) {
          TableAvailability.markMissingIfNeeded(e, 'match_players');
          played = const [];
        }
      }

      final List<EloHistoryEntry> entries = [];
      int runningElo = _currentElo;

      for (final row in (played as List)) {
        final match = row['matches'] as Map<String, dynamic>?;
        if (match == null) continue;
        final results = match['match_results'] as List?;
        if (results == null || results.isEmpty) continue;
        final result = results.first as Map<String, dynamic>;
        final winnerId = result['winner_id'] as String?;
        final matchTime =
            match['match_time'] as String? ?? match['created_at'] as String? ?? '';
        final won = winnerId == widget.userId;
        final delta = won ? 20 : -20;
        final eloBefore = runningElo - delta;

        entries.add(EloHistoryEntry(
          date: DateTime.tryParse(matchTime) ?? DateTime.now(),
          eloBefore: eloBefore,
          eloAfter: runningElo,
          delta: delta,
          won: won,
          matchId: match['id'] as String?,
        ));
        runningElo = eloBefore;
      }

      if (mounted) {
        setState(() {
          _history = entries;
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('EloHistory: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM');
    final wins = _history.where((e) => e.won).length;
    final winRate = _history.isEmpty
        ? 0
        : (wins / _history.length * 100).round();

    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      appBar: AppBar(
        title: Text('${widget.displayName} — ELO',
            style: const TextStyle(
                fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF0D1B2A),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: ModernTheme.accentGreen))
          : Column(children: [
              // ── Stats header ───────────────────────────────
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(children: [
                  _StatCard(
                      label: 'ELO Hiện tại',
                      value: '$_currentElo',
                      color: ModernTheme.accentGreen,
                      sub: RankSystem.getRankName(_currentElo)),
                  const SizedBox(width: 10),
                  _StatCard(
                      label: 'Trận gần nhất',
                      value: '${_history.length}',
                      color: Colors.blue,
                      sub: '$wins thắng'),
                  const SizedBox(width: 10),
                  _StatCard(
                      label: 'Tỉ lệ thắng',
                      value: '$winRate%',
                      color: winRate >= 50 ? Colors.green : Colors.orange,
                      sub: ''),
                ]),
              ),

              // ── fl_chart line chart ────────────────────────
              if (_history.length >= 2)
                Container(
                  height: 200,
                  margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A2E45),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  padding: const EdgeInsets.fromLTRB(12, 20, 16, 12),
                  child: _EloLineChart(history: _history),
                ),

              // ── Match list ─────────────────────────────────
              Expanded(
                child: _history.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.history, size: 56, color: Colors.grey),
                            SizedBox(height: 12),
                            Text('Chưa có trận đấu nào.',
                                style: TextStyle(color: Colors.grey)),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _history.length,
                        itemBuilder: (_, i) {
                          final e = _history[i];
                          return Card(
                            color: const Color(0xFF1A2E45),
                            margin: const EdgeInsets.only(bottom: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Row(children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color:
                                        (e.won ? Colors.green : Colors.red)
                                            .withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    e.won
                                        ? Icons.arrow_upward_rounded
                                        : Icons.arrow_downward_rounded,
                                    color:
                                        e.won ? Colors.green : Colors.red,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(
                                          e.won ? 'Chiến thắng' : 'Thất bại',
                                          style: TextStyle(
                                              color: e.won
                                                  ? Colors.green
                                                  : Colors.red,
                                              fontWeight: FontWeight.bold)),
                                      Text(fmt.format(e.date),
                                          style: const TextStyle(
                                              color: Colors.grey,
                                              fontSize: 12)),
                                    ])),
                                Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                          '${e.delta > 0 ? "+" : ""}${e.delta}',
                                          style: TextStyle(
                                              color: e.delta > 0
                                                  ? Colors.green
                                                  : Colors.red,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 18)),
                                      Text('${e.eloAfter} ELO',
                                          style: const TextStyle(
                                              color: Colors.grey, fontSize: 11)),
                                    ]),
                              ]),
                            ),
                          );
                        },
                      ),
              ),
            ]),
    );
  }
}

// ── fl_chart Line Chart Widget ────────────────────────────────────
class _EloLineChart extends StatelessWidget {
  final List<EloHistoryEntry> history;
  const _EloLineChart({required this.history});

  @override
  Widget build(BuildContext context) {
    // Oldest match first for the chart
    final reversed = history.reversed.toList();
    final spots = reversed
        .asMap()
        .entries
        .map((e) => FlSpot(e.key.toDouble(), e.value.eloAfter.toDouble()))
        .toList();

    final minY = (spots.map((s) => s.y).reduce((a, b) => a < b ? a : b) - 40)
        .floorToDouble();
    final maxY = (spots.map((s) => s.y).reduce((a, b) => a > b ? a : b) + 40)
        .ceilToDouble();

    return LineChart(
      LineChartData(
        minY: minY,
        maxY: maxY,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => const FlLine(
            color: Color(0x22FFFFFF),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              getTitlesWidget: (val, _) => Text(
                val.toInt().toString(),
                style:
                    const TextStyle(color: Colors.white54, fontSize: 10),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              getTitlesWidget: (val, _) {
                final i = val.toInt();
                if (i < 0 || i >= reversed.length) return const SizedBox();
                return Text(
                  '#${i + 1}',
                  style:
                      const TextStyle(color: Colors.white38, fontSize: 9),
                );
              },
            ),
          ),
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.35,
            color: ModernTheme.accentGreen,
            barWidth: 2.5,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, _, __, i) => FlDotCirclePainter(
                radius: i == spots.length - 1 ? 5 : 3,
                color: ModernTheme.accentGreen,
                strokeColor: Colors.white,
                strokeWidth: 1.5,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                colors: [
                  ModernTheme.accentGreen.withValues(alpha: 0.35),
                  ModernTheme.accentGreen.withValues(alpha: 0.0),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Stat Card ─────────────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  final String label, value, sub;
  final Color color;
  const _StatCard(
      {required this.label,
      required this.value,
      required this.color,
      required this.sub});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF1A2E45),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style:
                    const TextStyle(color: Colors.white54, fontSize: 10)),
            const SizedBox(height: 4),
            Text(value,
                style: TextStyle(
                    color: color,
                    fontSize: 20,
                    fontWeight: FontWeight.bold)),
            if (sub.isNotEmpty)
              Text(sub,
                  style: const TextStyle(
                      color: Colors.white38, fontSize: 10)),
          ]),
        ),
      );
}
