import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/modern_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../data/models/match_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/match_provider.dart';
import '../matches/match_result_detail_screen.dart';
import '../matches/matches_screen.dart' show CreateMatchSheet;
import '../widgets/skeleton_loader.dart';

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  String _statusFilter = 'all';

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!mounted) return;
      final ownerId = context.read<AuthProvider>().user?.id;
      if (ownerId == null) return;
      await context.read<MatchProvider>().loadOpenMatches(ownerId: ownerId);
      await context.read<MatchProvider>().loadMyMatches(ownerId);
    });
  }

  List<MatchModel> _ownerMatches(MatchProvider provider, String ownerId) {
    final merged = <String, MatchModel>{};
    for (final match in [...provider.openMatches, ...provider.myMatches]) {
      if (match.hostId == ownerId) {
        merged[match.id] = match;
      }
    }
    final list = merged.values.toList();
    if (_statusFilter != 'all') {
      return list.where((match) => match.status == _statusFilter).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final ownerId = context.read<AuthProvider>().user?.id;
    if (ownerId == null) {
      return const Scaffold(
        body: Center(child: Text('Không tìm thấy tài khoản chủ sân.')),
      );
    }

    return Consumer<MatchProvider>(
      builder: (context, provider, _) {
        final matches = _ownerMatches(provider, ownerId);

        return Scaffold(
          backgroundColor: ModernTheme.lightBg,
          appBar: AppBar(
            backgroundColor: ModernTheme.surfaceWhite,
            foregroundColor: ModernTheme.textPremiumDark,
            elevation: 0,
            title: const Text(
              'Trận đấu chủ sân',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.filter_list_rounded),
                tooltip: 'Lọc',
                onPressed: () async {
                  final result = await _showOwnerFilterDialog(context, _statusFilter);
                  if (result != null && mounted) {
                    setState(() => _statusFilter = result);
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Tải lại',
                onPressed: () async {
                  await provider.loadOpenMatches(ownerId: ownerId);
                  await provider.loadMyMatches(ownerId);
                },
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                builder: (_) => CreateMatchSheet(userId: ownerId),
              );
            },
            backgroundColor: ModernTheme.accentGreen,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Tạo trận'),
          ),
          body: provider.isLoading && matches.isEmpty
              ? ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: 5,
                  itemBuilder: (_, __) => const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: SkeletonBox(height: 188, borderRadius: 18),
                  ),
                )
              : matches.isEmpty
                  ? _EmptyOwnerMatches(statusFilter: _statusFilter)
                  : RefreshIndicator(
                      onRefresh: () async {
                        await provider.loadOpenMatches(ownerId: ownerId);
                        await provider.loadMyMatches(ownerId);
                      },
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: matches.length,
                        itemBuilder: (_, index) => _OwnerMatchCard(
                          match: matches[index],
                          ownerId: ownerId,
                        ),
                      ),
                    ),
        );
      },
    );
  }
}

class _EmptyOwnerMatches extends StatelessWidget {
  final String statusFilter;

  const _EmptyOwnerMatches({required this.statusFilter});

