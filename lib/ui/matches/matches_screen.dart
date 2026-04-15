import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/match_provider.dart';
import '../../logic/court_provider.dart';
import '../../data/models/match_model.dart';
import 'match_result_detail_screen.dart';
import '../widgets/skeleton_loader.dart';
import '../match/social_match_screen.dart';
import 'match_chat_screen.dart';
import 'match_filter_sheet.dart';
import 'match_invite_screen.dart';
import '../widgets/nearby_discovery_section.dart';
import 'widgets/match_preview_card.dart';
import 'widgets/match_cover_picker.dart';

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});
  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  MatchFilter _filter = const MatchFilter();

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    Future.microtask(() {
      if (!mounted) return;
      context.read<MatchProvider>().loadOpenMatches();
      context.read<CourtProvider>().loadCourts();
      context.read<MatchProvider>().initLocation();
      final uid = context.read<AuthProvider>().user?.id;
      if (uid != null) context.read<MatchProvider>().loadMyMatches(uid);
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  List<MatchModel> get _filteredOpen {
    var list = context.watch<MatchProvider>().openMatches; // Changed to watch for reactivity
    
    // ── Apply Filters ──────────────────────────────────────────
    if (_filter.status != 'all') {
      list = list.where((m) => m.status == _filter.status).toList();
    }
    if (_filter.courtId != null) {
      list = list.where((m) => m.courtId == _filter.courtId).toList();
    }
    if (_filter.skillLevel != null && _filter.skillLevel != 'all') {
      list = list.where((m) => (m.skillLevel ?? 'Open') == _filter.skillLevel).toList();
    }
    if (_filter.matchType != null && _filter.matchType != 'all') {
      list = list.where((m) => (m.matchType ?? 'Giao lưu') == _filter.matchType).toList();
    }
    if (_filter.dateFrom != null) {
      list = list
          .where((m) =>
              m.matchTime != null && m.matchTime!.isAfter(_filter.dateFrom!))
          .toList();
    }
    if (_filter.dateTo != null) {
      list = list
          .where((m) =>
              m.matchTime != null &&
              m.matchTime!
                  .isBefore(_filter.dateTo!.add(const Duration(days: 1))))
          .toList();
    }

    // ── Sorting Logic ──────────────────────────────────────────
    // 1. match còn chỗ (isFull == false) first
    // 2. gần đầy (playerCount descending)
    // 3. mới nhất (createdAt descending)
    list.sort((a, b) {
      // Rule 1: Slots available first
      if (a.isFull != b.isFull) {
        return a.isFull ? 1 : -1;
      }
      // Rule 2: Near full first (higher playerCount)
      if (a.playerCount != b.playerCount) {
        return b.playerCount.compareTo(a.playerCount);
      }
      // Rule 3: Newest first
      return b.createdAt.compareTo(a.createdAt);
    });

    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Matches',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        bottom: TabBar(
          controller: _tab,
          labelColor: ModernTheme.accentGreen,
          unselectedLabelColor: ModernTheme.textPremiumGray,
          indicatorColor: ModernTheme.accentGreen,
          tabs: const [Tab(text: 'Open'), Tab(text: 'My Matches')],
        ),
        actions: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: const Icon(Icons.filter_list),
                tooltip: 'Filter',
                onPressed: () async {
                  final result = await showModalBottomSheet<MatchFilter>(
                    context: context,
                    isScrollControlled: true,
                    shape: const RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.vertical(top: Radius.circular(24))),
                    builder: (_) => MatchFilterSheet(current: _filter),
                  );
                  if (result != null && mounted) {
                    setState(() => _filter = result);
                  }
                },
              ),
              if (_filter.isActive)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                        color: Colors.red, shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
          if (context.read<AuthProvider>().user?.role != 'player')
            IconButton(
              icon: const Icon(Icons.add_circle_outline,
                  color: ModernTheme.accentGreen),
              tooltip: 'Create Match',
              onPressed: () {
                final uid = context.read<AuthProvider>().user?.id;
                if (uid == null) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Sign in to create a match.')));
                  return;
                }
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  shape: const RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.vertical(top: Radius.circular(24))),
                  builder: (_) => _CreateMatchSheet(userId: uid),
                );
              },
            ),
        ],
      ),
      body: Consumer<MatchProvider>(
        builder: (ctx, provider, _) => TabBarView(
          controller: _tab,
          children: [
            _OpenTab(matches: _filteredOpen, loading: provider.isLoading),
            _MyTab(matches: provider.myMatches),
          ],
        ),
      ),
    );
  }
}

