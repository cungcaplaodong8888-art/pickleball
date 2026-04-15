import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import '../../core/services/app_sound_service.dart';
import '../widgets/smooth_interactions.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/match_provider.dart';
import '../../logic/court_provider.dart';
import '../../data/models/match_model.dart';
import '../matches/match_result_detail_screen.dart';
import '../widgets/skeleton_loader.dart';
import '../widgets/app_button.dart';
import '../matches/match_chat_screen.dart';
import '../matches/match_invite_screen.dart';
import '../matches/widgets/match_preview_card.dart';
import '../matches/widgets/match_cover_picker.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

// Simple filter model — replaces missing MatchFilterSheet
class MatchFilter {
  final String status;
  final String? courtId;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  const MatchFilter({this.status = 'all', this.courtId, this.dateFrom, this.dateTo});
  bool get isActive => status != 'all' || courtId != null || dateFrom != null || dateTo != null;
}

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
    if (_filter.status != 'all') list = list.where((m) => m.status == _filter.status).toList();
    if (_filter.courtId != null) list = list.where((m) => m.courtId == _filter.courtId).toList();
    if (_filter.dateFrom != null) {
      list = list.where((m) => m.matchTime != null && m.matchTime!.isAfter(_filter.dateFrom!)).toList();
    }
    if (_filter.dateTo != null) {
      list = list.where((m) => m.matchTime != null && m.matchTime!.isBefore(_filter.dateTo!.add(const Duration(days: 1)))).toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.tabMatches,
            style: const TextStyle(fontWeight: FontWeight.bold, color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        bottom: TabBar(
          controller: _tab,
          labelColor: ModernTheme.accentGreen,
          unselectedLabelColor: ModernTheme.textPremiumGray,
          indicatorColor: ModernTheme.accentGreen,
          tabs: [Tab(text: AppLocalizations.of(context)!.openMatches), Tab(text: AppLocalizations.of(context)!.myMatches)],
        ),
        actions: [
          // Filter button with badge
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: const Icon(Icons.filter_list),
                tooltip: 'Filter',
                onPressed: () async {
                  final result = await showDialog<String>(
                    context: context,
                    builder: (ctx) => SimpleDialog(
                      title: const Text('Lọc theo trạng thái'),
                      children: ['all', 'open', 'full', 'completed', 'cancelled']
                          .map((s) => SimpleDialogOption(
                                onPressed: () => Navigator.pop(ctx, s),
                                child: Text(s == 'all' ? 'Tất cả' : s),
                              ))
                          .toList(),
                    ),
                  );
                  if (result != null && mounted) {
                    setState(() => _filter = MatchFilter(status: result));
                  }
                },
              ),
              if (_filter.isActive)
                Positioned(
                  right: 8, top: 8,
                  child: Container(
                    width: 8, height: 8,
                    decoration: const BoxDecoration(
                        color: Colors.red, shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
          // Create button
          IconButton(
            icon: const Icon(Icons.add_circle_outline, color: ModernTheme.accentGreen),
            tooltip: 'Create Match',
            onPressed: () {
              final uid = context.read<AuthProvider>().user?.id;
              if (uid == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Sign in to create a match.')));
                return;
              }
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                builder: (_) => CreateMatchSheet(userId: uid),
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

// ─── Open Tab ────────────────────────────────────────────────────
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
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.sports_tennis, size: 64, color: Colors.grey.shade300),
        const SizedBox(height: 12),
        Text(AppLocalizations.of(context)!.noOpenMatches, style: const TextStyle(color: Colors.grey, fontSize: 16)),
        const SizedBox(height: 4),
        Text(AppLocalizations.of(context)!.tapToCreate, style: const TextStyle(color: Colors.grey)),
      ]));
    }
    return RefreshIndicator(
      onRefresh: () => context.read<MatchProvider>().loadOpenMatches(),
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: matches.length,
        itemBuilder: (_, i) => _MatchCard(
          match: matches[i],
          currentUserId: context.read<AuthProvider>().user?.id,
        ),
      ),
    );
  }
}

// ─── My Tab ──────────────────────────────────────────────────────
class _MyTab extends StatelessWidget {
  final List<MatchModel> matches;
  const _MyTab({required this.matches});

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthProvider>().user?.id;
    if (matches.isEmpty) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.history, size: 64, color: Colors.grey.shade300),
        const SizedBox(height: 12),
        Text(AppLocalizations.of(context)!.noMatchesYet, style: const TextStyle(color: Colors.grey, fontSize: 16)),
        Text(AppLocalizations.of(context)!.joinOrCreate, style: const TextStyle(color: Colors.grey)),
      ]));
    }
    return RefreshIndicator(
      onRefresh: () async {
        if (uid != null) await context.read<MatchProvider>().loadMyMatches(uid);
      },
      child: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: matches.length,
        itemBuilder: (_, i) => _MatchCard(
          match: matches[i],
          currentUserId: context.read<AuthProvider>().user?.id,
        ),
      ),
    );
  }
}

// ─── Match Card ──────────────────────────────────────────────────
class _MatchCard extends StatefulWidget {
  final MatchModel match;
  final String? currentUserId;
  const _MatchCard({required this.match, this.currentUserId});

  @override
  State<_MatchCard> createState() => _MatchCardState();
}