  @override
  Widget build(BuildContext context) {
    final label = _ownerStatusLabel(statusFilter);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.event_busy_rounded, size: 56, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(
              statusFilter == 'all'
                  ? 'Bạn chưa tạo trận nào.'
                  : 'Chưa có trận ở trạng thái $label.',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: ModernTheme.textPremiumDark,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Tạo trận mới hoặc đổi bộ lọc để xem thêm dữ liệu.',
              style: TextStyle(color: Colors.grey.shade600),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _OwnerMatchCard extends StatefulWidget {
  final MatchModel match;
  final String ownerId;

  const _OwnerMatchCard({
    required this.match,
    required this.ownerId,
  });

  @override
  State<_OwnerMatchCard> createState() => _OwnerMatchCardState();
}

class _OwnerMatchCardState extends State<_OwnerMatchCard> {
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    final match = widget.match;
    final title = sanitizeMatchTitle(
      match.title,
      courtName: match.courtName,
      fallbackId: match.id,
    );
    final notes = sanitizeText(match.notes);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8ECF2)),
        boxShadow: ModernTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: ModernTheme.textPremiumDark,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _OwnerStatusPill(
                label: localizeMatchStatus(match.status),
                color: _statusColor(match.status),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _OwnerStatusPill(
                label: localizeMatchType(match.matchType),
                color: const Color(0xFF47B5FF),
              ),
              _OwnerStatusPill(
                label: localizeSkillLevel(match.skillLevel),
                color: const Color(0xFFEEA63B),
              ),
              _OwnerStatusPill(
                label: '${match.playerCount}/${match.capacity} người',
                color: Colors.grey.shade700,
              ),
              if (match.waitlistCount > 0)
                _OwnerStatusPill(
                  label: '${match.waitlistCount} chờ',
                  color: Colors.blueGrey,
                ),
            ],
          ),
          const SizedBox(height: 12),
          _OwnerInfoRow(
            icon: Icons.calendar_month_outlined,
            label: match.matchTime == null
                ? 'Thời gian tự do'
                : DateFormat('dd/MM/yyyy HH:mm').format(match.matchTime!),
          ),
          const SizedBox(height: 8),
          _OwnerInfoRow(
            icon: Icons.location_on_outlined,
            label: sanitizeText(match.courtName).isEmpty
                ? 'Đang cập nhật sân'
                : sanitizeText(match.courtName),
          ),
          const SizedBox(height: 8),
          _OwnerInfoRow(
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
              style: TextStyle(color: Colors.grey.shade700, height: 1.35),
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
                      : () => context.push('/home/match/${match.id}/room'),
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: Text(match.isCompleted ? 'Xem kết quả' : 'Mở phòng'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                      ),
                      builder: (_) => CreateMatchSheet(
                        userId: widget.ownerId,
                        match: match,
                      ),
                    );
                  },
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Chỉnh sửa'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _submitting || match.status == 'cancelled' || match.status == 'completed'
                  ? null
                  : _cancelMatch,
              icon: const Icon(Icons.cancel_outlined, size: 18),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              label: const Text('Hủy trận'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelMatch() async {
    setState(() => _submitting = true);
    final provider = context.read<MatchProvider>();
    final ok = await provider.cancelMatch(widget.match.id, widget.ownerId);
    if (!mounted) return;
    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Đã hủy trận.' : 'Không thể hủy trận lúc này.'),
      ),
    );
    if (ok) {
      await provider.loadOpenMatches(ownerId: widget.ownerId);
      await provider.loadMyMatches(widget.ownerId);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return ModernTheme.accentGreen;
      case 'cancelled':
        return Colors.redAccent;
      case 'in_progress':
        return const Color(0xFFFFB74D);
      case 'pending_confirmation':
        return const Color(0xFF8E8E93);
      default:
        return ModernTheme.brand;
    }
  }
}

class _OwnerStatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _OwnerStatusPill({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.22)),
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

class _OwnerInfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlight;

  const _OwnerInfoRow({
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
          color: highlight ? ModernTheme.accentGreen : Colors.grey.shade600,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            sanitizeText(label),
            style: TextStyle(
              color: highlight ? ModernTheme.accentGreen : Colors.grey.shade700,
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

Future<String?> _showOwnerFilterDialog(BuildContext context, String current) {
  const statuses = <String, String>{
    'all': 'Tất cả',
    'open': 'Đang mở',
    'in_progress': 'Đang diễn ra',
    'pending_confirmation': 'Chờ xác nhận',
    'completed': 'Đã kết thúc',
    'cancelled': 'Đã hủy',
  };

  return showDialog<String>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: const Text('Lọc trận đấu chủ sân'),
      children: statuses.entries
          .map(
            (entry) => RadioListTile<String>(
              value: entry.key,
              groupValue: current,
              title: Text(entry.value),
              onChanged: (value) {
                if (value != null) {
                  Navigator.pop(dialogContext, value);
                }
              },
            ),
          )
          .toList(),
    ),
  );
}

String _ownerStatusLabel(String status) {
  switch (status) {
    case 'open':
      return 'đang mở';
    case 'in_progress':
      return 'đang diễn ra';
    case 'pending_confirmation':
      return 'chờ xác nhận';
    case 'completed':
      return 'đã kết thúc';
    case 'cancelled':
      return 'đã hủy';
    default:
      return 'đã chọn';
  }
}
