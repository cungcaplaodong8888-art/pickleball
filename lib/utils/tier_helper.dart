import 'package:flutter/material.dart';

enum PlayerTier { bronze, silver, gold, platinum, emerald, diamond }

class TierHelper {
  static const int bronzeMax = 500;
  static const int silverMax = 1500;
  static const int goldMax = 3500;
  static const int platinumMax = 7500;
  static const int emeraldMax = 15500;

  static PlayerTier getTier(int xp) {
    if (xp > emeraldMax) return PlayerTier.diamond;
    if (xp > platinumMax) return PlayerTier.emerald;
    if (xp > goldMax) return PlayerTier.platinum;
    if (xp > silverMax) return PlayerTier.gold;
    if (xp > bronzeMax) return PlayerTier.silver;
    return PlayerTier.bronze;
  }

  static int getNextTierMinXp(int xp) {
    final tier = getTier(xp);
    switch (tier) {
      case PlayerTier.bronze:
        return bronzeMax + 1;
      case PlayerTier.silver:
        return silverMax + 1;
      case PlayerTier.gold:
        return goldMax + 1;
      case PlayerTier.platinum:
        return platinumMax + 1;
      case PlayerTier.emerald:
        return emeraldMax + 1;
      case PlayerTier.diamond:
        return xp; // Max tier
    }
  }

  static int getCurrentTierMinXp(int xp) {
    final tier = getTier(xp);
    switch (tier) {
      case PlayerTier.diamond:
        return emeraldMax + 1;
      case PlayerTier.emerald:
        return platinumMax + 1;
      case PlayerTier.platinum:
        return goldMax + 1;
      case PlayerTier.gold:
        return silverMax + 1;
      case PlayerTier.silver:
        return bronzeMax + 1;
      case PlayerTier.bronze:
        return 0;
    }
  }

  static double getProgress(int xp) {
    final tier = getTier(xp);
    if (tier == PlayerTier.diamond) return 1.0;
    
    final currentMin = getCurrentTierMinXp(xp).toDouble();
    final nextMin = getNextTierMinXp(xp).toDouble();
    
    if (nextMin == currentMin) return 1.0;
    
    final progress = (xp - currentMin) / (nextMin - 1 - currentMin);
    return progress.clamp(0.0, 1.0);
  }

  static String getTierName(PlayerTier tier) {
    switch (tier) {
      case PlayerTier.diamond:
        return 'Kim cương';
      case PlayerTier.emerald:
        return 'Lục bảo';
      case PlayerTier.platinum:
        return 'Cao thủ';
      case PlayerTier.gold:
        return 'Chuyên nghiệp';
      case PlayerTier.silver:
        return 'Bán chuyên';
      case PlayerTier.bronze:
        return 'Nhập môn';
    }
  }

  static String getTierEnglishName(PlayerTier tier) {
    switch (tier) {
      case PlayerTier.diamond:
        return 'Diamond';
      case PlayerTier.emerald:
        return 'Emerald';
      case PlayerTier.platinum:
        return 'Platinum';
      case PlayerTier.gold:
        return 'Gold';
      case PlayerTier.silver:
        return 'Silver';
      case PlayerTier.bronze:
        return 'Bronze';
    }
  }

  static Color getTierColor(PlayerTier tier) {
    switch (tier) {
      case PlayerTier.diamond:
        return const Color(0xFF007FFF); // Electric Blue
      case PlayerTier.emerald:
        return const Color(0xFF39FF14); // Neon Green
      case PlayerTier.platinum:
        return const Color(0xFF00E5FF); // Cyan/Platinum
      case PlayerTier.gold:
        return const Color(0xFFFFD700); // Gold
      case PlayerTier.silver:
        return const Color(0xFFC0C0C0); // Silver
      case PlayerTier.bronze:
        return const Color(0xFFCD7F32); // Bronze
    }
  }

  static IconData getTierIcon(PlayerTier tier) {
    switch (tier) {
      case PlayerTier.diamond:
        return Icons.auto_awesome_rounded;
      case PlayerTier.emerald:
        return Icons.diamond_rounded;
      case PlayerTier.platinum:
        return Icons.verified_rounded;
      case PlayerTier.gold:
        return Icons.emoji_events_rounded;
      case PlayerTier.silver:
        return Icons.workspace_premium_rounded;
      case PlayerTier.bronze:
        return Icons.shield_rounded;
    }
  }
}
