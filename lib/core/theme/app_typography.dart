import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'modern_theme.dart';

class AppTypography {
  static TextTheme buildTextTheme(bool isDark) {
    final base = isDark ? Colors.white : ModernTheme.text900;
    final muted = isDark ? ModernTheme.textOnDark500 : ModernTheme.text500;

    return TextTheme(
      displayLarge:  GoogleFonts.poppins(fontSize: 57, fontWeight: FontWeight.w800, color: base, height: 1.1, letterSpacing: -1.5),
      displayMedium: GoogleFonts.poppins(fontSize: 45, fontWeight: FontWeight.w800, color: base, height: 1.15, letterSpacing: -1),
      displaySmall:  GoogleFonts.poppins(fontSize: 36, fontWeight: FontWeight.w700, color: base, height: 1.2),
      headlineLarge: GoogleFonts.poppins(fontSize: 28, fontWeight: FontWeight.w700, color: base, height: 1.25, letterSpacing: -0.5),
      headlineMedium:GoogleFonts.poppins(fontSize: 22, fontWeight: FontWeight.w700, color: base, height: 1.3),
      headlineSmall: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.w700, color: base, height: 1.35),
      titleLarge:    GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600, color: base, height: 1.4),
      titleMedium:   GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: base, height: 1.45),
      titleSmall:    GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: base, height: 1.5),
      bodyLarge:     GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w400, color: base, height: 1.55),
      bodyMedium:    GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w400, color: base, height: 1.5),
      bodySmall:     GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w400, color: muted, height: 1.5),
      labelLarge:    GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: base, letterSpacing: 0.1),
      labelMedium:   GoogleFonts.inter(fontSize: 11, fontWeight: FontWeight.w600, color: muted, letterSpacing: 0.5),
      labelSmall:    GoogleFonts.inter(fontSize: 10, fontWeight: FontWeight.w700, color: muted, letterSpacing: 0.8),
    );
  }
}