class _MatchCardState extends State<_MatchCard> {
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  void _subscribe() {
    final supabase = Supabase.instance.client;
    _channel = supabase.channel('matches:${widget.match.id}');
    
    _channel?.onBroadcast(
      event: 'match_resolved',
      callback: (payload) {
        if (mounted) {
          // Re-load matches to get the fresh data from DB
          context.read<MatchProvider>().loadMyMatches(widget.currentUserId ?? '');
        }
      },
    ).subscribe();
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final uid = widget.currentUserId;
    final alreadyJoined = match.playerIds.contains(uid);
    final isHost = uid == match.hostId;
    return MatchPreviewCard(
      match: match,
      currentPosition: null,
      onTap: match.isCompleted
          ? () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => MatchResultDetailScreen(match: match),
              ),
            )
          : null,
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
      child: TapScaleButton(
        scaleTo: 0.98,
        onTap: match.status == 'completed'
            ? () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => MatchResultDetailScreen(match: match)))
            : null,
        child: IntrinsicHeight(
          child: Row(children: [
            // Left status stripe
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
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Header row
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [statusColor.withValues(alpha: 0.9),
                        statusColor.withValues(alpha: 0.7)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(
                      color: statusColor.withValues(alpha: 0.3),
                      blurRadius: 6, offset: const Offset(0, 2))],
                ),
                child: Text(match.status.toUpperCase(),
                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800,
                        color: Colors.white, letterSpacing: 0.5)),
              ),
              const Spacer(),
              // Player avatar stack
              _PlayerAvatarStack(
                playerIds: match.playerIds,
                totalSlots: 4,
                statusColor: statusColor,
              ),
              const SizedBox(width: 6),
              Text('${match.playerCount}/${match.capacity}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12)),
            ]),
            const SizedBox(height: 10),

            if (match.title != null && match.title!.isNotEmpty) ...[
              Text(match.title!,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900,
                      color: ModernTheme.textPremiumDark)),
              const SizedBox(height: 6),
            ],

            if (match.matchType != null || match.skillLevel != null) ...[
              Row(children: [
                if (match.matchType != null) 
                  _MiniBadge(label: match.matchType!, color: Colors.blue),
                if (match.skillLevel != null) ...[
                  if (match.matchType != null) const SizedBox(width: 8),
                  _MiniBadge(label: match.skillLevel!, color: Colors.orange),
                ],
              ]),
              const SizedBox(height: 10),
            ],


            // Match info
            Row(children: [
              const Icon(Icons.person, size: 13, color: ModernTheme.accentGreen),
              const SizedBox(width: 5),
              Expanded(child: Text('Host: ${match.hostName ?? "Unknown"}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
              if (isHost)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('YOU HOST',
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold,
                          color: ModernTheme.accentGreen)),
                ),
            ]),
            if (match.matchTime != null) ...[
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.schedule, size: 13, color: Colors.grey),
                const SizedBox(width: 5),
                Text(fmt.format(match.matchTime!),
                    style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ]),
            ],
            if (match.courtName != null) ...[
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.location_on, size: 13, color: Colors.grey),
                const SizedBox(width: 5),
                Expanded(child: Text(match.courtName!,
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                    maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
            ],
            if (match.matchTime != null && match.status != 'completed') ...[
              const SizedBox(height: 6),
              _CountdownChip(countdown: _countdown(match.matchTime)),
            ],
            const SizedBox(height: 12),

            // Action buttons
            _buildActions(context, uid, alreadyJoined, isHost),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _buildActions(BuildContext ctx, String? uid, bool alreadyJoined, bool isHost) {
    // Completed match
    if (widget.match.isCompleted) {
      return TextButton.icon(
        onPressed: () => Navigator.push(ctx, MaterialPageRoute(
            builder: (_) => MatchResultDetailScreen(match: widget.match))),
        icon: const Icon(Icons.emoji_events_outlined, size: 15),
        label: Text(AppLocalizations.of(context)!.viewResults, style: const TextStyle(fontSize: 12)),
        style: TextButton.styleFrom(foregroundColor: Colors.blue),
      );
    }

    // Disputed match
    if (widget.match.isDisputed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.red.shade200),
        ),
        child: const Row(children: [
          Icon(Icons.warning_amber_rounded, color: Colors.red, size: 16),
          SizedBox(width: 8),
          Text('TRẬN ĐẤU ĐANG TRANH CHẤP', 
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 11)),
        ]),
      );
    }

    // Not logged in or not joined: show join button
    if (!alreadyJoined && uid != null && uid != widget.match.hostId) {
      final (canJoin, reason) = ctx.read<MatchProvider>().canJoinMatch(
        widget.match,
        playerElo: ctx.read<AuthProvider>().user?.eloRating,
        userId: uid,
      );

      return SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: !canJoin 
              ? null 
              : () async {
                  HapticFeedback.mediumImpact();
                  final ok = await ctx.read<MatchProvider>().joinMatch(widget.match.id, uid);
                  if (ok) AppSoundService.play(AppSound.matchJoined);
                  if (ctx.mounted) {
                    final msg = ok 
                        ? AppLocalizations.of(context)!.joinedMatch 
                        : (ctx.read<MatchProvider>().error ?? AppLocalizations.of(context)!.couldNotJoin);
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(msg)));
                    if (ok) ctx.read<MatchProvider>().loadMyMatches(uid);
                  }
                },
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 38),
            backgroundColor: !canJoin ? Colors.grey.shade400 : null,
          ),
          child: Text(
            canJoin ? AppLocalizations.of(context)!.joinOrCreate : reason, 
            style: const TextStyle(fontWeight: FontWeight.bold)
          ),
        ),
      );
    }


    // Already in match: show action bar
    if (alreadyJoined || isHost) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Status + chat row
        Row(children: [
          const Icon(Icons.check_circle, color: ModernTheme.accentGreen, size: 16),
          const SizedBox(width: 6),
          Text(isHost ? AppLocalizations.of(context)!.hosting : AppLocalizations.of(context)!.youreIn,
              style: TextStyle(color: ModernTheme.accentGreen,
                  fontWeight: FontWeight.bold, fontSize: 12)),
          const Spacer(),
          if (isHost && widget.match.status != 'completed') 
            IconButton(
              icon: const Icon(Icons.edit_note_rounded, color: Colors.blue, size: 22),
              onPressed: () => showModalBottomSheet(
                context: ctx,
                isScrollControlled: true,
                shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
                builder: (_) => CreateMatchSheet(userId: uid!, match: widget.match),
              ),
              tooltip: 'Edit Room',
            ),
          // Match group chat
          OutlinedButton.icon(

            onPressed: () => Navigator.push(ctx, MaterialPageRoute(
              builder: (_) => MatchChatScreen(
                matchId: widget.match.id,
                matchTitle: widget.match.courtName ?? 'Match Chat',
              ),
            )),
            icon: const Icon(Icons.chat_bubble_outline, size: 13),
            label: Text(AppLocalizations.of(context)!.chat, style: const TextStyle(fontSize: 11)),
            style: OutlinedButton.styleFrom(
              foregroundColor: ModernTheme.accentGreen,
              side: const BorderSide(color: ModernTheme.accentGreen),
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            ),
          ),
          const SizedBox(width: 6),
          // Invite friends
          OutlinedButton.icon(
            onPressed: () => Navigator.push(ctx, MaterialPageRoute(
              builder: (_) => MatchInviteScreen(
                matchId: widget.match.id,
                matchTitle: widget.match.courtName ?? 'Match',
              ),
            )),
            icon: const Icon(Icons.person_add_outlined, size: 13),
            label: Text(AppLocalizations.of(context)!.invite, style: const TextStyle(fontSize: 11)),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.blue,
              side: const BorderSide(color: Colors.blue),
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            ),
          ),
        ]),
        const SizedBox(height: 8),

        // Second row: report / leave / cancel
        Row(children: [
          // Report / Confirm / Dispute actions
          if (widget.match.status == 'full' || widget.match.isPendingConfirmation) ...[
            if (widget.match.isPendingConfirmation) ...[
              if (uid == widget.match.reportedBy)
                const Expanded(
                  child: Center(
                    child: Text('Đang chờ xác nhận...', 
                        style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic, fontSize: 12)),
                  ),
                )
              else
                ...[
                   Expanded(
                    child: ElevatedButton(
                      onPressed: () => _confirmResult(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ModernTheme.accentGreen,
                        minimumSize: const Size(0, 32),
                      ),
                      child: const Text('XÁC NHẬN', style: TextStyle(fontSize: 11, color: Colors.white)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _showDisputeDialog(ctx),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        minimumSize: const Size(0, 32),
                      ),
                      child: const Text('KHIẾU NẠI', style: TextStyle(fontSize: 11)),
                    ),
                  ),
                ]
            ] else if (widget.match.status == 'full') ...[
              if (widget.match.matchTime == null || DateTime.now().isAfter(widget.match.matchTime!.add(const Duration(minutes: 15))))
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _showReportSheet(ctx),
                    icon: const Icon(Icons.sports_score, size: 13),
                    label: Text(AppLocalizations.of(context)!.reportScore, style: const TextStyle(fontSize: 11)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.blue,
                      side: const BorderSide(color: Colors.blue),
                      minimumSize: const Size(0, 30),
                    ),
                  ),
                ),
              const SizedBox(width: 8),
            ],
          ],

          // Leave match (non-host participants)
          if (!isHost && uid != null)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: ctx,
                    builder: (d) => AlertDialog(
                      title: Text(AppLocalizations.of(context)!.leave),
                      content: Text(AppLocalizations.of(context)!.confirmLeave),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('No')),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
                          onPressed: () => Navigator.pop(d, true),
                          child: Text(AppLocalizations.of(context)!.leave, style: const TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true && ctx.mounted) {
                    final ok = await ctx.read<MatchProvider>().leaveMatch(widget.match.id, uid);
                    if (ok) AppSoundService.play(AppSound.matchLeft);
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                          content: Text(ok ? AppLocalizations.of(context)!.leftMatch : AppLocalizations.of(context)!.couldNotLeave)));
                    }
                  }
                },
                icon: const Icon(Icons.exit_to_app, size: 13),
                label: Text(AppLocalizations.of(context)!.leave, style: const TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orange,
                  side: const BorderSide(color: Colors.orange),
                  minimumSize: const Size(0, 30),
                ),
              ),
            ),

          // Cancel match (host only, not completed)
          if (isHost && uid != null && widget.match.status != 'completed')
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: ctx,
                    builder: (d) => AlertDialog(
                      title: Text(AppLocalizations.of(context)!.cancelMatch),
                      content: Text(AppLocalizations.of(context)!.cancelMatchNotify),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('No')),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                          onPressed: () => Navigator.pop(d, true),
                          child: Text(AppLocalizations.of(context)!.cancel, style: const TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true && ctx.mounted) {
                    final ok = await ctx.read<MatchProvider>().cancelMatch(widget.match.id, uid);
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                          content: Text(ok ? AppLocalizations.of(context)!.matchCancelled : AppLocalizations.of(context)!.failedToCancel)));
                    }
                  }
                },
                icon: const Icon(Icons.cancel_outlined, size: 13),
                label: Text(AppLocalizations.of(context)!.cancelMatch, style: const TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                  minimumSize: const Size(0, 30),
                ),
              ),
            ),
        ]),
      ]);
    }

    return const SizedBox.shrink();
  }

  void _showReportSheet(BuildContext ctx) {
    showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ReportResultSheet(match: widget.match),
    );
  }

  void _confirmResult(BuildContext ctx) async {
    final ok = await ctx.read<MatchProvider>().confirmMatchResult(widget.match.id, widget.currentUserId ?? '');
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
          content: Text(ok ? '✅ Đã xác nhận kết quả!' : 'Lỗi khi xác nhận.')));
    }
  }

  void _showDisputeDialog(BuildContext ctx) {
    final reasonCtrl = TextEditingController();
    showDialog(
      context: ctx,
      builder: (d) => AlertDialog(
        title: const Text('Khiếu nại kết quả'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Vui lòng nhập lý do khiếu nại (ví dụ: Team A báo sai tỉ số):', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Nhập lý do tại đây...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              if (reasonCtrl.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Vui lòng nhập lý do.')));
                return;
              }
              final ok = await ctx.read<MatchProvider>().disputeMatchResult(widget.match.id, reasonCtrl.text.trim(), widget.currentUserId ?? '');
              if (ctx.mounted) {
                Navigator.pop(d);
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                    content: Text(ok ? '⚠️ Đã gửi khiếu nại đến chủ sân.' : 'Lỗi khi gửi khiếu nại.')));
              }
            },
            child: const Text('Gửi khiếu nại', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  String _countdown(DateTime? dt) {
    if (dt == null) return '';
    final diff = dt.difference(DateTime.now());
    if (diff.isNegative) return 'Passed';
    if (diff.inDays > 0) return '${diff.inDays}d ${diff.inHours % 24}h';
    if (diff.inHours > 0) return '${diff.inHours}h ${diff.inMinutes % 60}m';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m';
    return 'Now!';
  }

  Color _statusColor(String s) {
    switch (s) {
      case 'open': return ModernTheme.accentGreen;
      case 'full': return Colors.orange;
      case 'pending_confirmation': return Colors.blueGrey;
      case 'disputed': return Colors.red;
      case 'completed': return Colors.blue;
      case 'cancelled': return Colors.red;
      default: return Colors.grey;
    }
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
        child: Text(label, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.bold)),
      );
}

