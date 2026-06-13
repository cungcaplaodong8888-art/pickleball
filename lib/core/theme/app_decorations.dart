import 'package:flutter/material.dart';
import 'modern_theme.dart';

/// Reusable BoxDecoration, ButtonStyle, and widget-level tokens
/// for the dark neon design system.
///
/// Usage:
///   Container(decoration: AppDecorations.card)
///   Container(decoration: AppDecorations.cardGlow)
///   ElevatedButton(style: AppButtonStyles.primary, ...)
class AppDecorations {
  AppDecorations._();

  // ── Cards ────────────────────────────────────────────────────

  /// Standard dark card — used in feed, dashboard, lists.
  static BoxDecoration get card => BoxDecoration(
        color: ModernTheme.surfaceD1,
        borderRadius: BorderRadius.circular(ModernTheme.r16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.06),
          width: 1,
        ),
      );

  /// Elevated dark card — modals, popups, bottom sheets.
  static BoxDecoration get cardElevated => BoxDecoration(
        color: ModernTheme.surfaceD2,
        borderRadius: BorderRadius.circular(ModernTheme.r16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
        boxShadow: ModernTheme.cardShadow,
      );

  /// Card with cyan glow border — selected state, highlighted items.
  static BoxDecoration get cardGlow => BoxDecoration(
        color: const Color(0xFF111C26),
        borderRadius: BorderRadius.circular(ModernTheme.r16),
        border: Border.all(
          color: ModernTheme.neonCyan.withValues(alpha: 0.35),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: ModernTheme.neonCyan.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      );

  /// Card with subtle cyan border — control bars, info panels.
  static BoxDecoration get cardSubtle => BoxDecoration(
        color: const Color(0xFF0D1820),
        borderRadius: BorderRadius.circular(ModernTheme.r12),
        border: Border.all(
          color: ModernTheme.neonCyan.withValues(alpha: 0.18),
          width: 1,
        ),
      );

  /// Map overlay panel — semi-transparent dark.
  static BoxDecoration get mapPanel => BoxDecoration(
        color: ModernTheme.surfaceD3,
        borderRadius: BorderRadius.circular(ModernTheme.r16),
        border: Border.all(
          color: ModernTheme.neonCyan.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: ModernTheme.neonCyan.withValues(alpha: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      );

  // ── Section containers ───────────────────────────────────────

  /// Section header background — used above card groups.
  static BoxDecoration get sectionHeader => BoxDecoration(
        color: ModernTheme.surfaceD1,
        border: Border(
          bottom: BorderSide(
            color: ModernTheme.neonCyan.withValues(alpha: 0.12),
            width: 1,
          ),
        ),
      );

  // ── Chips ────────────────────────────────────────────────────

  /// Cyan accent chip — court type, match type, amenity.
  static BoxDecoration get chipCyan => BoxDecoration(
        color: ModernTheme.neonCyan.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(ModernTheme.r8),
        border: Border.all(
          color: ModernTheme.neonCyan.withValues(alpha: 0.3),
          width: 1,
        ),
      );

  /// Green accent chip — active status, success.
  static BoxDecoration get chipGreen => BoxDecoration(
        color: ModernTheme.success.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(ModernTheme.r8),
        border: Border.all(
          color: ModernTheme.success.withValues(alpha: 0.35),
          width: 1,
        ),
      );

  /// Warning chip — pending, caution.
  static BoxDecoration get chipWarning => BoxDecoration(
        color: ModernTheme.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(ModernTheme.r8),
        border: Border.all(
          color: ModernTheme.warning.withValues(alpha: 0.35),
          width: 1,
        ),
      );

  /// Danger chip — error, hidden, deleted.
  static BoxDecoration get chipDanger => BoxDecoration(
        color: ModernTheme.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(ModernTheme.r8),
        border: Border.all(
          color: ModernTheme.error.withValues(alpha: 0.35),
          width: 1,
        ),
      );

  /// Neutral/muted chip — inactive, secondary info.
  static BoxDecoration get chipMuted => BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(ModernTheme.r8),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
      );

  // ── Status badges ────────────────────────────────────────────

  /// Pill-shaped status badge — active/visible.
  static BoxDecoration statusActive = BoxDecoration(
    color: ModernTheme.success.withValues(alpha: 0.14),
    borderRadius: BorderRadius.circular(999),
    border: Border.all(color: ModernTheme.success),
  );

  /// Pill-shaped status badge — hidden/inactive.
  static BoxDecoration statusHidden = BoxDecoration(
    color: ModernTheme.warning.withValues(alpha: 0.14),
    borderRadius: BorderRadius.circular(999),
    border: Border.all(color: ModernTheme.warning),
  );

  /// Pill-shaped status badge — error/danger.
  static BoxDecoration statusDanger = BoxDecoration(
    color: ModernTheme.error.withValues(alpha: 0.14),
    borderRadius: BorderRadius.circular(999),
    border: Border.all(color: ModernTheme.error),
  );

  // ── Input ────────────────────────────────────────────────────

  /// Dark input field background.
  static BoxDecoration get inputDark => BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(ModernTheme.r12),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 1,
        ),
      );

  // ── Dividers ─────────────────────────────────────────────────

  /// Subtle horizontal divider color for dark surfaces.
  static Color get dividerDark =>
      ModernTheme.neonCyan.withValues(alpha: 0.12);

  static Color get dividerSubtle =>
      Colors.white.withValues(alpha: 0.06);
}

