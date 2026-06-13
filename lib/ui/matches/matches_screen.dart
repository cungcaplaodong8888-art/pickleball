import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../data/models/court_model.dart';
import '../../data/models/match_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/court_provider.dart';
import '../../logic/match_provider.dart';
import '../widgets/skeleton_loader.dart';
import 'match_result_detail_screen.dart';
import 'widgets/match_cover_picker.dart';

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  MatchFilter _filter = const MatchFilter();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    Future.microtask(() async {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final provider = context.read<MatchProvider>();
      await provider.loadOpenMatches();
      await context.read<CourtProvider>().loadCourts();
      await provider.initLocation();
      final uid = auth.user?.id;
      if (uid != null) {
        await provider.loadMyMatches(uid);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<MatchModel> _applyFilter(List<MatchModel> source) {
    final courts = context.read<CourtProvider>().courts;
    var list = [...source];
    if (_filter.status != 'all') {
      list = list.where((match) => match.status == _filter.status).toList();
    }
    if (_filter.courtId != null) {
      list = list.where((match) => match.courtId == _filter.courtId).toList();
    }
    // Cluster filter: keep matches whose court belongs to the selected cluster
    if (_filter.clusterId != null) {
      final courtIdsInCluster = courts
          .where((c) => c.clusterId == _filter.clusterId)
          .map((c) => c.id)
          .toSet();
      list = list
          .where((match) =>
              match.courtId != null &&
              courtIdsInCluster.contains(match.courtId))
          .toList();
    }
    if (_filter.dateFrom != null) {
      list = list
          .where((match) =>
              match.matchTime != null && match.matchTime!.isAfter(_filter.dateFrom!))
          .toList();
    }
    if (_filter.dateTo != null) {
      list = list
          .where((match) =>
              match.matchTime != null &&
              match.matchTime!.isBefore(_filter.dateTo!.add(const Duration(days: 1))))
          .toList();
    }

    list.sort((a, b) {
      if (a.isFull != b.isFull) {
        return a.isFull ? 1 : -1;
      }
      if (a.playerCount != b.playerCount) {
        return b.playerCount.compareTo(a.playerCount);
      }
      return b.createdAt.compareTo(a.createdAt);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<MatchProvider>(
      builder: (context, provider, _) {
        final courts = context.watch<CourtProvider>().courts;
        final openMatches = _applyFilter(provider.openMatches);
        final myMatches = provider.myMatches;

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            backgroundColor: AppColors.surfaceL1,
            foregroundColor: AppColors.textPrimary,
            elevation: 0,
            title: const Text(
              'Trận đấu',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            bottom: TabBar(
              controller: _tabController,
              labelColor: AppColors.accent,
              unselectedLabelColor: AppColors.textMuted,
              indicatorColor: AppColors.accent,
              tabs: const [
                Tab(text: 'Đang mở'),
                Tab(text: 'Của tôi'),
              ],
            ),
            actions: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    icon: const Icon(Icons.filter_list_rounded),
                    tooltip: 'Lọc',
                    onPressed: () async {
                      final result = await _showFilterDialog(context, _filter);
                      if (result != null && mounted) {
                        setState(() => _filter = result);
                      }
                    },
                  ),
                  if (_filter.isActive)
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline_rounded),
                tooltip: 'Tạo trận',
                onPressed: () {
                  final uid = context.read<AuthProvider>().user?.id;
                  if (uid == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Đăng nhập để tạo trận đấu.'),
                      ),
                    );
                    return;
                  }
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                    ),
                    builder: (_) => CreateMatchSheet(userId: uid),
                  );
                },
              ),
            ],
          ),
          body: TabBarView(
            controller: _tabController,
            children: [
              _MatchListTab(
                matches: openMatches,
                loading: provider.isLoading,
                emptyTitle: 'Chưa có trận đang mở.',
                emptySubtitle: 'Bạn có thể tạo trận mới hoặc quay lại sau.',
                courts: courts,
                selectedClusterId: _filter.clusterId,
                onClusterSelected: (id) =>
                    setState(() => _filter = MatchFilter(
                          status: _filter.status,
                          courtId: _filter.courtId,
                          clusterId: id,
                          dateFrom: _filter.dateFrom,
                          dateTo: _filter.dateTo,
                        )),
              ),
              _MatchListTab(
                matches: myMatches,
                loading: false,
                emptyTitle: 'Bạn chưa có trận nào.',
                emptySubtitle: 'Hãy tham gia hoặc tạo trận mới.',
                courts: courts,
                selectedClusterId: null,
                onClusterSelected: null,
              ),
            ],
          ),
        );
      },
    );
  }
}

