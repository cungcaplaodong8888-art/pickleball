import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../widgets/app_button.dart';
import '../../logic/auth_provider.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with SingleTickerProviderStateMixin {
  final _nameCtrl    = TextEditingController();
  final _emailCtrl   = TextEditingController();
  final _passCtrl    = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _phoneCtrl   = TextEditingController();
  final _formKey     = GlobalKey<FormState>();
  bool _obscure = true;
  bool _obscureConfirm = true;
  bool _isOwner = false;
  bool _registered = false;
  double _passStrength = 0;
  String _passLabel = '';
  Color _passColor = Colors.grey;

  late AnimationController _animCtrl;
  late Animation<double> _logoScale, _fadeIn;
  late Animation<Offset> _slideUp;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 850));
    _logoScale = CurvedAnimation(parent: _animCtrl, curve: Curves.elasticOut);
    _fadeIn    = CurvedAnimation(parent: _animCtrl,
        curve: const Interval(0.25, 1.0, curve: Curves.easeOut));
    _slideUp   = Tween(begin: const Offset(0, 0.1), end: Offset.zero).animate(
        CurvedAnimation(parent: _animCtrl,
            curve: const Interval(0.25, 1.0, curve: Curves.easeOutCubic)));
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _nameCtrl.dispose(); _emailCtrl.dispose();
    _passCtrl.dispose(); _confirmCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  void _checkStrength(String p) {
    double score = 0;
    if (p.length >= 8)  score += 0.25;
    if (p.length >= 12) score += 0.15;
    if (RegExp(r'[A-Z]').hasMatch(p)) score += 0.2;
    if (RegExp(r'[0-9]').hasMatch(p)) score += 0.2;
    if (p.contains(RegExp(r'[!@#%^&*]'))) score += 0.2;
    String label; Color color;
    if (score < 0.35)      { label = 'Weak';   color = Colors.red; }
    else if (score < 0.65) { label = 'Fair';   color = Colors.orange; }
    else if (score < 0.85) { label = 'Good';   color = Colors.blue; }
    else                   { label = 'Strong'; color = ModernTheme.accentGreen; }
    setState(() { _passStrength = score.clamp(0, 1); _passLabel = label; _passColor = color; });
  }

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;
    try {
      await context.read<AuthProvider>().signUp(
        _emailCtrl.text.trim().toLowerCase(),
        _passCtrl.text.trim(),
        _nameCtrl.text.trim(),
        isOwner: _isOwner,
        phoneNumber: _isOwner ? _phoneCtrl.text.trim() : null,
      );
      debugPrint('[Register] signUp done - isOwner: $_isOwner');
      if (!mounted) return;

      if (_isOwner) {
        // Chủ sân đi vào màn chờ phê duyệt ngay sau khi đăng ký.
        context.go('/pending-approval');
      } else {
        final auth = context.read<AuthProvider>();
        if (auth.isAuthenticated) {
          context.go('/home');
        } else {
          setState(() => _registered = true);
        }
      }
    } catch (e) {
      debugPrint('Error during registration: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.read<AuthProvider>().errorMessage ?? e.toString()),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_registered) return _VerifyEmailScreen(email: _emailCtrl.text.trim());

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
            padding: const EdgeInsets.fromLTRB(28, 16, 28, 28),
            child: Form(
              key: _formKey,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                // Back
                Align(
                  alignment: Alignment.centerLeft,
                  child: GestureDetector(
                    onTap: () => context.pop(),
                    child: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.arrow_back_rounded,
                          color: Colors.white, size: 20),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Logo
                Center(child: ScaleTransition(
                  scale: _logoScale,
                  child: Container(
                    width: 80, height: 80,
                    decoration: BoxDecoration(
                      gradient: ModernTheme.primaryGradient,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [ModernTheme.glowGreen],
                    ),
                    child: const Icon(Icons.person_add_rounded,
                        color: Colors.white, size: 40),
                  ),
                )),
                const SizedBox(height: 18),
                FadeTransition(
                  opacity: _fadeIn,
                  child: Column(children: [
                    const Text('Create Account',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white, fontSize: 26,
                            fontWeight: FontWeight.w800, letterSpacing: -0.5)),
                    const SizedBox(height: 6),
                    Text('Join the pickleball community',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.45),
                            fontSize: 14)),
                  ]),
                ),
                const SizedBox(height: 32),

                SlideTransition(
                  position: _slideUp,
                  child: FadeTransition(
                    opacity: _fadeIn,
                    child: Column(children: [
                      // Name
                      _Field(ctrl: _nameCtrl, label: 'Display Name',
                          hint: 'How you appear to others',
                          icon: Icons.badge_outlined,
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Name is required' : null),
                      const SizedBox(height: 12),

                      // Email
                      _Field(ctrl: _emailCtrl, label: 'Email',
                          hint: 'you@example.com',
                          icon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Email is required';
                            if (!v.contains('@')) return 'Invalid email';
                            return null;
                          }),
                      const SizedBox(height: 12),

                      // Password
                      _Field(ctrl: _passCtrl, label: 'Password',
                          hint: 'Min. 8 characters',
                          icon: Icons.lock_outline_rounded,
                          obscure: _obscure,
                          onToggle: () => setState(() => _obscure = !_obscure),
                          autofillHints: const [AutofillHints.newPassword],
                          onChanged: _checkStrength,
                          validator: (v) {
                            if (v == null || v.length < 6)
                              return 'Min. 6 characters';
                            return null;
                          }),

                      // Strength bar
                      if (_passStrength > 0) ...[
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: _passStrength,
                              backgroundColor: Colors.white.withValues(alpha: 0.08),
                              valueColor: AlwaysStoppedAnimation<Color>(_passColor),
                              minHeight: 5),
                          )),
                          const SizedBox(width: 10),
                          Text(_passLabel, style: TextStyle(
                              color: _passColor, fontSize: 11,
                              fontWeight: FontWeight.w700)),
                        ]),
                      ],
                      const SizedBox(height: 12),

                      // Confirm password
                      _Field(ctrl: _confirmCtrl, label: 'Confirm Password',
                          hint: 'Re-enter password',
                          icon: Icons.lock_reset_rounded,
                          obscure: _obscureConfirm,
                          onToggle: () => setState(() => _obscureConfirm = !_obscureConfirm),
                          autofillHints: const [AutofillHints.newPassword],
                          validator: (v) => v != _passCtrl.text
                              ? 'Passwords do not match' : null),
                      const SizedBox(height: 16),

                      // Account type
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1)),
                        ),
                        child: Column(children: [
                          Row(children: [
                            const Icon(Icons.manage_accounts_outlined,
                                color: Colors.white54, size: 18),
                            const SizedBox(width: 8),
                            const Text('Account Type',
                                style: TextStyle(color: Colors.white70,
                                    fontWeight: FontWeight.w600, fontSize: 13)),
                          ]),
                          const SizedBox(height: 10),
                          Row(children: [
                            _TypeBtn('Player', Icons.sports_tennis_rounded,
                                !_isOwner, () => setState(() { _isOwner = false; })),
                            const SizedBox(width: 10),
                            _TypeBtn('Court Owner', Icons.location_on_rounded,
                                _isOwner, () => setState(() { _isOwner = true; })),
                          ]),
                          // ThÃ´ng bÃ¡o khi chá»n Court Owner
                          if (_isOwner) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: ModernTheme.accentGreen.withValues(alpha: 0.3)),
                              ),
                              child: const Row(children: [
                                Icon(Icons.info_outline_rounded, color: ModernTheme.accentGreen, size: 14),
                                SizedBox(width: 8),
                                Expanded(child: Text(
                                  'TÃ i khoáº£n Chá»§ sÃ¢n cáº§n Ä‘Æ°á»£c Admin phÃª duyá»‡t trÆ°á»›c khi sá»­ dá»¥ng.',
                                  style: TextStyle(color: ModernTheme.accentGreen, fontSize: 11, height: 1.4),
                                )),
                              ]),
                            ),
                          ],
                          // Ã” nháº­p sá»‘ Ä‘iá»‡n thoáº¡i â€” báº¯t buá»™c khi Ä‘Äƒng kÃ½ chá»§ sÃ¢n
                          if (_isOwner) ...[
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _phoneCtrl,
                              keyboardType: TextInputType.phone,
                              style: const TextStyle(color: Colors.white, fontSize: 15),
                              validator: (v) {
                                if (_isOwner) {
                                  if (v == null || v.trim().isEmpty) return 'Vui lÃ²ng nháº­p sá»‘ Ä‘iá»‡n thoáº¡i';
                                  if (v.trim().length < 9) return 'Sá»‘ Ä‘iá»‡n thoáº¡i khÃ´ng há»£p lá»‡';
                                }
                                return null;
                              },
                              decoration: InputDecoration(
                                labelText: 'Sá»‘ Ä‘iá»‡n thoáº¡i *',
                                hintText: '0912 345 678',
                                prefixIcon: const Icon(Icons.phone_outlined, color: Colors.white38, size: 20),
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
                                labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.45)),
                                hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.2)),
                                errorStyle: const TextStyle(color: Colors.red, fontSize: 11),
                              ),
                            ),
                          ],
                        ]),
                      ),
                      const SizedBox(height: 20),

                      // Register button
                      Consumer<AuthProvider>(
                        builder: (ctx, auth, _) => AppButton(
                          label: 'Create Account',
                          icon: Icons.rocket_launch_rounded,
                          loading: auth.isLoading,
                          onTap: _register,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Login link
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text('Already have an account?',
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.45),
                                fontSize: 14)),
                        TextButton(
                          onPressed: () => context.go('/login'),
                          style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 6)),
                          child: const Text('Sign In',
                              style: TextStyle(color: ModernTheme.accentGreen,
                                  fontWeight: FontWeight.w700, fontSize: 14)),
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