/// Reusable ButtonStyle tokens for the dark neon design system.
class AppButtonStyles {
  AppButtonStyles._();

  // ── Primary ──────────────────────────────────────────────────

  /// Primary action — green brand color, full-width capable.
  static ButtonStyle get primary => ElevatedButton.styleFrom(
        backgroundColor: ModernTheme.brand,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r12),
        ),
        elevation: 0,
        textStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 14,
          letterSpacing: 0.3,
        ),
      );

  /// Primary cyan — for dark map/dashboard contexts.
  static ButtonStyle get primaryCyan => ElevatedButton.styleFrom(
        backgroundColor: ModernTheme.neonCyan,
        foregroundColor: const Color(0xFF0D1820),
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r12),
        ),
        elevation: 0,
        textStyle: const TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: 14,
          letterSpacing: 0.5,
        ),
      );

  // ── Secondary ────────────────────────────────────────────────

  /// Secondary outlined — cyan border on dark background.
  static ButtonStyle get secondary => OutlinedButton.styleFrom(
        foregroundColor: ModernTheme.neonCyan,
        side: BorderSide(
          color: ModernTheme.neonCyan.withValues(alpha: 0.5),
          width: 1.5,
        ),
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r12),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      );

  /// Secondary green — for positive actions (confirm, save).
  static ButtonStyle get secondaryGreen => OutlinedButton.styleFrom(
        foregroundColor: ModernTheme.success,
        side: BorderSide(
          color: ModernTheme.success.withValues(alpha: 0.5),
          width: 1.5,
        ),
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r12),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      );

  // ── Ghost ────────────────────────────────────────────────────

  /// Ghost — text-only, no border, subtle hover.
  static ButtonStyle get ghost => TextButton.styleFrom(
        foregroundColor: ModernTheme.neonCyan,
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r8),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      );

  /// Ghost muted — for cancel / dismiss actions.
  static ButtonStyle get ghostMuted => TextButton.styleFrom(
        foregroundColor: const Color(0xFF94A3B8),
        minimumSize: const Size(0, 40),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r8),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      );

  // ── Destructive ──────────────────────────────────────────────

  /// Destructive outlined — delete, remove actions.
  static ButtonStyle get destructive => OutlinedButton.styleFrom(
        foregroundColor: ModernTheme.error,
        side: BorderSide(
          color: ModernTheme.error.withValues(alpha: 0.5),
          width: 1.5,
        ),
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r12),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      );

  /// Destructive filled — high-emphasis delete.
  static ButtonStyle get destructiveFilled => ElevatedButton.styleFrom(
        backgroundColor: ModernTheme.error,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r12),
        ),
        elevation: 0,
        textStyle: const TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      );

  // ── Small variants ───────────────────────────────────────────

  /// Small primary — for inline actions inside cards.
  static ButtonStyle get smallPrimary => ElevatedButton.styleFrom(
        backgroundColor: ModernTheme.brand,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r8),
        ),
        elevation: 0,
        textStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      );

  /// Small cyan outlined — for map/dashboard inline actions.
  static ButtonStyle get smallCyan => OutlinedButton.styleFrom(
        foregroundColor: ModernTheme.neonCyan,
        side: BorderSide(
          color: ModernTheme.neonCyan.withValues(alpha: 0.4),
          width: 1,
        ),
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ModernTheme.r8),
        ),
        textStyle: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 11,
          letterSpacing: 0.3,
        ),
      );
}
