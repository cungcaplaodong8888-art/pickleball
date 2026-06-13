import 'package:flutter/material.dart';

class ModernTheme {
  // ── Brand ─────────────────────────────────────────────────────
  static const Color brand      = Color(0xFF10D876); // vibrant green
  static const Color brandDark  = Color(0xFF0AB862);
  static const Color brandLight = Color(0xFF4ADE8F);
  static const Color teal       = Color(0xFF06B6D4);
  static const Color electric   = Color(0xFF6366F1); // indigo accent
  static const Color neonCyan   = Color(0xFF00E5FF); // Cyberpunk Cyan
  static const Color neonLime   = Color(0xFFCCFF00); // Futuristic Lime

  // ── Surfaces ──────────────────────────────────────────────────
  static const Color bg          = Color(0xFF121212); // Forced Dark Background
  static const Color surfaceL1   = Color(0xFF1E1E1E); // Forced Dark Surface
  static const Color bgDark      = Color(0xFF121212); // Deep Cinematic Black
  static const Color surfaceD1   = Color(0xFF1E1E1E); // Elevated Dark Card
  static const Color surfaceD2   = Color(0xFF252525); // Sci-fi Elevated
  static const Color surfaceD3   = Color(0xFF2C2C2C); // Modal Dark
  static const Color glassBg     = Color(0x14FFFFFF); // glass tint

  // ── Text ──────────────────────────────────────────────────────
  static const Color text900 = Color(0xFF0D1B2A);
  static const Color text700 = Color(0xFF334155);
  static const Color text500 = Color(0xFF64748B);
  static const Color text300 = Color(0xFF94A3B8);
  static const Color textOnDark900 = Color(0xFFFFFFFF);
  static const Color textOnDark700 = Color(0xFFCBD5E1);
  static const Color textOnDark500 = Color(0xFF64748B);

  // ── Status ────────────────────────────────────────────────────
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error   = Color(0xFFEF4444);
  static const Color info    = Color(0xFF3B82F6);

  // ── Shadows ───────────────────────────────────────────────────
  static List<BoxShadow> get cardShadow => [
    BoxShadow(color: const Color(0x0A000000), blurRadius: 2, offset: const Offset(0, 1)),
    BoxShadow(color: const Color(0x12000000), blurRadius: 8, offset: const Offset(0, 4)),
    BoxShadow(color: const Color(0x06000000), blurRadius: 16, offset: const Offset(0, 8)),
  ];
  static List<BoxShadow> get elevatedShadow => [
    BoxShadow(color: const Color(0x10000000), blurRadius: 4, offset: const Offset(0, 2)),
    BoxShadow(color: const Color(0x18000000), blurRadius: 16, offset: const Offset(0, 8)),
    BoxShadow(color: const Color(0x0A000000), blurRadius: 32, offset: const Offset(0, 16)),
  ];
  static List<BoxShadow> glowShadow(Color color, {double intensity = 0.3}) => [
    BoxShadow(color: color.withValues(alpha: intensity * 0.6), blurRadius: 8, spreadRadius: 0),
    BoxShadow(color: color.withValues(alpha: intensity * 0.25), blurRadius: 20, spreadRadius: 4),
  ];
  static List<BoxShadow> get neonGlow => [
    BoxShadow(color: neonCyan.withValues(alpha: 0.5), blurRadius: 10, spreadRadius: 1),
    BoxShadow(color: neonCyan.withValues(alpha: 0.2), blurRadius: 25, spreadRadius: 2),
  ];

