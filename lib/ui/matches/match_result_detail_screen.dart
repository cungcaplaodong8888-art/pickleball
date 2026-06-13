import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/services/table_availability.dart';
import '../widgets/skeleton_loader.dart';
import '../../data/models/match_model.dart';

class MatchResultDetailScreen extends StatefulWidget {
  final MatchModel match;
  const MatchResultDetailScreen({super.key, required this.match});
  @override
  State<MatchResultDetailScreen> createState() => _MatchResultDetailScreenState();
}

class _MatchResultDetailScreenState extends State<MatchResultDetailScreen> {
  Map<String, dynamic>? _result;
  List<Map<String, dynamic>> _players = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final supabase = Supabase.instance.client;
      final res = await supabase
          .from('match_results')
          .select()
          .eq('match_id', widget.match.id)
          .maybeSingle();
      _result = res;

      // Load player profiles
      dynamic playerRows = const [];
      if (!TableAvailability.isDisabled('match_players')) {
        try {
          playerRows = await supabase
              .from('match_players')
              .select('user_id, joined_at')
              .eq('match_id', widget.match.id)
              .order('joined_at', ascending: true);
        } catch (e) {
          TableAvailability.markMissingIfNeeded(e, 'match_players');
          playerRows = const [];
        }
      }

      final playerIds = (playerRows as List)
          .map((r) => r['user_id'] as String)
          .toList();

      if (playerIds.isNotEmpty) {
        final profiles = await supabase
            .from('profiles')
            .select('id, display_name, avatar_url, elo_rating')
            .inFilter('id', playerIds);
        final profileMap = {
          for (final p in (profiles as List).cast<Map<String, dynamic>>())
            p['id'] as String: p
        };
        _players = playerIds.map((id) => profileMap[id] ?? {'id': id, 'display_name': 'Người chơi'}).toList();
      }
    } catch (e) {
      debugPrint('MatchResultDetail: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('EEEE, d MMM yyyy · h:mm a');
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Chi tiết trận đấu',
            style: TextStyle(fontWeight: FontWeight.bold, color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                const SkeletonBox(height: 56, borderRadius: 12),
                const SizedBox(height: 14),
                const SkeletonBox(height: 120, borderRadius: 14),
                const SizedBox(height: 14),
                const SkeletonBox(height: 180, borderRadius: 14),
                const SizedBox(height: 14),
                const SkeletonBox(height: 200, borderRadius: 14),
              ]),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Status banner
                _StatusBanner(status: widget.match.status),
                const SizedBox(height: 16),

                // Match info
                _InfoCard(children: [
                  if (widget.match.matchTime != null)
                    _InfoRow(Icons.schedule_outlined, 'Ngày & Giờ',
                        fmt.format(widget.match.matchTime!)),
                  if (widget.match.courtName != null) ...[
                    const Divider(height: 1, indent: 44),
                    _InfoRow(Icons.location_on_outlined, 'Sân', widget.match.courtName!),
                  ],
                  const Divider(height: 1, indent: 44),
                  _InfoRow(Icons.person_outline, 'Người tạo', widget.match.hostName ?? 'Không xác định'),
                  const Divider(height: 1, indent: 44),
                  _InfoRow(Icons.people_outline, 'Người chơi', '${widget.match.playerCount}/4 người đã tham gia'),
                ]),
                const SizedBox(height: 20),

                // Score card
                if (_result != null) ...[
                  const Text('Tỷ số',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold,
                          color: ModernTheme.textPremiumDark)),
                  const SizedBox(height: 8),
                  _ScoreCard(result: _result!),
                  const SizedBox(height: 20),
                ] else if (widget.match.status == 'completed') ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(children: [
                      Icon(Icons.info_outline, color: Colors.orange, size: 18),
                      SizedBox(width: 8),
                      Text('Tỷ số trận đấu này chưa được cập nhật.',
                          style: TextStyle(color: Colors.orange, fontSize: 13)),
                    ]),
                  ),
                  const SizedBox(height: 20),
                ],

                // Players list
                const Text('Người chơi',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold,
                        color: ModernTheme.textPremiumDark)),
                const SizedBox(height: 8),
                _PlayersCard(players: _players, winnerId: _result?['winner_id'] as String?),
                const SizedBox(height: 32),
              ]),
            ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final String status;
  const _StatusBanner({required this.status});

  @override
  Widget build(BuildContext context) {
    final info = {
      'open': (Colors.green, Icons.lock_open_outlined, 'Đang mở cho người chơi'),
      'full': (Colors.orange, Icons.people, 'Đã đủ người — chờ bắt đầu'),
      'completed': (Colors.blue, Icons.emoji_events_outlined, 'Trận đấu đã kết thúc'),
    }[status] ?? (Colors.grey, Icons.help_outline, status);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: info.$1.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: info.$1.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        Icon(info.$2, color: info.$1, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Text(info.$3,
            style: TextStyle(color: info.$1, fontWeight: FontWeight.bold))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: info.$1, borderRadius: BorderRadius.circular(10)),
          child: Text(status.toUpperCase(),
              style: const TextStyle(color: Colors.white, fontSize: 10,
                  fontWeight: FontWeight.bold)),
        ),
      ]),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final List<Widget> children;
  const _InfoCard({required this.children});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6)],
        ),
        child: Column(children: children),
      );
}