class _OpenTab extends StatelessWidget {
  final List<MatchModel> matches;
  final bool loading;
  const _OpenTab({required this.matches, required this.loading});

  @override
  Widget build(BuildContext context) {
    if (loading && matches.isEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: 5,
        itemBuilder: (_, __) => Container(
          margin: const EdgeInsets.only(bottom: 12),
          height: 130,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
          ),
          child: const SkeletonBox(height: 130, borderRadius: 14),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {
        await context.read<MatchProvider>().loadOpenMatches();
        await context.read<MatchProvider>().initLocation();
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const SliverPadding(
            padding: EdgeInsets.only(top: 14),
            sliver: SliverToBoxAdapter(
              child: NearbyDiscoverySection(),
            ),
          ),
          if (matches.isEmpty) 
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: Text('No matches found in radius.')),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, i) => _MatchCard(match: matches[i], showMyActions: false),
                  childCount: matches.length,
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 100)), // Bottom padding for FAB
        ],
      ),
    );
  }
}

class _MyTab extends StatelessWidget {
  final List<MatchModel> matches;
  const _MyTab({required this.matches});

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthProvider>().user?.id;
    if (matches.isEmpty) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.history, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          const Text('No matches yet.',
              style: TextStyle(color: Colors.grey, fontSize: 16)),
          const Text('Join or create a match!',
              style: TextStyle(color: Colors.grey)),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {
        if (uid != null) await context.read<MatchProvider>().loadMyMatches(uid);
      },
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: matches.length,
        itemBuilder: (_, i) =>
            _MatchCard(match: matches[i], showMyActions: true),
      ),
    );
  }
}