  // ── Gradients ─────────────────────────────────────────────────
  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFF10D876), Color(0xFF06B6D4)],
    begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const LinearGradient navyGradient = LinearGradient(
    colors: [Color(0xFF0F1928), Color(0xFF162236)],
    begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const LinearGradient nightGradient = LinearGradient(
    colors: [Color(0xFF080E1A), Color(0xFF0F2027)],
    begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const LinearGradient goldGradient = LinearGradient(
    colors: [Color(0xFFFFD700), Color(0xFFF59E0B)],
    begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const LinearGradient silverGradient = LinearGradient(
    colors: [Color(0xFFE2E8F0), Color(0xFF94A3B8)],
    begin: Alignment.topLeft, end: Alignment.bottomRight);

  // ── Hanoi Retro / Indochina ──────────────────────────────────
  // ── Cinematic Dark Overrides ──────────────────────────────────
  static const Color ivory       = Color(0xFF121212); // No more yellow
  static const Color mossGreen   = Color(0xFF00E5FF); // Neon Cyan override
  static const Color bordeaux    = Color(0xFF1E1E1E); 
  static const Color goldAccent  = Color(0xFF00E5FF); 
  static const Color ivoryDark   = Color(0xFF1E1E1E); 
  static const LinearGradient indochinaGradient = LinearGradient(
    colors: [Color(0xFF3A6B35), Color(0xFF2D5429)],
    begin: Alignment.topLeft, end: Alignment.bottomRight);

  // ── Aliases (legacy compat) ───────────────────────────────────
  static const Color accentGreen      = brand;
  static const Color accentTeal       = teal;
  static const Color accentOrange     = Color(0xFFF97316);
  static const Color accentAmber      = Color(0xFFF59E0B);
  static const Color primaryBlue      = info;
  static const Color purpleVibrant    = electric;
  static const Color textPremiumDark  = text900;
  static const Color textPremiumGray  = text500;
  static const Color textSecondary    = text300;
  static const Color errorColor       = error;
  static const Color successColor     = success;
  static const Color warningColor     = warning;
  static const Color infoColor        = info;
  static const Color darkBg           = bgDark;
  static const Color surfaceDark      = surfaceD1;
  static const Color cardDark         = surfaceD2;
  static const Color lightBg          = bg;
  static const Color surfaceWhite     = surfaceL1;
  static const LinearGradient primaryGradient = brandGradient;
  static const LinearGradient accentGradient  = brandGradient;
  static const LinearGradient darkGradient    = navyGradient;

  // ── Spacing scale ─────────────────────────────────────────────
  static const double sp2  = 2.0;
  static const double sp4  = 4.0;
  static const double sp8  = 8.0;
  static const double sp12 = 12.0;
  static const double sp16 = 16.0;
  static const double sp20 = 20.0;
  static const double sp24 = 24.0;
  static const double sp32 = 32.0;
  static const double sp48 = 48.0;
  static const double spXS = 4.0;
  static const double spS  = 8.0;
  static const double spM  = 16.0;
  static const double spL  = 24.0;
  static const double spXL = 32.0;

  // ── Radii ─────────────────────────────────────────────────────
  static const double r4  = 4.0;
  static const double r6  = 6.0;
  static const double r8  = 8.0;
  static const double r10 = 10.0;
  static const double r12 = 12.0;
  static const double r16 = 16.0;
  static const double r20 = 20.0;
  static const double r24 = 24.0;
  static const double r32 = 32.0;
  static const double rS  = 8.0;
  static const double rM  = 14.0;
  static const double rL  = 20.0;
  static const double rXL = 28.0;
  static const double radiusSmall  = 8.0;
  static const double radiusMedium = 14.0;
  static const double radiusLarge  = 20.0;
  static BoxShadow get shadowMedium =>
      BoxShadow(color: const Color(0x1A000000), blurRadius: 8, offset: const Offset(0, 4));
  static BoxShadow get shadowLarge =>
      BoxShadow(color: const Color(0x26000000), blurRadius: 20, offset: const Offset(0, 8));
  static BoxShadow get glowGreen =>
      BoxShadow(color: brand.withValues(alpha: 0.35), blurRadius: 20, spreadRadius: 2);
  static BoxDecoration glassStyle({double opacity = 0.6, double radius = 24.0}) => BoxDecoration(
    color: Colors.black.withValues(alpha: opacity),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: Colors.white.withValues(alpha: 0.1), width: 1),
  );
  static const RadialGradient vignetteGradient = RadialGradient(
    colors: [Colors.transparent, Colors.black],
    stops: [0.6, 1.0],
    center: Alignment.center,
    radius: 1.2,
  );

  // ── Adaptive helpers ──────────────────────────────────────────
  static Color surface(BuildContext ctx) =>
      _dark(ctx) ? surfaceD1 : surfaceL1;
  static Color surfaceElevated(BuildContext ctx) =>
      _dark(ctx) ? surfaceD2 : const Color(0xFFF8FAFC);
  static Color bg_(BuildContext ctx) =>
      _dark(ctx) ? bgDark : bg;
  static Color text(BuildContext ctx) =>
      _dark(ctx) ? textOnDark900 : text900;
  static Color textGray(BuildContext ctx) =>
      _dark(ctx) ? textOnDark500 : text500;
  static Color divider(BuildContext ctx) =>
      _dark(ctx) ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
  static bool _dark(BuildContext ctx) =>
      Theme.of(ctx).brightness == Brightness.dark;

  // ── Rank system ───────────────────────────────────────────────
  static RankStyle rankStyle(String rank) {
    switch (rank) {
      case 'Diamond': return RankStyle(
        color: const Color(0xFF67E8F9), icon: '💎', minElo: 1600,
        gradient: const LinearGradient(
            colors: [Color(0xFF67E8F9), Color(0xFF818CF8)]),
        glow: const Color(0xFF67E8F9));
      case 'Platinum': return RankStyle(
        color: const Color(0xFF94A3B8), icon: '🔷', minElo: 1400,
        gradient: const LinearGradient(
            colors: [Color(0xFFB0C4DE), Color(0xFF7C8FAC)]),
        glow: const Color(0xFF94A3B8));
      case 'Gold': return RankStyle(
        color: const Color(0xFFFFD700), icon: '🥇', minElo: 1200,
        gradient: goldGradient,
        glow: const Color(0xFFFFD700));
      case 'Silver': return RankStyle(
        color: const Color(0xFF9CA3AF), icon: '🥈', minElo: 1100,
        gradient: silverGradient,
        glow: const Color(0xFF9CA3AF));
      default: return RankStyle(
        color: const Color(0xFFCD7F32), icon: '🥉', minElo: 0,
        gradient: const LinearGradient(
            colors: [Color(0xFFCD7F32), Color(0xFF92400E)]),
        glow: const Color(0xFFCD7F32));
    }
  }
}

class RankStyle {
  final Color color, glow;
  final LinearGradient gradient;
  final String icon;
  final int minElo;
  const RankStyle({
    required this.color, required this.icon,
    required this.minElo, required this.gradient,
    required this.glow,
  });
}
