import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:math' as math;
import '../../core/theme/modern_theme.dart';
import '../../core/rank_system.dart';
import '../../core/services/table_availability.dart';

/// Data model for a player's analysis info
class _PlayerInfo {
  final String id, name;
  final String? avatar;
  final int elo;
  final List<bool> recentForm; // true = win, false = loss (last 5)
  final int winStreak;

  const _PlayerInfo({
    required this.id,
    required this.name,
    this.avatar,
    required this.elo,
    required this.recentForm,
    required this.winStreak,
  });
}

/// Opponent Analysis Screen — "Soi kèo trước trận"
class OpponentAnalysisScreen extends StatefulWidget {
  final String playerAId;
  final String playerBId;

  const OpponentAnalysisScreen({
    super.key,
    required this.playerAId,
    required this.playerBId,
  });

  @override
  State<OpponentAnalysisScreen> createState() =>
      _OpponentAnalysisScreenState();
}

class _OpponentAnalysisScreenState extends State<OpponentAnalysisScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  _PlayerInfo? _playerA, _playerB;
  int _h2hA = 0, _h2hB = 0;
  bool _loading = true;
  late AnimationController _animCtrl;
  late Animation<double> _reveal;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _reveal = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic);
    _load();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      // Load both profiles
      final profiles = await _supabase
          .from('profiles')
          .select('id, display_name, avatar_url, elo_rating')
          .inFilter('id', [widget.playerAId, widget.playerBId]);

      Map<String, dynamic>? rawA, rawB;
      for (final p in (profiles as List)) {
        if (p['id'] == widget.playerAId) rawA = p;
        if (p['id'] == widget.playerBId) rawB = p;
      }

      // Load recent form for each player
      final formA = await _getRecentForm(widget.playerAId);
      final formB = await _getRecentForm(widget.playerBId);

      // Head-to-head
      final h2h = await _getH2H(widget.playerAId, widget.playerBId);

      if (mounted) {
        setState(() {
          _playerA = _PlayerInfo(
            id: widget.playerAId,
            name: (rawA?['display_name'] as String?) ?? 'Người chơi A',
            avatar: rawA?['avatar_url'] as String?,
            elo: (rawA?['elo_rating'] as int?) ?? 1000,
            recentForm: formA.form,
            winStreak: formA.streak,
          );
          _playerB = _PlayerInfo(
            id: widget.playerBId,
            name: (rawB?['display_name'] as String?) ?? 'Người chơi B',
            avatar: rawB?['avatar_url'] as String?,
            elo: (rawB?['elo_rating'] as int?) ?? 1000,
            recentForm: formB.form,
            winStreak: formB.streak,
          );
          _h2hA = h2h.winsA;
          _h2hB = h2h.winsB;
          _loading = false;
        });
        _animCtrl.forward();
      }
    } catch (e) {
      debugPrint('[OpponentAnalysis] $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<_FormResult> _getRecentForm(String userId) async {
    if (TableAvailability.isDisabled('match_players')) {
      return const _FormResult(form: [], streak: 0);
    }
    try {
      final played = await _supabase
          .from('match_players')
          .select(
              'matches!inner(status, match_results(winner_id))')
          .eq('user_id', userId)
          .eq('matches.status', 'completed')
          .order('matches.created_at', ascending: false)
          .limit(5);

      final List<bool> form = [];
      int streak = 0;
      bool streaking = true;

      for (final row in (played as List)) {
        final match = row['matches'] as Map<String, dynamic>?;
        final results = match?['match_results'] as List?;
        if (results == null || results.isEmpty) continue;
        final won = results.first['winner_id'] == userId;
        form.add(won);
        if (streaking && won) {
          streak++;
        } else {
          streaking = false;
        }
      }

      return _FormResult(form: form, streak: streak);
    } catch (e) {
      TableAvailability.markMissingIfNeeded(e, 'match_players');
      return const _FormResult(form: [], streak: 0);
    }
  }

  Future<_H2HResult> _getH2H(String uidA, String uidB) async {
    if (TableAvailability.isDisabled('match_players')) {
      return const _H2HResult(winsA: 0, winsB: 0);
    }
    try {
      // Find matches both players participated in
      final matchesA = await _supabase
          .from('match_players')
          .select('match_id')
          .eq('user_id', uidA);

      final matchesB = await _supabase
          .from('match_players')
          .select('match_id')
          .eq('user_id', uidB);

      final idsA = (matchesA as List).map((r) => r['match_id'] as String).toSet();
      final idsB = (matchesB as List).map((r) => r['match_id'] as String).toSet();
      final shared = idsA.intersection(idsB).toList();

      if (shared.isEmpty) return const _H2HResult(winsA: 0, winsB: 0);

      final results = await _supabase
          .from('match_results')
          .select('match_id, winner_id')
          .inFilter('match_id', shared);

      int winsA = 0, winsB = 0;
      for (final r in (results as List)) {
        final w = r['winner_id'] as String?;
        if (w == uidA) winsA++;
        if (w == uidB) winsB++;
      }
      return _H2HResult(winsA: winsA, winsB: winsB);
    } catch (e) {
      TableAvailability.markMissingIfNeeded(e, 'match_players');
      return const _H2HResult(winsA: 0, winsB: 0);
    }
  }

  String _getVerdict(int eloA, int eloB, String nameA, String nameB) {
    final diff = (eloA - eloB).abs();
    if (diff <= 50) return '⚖️ Kèo cân não!';
    if (diff > 200) {
      final weaker = eloA < eloB ? nameA : nameB;
      return '🔥 Thử thách cực đại cho $weaker!';
    }
    final stronger = eloA > eloB ? nameA : nameB;
    return '💪 $stronger đang có lợi thế!';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: const Color(0xFF0D1B2A),
        body: const Center(
            child: CircularProgressIndicator(color: ModernTheme.accentGreen)),
      );
    }

    final a = _playerA!;
    final b = _playerB!;
    final probA = _winProb(a.elo, b.elo);
    final verdict = _getVerdict(a.elo, b.elo, a.name, b.name);

    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      appBar: AppBar(
        title: const Text('⚔️ Soi Kèo Trước Trận',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.white,
                fontSize: 16)),
        backgroundColor: const Color(0xFF0D1B2A),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: FadeTransition(
        opacity: _reveal,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            // ── Player heads-up ──────────────────────────────
            _buildHeadsUp(a, b),
            const SizedBox(height: 20),

            // ── Verdict banner ───────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  const Color(0xFF1A2E45),
                  ModernTheme.accentGreen.withValues(alpha: 0.15),
                ]),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color:
                        ModernTheme.accentGreen.withValues(alpha: 0.3)),
              ),
              child: Text(verdict,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 20),

            // ── Win probability bar ──────────────────────────
            _buildProbabilityBar(a, b, probA),
            const SizedBox(height: 20),

            // ── Recent form ──────────────────────────────────
            _buildFormRow(a, b),
            const SizedBox(height: 20),

            // ── Head to head ─────────────────────────────────
            _buildH2H(a, b),
            const SizedBox(height: 20),

            // ── ELO comparison ───────────────────────────────
            _buildEloComparison(a, b),
          ]),
        ),
      ),
    );
  }

  // ── Heads-up split screen ─────────────────────────────────────
  Widget _buildHeadsUp(_PlayerInfo a, _PlayerInfo b) {
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Expanded(child: _PlayerColumn(player: a, alignRight: false)),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFFFD700).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: const Color(0xFFFFD700).withValues(alpha: 0.4)),
        ),
        child: const Text('VS',
            style: TextStyle(
                color: Color(0xFFFFD700),
                fontWeight: FontWeight.bold,
                fontSize: 20)),
      ),
      Expanded(child: _PlayerColumn(player: b, alignRight: true)),
    ]);
  }

  // ── Win probability bar ───────────────────────────────────────
  Widget _buildProbabilityBar(
      _PlayerInfo a, _PlayerInfo b, double probA) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2E45),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Tỉ lệ thắng dự kiến',
            style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                letterSpacing: 0.5)),
        const SizedBox(height: 12),
        Row(children: [
          Text('${(probA * 100).toStringAsFixed(0)}%',
              style: const TextStyle(
                  color: ModernTheme.accentGreen,
                  fontWeight: FontWeight.bold,
                  fontSize: 16)),
          const Spacer(),
          Text('${((1 - probA) * 100).toStringAsFixed(0)}%',
              style: const TextStyle(
                  color: Colors.orange,
                  fontWeight: FontWeight.bold,
                  fontSize: 16)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: AnimatedBuilder(
            animation: _reveal,
            builder: (context, child) => LinearProgressIndicator(
              value: probA * _reveal.value,
              minHeight: 12,
              backgroundColor: Colors.orange.withValues(alpha: 0.3),
              valueColor:
                  const AlwaysStoppedAnimation(ModernTheme.accentGreen),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(a.name.split(' ').last,
                style:
                    const TextStyle(color: Colors.white54, fontSize: 11)),
            Text(b.name.split(' ').last,
                style:
                    const TextStyle(color: Colors.white54, fontSize: 11)),
          ],
        ),
      ]),
    );
  }

  // ── Recent form ───────────────────────────────────────────────
  Widget _buildFormRow(_PlayerInfo a, _PlayerInfo b) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2E45),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Phong độ 5 trận gần nhất',
            style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                letterSpacing: 0.5)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _FormDots(player: a, alignRight: false)),
          const SizedBox(width: 8),
          Expanded(child: _FormDots(player: b, alignRight: true)),
        ]),
      ]),
    );
  }

  // ── Head-to-Head ──────────────────────────────────────────────
  Widget _buildH2H(_PlayerInfo a, _PlayerInfo b) {
    final total = _h2hA + _h2hB;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2E45),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Lịch Sử Đối Đầu',
            style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                letterSpacing: 0.5)),
        const SizedBox(height: 14),
        if (total == 0)
          const Center(
            child: Text('Chưa từng đối đầu trực tiếp',
                style: TextStyle(color: Colors.grey, fontSize: 13)),
          )
        else
          Column(children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Text('$_h2hA',
                    style: const TextStyle(
                        color: ModernTheme.accentGreen,
                        fontSize: 36,
                        fontWeight: FontWeight.bold)),
                Column(children: [
                  Text('$total trận',
                      style: const TextStyle(color: Colors.white54, fontSize: 11)),
                  const Text('Tổng cộng',
                      style: TextStyle(color: Colors.white38, fontSize: 10)),
                ]),
                Text('$_h2hB',
                    style: const TextStyle(
                        color: Colors.orange,
                        fontSize: 36,
                        fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '$_h2hA - $_h2hB (${a.name.split(' ').last} vs ${b.name.split(' ').last})',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ]),
      ]),
    );
  }

  // ── ELO comparison ────────────────────────────────────────────
  Widget _buildEloComparison(_PlayerInfo a, _PlayerInfo b) {
    final diff = (a.elo - b.elo).abs();
    final leader = a.elo > b.elo ? a : b;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1A2E45),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('So Sánh ELO',
            style: TextStyle(
                color: Colors.white70,
                fontSize: 12,
                letterSpacing: 0.5)),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          Column(children: [
            Text('${a.elo}',
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 22)),
            RankSystem.badge(a.elo),
          ]),
          Column(children: [
            Text('+$diff',
                style: TextStyle(
                    color: RankSystem.getRankColor(leader.elo),
                    fontWeight: FontWeight.bold,
                    fontSize: 16)),
            Text('chênh lệch',
                style: const TextStyle(color: Colors.white38, fontSize: 10)),
          ]),
          Column(children: [
            Text('${b.elo}',
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 22)),
            RankSystem.badge(b.elo),
          ]),
        ]),
      ]),
    );
  }

  double _winProb(int eloA, int eloB) {
    return 1.0 / (1.0 + math.pow(10, (eloB - eloA) / 400.0));
  }
}

