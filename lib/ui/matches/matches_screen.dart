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
import '../widgets/app_button.dart';
import 'match_chat_screen.dart';
import 'match_filter_sheet.dart';
import 'match_invite_screen.dart';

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
    var list = context.read<MatchProvider>().openMatches;
    if (_filter.status != 'all') {
      list = list.where((m) => m.status == _filter.status).toList();
    }
    if (_filter.courtId != null) {
      list = list.where((m) => m.courtId == _filter.courtId).toList();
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
    if (matches.isEmpty) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.sports_tennis, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          const Text('No open matches right now.',
              style: TextStyle(color: Colors.grey, fontSize: 16)),
          const SizedBox(height: 4),
          const Text('Tap + to create one!',
              style: TextStyle(color: Colors.grey)),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: () => context.read<MatchProvider>().loadOpenMatches(),
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: matches.length,
        itemBuilder: (_, i) =>
            _MatchCard(match: matches[i], showMyActions: false),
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
              : null,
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
                          child: Text(match.status.toUpperCase(),
                              style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: 0.5)),
                        ),
                        const Spacer(),
                        _PlayerAvatarStack(
                          playerIds: match.playerIds,
                          totalSlots: 4,
                          statusColor: statusColor,
                        ),
                        const SizedBox(width: 6),
                        Text('${match.playerCount}/4',
                            style: const TextStyle(
                                color: Colors.grey, fontSize: 12)),
                      ]),
                      const SizedBox(height: 10),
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

    if (!alreadyJoined && uid != null && uid != match.hostId && match.isOpen) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: () async {
            HapticFeedback.mediumImpact();
            final ok =
                await context.read<MatchProvider>().joinMatch(match.id, uid);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok
                      ? '🎉 Joined match!'
                      : 'Could not join — already full.')));
              if (ok) context.read<MatchProvider>().loadMyMatches(uid);
            }
          },
          style: ElevatedButton.styleFrom(minimumSize: const Size(0, 38)),
          child: const Text('Join Match',
              style: TextStyle(fontWeight: FontWeight.bold)),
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
                      if (context.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content:
                                Text(ok ? 'Left match.' : 'Could not leave.')));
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
                      if (context.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(ok
                                ? 'Match cancelled.'
                                : 'Failed to cancel.')));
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
  Map<String, String?> _avatars = {};
  final Set<String> _teamA = {};
  final Set<String> _teamB = {};
  bool _isTeamMode = false;

  @override
  void initState() {
    super.initState();
    _loadNames();
    _isTeamMode = widget.match.playerCount == 4;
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
          _avatars = avatars;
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
      if (ok && uid.isNotEmpty)
        context.read<MatchProvider>().loadMyMatches(uid);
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

class _CreateMatchSheet extends StatelessWidget {
  final String userId;
  const _CreateMatchSheet({required this.userId});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Create New Match',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 20),
          const TextField(decoration: InputDecoration(labelText: 'Match Time')),
          const SizedBox(height: 20),
          ElevatedButton(onPressed: () {}, child: const Text('Create')),
        ],
      ),
    );
  }
}
