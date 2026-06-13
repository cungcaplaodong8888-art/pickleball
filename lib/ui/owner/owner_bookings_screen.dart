import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pickleball_app/ui/widgets/empty_state.dart';
import 'package:provider/provider.dart';

import '../../core/app_snackbar.dart';
import '../../core/services/app_sound_service.dart';
import '../../core/theme/modern_theme.dart';
import '../../data/models/match_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/match_provider.dart';
import '../widgets/skeleton_loader.dart';

class OwnerBookingsScreen extends StatefulWidget {
  final String? ownerId;
  final String? title;
  final String? subtitle;
  final bool canCheckIn;

  const OwnerBookingsScreen({
    super.key,
    this.ownerId,
    this.title,
    this.subtitle,
    this.canCheckIn = true,
  });

  @override
  State<OwnerBookingsScreen> createState() => _OwnerBookingsScreenState();
}

class _OwnerBookingsScreenState extends State<OwnerBookingsScreen> {
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    final uid = widget.ownerId ?? context.read<AuthProvider>().user?.id;
    final provider = context.read<MatchProvider>();
    Future.microtask(() => provider.loadOpenMatches(ownerId: uid));
    provider.subscribeToMatches(ownerId: uid);
  }

  @override
  Widget build(BuildContext context) {
    final matchProvider = context.watch<MatchProvider>();
    final matches = matchProvider.openMatches;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: ModernTheme.bg_(context),
      body: Column(
        children: [
          _buildHeader(context, isDark),
          Expanded(
            child: matchProvider.isLoading
                ? _buildLoadingState()
                : matches.isEmpty
                    ? _buildEmptyState()
                    : _buildBookingList(matches, isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title ?? 'Bookings',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : ModernTheme.text900,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.subtitle ?? 'Active reservations at your courts',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? ModernTheme.textOnDark500 : ModernTheme.text500,
            ),
          ),
          if (!widget.canCheckIn) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.orange.withValues(alpha: 0.20),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.lock_clock_outlined,
                    size: 18,
                    color: Colors.orange,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tai khoan nay chi duoc xem lich. Quyen check-in chua duoc cap.',
                      style: TextStyle(
                        color: Colors.orange,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBookingList(List<MatchModel> matches, bool isDark) {
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        itemCount: matches.length,
        itemBuilder: (context, index) {
          return _BookingCard(
            match: matches[index],
            isDark: isDark,
            canCheckIn: widget.canCheckIn,
          );
        },
      ),
    );
  }

  Widget _buildLoadingState() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: 5,
      itemBuilder: (_, __) => const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: SkeletonBox(
          height: 80,
          width: double.infinity,
          borderRadius: 16,
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return const EmptyState(
      icon: Icons.calendar_today_outlined,
      title: 'No Bookings Yet',
      subtitle: 'There are currently no active reservations for your courts.',
    );
  }
}

class _BookingCard extends StatelessWidget {
  final MatchModel match;
  final bool isDark;
  final bool canCheckIn;

  const _BookingCard({
    required this.match,
    required this.isDark,
    required this.canCheckIn,
  });

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');
    final timeFormat = DateFormat('HH:mm');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? ModernTheme.surfaceD1 : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.grey.shade200,
        ),
        boxShadow: ModernTheme.cardShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: ModernTheme.brand.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.person_pin_circle_outlined,
                    color: ModernTheme.brand,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        match.hostName ?? 'Khach dat san',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        match.courtName ?? 'San Pickleball',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 14,
                  color: ModernTheme.brand,
                ),
                const SizedBox(width: 4),
                Text(
                  '${match.matchTime != null ? dateFormat.format(match.matchTime!) : ''} · ${match.matchTime != null ? timeFormat.format(match.matchTime!) : ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ModernTheme.brand,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildStatusBadge(match.status ?? 'confirmed'),
                if ((match.status ?? '') == 'payment_submitted') ...[
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.check_circle, color: ModernTheme.accentGreen, size: 24),
                    onPressed: () => context.read<MatchProvider>().confirmSlotPayment(match.id, match.hostId ?? ''),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.cancel, color: Colors.redAccent, size: 24),
                    onPressed: () => context.read<MatchProvider>().rejectSlotPayment(match.id, match.hostId ?? ''),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
                Tooltip(
                  message: canCheckIn
                      ? 'Check-in booking nay'
                      : 'Tai khoan nay chua duoc cap quyen check-in',
                  child: OutlinedButton(
                    onPressed: canCheckIn
                        ? () {
                            AppSoundService.play(AppSound.notificationPop);
                            AppSnackbar.success(
                              context,
                              'Check-in thanh cong!',
                            );
                          }
                        : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ModernTheme.brand,
                      side: const BorderSide(color: ModernTheme.brand),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text(
                      'Check-in',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color;
    String label;

    switch (status) {
      case 'payment_submitted':
        color = Colors.orange;
        label = 'CHO XAC NHAN';
        break;
      case 'payment_confirmed':
      case 'confirmed':
        color = ModernTheme.accentGreen;
        label = 'DA XAC NHAN';
        break;
      case 'payment_rejected':
        color = Colors.red;
        label = 'TU CHOI';
        break;
      default:
        color = Colors.grey;
        label = status.toUpperCase();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}