class MatchFilter {
  final String status;
  final String? courtId;
  final String? clusterId; // cluster filter
  final DateTime? dateFrom;
  final DateTime? dateTo;

  const MatchFilter({
    this.status = 'all',
    this.courtId,
    this.clusterId,
    this.dateFrom,
    this.dateTo,
  });

  bool get isActive =>
      status != 'all' ||
      courtId != null ||
      clusterId != null ||
      dateFrom != null ||
      dateTo != null;
}

class _MatchListTab extends StatelessWidget {
  final List<MatchModel> matches;
  final bool loading;
  final String emptyTitle;
  final String emptySubtitle;
  final List<Court> courts;
  final String? selectedClusterId;
  final ValueChanged<String?>? onClusterSelected;

  const _MatchListTab({
    required this.matches,
    required this.loading,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.courts,
    required this.selectedClusterId,
    required this.onClusterSelected,
  });

  /// Build the set of clusters that appear in the current match list.
  List<({String id, String name})> _clustersInMatches() {
    final seen = <String, String>{};
    for (final match in matches) {
      if (match.courtId == null) continue;
      final court = courts.cast<Court?>().firstWhere(
            (c) => c?.id == match.courtId,
            orElse: () => null,
          );
      final cid = court?.clusterId;
      final cname = court?.clusterName;
      if (cid != null && cid.isNotEmpty && cname != null && cname.isNotEmpty) {
        seen[cid] = cname;
      }
    }
    return seen.entries.map((e) => (id: e.key, name: e.value)).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Widget build(BuildContext context) {
    if (loading && matches.isEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.all(AppSpacing.base),
        itemCount: 5,
        itemBuilder: (_, __) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: SkeletonBox(height: 156, borderRadius: 18),
        ),
      );
    }

    final clusters = _clustersInMatches();
    final showClusterBar = clusters.isNotEmpty && onClusterSelected != null;

    if (matches.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.border),
                ),
                child: Icon(Icons.sports_tennis_rounded,
                    size: 34, color: AppColors.primary),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                emptyTitle,
                style: AppTextStyles.sectionTitle,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                emptySubtitle,
                style: AppTextStyles.caption,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        // ── Cluster filter chip bar ───────────────────────────
        if (showClusterBar)
          _ClusterFilterBar(
            clusters: clusters,
            selectedClusterId: selectedClusterId,
            onSelected: onClusterSelected!,
          ),
        // ── Match list ────────────────────────────────────────
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              final provider = context.read<MatchProvider>();
              await provider.loadOpenMatches();
              await provider.initLocation();
              final uid = context.read<AuthProvider>().user?.id;
              if (uid != null) {
                await provider.loadMyMatches(uid);
              }
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(AppSpacing.base),
              itemCount: matches.length,
              itemBuilder: (_, index) => _MatchListCard(
                match: matches[index],
                courts: courts,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MatchListCard extends StatelessWidget {
  final MatchModel match;
  final List<Court> courts;

  const _MatchListCard({required this.match, required this.courts});

  /// Look up the court for this match and return (clusterName, courtName).
  ({String? clusterName, String courtName}) _resolveLocation() {
    final rawCourtName = sanitizeText(match.courtName);
    if (match.courtId == null) {
      return (
        clusterName: null,
        courtName: rawCourtName.isEmpty ? 'Đang cập nhật sân' : rawCourtName,
      );
    }
    final court = courts.cast<Court?>().firstWhere(
          (c) => c?.id == match.courtId,
          orElse: () => null,
        );
    final clusterName = court?.clusterName?.isNotEmpty == true
        ? court!.clusterName
        : null;
    final courtName = rawCourtName.isNotEmpty
        ? rawCourtName
        : (court?.name.isNotEmpty == true ? court!.name : 'Đang cập nhật sân');
    return (clusterName: clusterName, courtName: courtName);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.read<MatchProvider>();
    final user = context.read<AuthProvider>().user;
    final isHost = user?.id == match.hostId;
    final userStatus = user == null ? null : provider.getUserMatchStatus(match, user.id);
    final title = sanitizeMatchTitle(
      match.title,
      courtName: match.courtName,
      fallbackId: match.id,
    );
    final notes = sanitizeText(match.notes);
    final route = '/home/match/${match.id}/room';
    final (canJoin, reason) = provider.joinActionState(
      match,
      playerElo: user?.eloRating,
      userId: user?.id,
    );
    final location = _resolveLocation();

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: AppDecorations.card,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: AppRadius.cardBR,
          onTap: match.isCompleted
              ? () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MatchResultDetailScreen(match: match),
                    ),
                  )
              : () => context.push(route),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: AppTextStyles.cardTitle.copyWith(fontSize: 18),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _ChipLabel(
                                label: localizeMatchStatus(match.status),
                                color: _statusColor(match.status),
                              ),
                              _ChipLabel(
                                label: localizeMatchType(match.matchType),
                                color: const Color(0xFF47B5FF),
                              ),
                              _ChipLabel(
                                label: localizeSkillLevel(match.skillLevel),
                                color: const Color(0xFFEEA63B),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${match.playerCount}/${match.capacity} người',
                          style: TextStyle(
                            color: match.isFull
                                ? AppColors.warning
                                : AppColors.textSecondary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (match.waitlistCount > 0)
                          Text(
                            '${match.waitlistCount} chờ',
                            style: AppTextStyles.caption,
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _InfoRow(
                  icon: Icons.calendar_month_outlined,
                  label: match.matchTime == null
                      ? 'Thời gian tự do'
                      : DateFormat('dd/MM/yyyy HH:mm').format(match.matchTime!),
                ),
                const SizedBox(height: 8),
                // ── Cluster + court location row ──────────────
                _LocationRow(
                  clusterName: location.clusterName,
                  courtName: location.courtName,
                ),
                const SizedBox(height: 8),
                _InfoRow(
                  icon: Icons.payments_outlined,
                  label: '${formatCurrency(match.pricePerSlot)} / chỗ',
                  highlight: true,
                ),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    notes,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall,
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: match.isCompleted
                            ? () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => MatchResultDetailScreen(match: match),
                                  ),
                                )
                            : () => context.push(route),
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: Text(match.isCompleted ? 'Xem kết quả' : 'Xem phòng'),
                      ),
                    ),
                    if (user != null) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ActionButton(
                          match: match,
                          userId: user.id,
                          userStatus: userStatus,
                          canJoin: canJoin,
                          blockReason: reason,
                          isHost: isHost,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return AppColors.success;
      case 'cancelled':
        return AppColors.danger;
      case 'in_progress':
        return AppColors.warning;
      case 'pending_confirmation':
        return AppColors.textMuted;
      default:
        return AppColors.accent;
    }
  }
}

