import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

class SmoothLatLngTween extends Tween<LatLng> {
  SmoothLatLngTween({required super.begin, required super.end});

  @override
  LatLng lerp(double t) {
    final beginValue = begin!;
    final endValue = end!;
    return LatLng(
      beginValue.latitude + (endValue.latitude - beginValue.latitude) * t,
      beginValue.longitude + (endValue.longitude - beginValue.longitude) * t,
    );
  }
}

class LiveUserMarker extends StatelessWidget {
  final double pulseValue;
  final double headingDegrees;
  final double size;

  const LiveUserMarker({
    super.key,
    required this.pulseValue,
    required this.headingDegrees,
    this.size = 68,
  });

  @override
  Widget build(BuildContext context) {
    final rippleScale = 0.55 + (pulseValue * 0.9);
    final rippleOpacity = 0.24 * (1 - pulseValue);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Transform.scale(
            scale: rippleScale,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF1A73E8).withValues(alpha: rippleOpacity),
                border: Border.all(
                  color: const Color(0xFF1A73E8).withValues(
                    alpha: math.max(0.12, rippleOpacity * 1.4),
                  ),
                  width: 2,
                ),
              ),
            ),
          ),
          Container(
            width: size * 0.28,
            height: size * 0.28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF1A73E8).withValues(alpha: 0.35),
                  blurRadius: 14,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Center(
              child: Container(
                width: size * 0.18,
                height: size * 0.18,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF1A73E8),
                ),
              ),
            ),
          ),
          Transform.rotate(
            angle: headingDegrees * math.pi / 180,
            child: Transform.translate(
              offset: Offset(0, -size * 0.24),
              child: Container(
                width: size * 0.34,
                height: size * 0.34,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A73E8),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.4),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF1A73E8).withValues(alpha: 0.45),
                      blurRadius: 12,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.navigation_rounded,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
