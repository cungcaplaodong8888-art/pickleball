import 'package:flutter/material.dart';
import 'dart:math' as math;

/// Public rank tier data class
class RankTier {
  final String name;
  final int minElo;
  final Color color;
  final String key;
  const RankTier(this.name, this.minElo, this.color, this.key);
}

/// Central rank tier definitions used across the app.
class RankSystem {
  static const List<RankTier> tiers = [
    RankTier('Cao Thủ', 2100, Color(0xFFFF6B35), 'master'),
    RankTier('Bạch Kim', 1800, Color(0xFFB0BEC5), 'platinum'),
    RankTier('Vàng', 1500, Color(0xFFFFD700), 'gold'),
    RankTier('Bạc', 1200, Color(0xFF9E9E9E), 'silver'),
    RankTier('Đồng', 0, Color(0xFFCD7F32), 'bronze'),
  ];

  static RankTier getTier(int elo) {
    for (final t in tiers) {
      if (elo >= t.minElo) return t;
    }
    return tiers.last;
  }

  static String getRankName(int elo) => getTier(elo).name;
  static Color getRankColor(int elo) => getTier(elo).color;

  static Widget badge(int elo, {double size = 16}) {
    final tier = getTier(elo);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: tier.color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tier.color.withValues(alpha: 0.5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(_tierIcon(tier.key), color: tier.color, size: size),
        const SizedBox(width: 4),
        Text(tier.name,
            style: TextStyle(
                color: tier.color,
                fontWeight: FontWeight.bold,
                fontSize: size - 2)),
      ]),
    );
  }

  static IconData _tierIcon(String key) {
    switch (key) {
      case 'master': return Icons.whatshot;
      case 'platinum': return Icons.diamond;
      case 'gold': return Icons.star;
      case 'silver': return Icons.star_half;
      default: return Icons.shield;
    }
  }

  /// Win probability for playerA vs playerB using ELO formula
  static double winProbability(int eloA, int eloB) {
    return 1.0 / (1.0 + math.pow(10, (eloB - eloA) / 400.0));
  }
}
