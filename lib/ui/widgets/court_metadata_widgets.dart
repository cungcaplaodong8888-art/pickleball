import 'package:flutter/material.dart';

import '../../core/constants/court_metadata.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../data/models/court_model.dart';

String _safeMetadataText(String? raw, {String fallback = 'Chưa cập nhật'}) {
  final text = sanitizeText(raw).trim();
  if (text.isEmpty) return fallback;
  if (text.contains('Ã') || text.contains('Ä') || text.contains('�')) {
    return fallback;
  }
  return text;
}

String _safeCourtTypeLabel(String? courtType) {
  switch ((courtType ?? '').trim().toLowerCase()) {
    case kCourtTypeIndoor:
      return 'Trong nhà';
    case kCourtTypeOutdoor:
      return 'Ngoài trời';
    default:
      return _safeMetadataText(courtTypeLabel(courtType));
  }
}

class CourtMetadataWrap extends StatelessWidget {
  final Court court;
  final bool compact;
  final bool dark;
  final EdgeInsetsGeometry padding;

  const CourtMetadataWrap({
    super.key,
    required this.court,
    this.compact = false,
    this.dark = false,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    final amenities = court.amenities
        .map((amenity) => (
              key: amenity,
              label: _safeMetadataText(amenityLabel(amenity), fallback: ''),
            ))
        .where((amenity) => amenity.label.isNotEmpty)
        .toList();
    final background = dark
        ? Colors.white.withValues(alpha: 0.08)
        : ModernTheme.accentGreen.withValues(alpha: 0.08);
    final border = dark
        ? ModernTheme.neonCyan.withValues(alpha: 0.22)
        : ModernTheme.accentGreen.withValues(alpha: 0.2);
    final textColor = dark ? Colors.white : ModernTheme.textPremiumDark;
    final style = TextStyle(
      fontSize: compact ? 11 : 12,
      fontWeight: FontWeight.w600,
      color: textColor,
    );

    return Padding(
      padding: padding,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          _MetadataChip(
            icon: court.courtType == kCourtTypeIndoor
                ? Icons.roofing_rounded
                : Icons.wb_sunny_outlined,
            label: 'Loại sân: ${_safeCourtTypeLabel(court.courtType)}',
            background: background,
            border: border,
            style: style,
          ),
          ...amenities.map(
            (amenity) => _MetadataChip(
              icon: _amenityIcon(amenity.key),
              label: amenity.label,
              background: background,
              border: border,
              style: style,
            ),
          ),
        ],
      ),
    );
  }

  static IconData _amenityIcon(String amenity) {
    switch (amenity) {
      case 'coach':
        return Icons.sports_rounded;
      case 'drinks':
        return Icons.local_drink_outlined;
      case 'racket_rental':
        return Icons.sports_tennis_outlined;
      case 'food':
        return Icons.restaurant_outlined;
      default:
        return Icons.verified_outlined;
    }
  }
}

class CourtMetadataSection extends StatelessWidget {
  final Court court;
  final bool dark;
  final String typeLabel;
  final String amenitiesLabel;

  const CourtMetadataSection({
    super.key,
    required this.court,
    this.dark = false,
    this.typeLabel = 'Loại sân',
    this.amenitiesLabel = 'Dịch vụ',
  });

  @override
  Widget build(BuildContext context) {
    final titleColor = dark ? Colors.white70 : ModernTheme.textPremiumDark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          typeLabel,
          style: TextStyle(
            color: titleColor,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 8),
        CourtMetadataWrap(court: court, dark: dark),
        const SizedBox(height: 14),
        Text(
          amenitiesLabel,
          style: TextStyle(
            color: titleColor,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 8),
        if (court.amenities.isEmpty)
          Text(
            'Chưa cập nhật',
            style: TextStyle(color: titleColor.withValues(alpha: 0.8)),
          )
        else
          CourtMetadataWrap(court: court, dark: dark),
      ],
    );
  }
}

class _MetadataChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color background;
  final Color border;
  final TextStyle style;

  const _MetadataChip({
    required this.icon,
    required this.label,
    required this.background,
    required this.border,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: style.color),
          const SizedBox(width: 6),
          Text(label, style: style),
        ],
      ),
    );
  }
}