class _ActionButton extends StatefulWidget {
  final MatchModel match;
  final String userId;
  final String? userStatus;
  final bool canJoin;
  final String blockReason;
  final bool isHost;

  const _ActionButton({
    required this.match,
    required this.userId,
    required this.userStatus,
    required this.canJoin,
    required this.blockReason,
    required this.isHost,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    if (widget.isHost) {
      return FilledButton.icon(
        onPressed: () => context.push('/home/match/${widget.match.id}/room'),
        icon: const Icon(Icons.manage_accounts_outlined, size: 18),
        label: const Text('Quản lý'),
      );
    }

    if (widget.userStatus != null) {
      return OutlinedButton.icon(
        onPressed: _submitting ? null : _leaveMatch,
        icon: const Icon(Icons.exit_to_app_rounded, size: 18),
        label: Text(
          widget.userStatus!.startsWith('waitlist_') ? 'Rời hàng chờ' : 'Rời trận',
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.redAccent,
          side: const BorderSide(color: Colors.redAccent),
        ),
      );
    }

    if (!widget.canJoin) {
      return OutlinedButton(
        onPressed: null,
        child: Text(_blockedLabel(widget.blockReason, widget.match)),
      );
    }

    return FilledButton.icon(
      onPressed: _submitting ? null : _joinMatch,
      icon: const Icon(Icons.login_rounded, size: 18),
      label: const Text('Tham gia'),
    );
  }

  Future<void> _joinMatch() async {
    setState(() => _submitting = true);
    final provider = context.read<MatchProvider>();
    final ok = await provider.joinMatch(widget.match.id, widget.userId);
    if (!mounted) return;
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Đã tham gia trận.' : provider.error ?? 'Không thể tham gia trận.'),
      ),
    );
    if (ok) {
      await provider.loadOpenMatches();
      await provider.loadMyMatches(widget.userId);
    }
  }

  Future<void> _leaveMatch() async {
    setState(() => _submitting = true);
    final provider = context.read<MatchProvider>();
    final ok = await provider.leaveMatch(widget.match.id, widget.userId);
    if (!mounted) return;
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Đã rời trận.' : provider.error ?? 'Không thể rời trận.'),
      ),
    );
  }

  String _blockedLabel(String reason, MatchModel match) {
    switch (reason) {
      case 'Đã đầy':
        return 'Đã đầy';
      case 'Đang diễn ra':
        return 'Đang diễn ra';
      case 'Chờ xác nhận':
        return 'Chờ xác nhận';
      case 'Đang tranh chấp':
        return 'Đang tranh chấp';
      case 'Bạn đang ở trận khác':
        return 'Đang ở trận khác';
      case 'Không phù hợp trình độ':
        return 'Không phù hợp';
      case 'Bạn đã ở trong trận này':
      case 'Bạn đã tham gia':
        return 'Đã tham gia';
      default:
        return match.isFull ? 'Đã đầy' : 'Không khả dụng';
    }
  }
}

