import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../logic/auth_provider.dart';
import '../../logic/match_provider.dart';
import '../widgets/empty_state.dart';
import '../../core/theme/modern_theme.dart';
import '../widgets/skeleton_loader.dart';

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  void _loadData() {
    final userId = context.read<AuthProvider>().user?.id;
    if (userId != null) {
      context.read<MatchProvider>().loadMyMatches(userId);
      // context.read<BookingProvider>().loadMyBookings(); // Stubbed for now
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hoạt động của tôi'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Trận đấu'),
            Tab(text: 'Đặt sân'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _MatchActivityTab(),
          _BookingActivityTab(),
        ],
      ),
    );
  }
}

class _MatchActivityTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final matchProv = context.watch<MatchProvider>();
    if (matchProv.isLoading) return const SkeletonList(builder: _buildMatchShimmer);
    if (matchProv.myMatches.isEmpty) {
      return const EmptyState(
        icon: Icons.sports_tennis_rounded,
        title: 'Chưa có trận đấu nào',
        subtitle: 'Hãy tham gia hoặc tạo trận đấu mới để bắt đầu!',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: matchProv.myMatches.length,
      itemBuilder: (context, index) {
        final match = matchProv.myMatches[index];
        final isCompleted = match.status == 'completed';
        
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            title: Text(match.courtName ?? 'Sân ẩn danh', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(DateFormat('dd/MM/yyyy • HH:mm').format(match.matchTime ?? DateTime.now())),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isCompleted ? ModernTheme.teal.withValues(alpha: 0.1) : ModernTheme.brand.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                isCompleted ? 'Hoàn thành' : 'Sắp tới',
                style: TextStyle(
                  color: isCompleted ? ModernTheme.teal : ModernTheme.brand,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _buildMatchShimmer() => const Padding(
    padding: EdgeInsets.all(16.0),
    child: SkeletonBox(height: 80, borderRadius: 12),
  );
}

class _BookingActivityTab extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.calendar_today_rounded,
      title: 'Chưa có lịch đặt sân',
      subtitle: 'Tìm kiếm sân gần bạn và đặt lịch ngay!',
    );
  }
}
