import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/friend_provider.dart';
import '../../logic/auth_provider.dart';
import '../../data/models/user_model.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/app_button.dart';
import 'player_profile_screen.dart';
import 'leaderboard_screen.dart';

enum _SortBy { elo, wins, matches, name }

class PlayersScreen extends StatefulWidget {
  const PlayersScreen({super.key});
  @override
  State<PlayersScreen> createState() => _PlayersScreenState();
}

class _PlayersScreenState extends State<PlayersScreen> {
  final _searchCtrl = TextEditingController();
  final _supabase = Supabase.instance.client;
  Timer? _debounce;

  List<AppUser> _allPlayers = [];
  List<AppUser> _searchResults = [];
  bool _loading = true;
  bool _searching = false;
  String _rankFilter = 'Tất cả';
  String _query = '';
  _SortBy _sortBy = _SortBy.elo;

  static const _ranks = ['Tất cả', 'Diamond', 'Platinum', 'Gold', 'Silver', 'Bronze'];

  @override
  void initState() {
    super.initState();
    _loadAll();
    final myId = context.read<AuthProvider>().user?.id;
    if (myId != null) {
      Future.microtask(() {
        if (mounted) context.read<FriendProvider>().loadAll(myId);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final data = await _supabase
          .from('profiles')
          .select('id, display_name, avatar_url, elo_rating, wins, matches_played')
          .order('elo_rating', ascending: false)
          .limit(200);
      if (mounted) {
        setState(() {
          _allPlayers = (data as List).map((j) => AppUser.fromJson(j)).toList();
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('[Players] $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String q) {
    setState(() => _query = q);
    _debounce?.cancel();
    if (q.trim().isEmpty) {
      setState(() { _searchResults = []; _searching = false; });
      return;
    }
    if (q.trim().length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 350),
        () => _searchSupabase(q.trim()));
  }

  Future<void> _searchSupabase(String q) async {
    setState(() => _searching = true);
    try {
      final data = await _supabase
          .from('profiles')
          .select('id, display_name, avatar_url, elo_rating, wins, matches_played')
          .ilike('display_name', '%$q%')
          .order('elo_rating', ascending: false)
          .limit(50);
      if (mounted) {
        setState(() {
        _searchResults = (data as List).map((j) => AppUser.fromJson(j)).toList();
        _searching = false;
      });
      }
    } catch (e) {
      if (mounted) setState(() => _searching = false);
    }
  }

  List<AppUser> get _displayed {
    final myId = context.read<AuthProvider>().user?.id ?? '';
    var base = _query.trim().isNotEmpty ? _searchResults : _allPlayers;
    base = base.where((p) {
      if (p.id == myId) return false;
      return _rankFilter == 'Tất cả' || p.rankTitle == _rankFilter;
    }).toList();
    // Sort
    switch (_sortBy) {
      case _SortBy.elo:     base.sort((a, b) => b.eloRating.compareTo(a.eloRating));
      case _SortBy.wins:    base.sort((a, b) => b.wins.compareTo(a.wins));
      case _SortBy.matches: base.sort((a, b) => b.matchesPlayed.compareTo(a.matchesPlayed));
      case _SortBy.name:    base.sort((a, b) => a.displayName.compareTo(b.displayName));
    }
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final fp = context.watch<FriendProvider>();
    final myId = context.read<AuthProvider>().user?.id ?? '';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final list = _displayed;

    return Scaffold(
      backgroundColor: ModernTheme.bg_(context),
      body: NestedScrollView(
        headerSliverBuilder: (_, __) => [
          SliverAppBar(
            pinned: true,
            floating: true,
            backgroundColor: isDark ? const Color(0xFF111827) : Colors.white,
            foregroundColor: isDark ? Colors.white : ModernTheme.textPremiumDark,
            elevation: 0,
            title: const Text('Người chơi',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            actions: [
              // Leaderboard
              IconButton(
                icon: const Icon(Icons.emoji_events_outlined),
                tooltip: 'Bảng Xếp Hạng',
                onPressed: () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const LeaderboardScreen())),
              ),
              // Sort button
              PopupMenuButton<_SortBy>(
                icon: Icon(Icons.sort_rounded,
                    color: isDark ? Colors.white70 : ModernTheme.textPremiumGray),
                tooltip: 'Sắp xếp',
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                onSelected: (v) => setState(() => _sortBy = v),
                itemBuilder: (_) => [
                  _sortItem(_SortBy.elo, 'Điểm ELO', Icons.trending_up_rounded, _sortBy),
                  _sortItem(_SortBy.wins, 'Thắng nhiều nhất', Icons.emoji_events_outlined, _sortBy),
                  _sortItem(_SortBy.matches, 'Chơi nhiều nhất', Icons.sports_tennis_outlined, _sortBy),
                  _sortItem(_SortBy.name, 'Tên (A–Z)', Icons.sort_by_alpha_rounded, _sortBy),
                ],
              ),
              const SizedBox(width: 4),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(96),
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: TextField(
                    controller: _searchCtrl,
                    autofillHints: const [],
                    autocorrect: false,
                    style: TextStyle(color: ModernTheme.text(context)),
                    onChanged: _onSearch,
                    decoration: InputDecoration(
                      hintText: 'Tìm người chơi theo tên…',
                      prefixIcon: _searching
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(width: 18, height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2)))
                          : const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _query.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              onPressed: () { _searchCtrl.clear(); _onSearch(''); })
                          : null,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none),
                      filled: true,
                      fillColor: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.grey.shade100,
                    ),
                  ),
                ),
                SizedBox(
                  height: 36,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    scrollDirection: Axis.horizontal,
                    itemCount: _ranks.length,
                    itemBuilder: (_, i) {
                      final r = _ranks[i];
                      final sel = _rankFilter == r;
                      final rs = r != 'All' ? ModernTheme.rankStyle(r) : null;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: AppChip(
                          label: rs != null ? '${rs.icon} $r' : 'Tất cả',
                          selected: sel,
                          selectedColor: rs?.color ?? ModernTheme.accentGreen,
                          onTap: () => setState(() => _rankFilter = r),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 6),
              ]),
            ),
          ),
        ],
        body: _loading
            ? const SkeletonList(count: 8, builder: SkeletonFriendTile.new)
            : list.isEmpty
                ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.person_search_rounded, size: 64, color: Colors.grey.shade300),
                    const SizedBox(height: 14),
                    Text(_query.isNotEmpty
                            ? 'Không tìm thấy người chơi nào cho "$_query"'
                            : 'Chưa có người chơi nào.',
                        style: const TextStyle(color: Colors.grey, fontSize: 15)),
                  ]))
                : RefreshIndicator(
                    onRefresh: _loadAll,
                    color: ModernTheme.accentGreen,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: list.length + 1,
                      itemBuilder: (ctx, i) {
                        if (i == list.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 8, bottom: 20),
                            child: Center(child: Text('${list.length} người chơi',
                                style: TextStyle(color: Colors.grey.shade400, fontSize: 12))),
                          );
                        }
                        final p = list[i];
                        final isFriend = fp.isFriend(p.id);
                        final pending = fp.hasPendingRequest(p.id);
                        final rs = ModernTheme.rankStyle(p.rankTitle);
                        return staggerItem(_PlayerTile(
                          player: p,
                          isFriend: isFriend,
                          isPending: pending,
                          rankStyle: rs,
                          sortBy: _sortBy,
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(
                              builder: (_) => PlayerProfileScreen(playerId: p.id))),
                          onAddFriend: myId.isEmpty ? null : () async {
                            HapticFeedback.lightImpact();
                            final ok = await fp.sendRequest(myId, p.id);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                                content: Text(ok ? '✅ Đã gửi lời mời kết bạn đến ${p.displayName}!'
                                    : 'Đã là bạn hoặc đang chờ xử lý.'),
                                behavior: SnackBarBehavior.floating,
                              ));
                            }
                          },
                        ), i);
                      },
                    ),
                  ),
      ),
    );
  }

  PopupMenuItem<_SortBy> _sortItem(_SortBy val, String label, IconData icon, _SortBy current) =>
      PopupMenuItem(
        value: val,
        child: Row(children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(
              color: current == val
                  ? ModernTheme.accentGreen.withValues(alpha: 0.12)
                  : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16,
                color: current == val ? ModernTheme.accentGreen : Colors.grey),
          ),
          const SizedBox(width: 10),
          Text(label, style: TextStyle(
              fontWeight: current == val ? FontWeight.w700 : FontWeight.normal,
              color: current == val ? ModernTheme.accentGreen : null)),
          if (current == val) ...[
            const Spacer(),
            const Icon(Icons.check_rounded, size: 16, color: ModernTheme.accentGreen),
          ],
        ]),
      );
}