class _MatchCard extends StatelessWidget {
  final MatchModel match;
  final bool showMyActions;
  const _MatchCard({required this.match, required this.showMyActions});

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthProvider>().user?.id;
    final alreadyJoined = match.playerIds.contains(uid);
    final isHost = uid == match.hostId;
    return MatchPreviewCard(
      match: match,
      currentPosition: context.read<MatchProvider>().currentPosition,
      onTap: match.status == 'completed'
          ? () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => MatchResultDetailScreen(match: match)),
            )
          : () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => SocialMatchScreen(matchId: match.id)),
            ),
      footer: _buildActions(context, uid, alreadyJoined, isHost),
    );
    final fmt = DateFormat('EEE, d MMM · h:mm a');
    final statusColor = _statusColor(match.status);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: ModernTheme.surface(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: ModernTheme.cardShadow,
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.05)
              : const Color(0xFFEDF0F4),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: match.status == 'completed'
              ? () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => MatchResultDetailScreen(match: match)))
              : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => SocialMatchScreen(matchId: match.id))),
          child: IntrinsicHeight(
            child: Row(children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: statusColor,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                statusColor.withValues(alpha: 0.9),
                                statusColor.withValues(alpha: 0.7)
                              ],
                            ),
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                  color: statusColor.withValues(alpha: 0.3),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2))
                            ],
                          ),
                          child: Text(
                              match.isFull && match.status == 'open'
                                  ? 'FULL'
                                  : match.status.toUpperCase(),
                              style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.5)),
                        ),
                        const Spacer(),
                        _PlayerAvatarStack(
                          playerIds: match.playerIds,
                          totalSlots: match.capacity,
                          statusColor: statusColor,
                        ),
                        const SizedBox(width: 6),
                        Text('${match.playerCount}/${match.capacity}',
                            style: TextStyle(
                                color: match.isFull ? Colors.orange : Colors.grey,
                                fontWeight: match.isFull ? FontWeight.bold : FontWeight.normal,
                                fontSize: 12)),
                      ]),
                      const SizedBox(height: 10),

                      // ── Title with Fallback ────────────────────────────────
                      Text(
                          match.title?.isNotEmpty == true
                              ? match.title!
                              : (match.courtName != null
                                  ? 'Kèo tại ${match.courtName}'
                                  : 'Phòng game #${match.id.substring(0, 5)}'),
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: ModernTheme.textPremiumDark,
                              height: 1.2)),
                      const SizedBox(height: 8),

                      // ── Badges with Fallback ────────────────────────────────
                      Row(children: [
                        _MiniBadge(
                            label: match.matchType?.isNotEmpty == true
                                ? match.matchType!
                                : 'Giao lưu',
                            color: Colors.blue),
                        const SizedBox(width: 8),
                        _MiniBadge(
                            label: match.skillLevel?.isNotEmpty == true
                                ? match.skillLevel!
                                : 'Open',
                            color: Colors.orange),
                      ]),
                      const SizedBox(height: 12),

                      Row(children: [
                        const Icon(Icons.person,
                            size: 13, color: ModernTheme.accentGreen),
                        const SizedBox(width: 5),
                        Expanded(
                            child: Text('Host: ${match.hostName ?? "Unknown"}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13))),
                        if (isHost)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('YOU HOST',
                                style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: ModernTheme.accentGreen)),
                          ),
                      ]),
                      if (match.matchTime != null) ...[
                        const SizedBox(height: 4),
                        Row(children: [
                          const Icon(Icons.schedule,
                              size: 13, color: Colors.grey),
                          const SizedBox(width: 5),
                          Text(fmt.format(match.matchTime!),
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 12)),
                        ]),
                      ],
                      if (match.courtName != null) ...[
                        const SizedBox(height: 4),
                        Row(children: [
                          const Icon(Icons.location_on,
                              size: 13, color: Colors.grey),
                          const SizedBox(width: 5),
                          Expanded(
                              child: Text(match.courtName!,
                                  style: const TextStyle(
                                      color: Colors.grey, fontSize: 12),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis)),
                        ]),
                      ],
                      if (match.matchTime != null &&
                          match.status != 'completed') ...[
                        const SizedBox(height: 6),
                        _CountdownChip(
                          countdown: _countdown(match.matchTime),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _buildActions(context, uid, alreadyJoined, isHost),
                    ],
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildActions(
      BuildContext context, String? uid, bool alreadyJoined, bool isHost) {
    if (match.status == 'completed') {
      return TextButton.icon(
        onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => MatchResultDetailScreen(match: match))),
        icon: const Icon(Icons.emoji_events_outlined, size: 15),
        label: const Text('View Results', style: TextStyle(fontSize: 12)),
        style: TextButton.styleFrom(foregroundColor: Colors.blue),
      );
    }

    final auth = context.read<AuthProvider>();
    final matchProvider = context.read<MatchProvider>();
    final (canJoin, reason) = matchProvider.canJoinMatch(
      match,
      playerElo: auth.user?.eloRating,
      userId: uid,
    );

    if (!alreadyJoined && uid != null && uid != match.hostId) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: !canJoin
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => SocialMatchScreen(matchId: match.id)),
                  );
                },
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 38),
            backgroundColor: !canJoin ? Colors.grey.shade400 : null,
          ),
          child: Text(
            canJoin ? 'Join Match' : reason,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      );
    }


    if (alreadyJoined || isHost) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.check_circle,
                color: ModernTheme.accentGreen, size: 16),
            const SizedBox(width: 6),
            Text(isHost ? "You're hosting" : "You're in",
                style: const TextStyle(
                    color: ModernTheme.accentGreen,
                    fontWeight: FontWeight.bold,
                    fontSize: 12)),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => MatchChatScreen(
                          matchId: match.id,
                          matchTitle: match.courtName ?? 'Match Chat'))),
              icon: const Icon(Icons.chat_bubble_outline, size: 13),
              label: const Text('Chat', style: TextStyle(fontSize: 11)),
              style: OutlinedButton.styleFrom(
                  foregroundColor: ModernTheme.accentGreen,
                  side: const BorderSide(color: ModernTheme.accentGreen),
                  minimumSize: const Size(0, 30),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5)),
            ),
            const SizedBox(width: 6),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => MatchInviteScreen(
                          matchId: match.id,
                          matchTitle: match.courtName ?? 'Match'))),
              icon: const Icon(Icons.person_add_outlined, size: 13),
              label: const Text('Invite', style: TextStyle(fontSize: 11)),
              style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.blue,
                  side: const BorderSide(color: Colors.blue),
                  minimumSize: const Size(0, 30),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5)),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            if (match.status == 'full')
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showReportSheet(context),
                  icon: const Icon(Icons.sports_score, size: 13),
                  label: const Text('Report Score',
                      style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.blue,
                      side: const BorderSide(color: Colors.blue),
                      minimumSize: const Size(0, 30)),
                ),
              ),
            if (!isHost && uid != null)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                                title: const Text('Leave Match'),
                                content: const Text(
                                    'Are you sure you want to leave this match?'),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(d, false),
                                      child: const Text('No')),
                                  ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.orange),
                                      onPressed: () => Navigator.pop(d, true),
                                      child: const Text('Leave',
                                          style:
                                              TextStyle(color: Colors.white)))
                                ]));
                    if (confirm == true && context.mounted) {
                      final ok = await context
                          .read<MatchProvider>()
                          .leaveMatch(match.id, uid);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content:
                                Text(ok ? 'Left match.' : 'Could not leave.')));
                      }
                    }
                  },
                  icon: const Icon(Icons.exit_to_app, size: 13),
                  label: const Text('Leave', style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orange,
                      side: const BorderSide(color: Colors.orange),
                      minimumSize: const Size(0, 30)),
                ),
              ),
            if (isHost && uid != null && match.status != 'completed')
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                                title: const Text('Cancel Match'),
                                content: const Text(
                                    'Cancel this match? All joined players will be notified.'),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(d, false),
                                      child: const Text('No')),
                                  ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red),
                                      onPressed: () => Navigator.pop(d, true),
                                      child: const Text('Cancel',
                                          style:
                                              TextStyle(color: Colors.white)))
                                ]));
                    if (confirm == true && context.mounted) {
                      final ok = await context
                          .read<MatchProvider>()
                          .cancelMatch(match.id, uid);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(ok
                                ? 'Match cancelled.'
                                : 'Failed to cancel.')));
                      }
                    }
                  },
                  icon: const Icon(Icons.cancel_outlined, size: 13),
                  label: const Text('Cancel Match',
                      style: TextStyle(fontSize: 11)),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                      minimumSize: const Size(0, 30)),
                ),
              ),
          ]),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'open':
        return ModernTheme.accentGreen;
      case 'full':
        return Colors.orange;
      case 'completed':
        return Colors.blue;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  void _showReportSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ReportResultSheet(match: match),
    );
  }

  Duration _countdown(DateTime? matchTime) {
    if (matchTime == null) return Duration.zero;
    final now = DateTime.now();
    return matchTime.isBefore(now) ? Duration.zero : matchTime.difference(now);
  }
}