class _CountdownChip extends StatelessWidget {

  final String countdown;
  const _CountdownChip({required this.countdown});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: (countdown == 'Now!') ? Colors.red.withValues(alpha: 0.1) : ModernTheme.accentGreen.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.timer_outlined, size: 12, color: (countdown == 'Now!') ? Colors.red : ModernTheme.accentGreen),
          const SizedBox(width: 4),
          Text(countdown, style: TextStyle(color: (countdown == 'Now!') ? Colors.red : ModernTheme.accentGreen,
              fontWeight: FontWeight.bold, fontSize: 11)),
        ]),
      );
}

// ─── Report Result Sheet ─────────────────────────────────────────
class _ReportResultSheet extends StatefulWidget {
  final MatchModel match;
  const _ReportResultSheet({required this.match});
  @override
  State<_ReportResultSheet> createState() => _ReportResultSheetState();
}

class _ReportResultSheetState extends State<_ReportResultSheet> {
  int _setsPlayed = 1;
  final List<int> _scoresA = [11, 0, 0];
  final List<int> _scoresB = [0, 0, 0];
  
  String? _winnerId, _loserId;
  bool _loading = false;
  Map<String, String> _names = {};
  Map<String, String?> _avatars = {};
  
  // 2v2: selected teams
  final Set<String> _teamA = {};
  final Set<String> _teamB = {};
  bool _isTeamMode = false; // true if 4 players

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
      if (mounted) setState(() { _names = names; _avatars = avatars; });
    } catch (e) {
      debugPrint('loadNames: $e');
    }
  }

  String _name(String id) => _names[id] ?? 'Player ${id.substring(0, 6)}';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 24, 24, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          const Text('Báo Cáo Tỉ Số',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold,
                  color: ModernTheme.textPremiumDark)),
          const SizedBox(height: 4),
          const Text('Vui lòng chọn số hiệp đã đấu và nhập tỉ số từng hiệp.',
              style: TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(height: 20),
          
          // Number of sets Dropdown
          DropdownButtonFormField<int>(
            value: _setsPlayed,
            decoration: InputDecoration(
              labelText: 'Số hiệp (Sets)',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            items: [1, 2, 3].map((s) => DropdownMenuItem(value: s, child: Text('$s Hiệp'))).toList(),
            onChanged: (v) => setState(() => _setsPlayed = v ?? 1),
          ),
          const SizedBox(height: 18),

          // Dynamic Score Inputs per Set
          for (int i = 0; i < _setsPlayed; i++) ...[
            Text('Hiệp ${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _ScoreInput(label: 'Đội A', value: _scoresA[i],
                  onChanged: (v) => setState(() => _scoresA[i] = v))),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 14),
                  child: Text('vs', style: TextStyle(fontWeight: FontWeight.bold,
                      fontSize: 20, color: Colors.grey))),
              Expanded(child: _ScoreInput(label: 'Đội B', value: _scoresB[i],
                  onChanged: (v) => setState(() => _scoresB[i] = v))),
            ]),
            const SizedBox(height: 16),
          ],
          const SizedBox(height: 8),

          if (_isTeamMode) ...[
            // 2v2: team assignment
            const Text('Phân chia Đội',
                style: TextStyle(fontWeight: FontWeight.bold, color: ModernTheme.textPremiumDark)),
            const SizedBox(height: 8),
            ...widget.match.playerIds.map((id) => _TeamAssignRow(
              name: _name(id), playerId: id,
              avatarUrl: _avatars[id],
              teamA: _teamA.contains(id),
              teamB: _teamB.contains(id),
              onTeamA: () => setState(() {
                _teamB.remove(id);
                if (_teamA.contains(id)) { _teamA.remove(id); } else { _teamA.add(id); }
              }),
              onTeamB: () => setState(() {
                _teamA.remove(id);
                if (_teamB.contains(id)) { _teamB.remove(id); } else { _teamB.add(id); }
              }),
            )),
            const SizedBox(height: 12),
            // Winner team selection
            const Text('Đội Chiến Thắng',
                style: TextStyle(fontWeight: FontWeight.bold, color: ModernTheme.textPremiumDark)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _WinnerBtn(
                label: 'Đội A Thắng',
                selected: _winnerId == 'team_a',
                color: ModernTheme.accentGreen,
                onTap: () => setState(() { _winnerId = 'team_a'; _loserId = 'team_b'; }),
              )),
              const SizedBox(width: 10),
              Expanded(child: _WinnerBtn(
                label: 'Đội B Thắng',
                selected: _winnerId == 'team_b',
                color: Colors.blue,
                onTap: () => setState(() { _winnerId = 'team_b'; _loserId = 'team_a'; }),
              )),
            ]),
          ] else ...[
            // 1v1: simple winner/loser
            DropdownButtonFormField<String>(
              value: _winnerId,
              hint: const Text('Chọn người chiến thắng'),
              decoration: InputDecoration(
                labelText: '🏆 Chiến thắng',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                prefixIcon: const Icon(Icons.emoji_events_outlined, color: Color(0xFFFFD700)),
              ),
              items: widget.match.playerIds.map((id) =>
                  DropdownMenuItem(value: id, child: Text(_name(id)))).toList(),
              onChanged: (v) => setState(() { _winnerId = v; if (_loserId == v) _loserId = null; }),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _loserId,
              hint: const Text('Chọn người thua'),
              decoration: InputDecoration(
                labelText: '😔 Thua cuộc',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                prefixIcon: const Icon(Icons.sentiment_dissatisfied_outlined),
              ),
              items: widget.match.playerIds.where((id) => id != _winnerId)
                  .map((id) => DropdownMenuItem(value: id, child: Text(_name(id)))).toList(),
              onChanged: (v) => setState(() => _loserId = v),
            ),
          ],
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _loading ? null : _submit,
            child: _loading
                ? const SizedBox(height: 20, width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('XÁC NHẬN KẾT QUẢ',
                    style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
          ),
        ]),
      ),
    );
  }

  Future<void> _submit() async {
    if (_winnerId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Vui lòng chọn đội thắng.')));
      return;
    }
    setState(() => _loading = true);

    // For 2v2: pass full team lists so ALL players get ELO updated
    String? effectiveWinnerId = _winnerId;
    String? effectiveLoserId = _loserId;
    List<String> winnerIds = [];
    List<String> loserIds = [];

    if (_isTeamMode) {
      final winTeam = _winnerId == 'team_a' ? _teamA : _teamB;
      final loseTeam = _winnerId == 'team_a' ? _teamB : _teamA;
      effectiveWinnerId = winTeam.isNotEmpty ? winTeam.first : null;
      effectiveLoserId = loseTeam.isNotEmpty ? loseTeam.first : null;
      winnerIds = winTeam.toList();
      loserIds = loseTeam.toList();
    }

    final ok = await context.read<MatchProvider>().reportResult(
      matchId: widget.match.id,
      reporterId: context.read<AuthProvider>().user?.id ?? '',
      teamAScore: _scoresA.sublist(0, _setsPlayed), 
      teamBScore: _scoresB.sublist(0, _setsPlayed),
      setsPlayed: _setsPlayed,
      winnerId: effectiveWinnerId, loserId: effectiveLoserId,
      winnerIds: winnerIds, loserIds: loserIds,
    );
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(ok ? '🏆 Result submitted! ELO updated.' : 'Failed to submit.')));
      final uid = context.read<AuthProvider>().user?.id;
      if (ok && uid != null) context.read<MatchProvider>().loadMyMatches(uid);
    }
  }
}

