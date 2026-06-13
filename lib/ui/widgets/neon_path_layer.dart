import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/theme/modern_theme.dart';

class NeonPathLayer extends StatefulWidget {
  final LatLng? from;
  final LatLng? to;
  const NeonPathLayer({super.key, this.from, this.to});

  @override
  State<NeonPathLayer> createState() => _NeonPathLayerState();
}

class _NeonPathLayerState extends State<NeonPathLayer>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.from == null || widget.to == null) return const SizedBox.shrink();

    final points = [widget.from!, widget.to!];

    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) => Stack(
        children: [
          // Glow base line
          PolylineLayer(
            polylines: [
              Polyline(
                points: points,
                strokeWidth: 6.0,
                color: ModernTheme.neonCyan.withValues(alpha: 0.2),
              ),
            ],
          ),
          // Animated dashed line using CustomPainter overlay
          Positioned.fill(
            child: IgnorePointer(
              child: _DashAnimationOverlay(
                animation: _controller,
                fromPoint: widget.from!,
                toPoint: widget.to!,
              ),
            ),
          ),
          // Sharp center line
          PolylineLayer(
            polylines: [
              Polyline(
                points: points,
                strokeWidth: 1.5,
                color: ModernTheme.neonCyan.withValues(alpha: 0.9),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashAnimationOverlay extends StatelessWidget {
  final Animation<double> animation;
  final LatLng fromPoint;
  final LatLng toPoint;

  const _DashAnimationOverlay({
    required this.animation,
    required this.fromPoint,
    required this.toPoint,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedNeonPainter(
        progress: animation.value,
        from: fromPoint,
        to: toPoint,
      ),
    );
  }
}

// Simplified: draws animated "pulse" dots along the path on screen-space
class _DashedNeonPainter extends CustomPainter {
  final double progress;
  final LatLng from;
  final LatLng to;

  _DashedNeonPainter({
    required this.progress,
    required this.from,
    required this.to,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw a radially animated glow dot at the progress position
    // We draw in screen-normalized space centered on the canvas
    final cx = size.width / 2 + (to.longitude - from.longitude) * progress * 40;
    final cy = size.height / 2 - (to.latitude - from.latitude) * progress * 40;

    final paint = Paint()
      ..color = ModernTheme.neonCyan.withValues(alpha: (1.0 - progress) * 0.8)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0);
    canvas.drawCircle(Offset(cx, cy), 8.0 * (0.5 + progress * 0.5), paint);
  }

  @override
  bool shouldRepaint(_DashedNeonPainter oldDelegate) => true;
}

/// A simple PolylineLayer showing a neon glow path between two LatLng points.
class GlowPolylineLayer extends StatelessWidget {
  final List<LatLng> points;
  const GlowPolylineLayer({super.key, required this.points});

  List<LatLng> _smoothPoints(List<LatLng> pts) {
    if (pts.length < 3) return pts;
    final res = <LatLng>[pts.first];
    for (int i = 1; i < pts.length - 1; i++) {
      final p1 = pts[i - 1];
      final p2 = pts[i];
      final p3 = pts[i + 1];
      
      // Interpolate points to "round" the corner at p2
      final corner1 = LatLng(
        p2.latitude + (p1.latitude - p2.latitude) * 0.15,
        p2.longitude + (p1.longitude - p2.longitude) * 0.15,
      );
      final corner2 = LatLng(
        p2.latitude + (p3.latitude - p2.latitude) * 0.15,
        p2.longitude + (p3.longitude - p2.longitude) * 0.15,
      );
      res.add(corner1);
      res.add(p2); // Middle point for midpoint sharp turn
      res.add(corner2);
    }
    res.add(pts.last);
    return res;
  }

  @override
  Widget build(BuildContext context) {
    if (points.length < 2) return const SizedBox.shrink();
    final smooth = _smoothPoints(points);

    return Stack(
      children: [
        // ── 01. Atmospheric Ambient Glow (24px) ──────────
        PolylineLayer(
          polylines: [
            Polyline(
              points: smooth,
              strokeWidth: 28.0,
              color: const Color(0xFFFF4D9D).withValues(alpha: 0.10),
            ),
          ],
        ),
        // ── 02. Fiber Optic Borders (8px) ───────────────
        PolylineLayer(
          polylines: [
            Polyline(
              points: smooth,
              strokeWidth: 16.0,
              color: ModernTheme.neonCyan.withValues(alpha: 0.18),
            ),
          ],
        ),
        // ── 03. Core High-Density Fiber (1.5px) ──────────
        PolylineLayer(
          polylines: [
            Polyline(
              points: smooth,
              strokeWidth: 8.0,
              color: const Color(0xFF3DF6FF).withValues(alpha: 0.72),
            ),
          ],
        ),
        PolylineLayer(
          polylines: [
            Polyline(
              points: smooth,
              strokeWidth: 2.4,
              color: Colors.white,
            ),
          ],
        ),
        PolylineLayer(
          polylines: [
            Polyline(
              points: smooth,
              strokeWidth: 1.0,
              color: const Color(0xFFFF8EC6).withValues(alpha: 0.85),
            ),
          ],
        ),
      ],
    );
  }
}