class _MiniBadge extends StatelessWidget {

  final String label;
  final Color color;
  const _MiniBadge({required this.label, required this.color});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Text(label,
            style: TextStyle(
                color: color, fontSize: 9, fontWeight: FontWeight.bold)),
      );
}



class _PlayerAvatarStack extends StatelessWidget {
  final List<String> playerIds;
  final int totalSlots;
  final Color statusColor;
  const _PlayerAvatarStack({
    required this.playerIds,
    required this.totalSlots,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    final avatars = <Widget>[];
    final maxShow = (totalSlots.clamp(1, 4));

    for (int i = 0; i < playerIds.length && i < maxShow; i++) {
      avatars.add(
        Container(
          margin: EdgeInsets.only(left: i * 6),
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: ClipOval(
            child: CircleAvatar(
              radius: 13,
              backgroundColor: statusColor.withValues(alpha: 0.1),
              backgroundImage: null,
              child: Icon(Icons.person, size: 16, color: statusColor),
            ),
          ),
        ),
      );
    }

    if (playerIds.length > maxShow) {
      avatars.add(
        Positioned(
          left: maxShow * 6.0,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              shape: BoxShape.circle,
            ),
            child: Text(
              '+${playerIds.length - maxShow}',
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      );
    }

    return Stack(children: avatars);
  }
}

class _CountdownChip extends StatelessWidget {
  final Duration countdown;
  const _CountdownChip({required this.countdown});

  @override
  Widget build(BuildContext context) {
    final days = countdown.inDays;
    final hours = countdown.inHours.remainder(24);
    final mins = countdown.inMinutes.remainder(60);
    String label;
    if (days > 0) {
      label = '$days d ${hours}h';
    } else if (hours > 0) {
      label = '$hours h ${mins}m';
    } else {
      label = '${countdown.inMinutes}m';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: ModernTheme.accentGreen.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ModernTheme.accentGreen.withValues(alpha: 0.3)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.timer, size: 12, color: ModernTheme.accentGreen),
        const SizedBox(width: 4),
        Text(label,
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: ModernTheme.accentGreen)),
      ]),
    );
  }
}

