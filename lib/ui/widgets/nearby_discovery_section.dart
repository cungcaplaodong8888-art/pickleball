import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:geolocator/geolocator.dart';
import '../../logic/match_provider.dart';
import '../../logic/court_provider.dart';
import '../../data/models/match_model.dart';
import '../../data/models/court_model.dart';
import '../../core/utils/proximity_helper.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../booking/court_booking_screen.dart';
import '../../logic/booking_provider.dart';

class NearbyDiscoverySection extends StatelessWidget {
  const NearbyDiscoverySection({super.key});

  List<Court> _sortedCourts(List<Court> courts, Position? pos) {
    final sorted = List<Court>.from(courts);
    if (pos != null) {
      sorted.sort((a, b) {
        final dA = ProximityHelper.getDistance(
            pos.latitude, pos.longitude, a.latitude, a.longitude);
        final dB = ProximityHelper.getDistance(
            pos.latitude, pos.longitude, b.latitude, b.longitude);
        return dA.compareTo(dB);
      });
    }
    return sorted;
  }

  Future<void> _openQuickBookingFlow(
    BuildContext context, {
    required Position? pos,
    required List<Court> courts,
  }) async {
    final sortedCourts = _sortedCourts(courts, pos);
    if (sortedCourts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hiện chưa có sân nào sẵn sàng để đặt.'),
        ),
      );
      return;
    }

    final selectedCourt = await showModalBottomSheet<Court>(
      context: context,
      backgroundColor: ModernTheme.surfaceD1,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chọn sân để đặt nhanh',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Mở thẳng khung chọn giờ cho sân phù hợp.',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: sortedCourts.length.clamp(0, 6),
                    separatorBuilder: (_, __) => Divider(
                      color: Colors.white.withValues(alpha: 0.08),
                      height: 1,
                    ),
                    itemBuilder: (_, index) {
                      final court = sortedCourts[index];
                      final distance = pos == null
                          ? null
                          : ProximityHelper.getDistance(
                              pos.latitude,
                              pos.longitude,
                              court.latitude,
                              court.longitude,
                            );
                      return ListTile(
                        onTap: () => Navigator.pop(sheetContext, court),
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          sanitizeText(court.name),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(
                          distance == null
                              ? sanitizeText(court.address)
                              : '${sanitizeText(court.address)} · ${ProximityHelper.formatDistance(distance)}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.65),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right,
                            color: ModernTheme.neonCyan),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!context.mounted || selectedCourt == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider(
          create: (_) => BookingProvider(),
          child: CourtBookingScreen(court: selectedCourt),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final matchProvider = context.watch<MatchProvider>();
    final courtProvider = context.watch<CourtProvider>();
    final pos = matchProvider.currentPosition;
    final radius = matchProvider.discoveryRadius;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pos != null) ...[
          _buildDiscoveryHUD(context, radius, matchProvider),
          const SizedBox(height: 12),
        ],
        QuickBookingBanner(
          key: const ValueKey<String>('quick_booking_banner'),
          onTap: () => _openQuickBookingFlow(
            context,
            pos: pos,
            courts: courtProvider.courts,
          ),
        ),
        _buildNearbyCourts(context, pos, courtProvider.courts),
        _buildNearbyMatches(context, pos, radius, matchProvider.openMatches),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildDiscoveryHUD(
      BuildContext context, double? radius, MatchProvider provider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('KHÁM PHÁ QUANH BẠN',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: ModernTheme.mossGreen,
                  letterSpacing: 1.5)),
          const SizedBox(height: 8),
          Row(
            children: [
              _RadiusChip(
                label: 'Tất cả',
                selected: radius == null,
                onSelected: (s) => provider.setDiscoveryRadius(null),
              ),
              const SizedBox(width: 8),
              _RadiusChip(
                label: '5 km',
                selected: radius == 5.0,
                onSelected: (s) => provider.setDiscoveryRadius(5.0),
              ),
              const SizedBox(width: 8),
              _RadiusChip(
                label: '10 km',
                selected: radius == 10.0,
                onSelected: (s) => provider.setDiscoveryRadius(10.0),
              ),
              const SizedBox(width: 8),
              _RadiusChip(
                label: '20 km',
                selected: radius == 20.0,
                onSelected: (s) => provider.setDiscoveryRadius(20.0),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNearbyCourts(
      BuildContext context, Position? pos, List<Court> allCourts) {
    if (allCourts.isEmpty) return const SizedBox.shrink();

    final List<Court> sorted = List.from(allCourts);
    if (pos != null) {
      sorted.sort((a, b) {
        final dA = ProximityHelper.getDistance(
            pos.latitude, pos.longitude, a.latitude, a.longitude);
        final dB = ProximityHelper.getDistance(
            pos.latitude, pos.longitude, b.latitude, b.longitude);
        return dA.compareTo(dB);
      });
    }

    final nearby = sorted.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text('SÂN GẦN BẠN',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: ModernTheme.textPremiumDark)),
        ),
        SizedBox(
          height: 160,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            itemCount: nearby.length,
            itemBuilder: (_, i) {
              final c = nearby[i];
              double? dist;
              if (pos != null) {
                dist = ProximityHelper.getDistance(
                    pos.latitude, pos.longitude, c.latitude, c.longitude);
              }
              return _NearbyCourtCard(court: c, distance: dist);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildNearbyMatches(BuildContext context, Position? pos,
      double? radius, List<MatchModel> allMatches) {
    if (allMatches.isEmpty) return const SizedBox.shrink();

    List<MatchModel> filtered =
        allMatches.where((m) => m.status == 'open').toList();

    final List<MapEntry<MatchModel, double?>> matchWithDist = filtered.map((m) {
      double? dist;
      if (pos != null && m.courtId != null) {
        final courts = context.read<CourtProvider>().courts;
        final court = courts.firstWhere((c) => c.id == m.courtId,
            orElse: () => Court(
                id: '',
                name: '',
                address: '',
                latitude: 0,
                longitude: 0,
                createdAt: DateTime.now()));
        if (court.id.isNotEmpty) {
          dist = ProximityHelper.getDistance(
              pos.latitude, pos.longitude, court.latitude, court.longitude);
        }
      }
      return MapEntry(m, dist);
    }).toList();

    if (radius != null) {
      matchWithDist
          .removeWhere((e) => e.value != null && e.value! > radius * 1000);
    }

    matchWithDist.sort((a, b) {
      final slotsA = a.key.capacity - a.key.playerCount;
      final slotsB = b.key.capacity - b.key.playerCount;
      return slotsB.compareTo(slotsA);
    });

    if (matchWithDist.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text('TRẬN GẦN ĐÂY',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: ModernTheme.textPremiumDark)),
        ),
        SizedBox(
          height: 190,
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            scrollDirection: Axis.horizontal,
            itemCount: matchWithDist.length,
            itemBuilder: (_, i) {
              final entry = matchWithDist[i];
              return _NearbyMatchCard(match: entry.key, distance: entry.value);
            },
          ),
        ),
      ],
    );
  }
}

class _RadiusChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Function(bool) onSelected;

  const _RadiusChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: onSelected,
      selectedColor: ModernTheme.mossGreen.withValues(alpha: 0.2),
      labelStyle: TextStyle(
        color: selected ? ModernTheme.mossGreen : Colors.grey,
        fontWeight: FontWeight.bold,
        fontSize: 12,
      ),
    );
  }
}

