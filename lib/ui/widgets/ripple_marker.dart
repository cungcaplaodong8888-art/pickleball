import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class RippleMarker extends StatefulWidget {
  final int count;
  final VoidCallback? onTap;
  final bool isSelected;
  final bool isScanned;

  const RippleMarker({
    super.key,
    required this.count,
    required this.onTap,
    this.isSelected = false,
    this.isScanned = false,
  });

  @override
  State<RippleMarker> createState() => _RippleMarkerState();
}

class _RippleMarkerState extends State<RippleMarker>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late AnimationController _glitchController;
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    _glitchController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
  }

  @override
  void didUpdateWidget(RippleMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isScanned && !oldWidget.isScanned) {
      _glitchController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _glitchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final markerBody = SizedBox(
      width: 48,
      height: 48,
      child: AnimatedBuilder(
        animation: _glitchController,
        builder: (context, child) {
          final glitchVal = _glitchController.value;
          final offset = glitchVal > 0 && glitchVal < 1.0
              ? Offset(_random.nextDouble() * 4 - 2, _random.nextDouble() * 4 - 2)
              : Offset.zero;

          // Selected: scale up slightly + use accent green tint
          final markerColor = widget.isSelected
              ? AppColors.accent
              : AppColors.primary;

          return Transform.translate(
            offset: offset,
            child: AnimatedScale(
              scale: widget.isSelected ? 1.25 : 1.0,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutBack,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Ripple Overlays
                  AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          _buildRipple(1.0, _controller.value, markerColor),
                          _buildRipple(0.5, (_controller.value + 0.5) % 1.0, markerColor),
                        ],
                      );
                    },
                  ),
                  // Central Pin HUD
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: glitchVal > 0
                          ? markerColor.withValues(alpha: 1.0 - glitchVal)
                          : (widget.isSelected
                              ? markerColor.withValues(alpha: 0.18)
                              : AppColors.background),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: glitchVal > 0 ? Colors.white : markerColor,
                        width: widget.isSelected ? 2.5 : 2,
                      ),
                      boxShadow: widget.isSelected
                          ? [
                              BoxShadow(
                                color: markerColor.withValues(alpha: 0.45),
                                blurRadius: 12,
                                spreadRadius: 1,
                              ),
                            ]
                          : ModernTheme.neonGlow,
                    ),
                    child: Center(
                      child: Text(
                        '${widget.count}',
                        style: TextStyle(
                          color: glitchVal > 0 ? Colors.white : markerColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                  // Triangle Pointer
                  Positioned(
                    bottom: 0,
                    child: Icon(
                      Icons.arrow_drop_down,
                      color: glitchVal > 0 ? Colors.white : markerColor,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (widget.onTap == null) {
      return markerBody;
    }

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: markerBody,
    );
  }

  Widget _buildRipple(double startScale, double progress, Color color) {
    final scale = progress * 2.5;
    final opacity = 1.0 - progress;

    return Container(
      width: 44 * scale,
      height: 44 * scale,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: color.withValues(alpha: opacity * 0.4),
          width: 1.5,
        ),
      ),
    );
  }
}