// â”€â”€ Type toggle button â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _TypeBtn extends StatelessWidget {
  final String label; final IconData icon;
  final bool selected; final VoidCallback onTap;
  const _TypeBtn(this.label, this.icon, this.selected, this.onTap);
  @override
  Widget build(BuildContext context) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? ModernTheme.accentGreen.withValues(alpha: 0.15)
                  : Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? ModernTheme.accentGreen.withValues(alpha: 0.4)
                    : Colors.white.withValues(alpha: 0.08),
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 16,
                  color: selected ? ModernTheme.accentGreen : Colors.white38),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(
                  color: selected ? ModernTheme.accentGreen : Colors.white54,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
                  fontSize: 13)),
            ]),
          ),
        ),
      );
}

// â”€â”€ Shared field widget â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _Field extends StatelessWidget {
  final TextEditingController ctrl;
  final String label, hint; final IconData icon;
  final bool obscure; final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final String? Function(String?)? validator;
  final VoidCallback? onToggle;
  final ValueChanged<String>? onChanged;

  const _Field({required this.ctrl, required this.label, required this.hint,
    required this.icon, this.obscure = false, this.keyboardType,
    this.autofillHints, this.validator, this.onToggle, this.onChanged});

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: ctrl, obscureText: obscure,
        keyboardType: keyboardType, autofillHints: autofillHints,
        onChanged: onChanged,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        validator: validator,
        decoration: InputDecoration(
          labelText: label, hintText: hint,
          prefixIcon: Icon(icon, color: Colors.white38, size: 20),
          suffixIcon: onToggle != null
              ? IconButton(
                  icon: Icon(obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                      color: Colors.white38, size: 20),
                  onPressed: onToggle)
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
              borderSide: const BorderSide(
                  color: ModernTheme.accentGreen, width: 2)),
          errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Colors.red, width: 1.5)),
          focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Colors.red, width: 2)),
          labelStyle: TextStyle(color: Colors.white.withValues(alpha: 0.45)),
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.2)),
          errorStyle: const TextStyle(color: Colors.red, fontSize: 11),
        ),
      );
}

