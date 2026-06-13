import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _logoCtrl;
  late AnimationController _textCtrl;
  late Animation<double> _logoScale;
  late Animation<double> _logoRotate;
  late Animation<double> _textFade;
  late Animation<Offset> _textSlide;
  late Animation<double> _glowPulse;

  @override
  void initState() {
    super.initState();

    _logoCtrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 900));
    _textCtrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 600));

    _logoScale = CurvedAnimation(parent: _logoCtrl, curve: Curves.elasticOut);
    _logoRotate = Tween(begin: -0.08, end: 0.0).animate(
        CurvedAnimation(parent: _logoCtrl, curve: Curves.easeOutBack));
    _glowPulse = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.12), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.12, end: 1.0), weight: 50),
    ]).animate(CurvedAnimation(parent: _logoCtrl, curve: Curves.easeInOut));

    _textFade = CurvedAnimation(parent: _textCtrl, curve: Curves.easeOut);
    _textSlide = Tween(begin: const Offset(0, 0.3), end: Offset.zero).animate(
        CurvedAnimation(parent: _textCtrl, curve: Curves.easeOutCubic));

    _startSequence();
  }

  Future<void> _startSequence() async {
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted) return;
    _logoCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    _textCtrl.forward();
    await Future.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    await _navigate();
  }

  Future<void> _navigate() async {
    final router = GoRouter.of(context);
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getBool('onboarding_seen') ?? false;
      if (!mounted) return;
      if (!seen) { router.go('/onboarding'); return; }

      // Đợi Supabase restore session từ storage (tối đa 3s)
      Session? session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        try {
          final res = await Supabase.instance.client.auth.refreshSession()
              .timeout(const Duration(seconds: 3));
          session = res.session;
        } catch (_) {
          // Không có session hợp lệ
        }
      }

      // Buffer nhỏ để đảm bảo auth state propagate xong
      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;

      if (session == null) {
        router.go('/login');
        return;
      }

      // Navigate theo role từ Supabase user metadata
      final user = Supabase.instance.client.auth.currentUser;
      final role = (user?.userMetadata?['role'] as String?)?.toLowerCase() ?? 'player';
      debugPrint('[Splash] session restored → userId=${user?.id}, role=$role');

      switch (role) {
        case 'admin':
          router.go('/home/admin');
          break;
        case 'owner':
          router.go('/home/owner-dashboard');
          break;
        default:
          router.go('/home');
      }
    } catch (_) {
      if (!mounted) return;
      router.go('/login');
    }
  }

  @override
  void dispose() {
    _logoCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0A0F1E), Color(0xFF0F2027), Color(0xFF111827)],
            begin: Alignment.topLeft, end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            // Animated logo
            AnimatedBuilder(
              animation: _logoCtrl,
              builder: (_, __) => Transform.scale(
                scale: _logoScale.value,
                child: Transform.rotate(
                  angle: _logoRotate.value,
                  child: Container(
                    width: 110, height: 110,
                    decoration: BoxDecoration(
                      gradient: ModernTheme.primaryGradient,
                      borderRadius: BorderRadius.circular(30),
                      boxShadow: [
                        BoxShadow(
                          color: ModernTheme.accentGreen
                              .withValues(alpha: 0.45 * _glowPulse.value),
                          blurRadius: 32 * _glowPulse.value,
                          spreadRadius: 2,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.sports_tennis_rounded,
                        size: 58, color: Colors.white),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),

            // Animated text
            FadeTransition(
              opacity: _textFade,
              child: SlideTransition(
                position: _textSlide,
                child: Column(children: [
                  ShaderMask(
                    shaderCallback: (b) => ModernTheme.primaryGradient.createShader(b),
                    child: const Text('Pickleball Pro',
                        style: TextStyle(color: Colors.white, fontSize: 32,
                            fontWeight: FontWeight.w900, letterSpacing: -0.5)),
                  ),
                  const SizedBox(height: 6),
                  Text('Kết nối · Thi đấu · Phát triển',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                          fontSize: 14, letterSpacing: 1.5)),
                ]),
              ),
            ),
            const SizedBox(height: 60),

            // Loading dots
            FadeTransition(
              opacity: _textFade,
              child: _LoadingDots(),
            ),
          ]),
        ),
      ),
    );
  }
}

class _LoadingDots extends StatefulWidget {
  @override
  State<_LoadingDots> createState() => _LoadingDotsState();
}

class _LoadingDotsState extends State<_LoadingDots>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 1200))..repeat();
  }
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _ctrl,
        builder: (_, __) => Row(mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final delay = i * 0.33;
            final t = ((_ctrl.value - delay) % 1.0).clamp(0.0, 1.0);
            final scale = 1.0 + 0.4 * (t < 0.5 ? t * 2 : (1 - t) * 2);
            final opacity = (t < 0.5 ? t * 2 : (1 - t) * 2).clamp(0.3, 1.0);
            return Container(
              width: 8, height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: ModernTheme.accentGreen.withValues(alpha: opacity),
                shape: BoxShape.circle,
              ),
              transform: Matrix4.identity()..scale(scale, scale),
            );
          }),
        ),
      );
}
