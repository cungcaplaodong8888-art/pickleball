import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shimmer/shimmer.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/rank_system.dart';
import '../../logic/auth_provider.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  final _supabase = Supabase.instance.client;

  List<Map<String, dynamic>> _players = [];
  int _myRank = 0;
  int _myElo = 0;
  bool _loading = true;

  // 5-minute cache
  DateTime? _lastFetch;
  List<Map<String, dynamic>>? _cachedPlayers;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    // Use cache if within 5 minutes and not forced
    final now = DateTime.now();
    if (!forceRefresh &&
        _lastFetch != null &&
        now.difference(_lastFetch!).inMinutes < 5 &&
        _cachedPlayers != null) {
      setState(() {
        _players = _cachedPlayers!;
        _loading = false;
      });
      return;
    }

    setState(() => _loading = true);
    try {
      final uid = context.read<AuthProvider>().user?.id;

      // Top 100 players
      final data = await _supabase
          .from('profiles')
          .select('id, display_name, avatar_url, elo_rating, wins, matches_played')
          .order('elo_rating', ascending: false)
          .limit(100);

      final players = (data as List).cast<Map<String, dynamic>>();

      // Find own rank
      int myRank = 0;
      int myElo = 0;
      for (int i = 0; i < players.length; i++) {
        if (players[i]['id'] == uid) {
          myRank = i + 1;
          myElo = (players[i]['elo_rating'] as int?) ?? 0;
          break;
        }
      }

      // If not in top 100, query own rank separately
      if (myRank == 0 && uid != null) {
        try {
          final myProfile = await _supabase
              .from('profiles')
              .select('elo_rating')
              .eq('id', uid)
              .single();
          myElo = (myProfile['elo_rating'] as int?) ?? 0;
          // Count how many players have higher ELO
          final res = await _supabase
              .from('profiles')
              .select('id')
              .gt('elo_rating', myElo);
          myRank = (res as List).length + 1;
        } catch (_) {}
      }

      _cachedPlayers = players;
      _lastFetch = now;

      if (mounted) {
        setState(() {
          _players = players;
          _myRank = myRank;
          _myElo = myElo;
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('[Leaderboard] $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthProvider>().user?.id;

    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      appBar: AppBar(
        title: const Text('🏆 Bảng Xếp Hạng',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF0D1B2A),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: () => _load(forceRefresh: true),
          ),
        ],
      ),
      body: _loading
          ? _buildSkeleton()
          : RefreshIndicator(
              onRefresh: () => _load(forceRefresh: true),
              color: ModernTheme.accentGreen,
              child: Column(children: [
                // Podium header for top 3
                if (_players.length >= 3) _buildPodium(),
                // List from rank 4+
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: _players.length > 3
                        ? _players.length - 3
                        : 0,
                    itemBuilder: (_, i) {
                      final rank = i + 4;
                      final p = _players[i + 3];
                      final isMe = p['id'] == uid;
                      return _buildRow(rank, p, isMe);
                    },
                  ),
                ),
              ]),
            ),
      // Sticky bottom bar: my rank
      bottomNavigationBar: _myRank > 0
          ? Container(
              color: const Color(0xFF1A2E45),
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: SafeArea(
                child: Row(children: [
                  const Icon(Icons.person_pin, color: ModernTheme.accentGreen),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Bạn đang đứng hạng #$_myRank',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14)),
                          Text('$_myElo ELO · ${RankSystem.getRankName(_myElo)}',
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 11)),
                        ]),
                  ),
                  RankSystem.badge(_myElo),
                ]),
              ),
            )
          : null,
    );
  }

  // ── Podium ─────────────────────────────────────────────────────
  Widget _buildPodium() {
    final uid = context.read<AuthProvider>().user?.id;
    final top = _players.take(3).toList();
    // Order: 2nd, 1st, 3rd for visual podium
    final order = [top[1], top[0], top[2]];
    final ranks = [2, 1, 3];
    final heights = [80.0, 110.0, 60.0];
    final medals = ['🥈', '🥇', '🥉'];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(3, (i) {
          final p = order[i];
          final rank = ranks[i];
          final isMe = p['id'] == uid;
          final elo = (p['elo_rating'] as int?) ?? 0;
          final name = (p['display_name'] as String?) ?? '?';
          final avatar = p['avatar_url'] as String?;

          return Expanded(
            child: Shimmer.fromColors(
              baseColor: rank == 1
                  ? const Color(0xFFFFD700)
                  : rank == 2
                      ? const Color(0xFFC0C0C0)
                      : const Color(0xFFCD7F32),
              highlightColor: Colors.white,
              enabled: rank <= 3,
              period: const Duration(seconds: 3),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                height: heights[i] + 120,
                decoration: BoxDecoration(
                  color: rank == 1
                      ? const Color(0xFFFFD700).withValues(alpha: 0.12)
                      : const Color(0xFF1A2E45),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: rank == 1
                        ? const Color(0xFFFFD700).withValues(alpha: 0.6)
                        : rank == 2
                            ? const Color(0xFFC0C0C0).withValues(alpha: 0.4)
                            : const Color(0xFFCD7F32).withValues(alpha: 0.4),
                    width: 1.5,
                  ),
                ),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(medals[i], style: const TextStyle(fontSize: 22)),
                      const SizedBox(height: 4),
                      CircleAvatar(
                        radius: 24,
                        backgroundImage: avatar != null
                            ? CachedNetworkImageProvider(avatar)
                            : null,
                        backgroundColor:
                            ModernTheme.accentGreen.withValues(alpha: 0.2),
                        child: avatar == null
                            ? Text(name[0].toUpperCase(),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold))
                            : null,
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          isMe ? 'Bạn' : name.split(' ').last,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Text('$elo', style: const TextStyle(color: ModernTheme.accentGreen, fontSize: 13, fontWeight: FontWeight.bold)),
                      Container(
                        height: heights[i],
                        margin: const EdgeInsets.only(top: 8),
                        decoration: BoxDecoration(
                          color: rank == 1
                              ? const Color(0xFFFFD700).withValues(alpha: 0.2)
                              : rank == 2
                                  ? const Color(0xFFC0C0C0)
                                      .withValues(alpha: 0.15)
                                  : const Color(0xFFCD7F32)
                                      .withValues(alpha: 0.15),
                          borderRadius: const BorderRadius.only(
                            bottomLeft: Radius.circular(14),
                            bottomRight: Radius.circular(14),
                          ),
                        ),
                        child: Center(
                          child: Text('#$rank',
                              style: TextStyle(
                                  color: rank == 1
                                      ? const Color(0xFFFFD700)
                                      : Colors.white54,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18)),
                        ),
                      ),
                    ]),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── Rank 4+ row ────────────────────────────────────────────────
  Widget _buildRow(int rank, Map<String, dynamic> p, bool isMe) {
    final elo = (p['elo_rating'] as int?) ?? 0;
    final name = (p['display_name'] as String?) ?? '?';
    final avatar = p['avatar_url'] as String?;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isMe
            ? ModernTheme.accentGreen.withValues(alpha: 0.12)
            : const Color(0xFF1A2E45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMe
              ? ModernTheme.accentGreen.withValues(alpha: 0.5)
              : Colors.transparent,
        ),
      ),
      child: Row(children: [
        SizedBox(
          width: 32,
          child: Text('#$rank',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: rank <= 10 ? Colors.amber : Colors.white54,
                  fontWeight: FontWeight.bold,
                  fontSize: 13)),
        ),
        const SizedBox(width: 8),
        CircleAvatar(
          radius: 18,
          backgroundImage:
              avatar != null ? CachedNetworkImageProvider(avatar) : null,
          backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.2),
          child: avatar == null
              ? Text(name[0].toUpperCase(),
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12))
              : null,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            isMe ? '$name (Bạn)' : name,
            style: TextStyle(
                color: isMe ? ModernTheme.accentGreen : Colors.white,
                fontWeight:
                    isMe ? FontWeight.bold : FontWeight.w500,
                fontSize: 13),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        RankSystem.badge(elo, size: 12),
        const SizedBox(width: 8),
        Text('$elo',
            style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 14)),
      ]),
    );
  }

  // ── Skeleton loader ────────────────────────────────────────────
  Widget _buildSkeleton() {
    return Shimmer.fromColors(
      baseColor: const Color(0xFF1A2E45),
      highlightColor: const Color(0xFF2A3F5A),
      child: Column(
        children: List.generate(
          10,
          (i) => Container(
            margin: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }
}