class _TeamAssignRow extends StatelessWidget {
  final String name, playerId;
  final String? avatarUrl;
  final bool teamA, teamB;
  final VoidCallback onTeamA, onTeamB;
  const _TeamAssignRow({required this.name, required this.playerId,
    this.avatarUrl, required this.teamA, required this.teamB,
    required this.onTeamA, required this.onTeamB});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          CircleAvatar(radius: 16,
            backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl!) : null,
            backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
            child: avatarUrl == null
                ? Text((name.isNotEmpty ? name[0].toUpperCase() : "?"),
                    style: const TextStyle(color: ModernTheme.accentGreen,
                        fontWeight: FontWeight.bold, fontSize: 11))
                : null),
          const SizedBox(width: 8),
          Expanded(child: Text(name, style: const TextStyle(fontWeight: FontWeight.w500))),
          _TeamToggle('A', teamA, ModernTheme.accentGreen, onTeamA),
          const SizedBox(width: 6),
          _TeamToggle('B', teamB, Colors.blue, onTeamB),
        ]),
      );
}

class _TeamToggle extends StatelessWidget {
  final String label; final bool selected; final Color color; final VoidCallback onTap;
  const _TeamToggle(this.label, this.selected, this.color, this.onTap);
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36, height: 32,
          decoration: BoxDecoration(
            color: selected ? color : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? color : Colors.grey.shade300),
          ),
          child: Center(child: Text(label,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12,
                  color: selected ? Colors.white : Colors.grey))),
        ),
      );
}

