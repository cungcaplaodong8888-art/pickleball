// Design system barrel export.
//
// Import this single file to access the full design system:
//
//   import 'package:pickleball_app/core/theme/app_theme.dart';
//
// Then use:
//   AppColors        — semantic color aliases
//   AppSpacing       — spacing constants
//   AppRadius        — border radius constants
//   AppTextStyles    — named text styles
//   AppDecorations   — BoxDecoration tokens
//   AppButtonStyles  — ButtonStyle tokens
//   ModernTheme      — raw color/shadow/gradient primitives (legacy)
//   AppTypography    — Material TextTheme builder (used in main.dart)

export 'modern_theme.dart';
export 'app_typography.dart';
export 'app_text_styles.dart';
export 'app_decorations.dart';

// ── Semantic aliases ──────────────────────────────────────────────────────────
// These thin wrappers give intent-based names on top of ModernTheme primitives,
// making widget code self-documenting without a full migration.

import 'package:flutter/material.dart';
import 'modern_theme.dart';

/// Semantic color aliases — intent-based names for the dark neon palette.
///
/// Usage:
///   color: AppColors.primary        // neon cyan
///   color: AppColors.background     // deep black
///   color: AppColors.textPrimary    // white
///   color: AppColors.border         // subtle cyan border
abstract class AppColors {
  // ── Background layers ────────────────────────────────────────
  static const Color background   = ModernTheme.bgDark;       // #121212
  static const Color surfaceL1    = ModernTheme.surfaceD1;    // #1E1E1E
  static const Color surfaceL2    = ModernTheme.surfaceD2;    // #252525
  static const Color surfaceL3    = ModernTheme.surfaceD3;    // #2C2C2C
  static const Color surfaceMap   = Color(0xFF0D1820);        // deep navy for map UI
  static const Color surfaceCard  = Color(0xFF111C26);        // card on map/dashboard

  // ── Brand / Primary ──────────────────────────────────────────
  static const Color primary      = ModernTheme.neonCyan;     // #00E5FF
  static const Color primaryDim   = Color(0xFF00B8CC);        // dimmed cyan
  static const Color accent       = ModernTheme.brand;        // #10D876 green
  static const Color accentDim    = ModernTheme.brandDark;    // #0AB862

  // ── Text ─────────────────────────────────────────────────────
  static const Color textPrimary   = Colors.white;
  static const Color textSecondary = Color(0xFFCBD5E1);       // textOnDark700
  static const Color textMuted     = Color(0xFF64748B);       // text500
  static const Color textDisabled  = Color(0xFF334155);       // text700

  // ── Status ───────────────────────────────────────────────────
  static const Color success  = ModernTheme.success;          // #22C55E
  static const Color warning  = ModernTheme.warning;          // #F59E0B
  static const Color danger   = ModernTheme.error;            // #EF4444
  static const Color info     = ModernTheme.info;             // #3B82F6

  // ── Borders / Dividers ───────────────────────────────────────
  /// Subtle border for cards on dark background.
  static Color get border      => ModernTheme.neonCyan.withValues(alpha: 0.2);
  /// Stronger border for selected/highlighted elements.
  static Color get borderGlow  => ModernTheme.neonCyan.withValues(alpha: 0.45);
  /// Very subtle divider between list items.
  static Color get divider     => Colors.white.withValues(alpha: 0.06);
  /// Section divider with slight cyan tint.
  static Color get dividerCyan => ModernTheme.neonCyan.withValues(alpha: 0.12);
}

/// Spacing constants — 4pt grid.
///
/// Usage:
///   padding: EdgeInsets.all(AppSpacing.md)
///   SizedBox(height: AppSpacing.lg)
abstract class AppSpacing {
  static const double xs  = 4.0;
  static const double sm  = 8.0;
  static const double md  = 12.0;
  static const double base = 16.0;
  static const double lg  = 20.0;
  static const double xl  = 24.0;
  static const double xxl = 32.0;
  static const double xxxl = 48.0;

  // Named aliases for common use cases
  static const double cardPadding    = base;    // 16
  static const double sectionGap     = xl;      // 24
  static const double screenPadding  = base;    // 16
  static const double itemGap        = sm;      // 8
  static const double chipPadding    = xs;      // 4 (horizontal)
  static const double iconGap        = sm;      // 8 (icon + label)
}

/// Border radius constants.
///
/// Usage:
///   borderRadius: BorderRadius.circular(AppRadius.card)
abstract class AppRadius {
  static const double xs     = 4.0;
  static const double sm     = 6.0;
  static const double md     = 8.0;
  static const double chip   = 8.0;
  static const double button = 12.0;
  static const double card   = 16.0;
  static const double modal  = 20.0;
  static const double pill   = 999.0;

  static BorderRadius get cardBR   => BorderRadius.circular(card);
  static BorderRadius get buttonBR => BorderRadius.circular(button);
  static BorderRadius get chipBR   => BorderRadius.circular(chip);
  static BorderRadius get modalBR  => BorderRadius.circular(modal);
  static BorderRadius get pillBR   => BorderRadius.circular(pill);
  static BorderRadius get bottomSheetBR =>
      const BorderRadius.vertical(top: Radius.circular(modal));
}