class _ReportResultSheet extends StatefulWidget {
  final MatchModel match;
  const _ReportResultSheet({required this.match});

  @override
  State<_ReportResultSheet> createState() => _ReportResultSheetState();
}

class _ReportResultSheetState extends State<_ReportResultSheet> {
  int _scoreA = 11;
  int _scoreB = 0;
  String? _winnerId;
  String? _loserId;
  bool _loading = false;
  Map<String, String> _names = {};

  @override
  void initState() {
    super.initState();
    _loadNames();
  }

  Future<void> _loadNames() async {
    if (widget.match.playerIds.isEmpty) return;
    try {
      final data = await Supabase.instance.client
          .from('profiles')
          .select('id, display_name, avatar_url')
          .inFilter('id', widget.match.playerIds);
      final names = <String, String>{};
      final avatars = <String, String?>{};
      for (final r in (data as List)) {
        final id = r['id'] as String;
        names[id] = r['display_name'] as String? ?? 'Player';
        avatars[id] = r['avatar_url'] as String?;
      }
      if (mounted) {
        setState(() {
          _names = names;
        });
      }
    } catch (e) {
      debugPrint('loadNames: $e');
    }
  }

  String _name(String id) => _names[id] ?? 'Player ${id.substring(0, 6)}';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Report Match Score',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: ModernTheme.textPremiumDark)),
              const SizedBox(height: 4),
              const Text('Enter score. ELO will be updated automatically.',
                  style: TextStyle(color: Colors.grey, fontSize: 13)),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                    child: _ScoreInput(
                  label: 'Team A',
                  value: _scoreA,
                  onChanged: (v) => setState(() => _scoreA = v),
                )),
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: Text('vs',
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                            color: Colors.grey))),
                Expanded(
                    child: _ScoreInput(
                  label: 'Team B',
                  value: _scoreB,
                  onChanged: (v) => setState(() => _scoreB = v),
                )),
              ]),
              const SizedBox(height: 18),
              DropdownButtonFormField<String>(
                value: _winnerId,
                hint: const Text('Select winner'),
                decoration: InputDecoration(
                  labelText: '🏆 Winner',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.emoji_events_outlined,
                      color: Color(0xFFFFD700)),
                ),
                items: widget.match.playerIds
                    .map((id) =>
                        DropdownMenuItem(value: id, child: Text(_name(id))))
                    .toList(),
                onChanged: (v) => setState(() {
                  _winnerId = v;
                  if (_loserId == v) _loserId = null;
                }),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('SUBMIT RESULT',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, letterSpacing: 1)),
              ),
            ]),
      ),
    );
  }

  Future<void> _submit() async {
    if (_winnerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a winner.')));
      return;
    }
    setState(() => _loading = true);

    final uid = context.read<AuthProvider>().user?.id ?? '';
    final ok = await context.read<MatchProvider>().reportResult(
          matchId: widget.match.id,
          reporterId: uid,
          teamAScore: [_scoreA],
          teamBScore: [_scoreB],
          setsPlayed: 1,
          winnerId: _winnerId,
          loserId: _loserId,
        );
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              ok ? '🏆 Result submitted! ELO updated.' : 'Failed to submit.')));
      if (ok && uid.isNotEmpty) {
        context.read<MatchProvider>().loadMyMatches(uid);
      }
    }
    setState(() => _loading = false);
  }
}