class _WinnerBtn extends StatelessWidget {
  final String label; final bool selected; final Color color; final VoidCallback onTap;
  const _WinnerBtn({required this.label, required this.selected, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.15) : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? color : Colors.grey.shade300,
                width: selected ? 1.5 : 1),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (selected) ...[
              Icon(Icons.emoji_events, color: color, size: 16),
              const SizedBox(width: 6),
            ],
            Text(label, textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13,
                    color: selected ? color : Colors.grey)),
          ]),
        ),
      );
}


// ── Player Avatar Stack ───────────────────────────────────────────
class _PlayerAvatarStack extends StatefulWidget {
  final List<String> playerIds;
  final int totalSlots;
  final Color statusColor;
  const _PlayerAvatarStack({
    required this.playerIds,
    required this.totalSlots,
    required this.statusColor,
  });
  @override
  State<_PlayerAvatarStack> createState() => _PlayerAvatarStackState();
}

class _PlayerAvatarStackState extends State<_PlayerAvatarStack> {
  final Map<String, String?> _avatarUrls = {};
  final Map<String, String> _names = {};

  @override
  void initState() {
    super.initState();
    if (widget.playerIds.isNotEmpty) _load();
  }

  Future<void> _load() async {
    try {
      final data = await Supabase.instance.client
          .from('profiles')
          .select('id, display_name, avatar_url')
          .inFilter('id', widget.playerIds);
      if (mounted) {
        setState(() {
          for (final p in (data as List).cast<Map<String, dynamic>>()) {
            _avatarUrls[p['id'] as String] = p['avatar_url'] as String?;
            _names[p['id'] as String] = p['display_name'] as String? ?? '?';
          }
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    const size = 22.0;
    const overlap = 14.0;
    final filledCount = widget.playerIds.length;
    final emptyCount = widget.totalSlots - filledCount;
    final totalWidth = size + (widget.totalSlots - 1) * overlap;

    return SizedBox(
      width: totalWidth,
      height: size,
      child: Stack(
        children: [
          // Filled slots (real players)
          for (var i = 0; i < filledCount; i++)
            Positioned(
              left: i * overlap,
              child: _buildAvatar(widget.playerIds[i], size),
            ),
          // Empty slots
          for (var i = 0; i < emptyCount; i++)
            Positioned(
              left: (filledCount + i) * overlap,
              child: Container(
                width: size, height: size,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Icon(Icons.add, size: 10, color: Colors.grey),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAvatar(String playerId, double size) {
    final url = _avatarUrls[playerId];
    final name = _names[playerId] ?? '?';
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      child: CircleAvatar(
        radius: size / 2,
        backgroundImage: url != null ? NetworkImage(url) : null,
        backgroundColor: widget.statusColor.withValues(alpha: 0.2),
        child: url == null
            ? Text(name.isNotEmpty ? (name.isNotEmpty ? name[0].toUpperCase() : "?") : '?',
                style: TextStyle(fontSize: size * 0.38,
                    color: widget.statusColor,
                    fontWeight: FontWeight.bold))
            : null,
      ),
    );
  }
}


// ── Animated Join Button ──────────────────────────────────────────
class _JoinButton extends StatefulWidget {
  final String matchId, userId;
  const _JoinButton({required this.matchId, required this.userId});
  @override State<_JoinButton> createState() => _JoinButtonState();
}

class _JoinButtonState extends State<_JoinButton>
    with SingleTickerProviderStateMixin {
  bool _loading = false;
  late AnimationController _ctrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 120));
    _scale = Tween(begin: 1.0, end: 0.94).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: _scale,
        child: GestureDetector(
          onTapDown: (_) => _ctrl.forward(),
          onTapUp: (_) async {
            await _ctrl.reverse();
            if (_loading) return;
            setState(() => _loading = true);
            HapticFeedback.mediumImpact();
            final ok = await context.read<MatchProvider>()
                .joinMatch(widget.matchId, widget.userId);
            if (mounted) {
              setState(() => _loading = false);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(ok ? '🎉 Joined! See you on the court!' : 'Could not join — already full.'),
                backgroundColor: ok ? ModernTheme.brand : ModernTheme.error,
              ));
              if (ok) {
                context.read<MatchProvider>().loadMyMatches(widget.userId);
                context
                    .read<MatchProvider>()
                    .loadOpenMatches(ownerId: widget.userId);
              }
            }
          },
          onTapCancel: () => _ctrl.reverse(),
          child: Container(
            width: double.infinity, height: 40,
            decoration: BoxDecoration(
              gradient: _loading ? null : const LinearGradient(
                colors: [ModernTheme.brand, ModernTheme.teal],
                begin: Alignment.centerLeft, end: Alignment.centerRight),
              color: _loading ? Colors.grey.shade300 : null,
              borderRadius: BorderRadius.circular(12),
              boxShadow: _loading ? [] : ModernTheme.glowShadow(
                  ModernTheme.brand, intensity: 0.25),
            ),
            child: _loading
                ? const Center(child: SizedBox(width: 18, height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white)))
                : const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.sports_tennis_rounded, color: Colors.white, size: 16),
                    SizedBox(width: 7),
                    Text('Join Match', style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700,
                        fontSize: 13)),
                  ]),
          ),
        ),
      );
}