// â”€â”€ Gradient Button â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _GradientBtn extends StatelessWidget {
  final String label; final IconData icon;
  final bool loading; final VoidCallback onTap;
  const _GradientBtn({required this.label, required this.icon,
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
            boxShadow: loading ? [] : [BoxShadow(
                color: ModernTheme.accentGreen.withValues(alpha: 0.3),
                blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: loading
              ? const Center(child: SizedBox(width: 22, height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5,
                      color: Colors.white)))
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, color: Colors.white, size: 18),
                  const SizedBox(width: 10),
                  Text(label, style: const TextStyle(color: Colors.white,
                      fontWeight: FontWeight.w700, fontSize: 16)),
                ]),
        ),
      );
}

// â”€â”€ Verify Email Screen â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
class _VerifyEmailScreen extends StatelessWidget {
  final String email;
  const _VerifyEmailScreen({required this.email});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0A0F1E), Color(0xFF111827)],
              begin: Alignment.topLeft, end: Alignment.bottomRight,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 90, height: 90,
                    margin: const EdgeInsets.only(bottom: 28),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: ModernTheme.accentGreen.withValues(alpha: 0.3),
                          width: 2),
                    ),
                    child: const Icon(Icons.mark_email_read_rounded,
                        size: 46, color: ModernTheme.accentGreen),
                  ),
                  const Text('Verify your email',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 26,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  Text('We sent a confirmation link to\n$email\n\nClick the link to activate your account.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontSize: 15, height: 1.6)),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: () => context.go('/login'),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: ModernTheme.accentGreen,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 54),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14))),
                    child: const Text('Go to Login',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}


