import 'package:flutter/material.dart';
import '../../core/theme/modern_theme.dart';
import 'particle_overlay.dart';

class MapHudOverlay extends StatelessWidget {
  final Widget? child;

  const MapHudOverlay({super.key, this.child});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (child != null) child!,
        // Vignette Overlay - darkens corners for cinematic focus
        IgnorePointer(
          child: Container(
            decoration: const BoxDecoration(
              gradient: ModernTheme.vignetteGradient,
            ),
          ),
        ),
        // Scan Line Grid Overlay - CRT/tactical monitor feel
        IgnorePointer(
          child: CustomPaint(
            size: Size.infinite,
            painter: _ScanLinePainter(),
          ),
        ),
        // Animated Particle System - floating glitch particles
        const ParticleOverlay(particleCount: 20),
      ],
    );
  }
}

class _ScanLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 1.0;

    for (double i = 0; i < size.height; i += 4) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }
    
    // Subtle vertical grid lines (cyan tint)
    final gridPaint = Paint()
      ..color = ModernTheme.neonCyan.withValues(alpha: 0.015)
      ..strokeWidth = 0.5;
    for (double i = 0; i < size.width; i += 40) {
      canvas.drawLine(Offset(i, 0), Offset(i, size.height), gridPaint);
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}
