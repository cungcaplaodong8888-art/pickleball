import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../core/theme/modern_theme.dart';

class CinematicVfxOverlay extends StatefulWidget {
  final bool showScanlines;
  final bool showParticles;

  const CinematicVfxOverlay({
    super.key,
    this.showScanlines = true,
    this.showParticles = true,
  });

  @override
  State<CinematicVfxOverlay> createState() => _CinematicVfxOverlayState();
}

class _CinematicVfxOverlayState extends State<CinematicVfxOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  final List<_Particle> _particles = [];
  final math.Random _random = math.Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 10),
    )..repeat();

    if (widget.showParticles) {
      _initParticles();
    }
  }

  void _initParticles() {
    for (int i = 0; i < 40; i++) {
      _particles.add(_Particle(
        x: _random.nextDouble(),
        y: _random.nextDouble(),
        size: _random.nextDouble() * 2 + 0.5,
        speed: _random.nextDouble() * 0.02 + 0.005,
        opacity: _random.nextDouble() * 0.4 + 0.1,
      ));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: Stack(
          children: [
            if (widget.showParticles)
              AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _ParticlePainter(
                      particles: _particles,
                      progress: _controller.value,
                    ),
                    size: Size.infinite,
                  );
                },
              ),
            if (widget.showScanlines)
              const _ScanlineOverlay(),
            // Layered vignette for a subtle cinematic tunnel-vision effect.
            Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 0.92,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.08),
                    Colors.black.withValues(alpha: 0.32),
                    Colors.black.withValues(alpha: 0.58),
                  ],
                  stops: const [0.52, 0.72, 0.88, 1.0],
                ),
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                gradient: ModernTheme.vignetteGradient,
              ),
            ),
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    ModernTheme.neonCyan.withValues(alpha: 0.035),
                    Colors.transparent,
                    const Color(0xFFFF4D9D).withValues(alpha: 0.03),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Particle {
  double x, y, size, speed, opacity;
  _Particle({
    required this.x,
    required this.y,
    required this.size,
    required this.speed,
    required this.opacity,
  });
}

class _ParticlePainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;

  _ParticlePainter({required this.particles, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;

    for (var p in particles) {
      // Calculate current position with wrap-around
      final currentY = (p.y - (progress * p.speed)) % 1.0;
      final offset = Offset(p.x * size.width, currentY * size.height);
      
      // Floating effect: slight horizontal oscillation
      final dx = math.sin(progress * math.pi * 2 + p.x * 10) * 5;
      
      paint.color = ModernTheme.neonCyan.withValues(alpha: p.opacity);
      canvas.drawCircle(offset.translate(dx, 0), p.size, paint);
      
      // Add a tiny glow to some particles
      if (p.size > 2.0) {
        canvas.drawCircle(
          offset.translate(dx, 0),
          p.size * 2,
          paint..color = ModernTheme.neonCyan.withValues(alpha: p.opacity * 0.3)
               ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _ScanlineOverlay extends StatelessWidget {
  const _ScanlineOverlay();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ScanlinePainter(),
      size: Size.infinite,
    );
  }
}

class _ScanlinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 1.0;

    // Fixed horizontal lines (classic CRT feel)
    for (double i = 0; i < size.height; i += 4) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }

    // Subtle darkening on the edges of the lines
    final gradientPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, size.height),
        [
          Colors.black.withValues(alpha: 0.05),
          Colors.transparent,
          Colors.black.withValues(alpha: 0.05),
        ],
        [0.0, 0.5, 1.0],
      );
    canvas.drawRect(Offset.zero & size, gradientPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