class _ChipLabel extends StatelessWidget {
  final String label;
  final Color color;

  const _ChipLabel({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        sanitizeText(label),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 11,
        ),
      ),
    );
  }
}

// ── Cluster filter chip bar ───────────────────────────────────────────────────
class _ClusterFilterBar extends StatelessWidget {
  final List<({String id, String name})> clusters;
  final String? selectedClusterId;
  final ValueChanged<String?> onSelected;

  const _ClusterFilterBar({
    required this.clusters,
    required this.selectedClusterId,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      color: AppColors.surfaceL1,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.base, vertical: AppSpacing.xs),
        children: [
          // "Tất cả" chip
          _ClusterChip(
            label: 'Tất cả',
            selected: selectedClusterId == null,
            onTap: () => onSelected(null),
          ),
          const SizedBox(width: AppSpacing.sm),
          ...clusters.map((c) => Padding(
                padding: const EdgeInsets.only(right: AppSpacing.sm),
                child: _ClusterChip(
                  label: c.name,
                  selected: selectedClusterId == c.id,
                  onTap: () => onSelected(
                      selectedClusterId == c.id ? null : c.id),
                ),
              )),
        ],
      ),
    );
  }
}

class _ClusterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ClusterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md, vertical: AppSpacing.xs),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accent.withValues(alpha: 0.18)
              : AppColors.divider,
          borderRadius: AppRadius.pillBR,
          border: Border.all(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.55)
                : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: AppTextStyles.meta.copyWith(
            color: selected ? AppColors.accent : AppColors.textSecondary,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

// ── Location row with cluster support ─────────────────────────────────────────
class _LocationRow extends StatelessWidget {
  final String? clusterName;
  final String courtName;

  const _LocationRow({required this.clusterName, required this.courtName});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(Icons.location_on_outlined,
              size: 16, color: AppColors.textMuted),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: clusterName != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      clusterName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cardTitle.copyWith(fontSize: 13),
                    ),
                    Text(
                      courtName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption,
                    ),
                  ],
                )
              : Text(
                  courtName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall,
                ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlight;

  const _InfoRow({
    required this.icon,
    required this.label,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: highlight ? AppColors.accent : AppColors.textMuted,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            sanitizeText(label),
            style: TextStyle(
              color: highlight ? AppColors.accent : AppColors.textSecondary,
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

Future<MatchFilter?> _showFilterDialog(BuildContext context, MatchFilter current) {
  const statuses = <String, String>{
    'all': 'Tất cả',
    'open': 'Đang mở',
    'full': 'Đã đầy',
    'in_progress': 'Đang diễn ra',
    'completed': 'Đã kết thúc',
    'cancelled': 'Đã hủy',
  };

  return showDialog<MatchFilter>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: const Text('Lọc theo trạng thái'),
      children: statuses.entries
          .map(
            (entry) => RadioListTile<String>(
              value: entry.key,
              groupValue: current.status,
              title: Text(entry.value),
              onChanged: (value) {
                if (value == null) return;
                Navigator.pop(dialogContext, MatchFilter(status: value));
              },
            ),
          )
          .toList(),
    ),
  );
}

class CreateMatchSheet extends StatefulWidget {
  final String userId;
  final MatchModel? match;

  const CreateMatchSheet({
    required this.userId,
    this.match,
    super.key,
  });

  @override
  State<CreateMatchSheet> createState() => CreateMatchSheetState();
}

class CreateMatchSheetState extends State<CreateMatchSheet> {
  late DateTime _matchTime;
  late TextEditingController _titleController;
  late TextEditingController _notesController;
  late TextEditingController _priceController;
  String? _courtId;
  String _matchType = 'Giao lưu';
  String _skillLevel = 'Mọi trình độ';
  int _capacity = 4;
  int _durationMinutes = 120;
  String? _imageUrl;
  bool _submitting = false;
  bool _uploadingImage = false;

  bool get _isEdit => widget.match != null;

  @override
  void initState() {
    super.initState();
    final match = widget.match;
    _matchTime = match?.matchTime ?? DateTime.now().add(const Duration(hours: 1));
    _courtId = match?.courtId;
    _matchType = localizeMatchType(match?.matchType) == 'Thi đấu' ? 'Thi đấu' : 'Giao lưu';
    _skillLevel = localizeSkillLevel(match?.skillLevel);
    _capacity = match?.capacity ?? 4;
    _durationMinutes = match?.durationMinutes ?? 120;
    _imageUrl = match?.roomImageUrl;
    _titleController = TextEditingController(
      text: sanitizeText(match?.title),
    );
    _notesController = TextEditingController(
      text: sanitizeText(match?.notes),
    );
    _priceController = TextEditingController(
      text: (match?.pricePerSlot ?? 0).toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final courts = context.watch<CourtProvider>().courts;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? 'Cập nhật trận đấu' : 'Tạo trận đấu',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Tiêu đề',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              value: _courtId,
              decoration: const InputDecoration(
                labelText: 'Sân',
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Chưa chọn sân'),
                ),
                ...courts.map(
                  (court) => DropdownMenuItem<String?>(
                    value: court.id,
                    child: Text(court.name),
                  ),
                ),
              ],
              onChanged: (value) => setState(() => _courtId = value),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _matchType,
                    decoration: const InputDecoration(
                      labelText: 'Loại trận',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Giao lưu', child: Text('Giao lưu')),
                      DropdownMenuItem(value: 'Thi đấu', child: Text('Thi đấu')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _matchType = value);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _skillLevel,
                    decoration: const InputDecoration(
                      labelText: 'Trình độ',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Mọi trình độ', child: Text('Mọi trình độ')),
                      DropdownMenuItem(value: 'Nghiệp dư', child: Text('Nghiệp dư')),
                      DropdownMenuItem(value: 'Trung bình', child: Text('Trung bình')),
                      DropdownMenuItem(value: 'Khá', child: Text('Khá')),
                      DropdownMenuItem(value: 'Chuyên nghiệp', child: Text('Chuyên nghiệp')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _skillLevel = value);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _priceController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Phí mỗi chỗ',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _capacity,
                    decoration: const InputDecoration(
                      labelText: 'Số chỗ',
                      border: OutlineInputBorder(),
                    ),
                    items: const [2, 4, 6, 8]
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text('$value chỗ'),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _capacity = value);
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: _durationMinutes,
              decoration: const InputDecoration(
                labelText: 'Thời lượng',
                border: OutlineInputBorder(),
              ),
              items: const [60, 120, 180]
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text('${value ~/ 60} giờ'),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _durationMinutes = value);
                }
              },
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: _pickDateTime,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Thời gian',
                  border: OutlineInputBorder(),
                ),
                child: Text(DateFormat('dd/MM/yyyy HH:mm').format(_matchTime)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Ghi chú',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            MatchCoverPicker(
              imageUrl: _imageUrl,
              onChanged: (url) => setState(() => _imageUrl = url),
              onUploadingChanged: (value) => setState(() => _uploadingImage = value),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: (_submitting || _uploadingImage) ? null : _submit,
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: Text(_isEdit ? 'Cập nhật trận' : 'Tạo trận'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDateTime() async {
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
      _matchTime = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    final price = double.tryParse(_priceController.text.trim()) ?? 0;
    final provider = context.read<MatchProvider>();

    final title = sanitizeText(_titleController.text).trim().isEmpty
        ? 'Kèo giao lưu'
        : sanitizeText(_titleController.text).trim();
    final notes = sanitizeText(_notesController.text).trim();

    final ok = _isEdit
        ? await provider.updateMatch(
            matchId: widget.match!.id,
            title: title,
            matchType: _matchType,
            skillLevel: _skillLevel,
            notes: notes,
            imageUrl: _imageUrl,
            capacity: _capacity,
            pricePerSlot: price,
            matchTime: _matchTime,
            durationMinutes: _durationMinutes,
          )
        : await provider.createMatch(
            hostId: widget.userId,
            courtId: _courtId,
            matchTime: _matchTime,
            title: title,
            matchType: _matchType,
            skillLevel: _skillLevel,
            notes: notes,
            imageUrl: _imageUrl,
            capacity: _capacity,
            pricePerSlot: price,
            durationMinutes: _durationMinutes,
          );

    if (!mounted) return;
    setState(() => _submitting = false);
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (_isEdit ? 'Đã cập nhật trận đấu.' : 'Đã tạo trận đấu.')
              : 'Không thể lưu trận đấu.',
        ),
      ),
    );

    if (ok) {
      await provider.loadOpenMatches();
      await provider.loadMyMatches(widget.userId);
    }
  }
}
