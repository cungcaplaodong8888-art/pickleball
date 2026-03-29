import 'package:flutter/material.dart';
import '../../core/services/app_sound_service.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../widgets/app_button.dart';
import '../../logic/auth_provider.dart';
import '../../data/models/user_model.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  final _formKey   = GlobalKey<FormState>();
  bool _obscure = true;
  String? _inlineError;

  late AnimationController _animCtrl;
  late Animation<double> _logoScale;
  late Animation<double> _fadeIn;
  late Animation<Offset> _slideUp;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 900));
    _logoScale = CurvedAnimation(parent: _animCtrl, curve: Curves.elasticOut);
    _fadeIn    = CurvedAnimation(parent: _animCtrl,
        curve: const Interval(0.3, 1.0, curve: Curves.easeOut));
    _slideUp   = Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(
        CurvedAnimation(parent: _animCtrl,
            curve: const Interval(0.3, 1.0, curve: Curves.easeOutCubic)));
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() => _inlineError = null);
    if (!_formKey.currentState!.validate()) return;
    try {
      final auth = context.read<AuthProvider>();
      final response = await auth.signIn(
          _emailCtrl.text.trim().toLowerCase(), _passCtrl.text);
      if (mounted && response.session != null) {
        await auth.refreshProfile(forceRefresh: true);
        AppSoundService.play(AppSound.loginSuccess);
        final user = auth.user;
        debugPrint('[Login] role: ${user?.role.name}');
        // Router tự redirect đúng route theo role qua refreshListenable
        if (user?.isActive == false) {
          context.go('/account-disabled');
        } else if (user?.role == UserRole.staff) {
          context.go('/home/staff');
        } else if (user?.role == UserRole.admin) {
          context.go('/home/admin');
        } else if (user?.role == UserRole.owner && user?.isVerified == true) {
          context.go('/home/owner-dashboard');
        } else if (user?.role == UserRole.owner) {
          context.go('/pending-approval');
        } else {
          context.go('/home');
        }
      }
    } catch (e, stack) {
      debugPrint('[Login] ERROR: $e\n$stack');
      if (mounted) {
        AppSoundService.play(AppSound.loginError);
        setState(() =>
            _inlineError = context.read<AuthProvider>().errorMessage ?? 'Network error. Please try again.');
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 28),
            child: Form(
              key: _formKey,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                const SizedBox(height: 32),

                // ── Animated logo ──────────────────────────────
                Center(
                  child: ScaleTransition(
                    scale: _logoScale,
                    child: Container(
                      width: 88, height: 88,
                      decoration: BoxDecoration(
                        gradient: ModernTheme.primaryGradient,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [ModernTheme.glowGreen],
                      ),
                      child: const Icon(Icons.sports_tennis_rounded,
                          color: Colors.white, size: 44),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ── Headline ───────────────────────────────────
                FadeTransition(
                  opacity: _fadeIn,
                  child: SlideTransition(
                    position: _slideUp,
                    child: Column(children: [
                      const Text('Welcome back',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white,
                              fontSize: 28, fontWeight: FontWeight.w800,
                              letterSpacing: -0.5)),
                      const SizedBox(height: 6),
                      Text('Sign in to your Pickleball Pro account',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.5),
                              fontSize: 14)),
                    ]),
                  ),
                ),
                const SizedBox(height: 40),

                // ── Error banner ───────────────────────────────
                FadeTransition(
                  opacity: _fadeIn,
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOut,
                    child: _inlineError != null
                        ? Container(
                            margin: const EdgeInsets.only(bottom: 18),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                            ),
                            child: Row(children: [
                              const Icon(Icons.error_outline_rounded,
                                  color: Colors.red, size: 18),
                              const SizedBox(width: 10),
                              Expanded(child: Text(_inlineError!,
                                  style: const TextStyle(color: Colors.red,
                                      fontSize: 13, fontWeight: FontWeight.w500))),
                            ]),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),

                // ── Fields ─────────────────────────────────────
                SlideTransition(
                  position: _slideUp,
                  child: FadeTransition(
                    opacity: _fadeIn,
                    child: Column(children: [
                      _Field(
                        controller: _emailCtrl,
                        label: 'Email',
                        hint: 'you@example.com',
                        icon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Email is required';
                          if (!v.contains('@')) return 'Enter a valid email';
                          return null;
                        },
                        onChange: (_) {
                          if (_inlineError != null) setState(() => _inlineError = null);
                        },
                      ),
                      const SizedBox(height: 14),
                      _Field(
                        controller: _passCtrl,
                        label: 'Password',
                        hint: '••••••••',
                        icon: Icons.lock_outline_rounded,
                        obscure: _obscure,
                        onToggleObscure: () => setState(() => _obscure = !_obscure),
                        autofillHints: const [AutofillHints.password],
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Password is required' : null,
                        onSubmit: (_) => _login(),
                        onChange: (_) {
                          if (_inlineError != null) setState(() => _inlineError = null);
                        },
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => context.push('/forgot-password'),
                          style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 4)),
                          child: const Text('Forgot password?',
                              style: TextStyle(color: ModernTheme.accentGreen,
                                  fontSize: 13)),
                        ),
                      ),
                      const SizedBox(height: 12),

                      Consumer<AuthProvider>(
                        builder: (ctx, auth, _) => AppButton(
                          label: 'Sign In',
                          icon: Icons.arrow_forward_rounded,
                          loading: auth.isLoading,
                          onTap: _login,
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ── Divider ──────────────────────────────
                      Row(children: [
                        Expanded(child: Divider(
                            color: Colors.white.withValues(alpha: 0.1))),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Text('or continue with',
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  fontSize: 12)),
                        ),
                        Expanded(child: Divider(
                            color: Colors.white.withValues(alpha: 0.1))),
                      ]),
                      const SizedBox(height: 18),

                      // ── OAuth row ────────────────────────────
                      Row(children: [
                        Expanded(child: _OAuthBtn(
                          icon: Icons.g_mobiledata_rounded,
                          label: 'Google',
                          iconColor: const Color(0xFFEA4335),
                          onTap: () async {
                            try {
                              await context.read<AuthProvider>().signInWithGoogle();
                            } catch (e) {
                              if (mounted) setState(() =>
                                  _inlineError = 'Google sign-in failed.');
                            }
                          },
                        )),
                        const SizedBox(width: 12),
                        Expanded(child: _OAuthBtn(
                          icon: Icons.apple_rounded,
                          label: 'Apple',
                          iconColor: Colors.white,
                          onTap: () async {
                            try {
                              await context.read<AuthProvider>().signInWithApple();
                            } catch (e) {
                              if (mounted) setState(() =>
                                  _inlineError = 'Apple sign-in failed.');
                            }
                          },
                        )),
                      ]),
                      const SizedBox(height: 28),

                      // ── Register link ────────────────────────
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text("Don't have an account?",
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.45),
                                fontSize: 14)),
                        TextButton(
                          onPressed: () => context.go('/register'),
                          style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 6)),
                          child: const Text('Sign Up',
                              style: TextStyle(
                                  color: ModernTheme.accentGreen,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14)),
                        ),
                      ]),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Reusable widgets ──────────────────────────────────────────────
