import 'package:flutter/material.dart';
import '../../core/services/app_sound_service.dart';
import '../../core/theme/modern_theme.dart';

class AchievementOverlay extends StatefulWidget {
  final String badgeName;
  final VoidCallback onDismiss;
  const AchievementOverlay({super.key, required this.badgeName, required this.onDismiss});
  @override
  State<AchievementOverlay> createState() => _AchievementOverlayState();
}

class _AchievementOverlayState extends State<AchievementOverlay> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    AppSoundService.play(AppSound.achievementUnlocked);
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _scaleAnim = CurvedAnimation(parent: _controller, curve: Curves.elasticOut);
    _controller.forward();
    Future.delayed(const Duration(seconds: 3), widget.onDismiss);
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 80, left: 0, right: 0,
      child: Center(
        child: ScaleTransition(
          scale: _scaleAnim,
          child: GestureDetector(
            onTap: widget.onDismiss,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                color: ModernTheme.textPremiumDark,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [ModernTheme.shadowLarge],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.emoji_events, color: Colors.amber, size: 32),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Achievement Unlocked!', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)),
                  Text(widget.badgeName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
