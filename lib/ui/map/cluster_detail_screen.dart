import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../data/models/court_model.dart';
import '../../data/models/match_model.dart';
import '../../logic/court_provider.dart';
import '../../logic/match_provider.dart';
import '../matches/widgets/match_preview_card.dart';
import 'court_detail_screen.dart';

/// Player-facing screen showing all courts and matches in a cluster (cụm sân).
///
/// Navigation:
///   - From map: tap cluster marker → push this screen
///   - From match card: tap cluster name → push this screen
class ClusterDetailScreen extends StatefulWidget {
  /// The cluster ID to display.
  final String clusterId;

  /// Cluster display name (used as header title).
  final String clusterName;

  /// Courts that belong to this cluster (pre-filtered by caller).
  /// If empty, the screen will look them up from CourtProvider.
  final List<Court> courts;

  const ClusterDetailScreen({
    super.key,
    required this.clusterId,
    required this.clusterName,
    this.courts = const [],
  });

  @override
  State<ClusterDetailScreen> createState() => _ClusterDetailScreenState();
}

class _ClusterDetailScreenState extends State<ClusterDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    // Ensure matches are loaded
    Future.microtask(() {
      if (!mounted) return;
      context.read<MatchProvider>().loadOpenMatches();
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  /// Resolve courts: use provided list or fall back to CourtProvider lookup.
  List<Court> _resolveCourts() {
    if (widget.courts.isNotEmpty) return widget.courts;
    try {
      return context
          .read<CourtProvider>()
          .courts
          .where((c) => c.clusterId == widget.clusterId)
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Filter open matches that belong to any court in this cluster.
  List<MatchModel> _resolveMatches(List<Court> courts) {
    final courtIds = courts.map((c) => c.id).toSet();
    try {
      return context
          .read<MatchProvider>()
          .openMatches
          .where((m) => m.courtId != null && courtIds.contains(m.courtId))
          .toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Widget build(BuildContext context) {
    final courts = _resolveCourts();
    final matches = _resolveMatches(courts);

    // Aggregate stats
    final totalUnits =
        courts.fold<int>(0, (sum, c) => sum + c.units.length);
    final minPrice = courts
        .where((c) => c.pricePerHour != null && c.pricePerHour! > 0)
        .map((c) => c.pricePerHour!)
        .fold<int?>(null, (min, p) => min == null || p < min ? p : min);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverAppBar(
            expandedHeight: 160,
            pinned: true,
            backgroundColor: AppColors.surfaceL1,
            foregroundColor: AppColors.textPrimary,
            iconTheme: const IconThemeData(color: AppColors.textPrimary),
            flexibleSpace: FlexibleSpaceBar(
              titlePadding:
                  const EdgeInsets.fromLTRB(AppSpacing.base, 0, AppSpacing.base, AppSpacing.base),
              title: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _s(widget.clusterName, 'Cụm sân'),
                    style: AppTextStyles.screenTitle.copyWith(fontSize: 14),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${courts.length} cơ sở · $totalUnits sân',
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.surfaceMap,
                      AppColors.background,
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.business_rounded,
                    size: 64,
                    color: AppColors.primary.withValues(alpha: 0.12),
                  ),
                ),
              ),
            ),
            bottom: TabBar(
              controller: _tab,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.textMuted,
              indicatorColor: AppColors.primary,
              tabs: [
                Tab(text: 'Cơ sở (${courts.length})'),
                Tab(text: 'Trận (${matches.length})'),
              ],
            ),
          ),
        ],
        body: TabBarView(
          controller: _tab,
          children: [
            // ── Tab 1: Courts ─────────────────────────────────
            _CourtsTab(
              courts: courts,
              minPrice: minPrice,
            ),
            // ── Tab 2: Matches ────────────────────────────────
            _MatchesTab(matches: matches),
          ],
        ),
      ),
    );
  }
}

// ── Courts tab ────────────────────────────────────────────────────────────────
class _CourtsTab extends StatelessWidget {
  final List<Court> courts;
  final int? minPrice;