class _NearbyCourtCard extends StatelessWidget {
  final Court court;
  final double? distance;

  const _NearbyCourtCard({required this.court, this.distance});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: ModernTheme.cardShadow,
      ),
      child: InkWell(
        onTap: () => context.push('/court-detail/${court.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sanitizeText(court.name),
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                sanitizeText(court.address),
                style: const TextStyle(color: Colors.grey, fontSize: 12),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const Spacer(),
              Row(
                children: [
                  const Icon(Icons.location_on,
                      color: ModernTheme.mossGreen, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    distance == null
                        ? '?'
                        : ProximityHelper.formatDistance(distance!),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NearbyMatchCard extends StatelessWidget {
  final MatchModel match;
  final double? distance;

  const _NearbyMatchCard({required this.match, this.distance});

  @override
  Widget build(BuildContext context) {
    final startTime =
        DateFormat('HH:mm').format(match.matchTime ?? DateTime.now());
    return Container(
      width: 200,
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [ModernTheme.surfaceD1, ModernTheme.surfaceD2],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: ModernTheme.cardShadow,
      ),
      child: InkWell(
        onTap: () => context.push('/social-match/${match.id}'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                sanitizeText(match.title),
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 14),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.access_time,
                      color: ModernTheme.neonCyan, size: 14),
                  const SizedBox(width: 4),
                  Text(startTime,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
              ),
              const Spacer(),
              Row(
                children: [
                  _MiniBadge(
                      label: '${match.playerCount}/${match.capacity}',
                      color: ModernTheme.goldAccent),
                  const SizedBox(width: 6),
                  _MiniBadge(
                      label: match.skillLevel ?? 'Mọi trình độ',
                      color: ModernTheme.mossGreen),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style:
            TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class QuickBookingBanner extends StatelessWidget {
  final VoidCallback onTap;
  const QuickBookingBanner({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: ModernTheme.primaryGradient,
        borderRadius: BorderRadius.circular(16),
        boxShadow: ModernTheme.elevatedShadow,
      ),
      child: Row(
        children: [
          const Icon(Icons.bolt, color: Colors.white, size: 32),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ĐẶT SÂN NHANH',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                Text(
                  'Tìm sân trống gần nhất và đặt ngay.',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: onTap,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: ModernTheme.brand,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('ĐẶT NGAY'),
          ),
        ],
      ),
    );
  }
}