class _InfoRow extends StatelessWidget {
  final IconData icon; final String label, value;
  const _InfoRow(this.icon, this.label, this.value);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Icon(icon, size: 18, color: ModernTheme.accentGreen),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w600,
                color: ModernTheme.textPremiumDark, fontSize: 14)),
          ])),
        ]),
      );
}

class _ScoreCard extends StatelessWidget {
  final Map<String, dynamic> result;
  const _ScoreCard({required this.result});

  @override
  Widget build(BuildContext context) {
    final scoreA = result['team_a_score'] as int? ?? 0;
    final scoreB = result['team_b_score'] as int? ?? 0;
    final aWon = scoreA > scoreB;
    final bWon = scoreB > scoreA;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        _ScoreSide('Đội A', scoreA, aWon),
        Column(children: [
          const Text('VS', style: TextStyle(color: Colors.white54,
              fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: Colors.white12,
                borderRadius: BorderRadius.circular(8)),
            child: const Text('CHUNG CUỘC', style: TextStyle(color: Colors.white70,
                fontSize: 10, letterSpacing: 1)),
          ),
        ]),
        _ScoreSide('Đội B', scoreB, bWon),
      ]),
    );
  }
}


class _EloBadge extends StatefulWidget {
  final int delta;
  const _EloBadge({required this.delta});
  @override State<_EloBadge> createState() => _EloBadgeState();
}

class _EloBadgeState extends State<_EloBadge>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 600));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final isPos = widget.delta > 0;
    final color = isPos ? ModernTheme.accentGreen : Colors.red;
    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(isPos ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                size: 12, color: color),
            const SizedBox(width: 3),
            Text('${isPos ? "+" : ""}${widget.delta} ELO',
                style: TextStyle(color: color, fontSize: 11,
                    fontWeight: FontWeight.w800)),
          ]),
        ),
      ),
    );
  }
}

class _ScoreSide extends StatelessWidget {
  final String label; final int score; final bool isWinner;
  const _ScoreSide(this.label, this.score, this.isWinner);
  @override
  Widget build(BuildContext context) => Column(children: [
        if (isWinner) const Text('🏆', style: TextStyle(fontSize: 20)),
        Text('$score', style: TextStyle(
            color: isWinner ? ModernTheme.accentGreen : Colors.white,
            fontSize: 52, fontWeight: FontWeight.bold, height: 1.1)),
        Text(label, style: TextStyle(
            color: isWinner ? ModernTheme.accentGreen : Colors.white60,
            fontSize: 13, fontWeight: isWinner ? FontWeight.bold : FontWeight.normal)),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _EloBadge(delta: isWinner ? 20 : -20),
        ),
      ]);
}

