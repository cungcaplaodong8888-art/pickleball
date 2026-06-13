import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  final _controller = PageController();
  int _current = 0;
  late List<AnimationController> _animCtrls;
  late List<Animation<double>> _iconAnims;

  static const _pages = [
    _Page(
      icon: Icons.sports_tennis_rounded,
      gradient: [Color(0xFF10D876), Color(0xFF06B6D4)],
      title: 'Tìm sân gần bạn',
      subtitle: 'Khám phá và dẫn đường tới các sân pickleball trong khu vực với bản đồ tương tác.',
    ),
    _Page(
      icon: Icons.people_rounded,
      gradient: [Color(0xFF3B82F6), Color(0xFF8B5CF6)],
      title: 'Chơi & Thi đấu',
      subtitle: 'Tạo trận, tham gia các trò chơi và thi đấu với những người chơi khác để thăng hạng.',
    ),
    _Page(
      icon: Icons.emoji_events_rounded,
      gradient: [Color(0xFFFFD700), Color(0xFFF97316)],
      title: 'Theo dõi ELO',
      subtitle: 'Mỗi trận đấu sẽ cập nhật chỉ số ELO của bạn. Vươn lên từ Đồng, Bạc, Vàng đến Kim cương.',
    ),
    _Page(
      icon: Icons.chat_bubble_rounded,
      gradient: [Color(0xFFEC4899), Color(0xFFF97316)],
      title: 'Xây dựng cộng đồng',
      subtitle: 'Kết nối với bạn bè, chia sẻ khoảnh khắc trên bảng tin và trò chuyện với đồng đội.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animCtrls = List.generate(_pages.length, (i) => AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700)));
    _iconAnims = _animCtrls.map((c) =>
        CurvedAnimation(parent: c, curve: Curves.elasticOut)).toList();
    _animCtrls[0].forward();
  }

  @override
  void dispose() {
    for (final c in _animCtrls) {
      c.dispose();
    }
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_current < _pages.length - 1) {
      _controller.nextPage(
          duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    final router = GoRouter.of(context);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_seen', true);
    if (!mounted) return;
    router.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        // Animated background
        AnimatedContainer(
          duration: const Duration(milliseconds: 500),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Color(_pages[_current].gradient[0].value).withValues(alpha: 0.15),
                const Color(0xFF0A0F1E),
              ],
              begin: Alignment.topCenter, end: Alignment.bottomCenter,
            ),
          ),
        ),
        SafeArea(
          child: Column(children: [
            // Skip button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(children: [
                const Spacer(),
                TextButton(
                  onPressed: _finish,
                  child: const Text('Bỏ qua',
                      style: TextStyle(color: Colors.white60, fontSize: 14)),
                ),
              ]),
            ),

            // Page content
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) {
                  HapticFeedback.selectionClick();
                  setState(() => _current = i);
                  _animCtrls[i].forward(from: 0);
                },
                itemBuilder: (_, i) {
                  final page = _pages[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      // Animated icon
                      ScaleTransition(
                        scale: _iconAnims[i],
                        child: Container(
                          width: 140, height: 140,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: page.gradient,
                              begin: Alignment.topLeft, end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(40),
                            boxShadow: [
                              BoxShadow(
                                color: page.gradient[0].withValues(alpha: 0.4),
                                blurRadius: 30, offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: Icon(page.icon, size: 72, color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 48),
                      Text(page.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28, fontWeight: FontWeight.w800,
                              height: 1.2, letterSpacing: -0.5)),
                      const SizedBox(height: 16),
                      Text(page.subtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.6),
                              fontSize: 16, height: 1.55)),
                    ]),
                  );
                },
              ),
            ),

            // Bottom controls
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 40),
              child: Column(children: [
                // Dot indicators
                Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(
                  _pages.length, (i) {
                    final sel = i == _current;
                    final color = Color(_pages[_current].gradient[0].value);
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: sel ? 24 : 7, height: 7,
                      decoration: BoxDecoration(
                        color: sel ? color : Colors.white.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  },
                )),
                const SizedBox(height: 28),
                // Next / Get started button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                          colors: _pages[_current].gradient),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [BoxShadow(
                          color: Color(_pages[_current].gradient[0].value)
                              .withValues(alpha: 0.35),
                          blurRadius: 16, offset: const Offset(0, 6))],
                    ),
                    child: TextButton(
                      onPressed: _next,
                      style: TextButton.styleFrom(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16))),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text(
                          _current == _pages.length - 1 ? 'Bắt đầu ngay' : 'Tiếp tục',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 16,
                              fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          _current == _pages.length - 1
                              ? Icons.rocket_launch_rounded
                              : Icons.arrow_forward_rounded,
                          color: Colors.white, size: 18,
                        ),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Page {
  final IconData icon;
  final List<Color> gradient;
  final String title, subtitle;
  const _Page({required this.icon, required this.gradient,
      required this.title, required this.subtitle});
}
