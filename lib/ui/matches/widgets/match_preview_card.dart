import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/proximity_helper.dart';
import '../../../core/utils/ui_utils.dart';
import '../../../data/models/match_model.dart';
import '../../../logic/court_provider.dart';
import '../../map/cluster_detail_screen.dart';

class MatchPreviewCard extends StatelessWidget {
  final MatchModel match;
  final VoidCallback? onTap;
  final Widget? footer;
  final Position? currentPosition;
  final bool compact;
  final bool showDistanceBadge;

  const MatchPreviewCard({
    super.key,
    required this.match,
    this.onTap,
    this.footer,
    this.currentPosition,
    this.compact = false,
    this.showDistanceBadge = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final statusColor = _statusColor(match.status);
    final surfaceColor = isDark ? AppColors.surfaceCard : Colors.white;
    final borderColor = isDark ? AppColors.divider : const Color(0xFFE8ECF2);
    final title = _titleFor(match);
    final distanceLabel = _distanceLabel();

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: AppRadius.cardBR,
        border: Border.all(color: borderColor),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.34),
                  blurRadius: 22,
                  offset: const Offset(0, 12),
                ),
              ]
            : ModernTheme.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: compact ? 120 : 156,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildHeaderImage(context),
                    const _HeaderScrim(),
                    Positioned(
                      left: 12,
                      right: 12,
                      top: 12,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (distanceLabel != null)
                            _HeaderChip(
                              label: distanceLabel,
                              backgroundColor:
                                  Colors.black.withValues(alpha: 0.48),
                              foregroundColor: Colors.white,
                            ),
                          _HeaderChip(
                            label: _statusLabel(match.status),
                            backgroundColor:
                                statusColor.withValues(alpha: 0.94),
                            foregroundColor: Colors.white,
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 10,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final stacked = constraints.maxWidth < 280;
                          final titleBlock = Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                sanitizeText(title),
                                maxLines: compact ? 1 : 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: compact ? 16 : 18,
                                  height: 1.08,
                                ),
                              ),
                              const SizedBox(height: 4),
                              if (match.courtName != null)
                                Text(
                                  sanitizeText(match.courtName!),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.88),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          );

                          if (stacked) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                titleBlock,
                                const SizedBox(height: 10),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: _CapacityPill(
                                    current: match.playerCount,
                                    capacity: match.capacity,
                                    waitlistCount: match.waitlistCount,
                                  ),
                                ),
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(child: titleBlock),
                              const SizedBox(width: 10),
                              _CapacityPill(
                                current: match.playerCount,
                                capacity: match.capacity,
                                waitlistCount: match.waitlistCount,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 12 : 14,
                  compact ? 12 : 14,
                  compact ? 12 : 14,
                  footer == null ? (compact ? 12 : 14) : 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _InfoBadge(
                          label: localizeMatchType(match.matchType),
                          color: const Color(0xFF47B5FF),
                        ),
                        _InfoBadge(
                          label: localizeSkillLevel(match.skillLevel),
                          color: const Color(0xFFEEA63B),
                        ),
                        if (match.matchTime != null)
                          _MetaText(
                            label: _timeLabel(match.matchTime!),
                            isDark: isDark,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildParticipantRow(context, isDark),
                    const SizedBox(height: 10),
                    _buildLocationRow(context, isDark),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.person_outline,
                          size: 14,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.68)
                              : Colors.grey.shade600,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _participantText(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.78)
                                  : Colors.grey.shade700,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              height: 1.25,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (match.notes?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.sm + 2),
                        decoration: isDark
                            ? AppDecorations.cardSubtle
                            : BoxDecoration(
                                color: const Color(0xFFF7F9FC),
                                borderRadius: AppRadius.chipBR,
                              ),
                        child: Text(
                          sanitizeText(match.notes!),
                          maxLines: compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDark
                                ? AppColors.textSecondary
                                : Colors.grey.shade700,
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                    if (footer != null) ...[
                      const SizedBox(height: 12),
                      footer!,
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderImage(BuildContext context) {
    final imageUrl = match.resolvedImageUrl;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fallbackGradient = LinearGradient(
      colors: isDark
          ? const [Color(0xFF17313F), Color(0xFF081119)]
          : const [Color(0xFFDDE9F2), Color(0xFFF6FAFD)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    if (imageUrl == null || imageUrl.isEmpty) {
      return Container(
        decoration: BoxDecoration(gradient: fallbackGradient),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              right: -24,
              top: -24,
              child: Icon(
                Icons.sports_tennis_rounded,
                size: compact ? 72 : 92,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.7),
              ),
            ),
            Positioned(
              left: 16,
              bottom: 16,
              child: Text(
                match.courtName ?? 'Ảnh phòng',
                style: TextStyle(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.28)
                      : Colors.black.withValues(alpha: 0.12),
                  fontWeight: FontWeight.w900,
                  fontSize: compact ? 18 : 22,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: BoxFit.cover,
      errorWidget: (_, __, ___) => Container(
        decoration: BoxDecoration(gradient: fallbackGradient),
        child: const Center(
          child: Icon(
            Icons.sports_tennis_rounded,
            size: 34,
            color: Colors.white70,
          ),
        ),
      ),
      placeholder: (_, __) => Container(
        decoration: BoxDecoration(gradient: fallbackGradient),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white70,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLocationRow(BuildContext context, bool isDark) {
    // Try to look up cluster name from CourtProvider
    String? clusterName;
    String? clusterId;
    String courtName = match.courtName != null
        ? sanitizeText(match.courtName!)
        : '';

    if (match.courtId != null) {
      try {
        final courts = context.read<CourtProvider>().courts;
        final court = courts.cast<dynamic>().firstWhere(
              (c) => c.id == match.courtId,
              orElse: () => null,
            );
        if (court != null) {
          final cn = court.clusterName as String?;
          if (cn != null && cn.isNotEmpty) clusterName = cn;
          final cid = court.clusterId as String?;
          if (cid != null && cid.isNotEmpty) clusterId = cid;
          if (courtName.isEmpty && (court.name as String).isNotEmpty) {
            courtName = court.name as String;
          }
        }
      } catch (_) {
        // CourtProvider not available in this context — safe fallback
      }
    }

    if (courtName.isEmpty) courtName = 'Đang cập nhật sân';

    final iconColor = isDark
        ? Colors.white.withValues(alpha: 0.68)
        : Colors.grey.shade600;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(Icons.location_on_outlined, size: 14, color: iconColor),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: clusterName != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Cluster name — tappable → ClusterDetailScreen
                    GestureDetector(
                      onTap: clusterId != null
                          ? () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ClusterDetailScreen(
                                    clusterId: clusterId!,
                                    clusterName: clusterName!,
                                  ),
                                ),
                              )
                          : null,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              clusterName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.cardTitle.copyWith(
                                fontSize: 12,
                                color: isDark
                                    ? AppColors.primary
                                    : AppColors.accent,
                                decoration: clusterId != null
                                    ? TextDecoration.underline
                                    : null,
                                decorationColor: isDark
                                    ? AppColors.primary.withValues(alpha: 0.5)
                                    : AppColors.accent.withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                          if (clusterId != null) ...[
                            const SizedBox(width: 3),
                            Icon(Icons.open_in_new_rounded,
                                size: 10,
                                color: isDark
                                    ? AppColors.primary.withValues(alpha: 0.6)
                                    : AppColors.accent.withValues(alpha: 0.6)),
                          ],
                        ],
                      ),
                    ),
                    Text(
                      courtName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        color: isDark
                            ? AppColors.textSecondary
                            : Colors.grey.shade600,
                      ),
                    ),
                  ],
                )
              : Text(
                  courtName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.84)
                        : Colors.grey.shade700,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildParticipantRow(BuildContext context, bool isDark) {
    final visibleProfiles = match.playerProfiles
        .whereType<Map>()
        .map((raw) => Map<String, dynamic>.from(raw))
        .take(4)
        .toList();

    if (visibleProfiles.isEmpty) {
      return Text(
        formatPeopleJoined(match.playerCount),
        style: TextStyle(
          color: isDark
              ? Colors.white.withValues(alpha: 0.70)
              : Colors.grey.shade600,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final avatars = Wrap(
          spacing: 0,
          runSpacing: 6,
          children: visibleProfiles.map((profile) {
            final avatarUrl = profile['profiles'] is Map<String, dynamic>
                ? (profile['profiles'] as Map<String, dynamic>)['avatar_url']
                    as String?
                : profile['avatar_url'] as String?;
            final name = profile['profiles'] is Map<String, dynamic>
                ? (profile['profiles'] as Map<String, dynamic>)['display_name']
                    as String?
                : profile['display_name'] as String?;
            return _ParticipantAvatar(
              avatarUrl: avatarUrl,
              name: name,
              accentColor: _statusColor(match.status),
            );
          }).toList(),
        );

        if (constraints.maxWidth < 290) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              avatars,
              const SizedBox(height: 8),
              Text(
                _participantText(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.78)
                      : Colors.grey.shade700,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ],
          );
        }

        return Row(
          children: [
            Flexible(flex: 0, child: avatars),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _participantText(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.78)
                      : Colors.grey.shade700,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  String _participantText() {
    return formatPeopleJoined(match.playerCount);
  }

  String _titleFor(MatchModel match) {
    return sanitizeMatchTitle(
      match.title,
      courtName: match.courtName,
      fallbackId: match.id,
    );
  }

  String? _distanceLabel() {
    if (!showDistanceBadge || currentPosition == null) return null;
    if (match.courtLatitude == null || match.courtLongitude == null) return null;
    final km = ProximityHelper.getDistance(
      currentPosition!.latitude,
      currentPosition!.longitude,
      match.courtLatitude!,
      match.courtLongitude!,
    );
    if (km < 3) return '🔥 Gần bạn';
    if (km < 10) return '📍 Gần';
    return ProximityHelper.formatDistance(km);
  }

  String _timeLabel(DateTime dt) {
    final local = TimeOfDay.fromDateTime(dt);
    final hour = local.hourOfPeriod == 0 ? 12 : local.hourOfPeriod;
    final suffix = local.period == DayPeriod.am ? 'SA' : 'CH';
    return '$hour:${local.minute.toString().padLeft(2, '0')} $suffix';
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'open':
        return const Color(0xFF18A56B);
      case 'full':
        return const Color(0xFFE57C23);
      case 'in_progress':
        return const Color(0xFF4C78FF);
      case 'pending_confirmation':
        return const Color(0xFFB17E00);
      case 'disputed':
        return const Color(0xFFD64545);
      case 'completed':
        return const Color(0xFF4B81C3);
      case 'cancelled':
        return const Color(0xFF8C8C8C);
      default:
        return const Color(0xFF77818C);
    }
  }

  static String _statusLabel(String status) {
    return localizeMatchStatus(status).toUpperCase();
  }
}

class _HeaderScrim extends StatelessWidget {
  const _HeaderScrim();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0x8A09131D),
            const Color(0xBF07111A),
            const Color(0xEA04080D),
          ],
          stops: const [0.0, 0.52, 1.0],
        ),
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  const _HeaderChip({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 180),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: foregroundColor,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}

class _CapacityPill extends StatelessWidget {
  final int current;
  final int capacity;
  final int waitlistCount;

  const _CapacityPill({required this.current, required this.capacity, this.waitlistCount = 0});

  @override
  Widget build(BuildContext context) {
    final isFull = current >= capacity;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                isFull ? 'Đã đầy' : formatCapacityLabel(current, capacity),
                style: TextStyle(
                  color: isFull ? const Color(0xFFFFD27A) : Colors.white70,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          if (waitlistCount > 0) ...[
            const SizedBox(height: 2),
            Text(
              '+$waitlistCount chờ',
              style: const TextStyle(
                color: Color(0xFFE57C23),
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.3,
              ),
            ),
          ]
        ],
      ),
    );
  }
}

class _InfoBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _InfoBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 160),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.24)),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.35,
          ),
        ),
      ),
    );
  }
}

class _MetaText extends StatelessWidget {
  final String label;
  final bool isDark;

  const _MetaText({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color:
            isDark ? Colors.white.withValues(alpha: 0.68) : Colors.grey.shade600,
        fontSize: 11,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _ParticipantAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String? name;
  final Color accentColor;

  const _ParticipantAvatar({
    required this.avatarUrl,
    required this.name,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final initials = (name?.trim().isNotEmpty == true)
        ? name!.trim().substring(0, 1).toUpperCase()
        : '?';
    return Container(
      margin: const EdgeInsets.only(right: 6),
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 1.6),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: CircleAvatar(
        radius: 13,
        backgroundColor: accentColor.withValues(alpha: 0.16),
        backgroundImage:
            avatarUrl?.isNotEmpty == true ? CachedNetworkImageProvider(avatarUrl!) : null,
        child: avatarUrl?.isNotEmpty == true
            ? null
            : Text(
                initials,
                style: TextStyle(
                  color: accentColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
      ),
    );
  }
}