  const _CourtsTab({required this.courts, this.minPrice});

  @override
  Widget build(BuildContext context) {
    if (courts.isEmpty) {
      return _EmptyState(
        icon: Icons.location_off_outlined,
        title: 'Chưa có cơ sở nào',
        subtitle: 'Cụm sân này chưa có cơ sở được thêm vào.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.base),
      itemCount: courts.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, i) => _CourtCard(court: courts[i]),
    );
  }
}

class _CourtCard extends StatelessWidget {
  final Court court;
  const _CourtCard({required this.court});

  @override
  Widget build(BuildContext context) {
    final name = _s(court.name, 'Cơ sở');
    final address = _s(court.address, 'Chưa cập nhật địa chỉ');
    final unitCount = court.units.length;
    final price = court.pricePerHour;

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CourtDetailScreen(court: court),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.base),
        decoration: AppDecorations.card,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Court image or placeholder
            ClipRRect(
              borderRadius: AppRadius.chipBR,
              child: Container(
                width: 64,
                height: 64,
                color: AppColors.surfaceL2,
                child: court.imageUrl != null
                    ? Image.network(
                        court.imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _courtPlaceholder(),
                      )
                    : _courtPlaceholder(),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: AppTextStyles.cardTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: AppSpacing.xs),
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined,
                          size: 12, color: AppColors.textMuted),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(address,
                            style: AppTextStyles.caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.sm,
                    children: [
                      if (unitCount > 0)
                        _MiniChip(
                          label: '$unitCount sân',
                          icon: Icons.grid_view_rounded,
                        ),
                      if (price != null && price > 0)
                        _MiniChip(
                          label: '${formatCurrency(price.toDouble())}/giờ',
                          icon: Icons.attach_money_rounded,
                          accent: true,
                        ),
                      if (court.courtType != null)
                        _MiniChip(
                          label: courtTypeLabel(court.courtType),
                          icon: Icons.sports_tennis_outlined,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(Icons.chevron_right_rounded,
                color: AppColors.textMuted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _courtPlaceholder() => Center(
        child: Icon(Icons.sports_tennis_outlined,
            color: AppColors.textMuted, size: 28),
      );

  String courtTypeLabel(String? type) {
    switch (type) {
      case 'indoor':
        return 'Trong nhà';
      case 'outdoor':
        return 'Ngoài trời';
      default:
        return type ?? '';
    }
  }
}

// ── Matches tab ───────────────────────────────────────────────────────────────
class _MatchesTab extends StatelessWidget {
  final List<MatchModel> matches;
  const _MatchesTab({required this.matches});

  @override
  Widget build(BuildContext context) {
    if (matches.isEmpty) {
      return _EmptyState(
        icon: Icons.sports_tennis_rounded,
        title: 'Chưa có trận nào',
        subtitle: 'Hiện chưa có trận đang mở trong cụm sân này.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.base),
      itemCount: matches.length,
      itemBuilder: (context, i) => MatchPreviewCard(
        match: matches[i],
        onTap: () => Navigator.of(context)
            .pushNamed('/home/match/${matches[i].id}/room'),
      ),
    );
  }
}

// ── Shared helpers ────────────────────────────────────────────────────────────
class _MiniChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool accent;

  const _MiniChip({
    required this.label,
    required this.icon,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = accent ? AppColors.accent : AppColors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppRadius.chipBR,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
          Text(label,
              style: AppTextStyles.meta.copyWith(color: color, fontSize: 10)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(icon, color: AppColors.primary, size: 28),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(title,
                style: AppTextStyles.sectionTitle,
                textAlign: TextAlign.center),
            const SizedBox(height: AppSpacing.sm),
            Text(subtitle,
                style: AppTextStyles.caption,
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

// ── Utility ───────────────────────────────────────────────────────────────────
String _s(String? raw, String fallback) {
  if (raw == null || raw.trim().isEmpty) return fallback;
  final t = raw.trim();
  if (t.contains('Ã') || t.contains('Ä') || t.contains('\uFFFD')) {
    return fallback;
  }
  return t;
}
