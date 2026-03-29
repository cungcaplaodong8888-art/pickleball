import 'package:flutter/material.dart';
import '../../utils/tier_helper.dart';

class TierBadge extends StatelessWidget {
  final int xp;
  final double size;
  final bool showLabel;

  const TierBadge({
    super.key,
    required this.xp,
    this.size = 24,
    this.showLabel = false,
  });

  @override
  Widget build(BuildContext context) {
    final tier = TierHelper.getTier(xp);
    final color = TierHelper.getTierColor(tier);
    final icon = TierHelper.getTierIcon(tier);
    final name = TierHelper.getTierName(tier);

    final badge = Container(
      padding: EdgeInsets.all(size * 0.2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        shape: BoxShape.circle,
        border: Border.all(color: color.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Icon(icon, color: color, size: size * 0.6),
    );

    if (!showLabel) return badge;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(width: 8),
        Text(
          name,
          style: TextStyle(
            color: color.withValues(alpha: 0.9), // Changed to withOpacity as modern Flutter still supports it well, or use .withValues(alpha:) if strict
            fontWeight: FontWeight.w700,
            fontSize: size * 0.5,
          ),
        ),
      ],
    );
  }
}
