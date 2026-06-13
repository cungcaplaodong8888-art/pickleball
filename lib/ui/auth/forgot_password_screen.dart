import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen>
    with SingleTickerProviderStateMixin {
  final _ctrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _sent = false;
  bool _loading = false;
  late AnimationController _animCtrl;
  late Animation<double> _fadeIn;
  late Animation<Offset> _slideUp;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 700));
    _fadeIn = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _slideUp = Tween(begin: const Offset(0, 0.1), end: Offset.zero).animate(
        CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic));
    _animCtrl.forward();
  }

  @override
  void dispose() { _animCtrl.dispose(); _ctrl.dispose(); super.dispose(); }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    setState(() => _loading = true);
    try {
      await auth.resetPassword(_ctrl.text.trim().toLowerCase());
      if (mounted) setState(() { _sent = true; _loading = false; });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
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
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 16, 28, 28),
            child: FadeTransition(
              opacity: _fadeIn,
              child: SlideTransition(
                position: _slideUp,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  // Back button
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () => context.pop(),
                      child: Container(
                        width: 40, height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.arrow_back_rounded,
                            color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Icon
                  Center(
                    child: Container(
                      width: 80, height: 80,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1)),
                      ),
                      child: const Icon(Icons.lock_reset_rounded,
                          size: 40, color: ModernTheme.accentGreen),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Title
                  const Text('Reset Password',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white,
                          fontSize: 26, fontWeight: FontWeight.w800,
                          letterSpacing: -0.5)),
                  const SizedBox(height: 10),
                  Text(
                    _sent
                        ? 'We sent a password reset link to\n${_ctrl.text}'
                        : 'Enter your email and we\'ll send\nyou a reset link.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 15, height: 1.5),
                  ),
                  const SizedBox(height: 40),

                  if (_sent) ...[
                    // Success state
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: ModernTheme.accentGreen.withValues(alpha: 0.3)),
                      ),
                      child: Column(children: [
                        const Icon(Icons.mark_email_read_rounded,
                            color: ModernTheme.accentGreen, size: 48),
                        const SizedBox(height: 12),
                        const Text('Check your inbox',
                            style: TextStyle(color: ModernTheme.accentGreen,
                                fontWeight: FontWeight.w700, fontSize: 16)),
                        const SizedBox(height: 6),
                        Text('Didn\'t receive it? Check spam folder or',
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.5),
                                fontSize: 13)),
                        TextButton(
                          onPressed: () => setState(() => _sent = false),
                          child: const Text('try a different email',
                              style: TextStyle(color: ModernTheme.accentGreen)),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 28),
                    _BackToLoginBtn(onTap: () => context.go('/login')),
                  ] else ...[
                    // Form
                    Form(
                      key: _formKey,
                      child: TextFormField(
                        controller: _ctrl,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Email',
                          prefixIcon: const Icon(Icons.email_outlined,
                              color: Colors.white38, size: 20),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.07),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.1))),
                          focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(
                                  color: ModernTheme.accentGreen, width: 2)),
                          labelStyle: TextStyle(
                              color: Colors.white.withValues(alpha: 0.5)),
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Enter your email';
                          if (!v.contains('@')) return 'Invalid email';
                          return null;
                        },
                        onFieldSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _GradientBtn(loading: _loading, onTap: _send),
                    const SizedBox(height: 16),
                    _BackToLoginBtn(onTap: () => context.pop()),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GradientBtn extends StatelessWidget {
  final bool loading; final VoidCallback onTap;
  const _GradientBtn({required this.loading, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: loading ? null : onTap,
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            gradient: loading
                ? const LinearGradient(colors: [Colors.grey, Colors.grey])
                : ModernTheme.primaryGradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: loading ? [] : [BoxShadow(
                color: ModernTheme.accentGreen.withValues(alpha: 0.3),
                blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: loading
              ? const Center(child: SizedBox(width: 22, height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5,
                      color: Colors.white)))
              : const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.send_rounded, color: Colors.white, size: 18),
                  SizedBox(width: 10),
                  Text('Send Reset Link', style: TextStyle(color: Colors.white,
                      fontWeight: FontWeight.w700, fontSize: 16)),
                ]),
        ),
      );
}

class _BackToLoginBtn extends StatelessWidget {
  final VoidCallback onTap;
  const _BackToLoginBtn({required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.arrow_back_rounded, size: 14,
              color: Colors.white.withValues(alpha: 0.45)),
          const SizedBox(width: 6),
          Text('Back to Sign In',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.45),
                  fontSize: 14)),
        ])),
      );
}