class _PlayersCard extends StatelessWidget {
  final List<Map<String, dynamic>> players;
  final String? winnerId;
  const _PlayersCard({required this.players, this.winnerId});

  @override
  Widget build(BuildContext context) {
    if (players.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(14)),
        child: const Center(child: Text('Không có dữ liệu người chơi.',
            style: TextStyle(color: Colors.grey))),
      );
    }

    // Split into teams: first 2 = Team A, last 2 = Team B
    final teamA = players.take(2).toList();
    final teamB = players.skip(2).take(2).toList();
    final teamAWon = teamA.any((p) => p['id'] == winnerId);
    final teamBWon = teamB.any((p) => p['id'] == winnerId);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6)],
      ),
      child: Column(children: [
        // Team A
        if (teamA.isNotEmpty) ...[
          _TeamHeader('Đội A', teamAWon),
          ...teamA.map((p) => _PlayerRow(player: p, isWinner: p['id'] == winnerId)),
        ],
        if (teamA.isNotEmpty && teamB.isNotEmpty)
          const Divider(height: 1),
        // Team B
        if (teamB.isNotEmpty) ...[
          _TeamHeader('Đội B', teamBWon),
          ...teamB.map((p) => _PlayerRow(player: p, isWinner: p['id'] == winnerId)),
        ],
        // If <4 players, show remaining individually
        if (teamA.isEmpty || teamB.isEmpty)
          ...players.map((p) => _PlayerRow(player: p, isWinner: p['id'] == winnerId)),
      ]),
    );
  }
}

class _TeamHeader extends StatelessWidget {
  final String label; final bool isWinner;
  const _TeamHeader(this.label, this.isWinner);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isWinner
              ? ModernTheme.accentGreen.withValues(alpha: 0.08)
              : Colors.grey.shade50,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
        ),
        child: Row(children: [
          Text(label, style: TextStyle(
              fontWeight: FontWeight.bold, fontSize: 13,
              color: isWinner ? ModernTheme.accentGreen : Colors.grey)),
          const SizedBox(width: 6),
          if (isWinner) const Text('👑', style: TextStyle(fontSize: 14)),
          const Spacer(),
          if (isWinner)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: ModernTheme.accentGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text('THẮNG',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold,
                      color: ModernTheme.accentGreen)),
            ),
        ]),
      );
}

class _PlayerRow extends StatelessWidget {
  final Map<String, dynamic> player; final bool isWinner;
  const _PlayerRow({required this.player, required this.isWinner});
  @override
  Widget build(BuildContext context) {
    final name = player['display_name'] as String? ?? 'Người chơi';
    final photoUrl = player['avatar_url'] as String?;
    final elo = (player['elo_rating'] as num?)?.toInt() ?? 1000;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        CircleAvatar(
          radius: 18,
          backgroundImage: photoUrl != null ? NetworkImage(photoUrl) : null,
          backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
          child: photoUrl == null
              ? Text((name.isNotEmpty ? name[0].toUpperCase() : "?"),
                  style: const TextStyle(color: ModernTheme.accentGreen,
                      fontWeight: FontWeight.bold, fontSize: 13))
              : null,
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: TextStyle(
              fontWeight: isWinner ? FontWeight.bold : FontWeight.w500, fontSize: 13)),
          Text('$elo ELO', style: const TextStyle(fontSize: 11, color: Colors.grey)),
        ])),
        if (isWinner)
          const Text('+20', style: TextStyle(color: ModernTheme.accentGreen,
              fontWeight: FontWeight.bold, fontSize: 13))
        else
          const Text('-20', style: TextStyle(color: Colors.red, fontSize: 13)),
      ]),
    );
  }
}
