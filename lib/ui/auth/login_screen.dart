// ══════════════════════════════════════════════════════════════════════════════
// login_screen.dart  —  Fixed: no unmounted-context crash, no redundant nav
// ══════════════════════════════════════════════════════════════════════════════
//
// BUG-FIX NOTES:
//  1. Double mounted-guard  — `if (!mounted) return;` added immediately after
//     EVERY `await` that is followed by any context / setState usage.
//  2. Redundant navigation removed  — GoRouter's `refreshListenable` already
//     redirects to the correct route when AuthProvider notifies listeners.
//     Calling `context.go(...)` manually after the widget is potentially
//     unmounted causes "This widget has been unmounted" crashes.  The explicit
//     navigation block is intentionally deleted; the router handles it.
//  3. Duplicate sound removed  — AuthProvider.signIn() already calls
//     AppSoundService.play(loginSuccess / loginError) internally.  Playing it
//     again here from the UI layer causes a double-beep and an unsafe
//     post-unmount call.  The AppSoundService import is removed entirely.
//  4. UserModel import removed  — it was only needed for the now-deleted
//     manual role-based navigation block.
// ══════════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../widgets/app_button.dart';
import '../../logic/auth_provider.dart';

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

  // ── Core login handler ──────────────────────────────────────────────────────
  Future<void> _login() async {
    setState(() => _inlineError = null);
    if (!_formKey.currentState!.validate()) return;

    try {
      // Capture auth reference BEFORE any await so we never read context after
      // the widget might have been unmounted.
      final auth = context.read<AuthProvider>();

      final response = await auth.signIn(
          _emailCtrl.text.trim().toLowerCase(), _passCtrl.text);

      // ── GUARD 1 ────────────────────────────────────────────────────────────
      // GoRouter's refreshListenable fires inside signIn() when notifyListeners
      // is called, which may immediately navigate to /home and unmount this
      // widget before signIn() returns here.  We must bail out silently.
      if (!mounted) return;

      // If signIn succeeded but the session is somehow null (edge-case), there
      // is nothing for the UI to do — the router will handle it.
      if (response.session == null) return;

      // refreshProfile ensures the user object is fully populated before the
      // router's next redirect evaluation.  This is safe here because we still
      // hold a valid `auth` reference (a ChangeNotifier, not context-bound).
      await auth.refreshProfile(forceRefresh: true);

      // ── GUARD 2 ────────────────────────────────────────────────────────────
      // A second await means another chance for the router to have navigated
      // away.  Check mounted again before touching context or setState.
      if (!mounted) return;

      // ── NO context.go() HERE — intentionally omitted ───────────────────────
      // GoRouter already redirected to the correct role-based route (roleHome)
      // via the `refreshListenable` redirect callback in AppRouter.createRouter.
      // Adding a manual context.go() here would:
      //   a) crash if the widget is already unmounted, or
      //   b) create a navigation conflict / double-push if it's still mounted.
      // The router is the single source of truth for navigation after auth.

    } catch (e, stack) {
      debugPrint('[Login] ERROR: $e\n$stack');
      // ── GUARD (catch) ───────────────────────────────────────────────────────
      // The widget could have been unmounted even before the exception bubbled
      // up (e.g. a session token arrived on another tab simultaneously).
      if (!mounted) return;

      // Sound is already played by AuthProvider.signIn() in its catch block.
      // Only update the UI error banner here.
      setState(() =>
          _inlineError = context.read<AuthProvider>().errorMessage
              ?? 'Lỗi kết nối. Vui lòng thử lại.');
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
                            // Capture before await
                            final auth = context.read<AuthProvider>();
                            try {
                              await auth.signInWithGoogle();
                              // Router handles redirect — no context.go() needed.
                              // Guard in case widget was unmounted during OAuth redirect.
                              if (!mounted) return;
                            } catch (e) {
                              if (!mounted) return;
                              setState(() => _inlineError = 'Google sign-in failed.');
                            }
                          },
                        )),
                        const SizedBox(width: 12),
                        Expanded(child: _OAuthBtn(
                          icon: Icons.apple_rounded,
                          label: 'Apple',
                          iconColor: Colors.white,
                          onTap: () async {
                            final auth = context.read<AuthProvider>();
                            try {
                              await auth.signInWithApple();
                              if (!mounted) return;
                            } catch (e) {
                              if (!mounted) return;
                              setState(() => _inlineError = 'Apple sign-in failed.');
                            }
                          },
                        )),
                      ]),
                      const SizedBox(height: 28),

                      // ── Register link ────────────────────────
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 2,
                        children: [
                          Text("Don't have an account?",
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  fontSize: 14)),
                          TextButton(
                            onPressed: () => context.go('/register'),
                            style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6)),
                            child: const Text('Sign Up',
                                style: TextStyle(
                                    color: ModernTheme.accentGreen,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14)),
                          ),
                        ],
                      ),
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
