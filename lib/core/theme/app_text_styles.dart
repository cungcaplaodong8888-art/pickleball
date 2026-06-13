import 'package:flutter/material.dart';
import 'modern_theme.dart';

/// Named semantic text styles for the dark neon UI.
///
/// Usage:
///   Text('Bảng điều khiển', style: AppTextStyles.screenTitle)
///   Text('Tổng quan', style: AppTextStyles.sectionTitle)
///
/// All styles are designed for dark backgrounds (bgDark / surfaceD1).
/// For light contexts, override `color` explicitly.
class AppTextStyles {
  AppTextStyles._();

  // ── Screen / Page level ──────────────────────────────────────

  /// Top-level screen title in AppBar or hero area.
  /// e.g. "Bảng điều khiển", "Bản đồ sân"
  static const TextStyle screenTitle = TextStyle(
    fontSize: 16,
    fontWeight: FontWeight.w900,
    color: ModernTheme.neonCyan,
    letterSpacing: 1.5,
    fontFamily: 'monospace',
  );

  /// Large display heading — used in hero cards or stat blocks.
  static const TextStyle displayLarge = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w900,
    color: Colors.white,
    letterSpacing: -0.5,
    height: 1.2,
  );

  static const TextStyle displayMedium = TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w800,
    color: Colors.white,
    letterSpacing: -0.3,
    height: 1.25,
  );

  // ── Section level ────────────────────────────────────────────

  /// Section header inside a tab or card group.
  /// e.g. "Hoạt động gần đây", "Báo cáo cuối ngày"
  static const TextStyle sectionTitle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w800,
    color: ModernTheme.neonCyan,
    letterSpacing: 1.2,
    fontFamily: 'monospace',
  );

  /// Sub-section label, slightly smaller.
  static const TextStyle sectionSubtitle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: ModernTheme.neonCyan,
    letterSpacing: 0.8,
    fontFamily: 'monospace',
  );

  // ── Card level ───────────────────────────────────────────────

  /// Primary label inside a card — court name, match title, etc.
  static const TextStyle cardTitle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w900,
    color: Colors.white,
    letterSpacing: 0.3,
    fontFamily: 'monospace',
  );

  /// Secondary label inside a card — address, subtitle.
  static const TextStyle cardSubtitle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: Color(0xFF94A3B8), // text300
    letterSpacing: 0.2,
    fontFamily: 'monospace',
  );

  // ── Body ─────────────────────────────────────────────────────

  /// Standard body text — feed posts, descriptions.
  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w400,
    color: Colors.white,
    height: 1.55,
  );

  /// Slightly smaller body — secondary info, notes.
  static const TextStyle bodySmall = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    color: Color(0xFFCBD5E1), // textOnDark700
    height: 1.5,
  );

  // ── Caption / Meta ───────────────────────────────────────────

  /// Caption — timestamps, counts, short labels.
  static const TextStyle caption = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: Color(0xFF64748B), // text500
    letterSpacing: 0.2,
  );

  /// Tiny meta — chip labels, badge text, monospace data.
  static const TextStyle meta = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w700,
    color: Color(0xFF64748B),
    letterSpacing: 0.8,
    fontFamily: 'monospace',
  );

  /// Monospace data label — scores, stats, IDs.
  static const TextStyle monoData = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: ModernTheme.neonCyan,
    letterSpacing: 0.5,
    fontFamily: 'monospace',
  );

  // ── Status / Accent ──────────────────────────────────────────

  /// Positive value — revenue, success count.
  static const TextStyle valuePositive = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w900,
    color: ModernTheme.neonCyan,
    letterSpacing: -0.5,
    fontFamily: 'monospace',
  );

  /// Warning / alert label.
  static const TextStyle valueWarning = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: Color(0xFFF59E0B),
    letterSpacing: 0.2,
  );

  /// Danger / error label.
  static const TextStyle valueDanger = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: Color(0xFFEF4444),
    letterSpacing: 0.2,
  );

  // ── Button labels ────────────────────────────────────────────

  static const TextStyle buttonPrimary = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w800,
    color: Colors.white,
    letterSpacing: 0.3,
  );

  static const TextStyle buttonSecondary = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    color: ModernTheme.neonCyan,
    letterSpacing: 0.2,
  );

  static const TextStyle buttonSmall = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: ModernTheme.neonCyan,
    letterSpacing: 0.5,
    fontFamily: 'monospace',
  );

  // ── Helpers ──────────────────────────────────────────────────

  /// Copy a style with a different color — convenience shorthand.
  static TextStyle withColor(TextStyle base, Color color) =>
      base.copyWith(color: color);

  /// Copy a style with opacity applied to its color.
  static TextStyle withOpacity(TextStyle base, double opacity) =>
      base.copyWith(color: base.color?.withValues(alpha: opacity));
}