class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String label, hint;
  final IconData icon;
  final bool obscure;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final String? Function(String?)? validator;
  final VoidCallback? onToggleObscure;
  final ValueChanged<String>? onSubmit;
  final ValueChanged<String>? onChange;

  const _Field({
    required this.controller, required this.label, required this.hint,
    required this.icon, this.obscure = false, this.keyboardType,
    this.autofillHints, this.validator, this.onToggleObscure,
    this.onSubmit, this.onChange,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboardType,
        autofillHints: autofillHints,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        validator: validator,
        onFieldSubmitted: onSubmit,
        onChanged: onChange,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon, color: Colors.white38, size: 20),
          suffixIcon: onToggleObscure != null
              ? IconButton(
                  icon: Icon(obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                      color: Colors.white38, size: 20),
                  onPressed: onToggleObscure)
              : null,
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.07),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: ModernTheme.accentGreen, width: 2)),
          errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Colors.red, width: 1.5)),
          focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Colors.red, width: 2)),
          labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.2)),
          errorStyle: const TextStyle(color: Colors.red, fontSize: 12),
        ),
      );
}

class _GradientButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool loading;
  final VoidCallback onTap;
  const _GradientButton({required this.label, required this.icon,
      required this.loading, required this.onTap});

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
            boxShadow: loading ? [] : [
              BoxShadow(color: ModernTheme.accentGreen.withValues(alpha: 0.3),
                  blurRadius: 12, offset: const Offset(0, 4))
            ],
          ),
          child: loading
              ? const Center(child: SizedBox(width: 22, height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)))
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(label, style: const TextStyle(color: Colors.white,
                      fontWeight: FontWeight.w700, fontSize: 16, letterSpacing: 0.3)),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 18),
                ]),
        ),
      );
}

class _OAuthBtn extends StatelessWidget {
  final IconData icon; final String label;
  final Color iconColor; final VoidCallback onTap;
  const _OAuthBtn({required this.icon, required this.label,
      required this.iconColor, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            borderRadius: BorderRadius.circular(12),
            color: Colors.white.withValues(alpha: 0.05),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: iconColor, size: 22),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(color: Colors.white,
                fontWeight: FontWeight.w600, fontSize: 14)),
          ]),
        ),
      );
}
