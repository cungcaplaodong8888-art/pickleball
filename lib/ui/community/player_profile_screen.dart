
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/modern_theme.dart';
import '../../core/services/table_availability.dart';
import '../../data/models/court_model.dart';
import '../../data/models/user_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/friend_provider.dart';
import '../map/court_detail_screen.dart';
import '../matches/opponent_analysis_screen.dart';
import '../social/chat_screen.dart';
import '../widgets/skeleton_loader.dart';
import 'elo_history_screen.dart';

class PlayerProfileScreen extends StatefulWidget {
  final String playerId;
  final int initialTab;

  const PlayerProfileScreen({
    super.key,
    required this.playerId,
    this.initialTab = 0,
  });

  @override
  State<PlayerProfileScreen> createState() => _PlayerProfileScreenState();
}

class _ManagedCourtView {
  final Court court;
  final List<String> services;
  final bool isBusy;

  const _ManagedCourtView({
    required this.court,
    required this.services,
    required this.isBusy,
  });
}

class _PlayerProfileScreenState extends State<PlayerProfileScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;

  AppUser? _player;
  List<Map<String, dynamic>> _recentMatches = [];
  List<_ManagedCourtView> _managedCourts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tab = TabController(
      length: 2,
      initialIndex: widget.initialTab % 2,
      vsync: this,
    );
    _load();
    final myId = context.read<AuthProvider>().user?.id;
    if (myId != null) {
      context.read<FriendProvider>().loadAll(myId);
    }
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final supabase = Supabase.instance.client;
      final profileData = await supabase
          .from('profiles')
          .select()
          .eq('id', widget.playerId)
          .single();

      _player = AppUser.fromJson({...profileData, 'email': ''});

      if (_player!.role == 'owner') {
        await _loadOwnerCourts(supabase);
      } else {
        await _loadRecentMatches(supabase);
      }
    } catch (e) {
      debugPrint('[PlayerProfile] $e');
    }

    if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadRecentMatches(SupabaseClient supabase) async {
    if (TableAvailability.isDisabled('match_players')) {
      _recentMatches = [];
      return;
    }

    dynamic joinedRows = const [];
    try {
      joinedRows = await supabase
          .from('match_players')
          .select('match_id, joined_at')
          .eq('user_id', widget.playerId)
          .order('joined_at', ascending: false)
          .limit(10);
    } catch (e) {
      TableAvailability.markMissingIfNeeded(e, 'match_players');
      _recentMatches = [];
      return;
    }

    final ids = (joinedRows as List)
        .map((row) => row['match_id'] as String)
        .toList();

    if (ids.isEmpty) {
      _recentMatches = [];
      return;
    }

    final matches = await supabase
        .from('matches')
        .select(
          'id, status, match_time, courts(name), '
          'match_results(team_a_score, team_b_score, winner_id)',
        )
        .inFilter('id', ids)
        .order('match_time', ascending: false);

    _recentMatches = (matches as List).cast<Map<String, dynamic>>();
  }

  Future<void> _loadOwnerCourts(SupabaseClient supabase) async {
    final courtRows = await supabase
        .from('courts')
        .select()
        .eq('owner_id', widget.playerId)
        .order('created_at', ascending: false);

    final rawCourts = (courtRows as List).cast<Map<String, dynamic>>();
    final courts = rawCourts.map(Court.fromJson).toList();
    final courtIds =
        courts.map((court) => court.id).where((id) => id.isNotEmpty).toList();

    final servicesByCourtId = <String, List<String>>{};
    final busyCourtIds = <String>{};

    for (final row in rawCourts) {
      final courtId = row['id']?.toString() ?? '';
      final services = _extractServicesFromCourtRow(row);
      if (courtId.isNotEmpty && services.isNotEmpty) {
        servicesByCourtId[courtId] = services;
      }
    }

    if (courtIds.isNotEmpty) {
      try {
        final serviceRows = await supabase
            .from('court_services')
            .select('court_id, name, is_active')
            .inFilter('court_id', courtIds);

        for (final row in (serviceRows as List).cast<Map<String, dynamic>>()) {
          if (row['is_active'] == false) continue;
          final courtId = row['court_id']?.toString() ?? '';
          final name = row['name']?.toString().trim() ?? '';
          if (courtId.isEmpty || name.isEmpty) continue;
          servicesByCourtId.putIfAbsent(courtId, () => []);
          if (!servicesByCourtId[courtId]!.contains(name)) {
            servicesByCourtId[courtId]!.add(name);
          }
        }
      } catch (e) {
        debugPrint('[PlayerProfile] load court services error: $e');
      }

      try {
        final bookingRows = await supabase
            .from('bookings')
            .select('court_id, status')
            .inFilter('court_id', courtIds)
            .inFilter('status', ['pending', 'confirmed', 'active']);

        for (final row in (bookingRows as List).cast<Map<String, dynamic>>()) {
          final courtId = row['court_id']?.toString() ?? '';
          if (courtId.isNotEmpty) {
            busyCourtIds.add(courtId);
          }
        }
      } catch (e) {
        debugPrint('[PlayerProfile] load booking status error: $e');
      }
    }

    _managedCourts = courts
        .map(
          (court) => _ManagedCourtView(
            court: court,
            services: List<String>.from(servicesByCourtId[court.id] ?? const []),
            isBusy: busyCourtIds.contains(court.id),
          ),
        )
        .toList();
  }

  List<String> _extractServicesFromCourtRow(Map<String, dynamic> row) {
    final result = <String>[];
    final raw = row['services'] ?? row['service'] ?? row['amenities'];

    if (raw is List) {
      for (final item in raw) {
        final text = item?.toString().trim() ?? '';
        if (text.isNotEmpty && !result.contains(text)) {
          result.add(text);
        }
      }
    } else if (raw is String) {
      final items = raw
          .split(RegExp(r'[,;\n]'))
          .map((item) => item.trim())
          .where((item) => item.isNotEmpty);
      for (final item in items) {
        if (!result.contains(item)) {
          result.add(item);
        }
      }
    }

    return result;
  }

  void _confirmUnfriend(BuildContext context, String myId) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hủy kết bạn'),
        content: Text('Xóa ${_player!.displayName} khỏi danh sách bạn bè?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              context.read<FriendProvider>().unfriend(myId, widget.playerId);
            },
            child: const Text(
              'Hủy kết bạn',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: ModernTheme.lightBg,
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
        body: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                height: 280,
                color: const Color(0xFF1E293B),
                child: const Center(
                  child: CircularProgressIndicator(
                    color: ModernTheme.accentGreen,
                    strokeWidth: 2,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    const Row(
                      children: [
                        Expanded(child: SkeletonBox(height: 40, borderRadius: 10)),
                        SizedBox(width: 10),
                        Expanded(child: SkeletonBox(height: 40, borderRadius: 10)),
                        SizedBox(width: 10),
                        SkeletonBox(width: 40, height: 40, borderRadius: 10),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const SkeletonBox(height: 80, borderRadius: 12),
                    const SizedBox(height: 14),
                    ...List.generate(
                      4,
                      (_) => const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: SkeletonBox(height: 60, borderRadius: 10),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_player == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Người chơi')),
        body: const Center(child: Text('Không tìm thấy người chơi')),
      );
    }

    final player = _player!;
    final myId = context.read<AuthProvider>().user?.id;
    final friendProvider = context.watch<FriendProvider>();
    final isFriend = friendProvider.isFriend(widget.playerId);
    final hasPending = friendProvider.hasPendingRequest(widget.playerId);
    final isMe = myId == widget.playerId;
    final isOwner = player.role == 'owner';

    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      body: NestedScrollView(
        headerSliverBuilder: (_, __) => [
          SliverAppBar(
            expandedHeight: 280,
            pinned: true,
            backgroundColor: ModernTheme.textPremiumDark,
            foregroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              background: _ProfileHeader(player: player, isMe: isMe),
            ),
          ),
          if (!isMe && myId != null)
            SliverToBoxAdapter(
              child: _ActionBar(
                player: player,
                isFriend: isFriend,
                hasPending: hasPending,
                onMessage: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      friendId: widget.playerId,
                      friendName: player.displayName,
                      friendPhotoUrl: player.photoUrl != null
                          ? '${player.photoUrl}${player.photoUrl!.contains('?') ? '&' : '?'}v=${DateTime.now().millisecondsSinceEpoch}'
                          : null,
                    ),
                  ),
                ),
                onFriendAction: () async {
                  if (isFriend) {
                    _confirmUnfriend(context, myId);
                  } else if (!hasPending) {
                    final ok = await friendProvider.sendRequest(myId, widget.playerId);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(ok ? 'Đã gửi yêu cầu kết bạn!' : 'Yêu cầu đã được gửi trước đó.'),
                      ),
                    );
                  }
                },
                onViewCourts: () => _tab.animateTo(0),
                onViewElo: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => EloHistoryScreen(
                      userId: widget.playerId,
                      displayName: player.displayName,
                    ),
                  ),
                ),
                onAnalyze: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OpponentAnalysisScreen(
                      playerAId: myId,
                      playerBId: widget.playerId,
                    ),
                  ),
                ),
                onBlock: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Chặn người dùng'),
                      content: Text(
                        'Chặn ${player.displayName}? Họ sẽ không thể gửi tin nhắn hoặc yêu cầu kết bạn cho bạn.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Hủy'),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Chặn', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true && context.mounted) {
                    final friendProvider = context.read<FriendProvider>();
                    await friendProvider.blockUser(myId, widget.playerId);
                    if (context.mounted) {
                      Navigator.pop(context);
                    }
                  }
                },
              ),
            ),
          if (!isOwner) SliverToBoxAdapter(child: _StatsRow(player: player)),
          SliverPersistentHeader(
            pinned: true,
            delegate: _TabDelegate(_tab, isOwner: isOwner),
          ),
        ],
        body: TabBarView(
          controller: _tab,
          children: [
            isOwner
                ? _ManagedCourtsTab(courts: _managedCourts)
                : _MatchesTab(matches: _recentMatches, playerId: widget.playerId),
            _AboutTab(player: player, managedCourts: _managedCourts),
          ],
        ),
      ),
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final AppUser player;
  final bool isMe;

  const _ProfileHeader({required this.player, required this.isMe});

  @override
  Widget build(BuildContext context) {
    final rankStyle = ModernTheme.rankStyle(player.rankTitle);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0D1B2A),
            rankStyle.color.withValues(alpha: 0.2),
            const Color(0xFF0D1B2A),
          ],
          stops: const [0.0, 0.5, 1.0],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          CircleAvatar(
            radius: 46,
            backgroundImage: player.photoUrl != null
                ? NetworkImage(
                    '${player.photoUrl}${player.photoUrl!.contains('?') ? '&' : '?'}v=${DateTime.now().millisecondsSinceEpoch}',
                  )
                : null,
            backgroundColor: rankStyle.color.withValues(alpha: 0.2),
            child: player.photoUrl == null
                ? Text(
                    (player.displayName.isNotEmpty ? player.displayName[0].toUpperCase() : "?"),
                    style: const TextStyle(
                      fontSize: 36,
                      color: ModernTheme.accentGreen,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          Text(
            player.displayName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (player.role == 'owner') ...[
                _Chip('Chủ sân', Colors.orange),
              ] else ...[
                _Chip('${player.eloRating} ELO', ModernTheme.accentGreen),
                const SizedBox(width: 8),
                _Chip(player.rankTitle, _rankColor(player.rankTitle)),
              ],
              if (isMe) ...[
                const SizedBox(width: 8),
                _Chip('Bạn', Colors.blue),
              ],
            ],
          ),
          if (player.createdAt != null) ...[
            const SizedBox(height: 6),
            Text(
              'Tham gia từ ${DateFormat('MM/yyyy').format(player.createdAt!)}',
              style: const TextStyle(color: Colors.white38, fontSize: 11),
            ),
          ],
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Color _rankColor(String rank) {
    switch (rank) {
      case 'Diamond':
        return Colors.cyan;
      case 'Platinum':
        return Colors.blueGrey;
      case 'Gold':
        return const Color(0xFFFFD700);
      case 'Silver':
        return Colors.grey;
      default:
        return const Color(0xFFCD7F32);
    }
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;

  const _Chip(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }
}
class _ActionBar extends StatelessWidget {
  final AppUser player;
  final bool isFriend;
  final bool hasPending;
  final VoidCallback onMessage;
  final VoidCallback onFriendAction;
  final VoidCallback onViewElo;
  final VoidCallback onViewCourts;
  final VoidCallback onBlock;
  final VoidCallback? onAnalyze;

  const _ActionBar({
    required this.player,
    required this.isFriend,
    required this.hasPending,
    required this.onMessage,
    required this.onFriendAction,
    required this.onViewElo,
    required this.onViewCourts,
    required this.onBlock,
    this.onAnalyze,
  });

  @override
  Widget build(BuildContext context) {
    final isOwner = player.role == 'owner';

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: onMessage,
              icon: const Icon(Icons.chat_bubble_outline, size: 15),
              label: const Text('Nhắn tin'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.blue,
                side: const BorderSide(color: Colors.blue),
                minimumSize: const Size(0, 38),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: isOwner ? onViewCourts : onFriendAction,
              icon: Icon(
                isOwner
                    ? Icons.storefront_outlined
                    : (isFriend ? Icons.person_remove_outlined : Icons.person_add_outlined),
                size: 15,
              ),
              label: Text(
                isOwner
                    ? 'Xem danh sách sân'
                    : (isFriend ? 'Bạn bè' : hasPending ? 'Đang chờ' : 'Thêm bạn bè'),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: isOwner
                    ? ModernTheme.accentGreen
                    : (isFriend ? Colors.grey : ModernTheme.accentGreen),
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 38),
              ),
            ),
          ),
          if (!isOwner) const SizedBox(width: 8),
          if (!isOwner) ...[
            OutlinedButton(
              onPressed: onViewElo,
              style: OutlinedButton.styleFrom(
                foregroundColor: ModernTheme.accentGreen,
                side: const BorderSide(color: ModernTheme.accentGreen),
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Icon(Icons.trending_up, size: 18),
            ),
            const SizedBox(width: 6),
          ],
          if (!isOwner && onAnalyze != null)
            OutlinedButton(
              onPressed: onAnalyze,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.orange,
                side: const BorderSide(color: Colors.orange),
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              child: const Icon(Icons.analytics_outlined, size: 18),
            ),
          if (!isOwner) const SizedBox(width: 6),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.grey, size: 20),
            onSelected: (value) {
              if (value == 'block') {
                onBlock();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem<String>(
                value: 'block',
                child: Row(
                  children: [
                    Icon(Icons.block, size: 16, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Chặn người dùng', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  final AppUser player;

  const _StatsRow({required this.player});

  @override
  Widget build(BuildContext context) {
    final rankStyle = ModernTheme.rankStyle(player.rankTitle);
    return Container(
      color: ModernTheme.surface(context),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          _StatCard('${player.matchesPlayed}', 'Trận đấu', Icons.sports_tennis_rounded, Colors.blue),
          const SizedBox(width: 8),
          _StatCard('${player.wins}', 'Thắng', Icons.emoji_events_rounded, Colors.amber),
          const SizedBox(width: 8),
          _StatCard('${(player.winRate * 100).toStringAsFixed(0)}%', 'Tỉ lệ thắng', Icons.trending_up_rounded, ModernTheme.brand),
          const SizedBox(width: 8),
          _StatCard('${player.eloRating}', 'ELO', Icons.bar_chart_rounded, rankStyle.color),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;
  final Color color;

  const _StatCard(this.value, this.label, this.icon, this.color);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.15)),
        ),
        child: Column(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color),
            ),
            Text(
              label,
              style: TextStyle(fontSize: 9, color: color.withValues(alpha: 0.7), fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _TabDelegate extends SliverPersistentHeaderDelegate {
  final TabController tab;
  final bool isOwner;

  const _TabDelegate(this.tab, {required this.isOwner});

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: Colors.white,
      child: TabBar(
        controller: tab,
        labelColor: ModernTheme.accentGreen,
        unselectedLabelColor: ModernTheme.textPremiumGray,
        indicatorColor: ModernTheme.accentGreen,
        labelPadding: const EdgeInsets.symmetric(horizontal: 8),
        tabs: isOwner
            ? const [
                Tab(text: 'Sân đang quản lý'),
                Tab(text: 'Thông tin'),
              ]
            : const [
                Tab(text: 'Trận đấu gần đây'),
                Tab(text: 'Thông tin'),
              ],
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _TabDelegate oldDelegate) => false;
}

class _MatchesTab extends StatelessWidget {
  final List<Map<String, dynamic>> matches;
  final String playerId;

  const _MatchesTab({required this.matches, required this.playerId});

  @override
  Widget build(BuildContext context) {
    if (matches.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.sports_tennis, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Text('Chưa có trận đấu nào.', style: TextStyle(color: Colors.grey)),
          ],
        ),
      );
    }

    final formatter = DateFormat('d MMM yyyy');
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: matches.length,
      itemBuilder: (_, index) {
        final match = matches[index];
        final court = match['courts'] as Map<String, dynamic>?;
        final results = (match['match_results'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        final result = results.isNotEmpty ? results.first : null;
        final isWinner = result?['winner_id'] == playerId;
        final status = match['status'] as String? ?? 'open';
        final matchTime = match['match_time'] as String?;

        final Color statusColor;
        final String statusLabel;
        if (status == 'completed') {
          statusColor = isWinner ? ModernTheme.accentGreen : Colors.red;
          statusLabel = isWinner ? 'THẮNG' : 'THUA';
        } else {
          statusColor = status == 'open' ? Colors.blue : Colors.orange;
          statusLabel = status.toUpperCase();
        }

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                status == 'completed'
                    ? (isWinner ? Icons.emoji_events : Icons.close)
                    : Icons.sports_tennis,
                color: statusColor,
                size: 20,
              ),
            ),
            title: Text(court?['name'] as String? ?? 'Trận đấu', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (matchTime != null)
                  Text(formatter.format(DateTime.parse(matchTime)), style: const TextStyle(fontSize: 11)),
                if (result != null)
                  Text('Tỷ số: ${result['team_a_score']} - ${result['team_b_score']}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(statusLabel, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor)),
            ),
          ),
        );
      },
    );
  }
}
class _ManagedCourtsTab extends StatelessWidget {
  final List<_ManagedCourtView> courts;

  const _ManagedCourtsTab({required this.courts});

  @override
  Widget build(BuildContext context) {
    if (courts.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.storefront_outlined, size: 56, color: Colors.grey),
            SizedBox(height: 12),
            Text('Chưa có sân đang quản lý.', style: TextStyle(color: Colors.grey)),
          ],
        ),
      );
    }

    final currency = NumberFormat.decimalPattern('vi_VN');

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: courts.length,
      itemBuilder: (_, index) {
        final item = courts[index];
        final address = [item.court.address, item.court.city]
            .where((part) => part != null && part.isNotEmpty)
            .join(', ');
        final price = item.court.pricePerHour != null
            ? '${currency.format(item.court.pricePerHour)} đ/giờ'
            : 'Chưa cập nhật giá';
        final statusColor = item.isBusy ? Colors.orange : ModernTheme.accentGreen;
        final statusLabel = item.isBusy ? 'Đang bận' : 'Còn trống';

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => CourtDetailScreen(court: item.court)),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: ModernTheme.accentGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.storefront_outlined, color: ModernTheme.accentGreen),
            ),
            title: Text(item.court.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(address.isEmpty ? 'Chưa có địa chỉ' : address, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 4),
                  Text(price, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                  ),
                ),
                const SizedBox(height: 6),
                const Icon(Icons.chevron_right, color: Colors.grey),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AboutTab extends StatelessWidget {
  final AppUser player;
  final List<_ManagedCourtView> managedCourts;

  const _AboutTab({required this.player, required this.managedCourts});

  @override
  Widget build(BuildContext context) {
    final ownerServices = managedCourts.expand((item) => item.services).toSet().toList()..sort();
    final ownerAddresses = managedCourts
        .map(
          (item) => [item.court.address, item.court.city]
              .where((part) => part != null && part.isNotEmpty)
              .join(', '),
        )
        .where((value) => value.isNotEmpty)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _InfoCard(
          children: [
            if (player.role == 'owner') ...[
              _InfoRow(Icons.storefront_outlined, 'Vai trò', 'Chủ sân'),
              if (player.phoneNumber != null && player.phoneNumber!.isNotEmpty) ...[
                const Divider(height: 1, indent: 44),
                _InfoRow(Icons.phone_outlined, 'Số điện thoại', player.phoneNumber!),
              ],
              if (ownerAddresses.isNotEmpty) ...[
                const Divider(height: 1, indent: 44),
                _InfoRow(Icons.location_on_outlined, 'Địa chỉ', ownerAddresses.join('\n')),
              ],
              const Divider(height: 1, indent: 44),
              _InfoRow(
                Icons.room_service_outlined,
                'Dịch vụ đi kèm',
                ownerServices.isEmpty ? 'Chưa cập nhật' : ownerServices.join(', '),
              ),
              const Divider(height: 1, indent: 44),
              _InfoRow(Icons.format_list_numbered_outlined, 'Sân đang quản lý', '${managedCourts.length}'),
            ] else ...[
              _InfoRow(Icons.military_tech_outlined, 'Rank', player.rankTitle),
              const Divider(height: 1, indent: 44),
              _InfoRow(Icons.trending_up, 'ELO Rating', '${player.eloRating}'),
              const Divider(height: 1, indent: 44),
              _InfoRow(Icons.sports_tennis, 'Số trận đã đấu', '${player.matchesPlayed}'),
              const Divider(height: 1, indent: 44),
              _InfoRow(Icons.emoji_events_outlined, 'Tổng trận thắng', '${player.wins}'),
              const Divider(height: 1, indent: 44),
              _InfoRow(Icons.percent, 'Win Rate', '${(player.winRate * 100).toStringAsFixed(1)}%'),
            ],
            if (player.createdAt != null) ...[
              const Divider(height: 1, indent: 44),
              _InfoRow(Icons.calendar_today_outlined, 'Thành viên từ', DateFormat('MMMM yyyy').format(player.createdAt!)),
            ],
          ],
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  final List<Widget> children;

  const _InfoCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6),
        ],
      ),
      child: Column(children: children),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow(this.icon, this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: ModernTheme.accentGreen),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
