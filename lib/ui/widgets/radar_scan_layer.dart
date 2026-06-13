import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/theme/modern_theme.dart';

class RadarScanLayer extends StatelessWidget {
  final LatLng? userPosition;
  final double animationValue; // 0.0 to 1.0 from a 3s Pulse
  final List<LatLng>? route;

  const RadarScanLayer({
    super.key,
    this.userPosition,
    required this.animationValue,
    this.route,
  });

  @override
  Widget build(BuildContext context) {
    if (userPosition == null) return const SizedBox.shrink();

    return MobileLayerTransformer(
      child: CustomPaint(
        painter: _RadarPainter(
          center: userPosition!,
          progress: animationValue,
          route: route,
          mapState: MapCamera.of(context),
        ),
        size: Size.infinite,
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final LatLng center;
  final double progress;
  final List<LatLng>? route;
  final MapCamera mapState;

  _RadarPainter({
    required this.center,
    required this.progress,
    this.route,
    required this.mapState,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final offset = mapState.getOffsetFromOrigin(center);
    
    // ── 01. Radar Pulse Ring ──────────────────────────
    final maxRadius = 300.0; // Screen pixels
    final ringRadius = progress * maxRadius;
    final ringOpacity = (1.0 - progress).clamp(0.0, 1.0);

    final ringPaint = Paint()
      ..color = ModernTheme.neonCyan.withValues(alpha: ringOpacity * 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0);

    canvas.drawCircle(offset, ringRadius, ringPaint);

    // Subtle second ring
    if (progress > 0.3) {
      final innerProgress = (progress - 0.3) / 0.7;
      final innerRadius = innerProgress * maxRadius;
      final innerOpacity = (1.0 - innerProgress).clamp(0.0, 1.0);
      canvas.drawCircle(offset, innerRadius, ringPaint..color = ModernTheme.neonCyan.withValues(alpha: innerOpacity * 0.15));
    }

    // ── 02. Trajectory Projection (Vector 50m) ───────
    if (route != null && route!.length > 1) {
      // Find direction from user to first route point or next segment
      final nextPoint = route![1]; 
      final bear = _calculateBearing(center, nextPoint);
      
      // Project 50m in that direction (approx 0.00045 degree)
      const dist = 0.00045; 
      final projectedLat = center.latitude + dist * cos(bear);
      final projectedLon = center.longitude + dist * sin(bear);
      final projectedLatLng = LatLng(projectedLat, projectedLon);
      
      final projOffset = mapState.getOffsetFromOrigin(projectedLatLng);
      
      final vectorPaint = Paint()
        ..color = ModernTheme.neonCyan.withValues(alpha: 0.4)
        ..strokeWidth = 1.0
        ..style = PaintingStyle.stroke;
        
      // Dash effect for vector
      _drawDashedLine(canvas, offset, projOffset, vectorPaint);
      
      // Tip of vector
      canvas.drawCircle(projOffset, 2.0, vectorPaint..style = PaintingStyle.fill..color = ModernTheme.neonCyan);
    }
  }

  double _calculateBearing(LatLng start, LatLng end) {
    return atan2(end.longitude - start.longitude, end.latitude - start.latitude);
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    const dashWidth = 5.0;
    const dashSpace = 5.0;
    double distance = (p2 - p1).distance;
    double currentDist = 0;
    
    while (currentDist < distance) {
      canvas.drawLine(
        Offset.lerp(p1, p2, currentDist / distance)!,
        Offset.lerp(p1, p2, min(currentDist + dashWidth, distance) / distance)!,
        paint,
      );
      currentDist += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(_RadarPainter oldDelegate) => true;
}