// ── Player Column widget ──────────────────────────────────────────
class _PlayerColumn extends StatelessWidget {
  final _PlayerInfo player;
  final bool alignRight;
  const _PlayerColumn({required this.player, required this.alignRight});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Hero(
          tag: 'avatar_${player.id}',
          child: CircleAvatar(
            radius: 36,
            backgroundImage: player.avatar != null
                ? CachedNetworkImageProvider(player.avatar!)
                : null,
            backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.2),
            child: player.avatar == null
                ? Text(player.name.isNotEmpty ? player.name[0].toUpperCase() : "?",
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 22))
                : null,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          player.name,
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
          maxLines: 2,
          textAlign: alignRight ? TextAlign.right : TextAlign.left,
        ),
        const SizedBox(height: 4),
        RankSystem.badge(player.elo),
        if (player.winStreak >= 3) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
              border:
                  Border.all(color: Colors.orange.withValues(alpha: 0.4)),
            ),
            child: Text('🔥 ${player.winStreak} trận liên tiếp',
                style: const TextStyle(
                    color: Colors.orange,
                    fontSize: 10,
                    fontWeight: FontWeight.bold)),
          ),
        ],
      ],
    );
  }
}

// ── Form dots widget ──────────────────────────────────────────────
class _FormDots extends StatelessWidget {
  final _PlayerInfo player;
  final bool alignRight;
  const _FormDots({required this.player, required this.alignRight});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignRight ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(player.name.split(' ').last,
            style: const TextStyle(
                color: Colors.white70, fontSize: 11)),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment:
              alignRight ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: player.recentForm.map((won) => Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: won ? Colors.green : Colors.red,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(won ? 'T' : 'B',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 9)),
            ),
          )).toList(),
        ),
        if (player.winStreak >= 3)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('🔥 Đang thăng hoa!',
                style: const TextStyle(
                    color: Colors.orange,
                    fontWeight: FontWeight.bold,
                    fontSize: 11)),
          ),
      ],
    );
  }
}

// ── Internal result models ────────────────────────────────────────
class _FormResult {
  final List<bool> form;
  final int streak;
  const _FormResult({required this.form, required this.streak});
}

class _H2HResult {
  final int winsA, winsB;
  const _H2HResult({required this.winsA, required this.winsB});
}