class _PlayerTile extends StatelessWidget {
  final AppUser player;
  final bool isFriend, isPending;
  final RankStyle rankStyle;
  final _SortBy sortBy;
  final VoidCallback onTap;
  final VoidCallback? onAddFriend;

  const _PlayerTile({
    required this.player, required this.isFriend, required this.isPending,
    required this.rankStyle, required this.sortBy,
    required this.onTap, this.onAddFriend,
  });

  String get _sortStat {
    switch (sortBy) {
      case _SortBy.wins:    return '${player.wins} trận thắng';
      case _SortBy.matches: return '${player.matchesPlayed} trận đấu';
      case _SortBy.name:    return '${player.eloRating} ELO';
      default:              return '${player.wins}W · ${player.matchesPlayed}M';
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              // Avatar with friend badge
              Stack(clipBehavior: Clip.none, children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: isFriend
                        ? Border.all(color: ModernTheme.accentGreen, width: 2)
                        : null,
                  ),
                  child: CircleAvatar(
                    radius: 26,
                    backgroundImage: player.photoUrl != null
                        ? NetworkImage(player.photoUrl!) : null,
                    backgroundColor: rankStyle.color.withValues(alpha: 0.15),
                    child: player.photoUrl == null
                        ? Text(player.displayName.isNotEmpty
                                ? player.displayName[0].toUpperCase() : '?',
                            style: TextStyle(color: rankStyle.color,
                                fontWeight: FontWeight.w800, fontSize: 16))
                        : null,
                  ),
                ),
                if (isFriend)
                  Positioned(right: -2, bottom: -2,
                    child: Container(
                      width: 16, height: 16,
                      decoration: BoxDecoration(
                        color: ModernTheme.accentGreen,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: const Icon(Icons.check_rounded, color: Colors.white, size: 9),
                    )),
              ]),
              const SizedBox(width: 14),
              // Info
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(player.displayName,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14,
                        color: ModernTheme.text(context))),
                const SizedBox(height: 3),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: rankStyle.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text('${rankStyle.icon} ${player.rankTitle}',
                        style: TextStyle(fontSize: 10, color: rankStyle.color,
                            fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 8),
                  Text(_sortStat,
                      style: TextStyle(color: ModernTheme.textGray(context), fontSize: 11)),
                ]),
              ])),
              // ELO pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  gradient: rankStyle.gradient,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('${player.eloRating}',
                    style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.w800, fontSize: 13)),
              ),
              const SizedBox(width: 8),
              // Friend button
              if (!isFriend && onAddFriend != null)
                isPending
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                        ),
                        child: const Text('Đang chờ',
                            style: TextStyle(color: Colors.orange, fontSize: 10,
                                fontWeight: FontWeight.w700)))
                    : GestureDetector(
                        onTap: onAddFriend,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: ModernTheme.accentGreen.withValues(alpha: 0.3)),
                          ),
                          child: const Icon(Icons.person_add_alt_1_rounded,
                              color: ModernTheme.accentGreen, size: 16),
                        ),
                      ),
            ]),
          ),
        ),
      );
}