class _ScoreInput extends StatelessWidget {
  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  const _ScoreInput({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Column(children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold,
            color: ModernTheme.textPremiumDark)),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: value > 0 ? () => onChanged(value - 1) : null,
            color: ModernTheme.accentGreen,
          ),
          Text('$value', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold,
              color: ModernTheme.textPremiumDark)),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => onChanged(value + 1),
            color: ModernTheme.accentGreen,
          ),
        ]),
      ]);
}

// ─── Create Match Sheet ──────────────────────────────────────────
class CreateMatchSheet extends StatefulWidget {
  final String userId;
  final MatchModel? match; // If provided, we are editing
  const CreateMatchSheet({required this.userId, this.match, super.key});
  @override
  State<CreateMatchSheet> createState() => CreateMatchSheetState();
}


class CreateMatchSheetState extends State<CreateMatchSheet> {
  late DateTime _dt;
  String? _courtId;
  String? _matchType;
  String? _skillLevel;
  late TextEditingController _titleCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _priceCtrl;
  String? _imageUrl;
  int _capacity = 4;
  bool _loading = false;
  bool _uploadingImage = false;

  @override
  void initState() {
    super.initState();
    final m = widget.match;
    _dt = m?.matchTime ?? DateTime.now().add(const Duration(hours: 1));
    _courtId = m?.courtId;
    _matchType = m?.matchType ?? 'Giao lưu';
    _skillLevel = m?.skillLevel ?? 'Nghiệp dư';
    _titleCtrl = TextEditingController(text: m?.title ?? '');
    _notesCtrl = TextEditingController(text: m?.notes ?? '');
    _priceCtrl = TextEditingController(text: (m?.pricePerSlot ?? 0).toStringAsFixed(0));
    _imageUrl = m?.roomImageUrl;
    _capacity = m?.capacity ?? 4;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    bool isEdit = widget.match != null;

    final courts = context.watch<CourtProvider>().courts;
    final fmt = DateFormat('EEE, d MMM · h:mm a');
    final previewImageUrl =
        _imageUrl ?? widget.match?.roomImageUrl ?? widget.match?.courtImageUrl;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.black.withValues(alpha: 0.34),
            hintStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.58),
              fontSize: 13,
            ),
            labelStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.86),
              fontWeight: FontWeight.w600,
            ),
            prefixIconColor: Colors.white.withValues(alpha: 0.82),
            suffixIconColor: Colors.white.withValues(alpha: 0.82),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: 0.10),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: ModernTheme.neonCyan.withValues(alpha: 0.72),
                width: 1.3,
              ),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 16,
            ),
          ),
        ),
        child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF091019),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: ModernTheme.neonCyan.withValues(alpha: 0.20),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.44),
              blurRadius: 32,
              offset: const Offset(0, 18),
            ),
            BoxShadow(
              color: ModernTheme.neonCyan.withValues(alpha: 0.08),
              blurRadius: 26,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              Positioned.fill(
                child: previewImageUrl?.isNotEmpty == true
                    ? Image.network(
                        previewImageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      )
                    : DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              const Color(0xFF102130),
                              const Color(0xFF081019),
                              ModernTheme.neonCyan.withValues(alpha: 0.08),
                            ],
                          ),
                        ),
                      ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: const [
                        Color(0xE6141E29),
                        Color(0xCC101924),
                        Color(0xF4080D14),
                      ],
                      stops: [0.0, 0.40, 1.0],
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [
                        ModernTheme.neonCyan.withValues(alpha: 0.16),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.20),
                      ],
                      stops: const [0.0, 0.28, 1.0],
                    ),
                  ),
                ),
              ),
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
        // Handle bar
        Center(child: Container(
          width: 42, height: 4, margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.28), borderRadius: BorderRadius.circular(999)),
        )),
        Row(children: [
          Container(
            width: 46, height: 46,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF07C6E8), Color(0xFF11E2FF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: ModernTheme.neonCyan.withValues(alpha: 0.22),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: const Icon(Icons.sports_tennis_rounded, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('TACTICAL ROOM SETUP',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: ModernTheme.neonCyan.withValues(alpha: 0.92),
                  )),
              const SizedBox(height: 4),
              const Text('Create a premium match room',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800,
                      color: Colors.white)),
              const SizedBox(height: 4),
              Text('Layered dark overlay keeps the form readable over the room cover.',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 12, height: 1.35)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _titleCtrl,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
          decoration: InputDecoration(
            labelText: 'Tên phòng (Room Title)',
            prefixIcon: const Icon(Icons.title_rounded),
          ),
        ),
        const SizedBox(height: 12),

        const SizedBox(height: 20),
        // Date/time picker
        TapScaleButton(
          scaleTo: 0.97,
          onTap: () async {
            final d = await showDatePicker(
              context: context, initialDate: _dt,
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 30)),
            );
            if (d == null || !mounted) return;
            final t = await showTimePicker(
                context: context, initialTime: TimeOfDay.fromDateTime(_dt));
            if (t == null) return;
            setState(() => _dt = DateTime(d.year, d.month, d.day, t.hour, t.minute));
          },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.26),
              border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              Icon(Icons.calendar_today, color: ModernTheme.neonCyan.withValues(alpha: 0.92), size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(fmt.format(_dt),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          value: _courtId,
          dropdownColor: const Color(0xFF0E1822),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          hint: Text('Select Court (optional)',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.58))),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('No specific court')),
            ...courts.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name))),
          ],
          onChanged: (v) => setState(() => _courtId = v),
          decoration: InputDecoration(
            labelText: 'Sân đấu',
            prefixIcon: const Icon(Icons.location_on_outlined),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              value: _matchType,
              dropdownColor: const Color(0xFF0E1822),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              items: ['Giao lưu', 'Luyện tập', 'Đấu giải', 'Competitive']
                  .map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setState(() => _matchType = v),
              decoration: InputDecoration(
                labelText: 'Thể loại',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<String>(
              value: _skillLevel,
              dropdownColor: const Color(0xFF0E1822),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              items: ['Nghiệp dư', 'Trung bình', 'Khá', 'Chuyên nghiệp']
                  .map((l) => DropdownMenuItem(value: l, child: Text(l))).toList(),
              onChanged: (v) => setState(() => _skillLevel = v),
              decoration: InputDecoration(
                labelText: 'Trình độ',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _priceCtrl,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                labelText: 'Phí / slot',
                prefixIcon: const Icon(Icons.payments_outlined),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<int>(
              value: _capacity,
              dropdownColor: const Color(0xFF0E1822),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              items: [2, 4, 6, 8, 12]
                  .map((c) => DropdownMenuItem(value: c, child: Text('$c người'))).toList(),
              onChanged: (v) => setState(() => _capacity = v ?? 4),
              decoration: InputDecoration(
                labelText: 'Số lượng',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _notesCtrl,
          maxLines: 2,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            labelText: 'Ghi chú (Notes)',
            prefixIcon: const Icon(Icons.notes_rounded),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),

        const SizedBox(height: 20),
        MatchCoverPicker(
          imageUrl: previewImageUrl,
          onChanged: (url) => setState(() => _imageUrl = url),
          onUploadingChanged: (value) => setState(() => _uploadingImage = value),
        ),
        const SizedBox(height: 16),
        AppButton(
          label: isEdit ? 'Update Settings' : 'Launch Game Room',
          icon: isEdit ? Icons.edit_note_rounded : Icons.rocket_launch_rounded,
          loading: _loading,
          onTap: (_loading || _uploadingImage) ? null : () async {
            setState(() => _loading = true);
            final price = double.tryParse(_priceCtrl.text) ?? 0.0;
            
            bool ok;
            if (isEdit) {
              ok = await context.read<MatchProvider>().updateMatch(
                matchId: widget.match!.id,
                title: _titleCtrl.text,
                matchType: _matchType,
                skillLevel: _skillLevel,
                notes: _notesCtrl.text,
                imageUrl: _imageUrl,
                capacity: _capacity,
                pricePerSlot: price,
                matchTime: _dt,
              );
            } else {
              ok = await context.read<MatchProvider>().createMatch(
                hostId: widget.userId,
                courtId: _courtId,
                matchTime: _dt,
                title: _titleCtrl.text,
                matchType: _matchType,
                skillLevel: _skillLevel,
                notes: _notesCtrl.text,
                imageUrl: _imageUrl,
                capacity: _capacity,
                pricePerSlot: price,
              );
            }

            setState(() => _loading = false);
            if (mounted) {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(ok ? (isEdit ? '✅ Match updated!' : '✅ Room launched!') : 'Failed to save.')));
              if (ok) {
                context.read<MatchProvider>().loadMyMatches(widget.userId);
                context
                    .read<MatchProvider>()
                    .loadOpenMatches(ownerId: widget.userId);
              }
            }
          },
        ),

                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