class _ScoreInput extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  const _ScoreInput({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text(label,
          style: const TextStyle(
              fontWeight: FontWeight.bold, color: ModernTheme.textPremiumDark)),
      const SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value > 0 ? () => onChanged(value - 1) : null,
          color: ModernTheme.accentGreen,
        ),
        Text('$value',
            style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          onPressed: () => onChanged(value + 1),
          color: ModernTheme.accentGreen,
        ),
      ]),
    ]);
  }
}

class _CreateMatchSheet extends StatefulWidget {
  final String userId;
  const _CreateMatchSheet({required this.userId});

  @override
  State<_CreateMatchSheet> createState() => _CreateMatchSheetState();
}

class _CreateMatchSheetState extends State<_CreateMatchSheet> {
  DateTime _matchTime = DateTime.now().add(const Duration(hours: 1));
  String? _selectedCourtId;
  String? _imageUrl;
  bool _creating = false;
  bool _uploadingImage = false;
  List<Map<String, dynamic>> _courts = [];
  bool _loadingCourts = true;

  @override
  void initState() {
    super.initState();
    _loadCourts();
  }

  Future<void> _loadCourts() async {
    try {
      final data = await Supabase.instance.client
          .from('courts')
          .select('id, name, city')
          .order('name')
          .limit(30);
      if (mounted) {
        setState(() {
          _courts = List<Map<String, dynamic>>.from(data);
          _loadingCourts = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadingCourts = false);
    }
  }

  Future<void> _pickTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _matchTime,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_matchTime),
    );
    if (time == null || !mounted) return;
    setState(() {
      _matchTime = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _create() async {
    if (_selectedCourtId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Vui lòng chọn sân trước khi tạo kèo'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.orange,
      ));
      return;
    }
    setState(() => _creating = true);
    final ok = await context.read<MatchProvider>().createMatch(
      hostId: widget.userId,
      courtId: _selectedCourtId,
      matchTime: _matchTime,
      title: 'Kèo giao lưu', // Default for simplified player creating if allowed
      matchType: 'Giao lưu',
      skillLevel: 'Nghiệp dư',
      imageUrl: _imageUrl,
      capacity: 4,
    );

    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(ok ? '✅ Tạo kèo thành công!' : '❌ Không tạo được kèo'),
      behavior: SnackBarBehavior.floating,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24,
          MediaQuery.of(context).viewInsets.bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            const Expanded(
              child: Text('Tạo kèo đấu',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context),
            ),
          ]),
          const SizedBox(height: 16),

          // Chọn sân
          _loadingCourts
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
              : DropdownButtonFormField<String>(
                  value: _selectedCourtId,
                  decoration: InputDecoration(
                    labelText: 'Chọn sân *',
                    prefixIcon: const Icon(Icons.sports_tennis_outlined),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  items: [
                    ..._courts.map((c) => DropdownMenuItem(
                          value: c['id'] as String,
                          child: Text(
                            '${c['name']}${c['city'] != null ? ' · ${c['city']}' : ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                  ],
                  onChanged: (v) => setState(() {
                    _selectedCourtId = v;
                  }),
                ),
          const SizedBox(height: 12),

          // Chọn giờ
          InkWell(
            onTap: _pickTime,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Thời gian',
                prefixIcon: const Icon(Icons.access_time_rounded),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                '${_matchTime.day}/${_matchTime.month}/${_matchTime.year}  '
                '${_matchTime.hour.toString().padLeft(2, '0')}:${_matchTime.minute.toString().padLeft(2, '0')}',
                style: const TextStyle(fontSize: 15),
              ),
            ),
          ),
          const SizedBox(height: 20),

          MatchCoverPicker(
            imageUrl: _imageUrl,
            onChanged: (url) => setState(() => _imageUrl = url),
            onUploadingChanged: (value) => setState(() => _uploadingImage = value),
          ),
          const SizedBox(height: 16),

          ElevatedButton(
            onPressed: (_creating || _uploadingImage) ? null : _create,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: _creating
                ? const SizedBox(
                    height: 20, width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('Tạo kèo',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
