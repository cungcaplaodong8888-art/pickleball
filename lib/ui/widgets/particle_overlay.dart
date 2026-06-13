import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/modern_theme.dart';

class ParticleOverlay extends StatefulWidget {
  final int particleCount;
  const ParticleOverlay({super.key, this.particleCount = 30});

  @override
  State<ParticleOverlay> createState() => _ParticleOverlayState();
}

class _ParticleOverlayState extends State<ParticleOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late List<_Particle> _particles;
  final _rand = math.Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 20),
    )..repeat();
    _particles = List.generate(
      widget.particleCount,
      (_) => _Particle.random(_rand),
    );
    _controller.addListener(() {
      for (final p in _particles) {
        p.update(0.0016, _rand);
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ParticlePainter(particles: _particles),
      ),
    );
  }
}

class _Particle {
  double x, y, vx, vy, size, opacity;
  Color color;

  _Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.size,
    required this.opacity,
    required this.color,
  });

  static _Particle random(math.Random rand) {
    final colors = [
      ModernTheme.neonCyan,
      const Color(0xFF00FFA3),
      Colors.white,
      const Color(0xFF7A00FF),
    ];
    return _Particle(
      x: rand.nextDouble(),
      y: rand.nextDouble(),
      vx: (rand.nextDouble() - 0.5) * 0.00008,
      vy: (rand.nextDouble() - 0.5) * 0.00012,
      size: rand.nextDouble() * 2.5 + 0.5,
      opacity: rand.nextDouble() * 0.5 + 0.1,
      color: colors[rand.nextInt(colors.length)],
    );
  }

  void update(double dt, math.Random rand) {
    x += vx;
    y += vy;
    opacity = (opacity - 0.002).clamp(0.0, 1.0);
    if (opacity <= 0.05 || x < 0 || x > 1 || y < 0 || y > 1) {
      final p = _Particle.random(rand);
      x = p.x;
      y = p.y;
      vx = p.vx;
      vy = p.vy;
      size = p.size;
      opacity = p.opacity;
      color = p.color;
    }
  }
}

class _ParticlePainter extends CustomPainter {
  final List<_Particle> particles;
  _ParticlePainter({required this.particles});

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in particles) {
      final paint = Paint()
        ..color = p.color.withValues(alpha: p.opacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0);
      canvas.drawCircle(
        Offset(p.x * size.width, p.y * size.height),
        p.size,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ParticlePainter oldDelegate) => true;
}
