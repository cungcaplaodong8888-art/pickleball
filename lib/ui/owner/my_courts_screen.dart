import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/court_provider.dart';
import '../../data/models/court_model.dart';
import 'add_court_screen.dart';
import 'edit_court_screen.dart';
import '../widgets/skeleton_loader.dart';
import 'package:pickleball_app/ui/widgets/empty_state.dart';

class MyCourtsScreen extends StatefulWidget {
  const MyCourtsScreen({super.key});

  @override
  State<MyCourtsScreen> createState() => _MyCourtsScreenState();
}

class _MyCourtsScreenState extends State<MyCourtsScreen> {
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    final uid = context.read<AuthProvider>().user?.id;
    Future.microtask(() => context.read<CourtProvider>().loadCourts(ownerId: uid));
  }

  @override
  Widget build(BuildContext context) {
    final courtProvider = context.watch<CourtProvider>();
    final courts = courtProvider.courts;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: ModernTheme.bg_(context),
      body: Column(
        children: [
          _buildHeader(context, isDark),
          Expanded(
            child: courtProvider.isLoading
                ? _buildLoadingState()
                : courts.isEmpty
                    ? _buildEmptyState(context)
                    : _buildCourtList(courts, isDark),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _navigateToAddCourt(context),
        backgroundColor: ModernTheme.brand,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'My Courts',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : ModernTheme.text900,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Manage your venues and availability',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? ModernTheme.textOnDark500 : ModernTheme.text500,
                ),
              ),
            ],
          ),
          _buildCountBadge(context),
        ],
      ),
    );
  }

  Widget _buildCountBadge(BuildContext context) {
    final count = context.select<CourtProvider, int>((p) => p.courts.length);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: ModernTheme.brand.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$count Courts',
        style: const TextStyle(
          color: ModernTheme.brand,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildCourtList(List<Court> courts, bool isDark) {
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 80),
        itemCount: courts.length,
        itemBuilder: (context, index) {
          return _CourtCard(court: courts[index], isDark: isDark);
        },
      ),
    );
  }

  Widget _buildLoadingState() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: 4,
      itemBuilder: (_, __) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: SkeletonBox(height: 120, width: double.infinity, borderRadius: 16),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return EmptyState(
      icon: Icons.location_off_rounded,
      title: 'No Courts Found',
      subtitle: 'You haven\'t added any courts yet. Start your journey by adding your first venue.',
      actionLabel: 'Add Your First Court',
      onAction: () => _navigateToAddCourt(context),
    );
  }

  void _navigateToAddCourt(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddCourtScreen()),
    ).then((_) => context.read<CourtProvider>().loadCourts());
  }
}

class _CourtCard extends StatelessWidget {
  final Court court;
  final bool isDark;

  const _CourtCard({required this.court, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isDark ? ModernTheme.surfaceD1 : Colors.white,
        borderRadius: BorderRadius.circular(ModernTheme.r16),
        boxShadow: ModernTheme.cardShadow,
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.grey.shade200,
        ),
      ),
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: _buildImageStub(),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    court.name,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Row(
                    children: [
                      CircleAvatar(radius: 3, backgroundColor: Colors.green),
                      SizedBox(width: 4),
                      Text('AVAILABLE', style: TextStyle(color: Colors.green, fontSize: 8, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 14, color: Colors.grey),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        court.address,
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildFeatureChip(Icons.grid_view_rounded, '${court.subCourtCount ?? 1} Courts'),
                    const SizedBox(width: 8),
                    _buildFeatureChip(Icons.payments_outlined, '${court.pricePerHour ?? 0}k/h'),
                  ],
                ),
              ],
            ),
            trailing: IconButton(
              icon: const Icon(Icons.edit_outlined, color: ModernTheme.brand),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => EditCourtScreen(court: court)),
                ).then((_) => context.read<CourtProvider>().loadCourts());
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageStub() {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        gradient: ModernTheme.primaryGradient,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.sports_tennis, color: Colors.white, size: 30),
    );
  }

  Widget _buildFeatureChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: ModernTheme.brand.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: ModernTheme.brand),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: ModernTheme.brand,
            ),
          ),
        ],
      ),
    );
  }
}
