import 'package:flutter/material.dart';
import '../../core/services/app_sound_service.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/user_provider.dart';
import '../../logic/common/locale_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;
  bool _matchReminders = true;
  bool _notifSound = true;
  bool _notifVibration = true;
  String _language = 'en';
  bool _darkMode = false;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final localeProvider = context.read<LocaleProvider>();
    if (mounted) {
      setState(() {
        _notificationsEnabled = prefs.getBool('notif_enabled') ?? true;
        _matchReminders = prefs.getBool('match_reminders') ?? true;
        _notifSound = prefs.getBool('notif_sound') ?? true;
        _notifVibration = prefs.getBool('notif_vibration') ?? true;
        _language = prefs.getString('language') ?? 'vi';
        _darkMode = localeProvider.isDark;
      });
    }
  }

  Future<void> _setPref(String key, dynamic value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is bool) await prefs.setBool(key, value);
    if (value is String) await prefs.setString(key, value);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final localeProvider = context.read<LocaleProvider>();

    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: Text(AppLocalizations.of(context)!.settings,
            style: const TextStyle(fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Profile banner
          if (auth.user != null)
            Consumer<UserProvider>(
              builder: (ctx, up, _) {
                final user = up.currentUser ?? auth.user!;
                final rs = ModernTheme.rankStyle(user.rankTitle);
                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0D1B2A), Color(0xFF1C3050)],
                      begin: Alignment.topLeft, end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: ModernTheme.elevatedShadow,
                  ),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundImage: user.photoUrl != null
                          ? NetworkImage(user.photoUrl!) : null,
                      backgroundColor: ModernTheme.brand.withValues(alpha: 0.2),
                      child: user.photoUrl == null
                          ? Text(user.displayName[0].toUpperCase(),
                              style: const TextStyle(color: ModernTheme.brand,
                                  fontWeight: FontWeight.w800, fontSize: 20))
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(user.displayName,
                          style: const TextStyle(color: Colors.white,
                              fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 4),
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: rs.color.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: rs.color.withValues(alpha: 0.3)),
                          ),
                          child: Text('${rs.icon} ${user.rankTitle}',
                              style: TextStyle(color: rs.color,
                                  fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 8),
                        Text('${user.eloRating} ELO',
                            style: const TextStyle(
                                color: Colors.white60, fontSize: 12)),
                      ]),
                    ])),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: ModernTheme.brand.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: ModernTheme.brand.withValues(alpha: 0.25)),
                      ),
                      child: Column(children: [
                        Text('${user.wins}',
                            style: const TextStyle(color: ModernTheme.brand,
                                fontWeight: FontWeight.w800, fontSize: 18)),
                        const Text('wins', style: TextStyle(
                            color: Colors.white54, fontSize: 10)),
                      ]),
                    ),
                  ]),
                );
              },
            ),
          // Account section
          if (auth.user != null) ...[
            _SectionHeader(AppLocalizations.of(context)!.account),
            _SettingsCard(children: [
              _UserTile(
                name: auth.user!.displayName,
                email: auth.user!.email,
                photoUrl: auth.user!.photoUrl,
              ),
            ]),
            const SizedBox(height: 16),
          ],

          // Notifications
          _SectionHeader(AppLocalizations.of(context)!.notifications),
          _SettingsCard(children: [
            _SwitchTile(
              icon: Icons.notifications_outlined,
              label: AppLocalizations.of(context)!.pushNotifications,
              subtitle: AppLocalizations.of(context)!.matchUpdates,
              value: _notificationsEnabled,
              onChanged: (v) {
                setState(() => _notificationsEnabled = v);
                _setPref('notif_enabled', v);
              },
            ),
            const Divider(height: 1, indent: 54),
            _SwitchTile(
              icon: Icons.alarm_outlined,
              label: AppLocalizations.of(context)!.matchReminders,
              subtitle: AppLocalizations.of(context)!.matchRemindersSubtitle,
              value: _matchReminders,
              onChanged: (v) {
                setState(() => _matchReminders = v);
                _setPref('match_reminders', v);
              },
            ),
          _SwitchTile(
              icon: Icons.volume_up_outlined,
              label: AppLocalizations.of(context)!.notificationSound,
              subtitle: AppLocalizations.of(context)!.notificationSoundSubtitle,
              value: _notifSound,
              onChanged: (v) {
                setState(() => _notifSound = v);
                _setPref('notif_sound', v); AppSoundService.setSoundEnabled(v);
              },
            ),
          _SwitchTile(
              icon: Icons.vibration_outlined,
              label: AppLocalizations.of(context)!.vibration,
              subtitle: AppLocalizations.of(context)!.vibrationSubtitle,
              value: _notifVibration,
              onChanged: (v) {
                setState(() => _notifVibration = v);
                _setPref('notif_vibration', v); AppSoundService.setHapticEnabled(v);
              },
            ),
          ]),
          const SizedBox(height: 16),

          // Appearance
          _SectionHeader(AppLocalizations.of(context)!.appearance),
          _SettingsCard(children: [
            _SwitchTile(
              icon: Icons.dark_mode_outlined,
              label: AppLocalizations.of(context)!.darkMode,
              subtitle: AppLocalizations.of(context)!.darkModeSubtitle,
              value: _darkMode,
              onChanged: (v) {
                setState(() => _darkMode = v);
                context.read<LocaleProvider>().setDarkMode(v);
              },
            ),
          ]),
          const SizedBox(height: 16),

          // Language
          _SectionHeader(AppLocalizations.of(context)!.language),
          _SettingsCard(children: [
            _SelectTile(
              icon: Icons.language_outlined,
              label: AppLocalizations.of(context)!.appLanguage,
              value: _language == 'vi' ? AppLocalizations.of(context)!.vietnamese : AppLocalizations.of(context)!.english,
              onTap: () => _showLanguagePicker(context, localeProvider),
            ),
          ]),
          const SizedBox(height: 16),

          // About
          _SectionHeader(AppLocalizations.of(context)!.about),
          _SettingsCard(children: [
            _NavTile(
              icon: Icons.info_outline,
              label: AppLocalizations.of(context)!.version,
              trailing: const Text('1.0.0',
                  style: TextStyle(color: Colors.grey, fontSize: 13)),
            ),
            const Divider(height: 1, indent: 54),
            _NavTile(
              icon: Icons.privacy_tip_outlined,
              label: AppLocalizations.of(context)!.privacyPolicy,
              onTap: () {},
            ),
            const Divider(height: 1, indent: 54),
            _NavTile(
              icon: Icons.description_outlined,
              label: AppLocalizations.of(context)!.termsOfService,
              onTap: () {},
            ),
          ]),
          const SizedBox(height: 24),

          // Sign out / delete account
          if (auth.user != null) ...[
            _SettingsCard(children: [
              _NavTile(
                icon: Icons.logout,
                label: AppLocalizations.of(context)!.signOut,
                color: Colors.red,
                onTap: () => _confirmSignOut(context),
              ),
            ]),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () => _confirmDeleteAccount(context),
                child: Text(AppLocalizations.of(context)!.deleteAccount,
                    style: const TextStyle(color: Colors.red, fontSize: 12)),
              ),
            ),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _showLanguagePicker(BuildContext context, LocaleProvider locale) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(AppLocalizations.of(context)!.chooseLanguage,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold,
                  color: ModernTheme.textPremiumDark)),
          const SizedBox(height: 16),
          _LangOption(
            label: '🇬🇧  ${AppLocalizations.of(context)!.english}',
            selected: _language == 'en',
            onTap: () {
              setState(() => _language = 'en');
              _setPref('language', 'en');
              locale.setLocale(const Locale('en'));
              Navigator.pop(context);
            },
          ),
          const SizedBox(height: 8),
          _LangOption(
            label: '🇻🇳  ${AppLocalizations.of(context)!.vietnamese}',
            selected: _language == 'vi',
            onTap: () {
              setState(() => _language = 'vi');
              _setPref('language', 'vi');
              locale.setLocale(const Locale('vi'));
              Navigator.pop(context);
            },
          ),
        ]),
      ),
    );
  }

  void _confirmSignOut(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.signOut),
        content: Text(AppLocalizations.of(context)!.confirmSignOut),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: Text(AppLocalizations.of(context)!.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              context.read<AuthProvider>().signOut();
            },
            child: Text(AppLocalizations.of(context)!.signOut, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteAccount(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.deleteAccount, style: const TextStyle(color: Colors.red)),
        content: Text(AppLocalizations.of(context)!.confirmDelete),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: Text(AppLocalizations.of(context)!.cancel)),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await context.read<AuthProvider>().signOut();
              } catch (e) {
                debugPrint('delete: $e');
              }
            },
            child: Text(AppLocalizations.of(context)!.delete, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

// ── Widgets ──────────────────────────────────────────────────────
class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Text(text.toUpperCase(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                color: Colors.grey, letterSpacing: 1)),
      );
}

class _SettingsCard extends StatelessWidget {
  final List<Widget> children;
  const _SettingsCard({required this.children});
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
        decoration: BoxDecoration(
          color: isDark ? ModernTheme.surfaceD1 : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: ModernTheme.cardShadow,
          border: Border.all(color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFEDF0F4)),
        ),
        child: Column(children: children),
      );
  }
}

class _UserTile extends StatelessWidget {
  final String name, email;
  final String? photoUrl;
  const _UserTile({required this.name, required this.email, this.photoUrl});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          CircleAvatar(
            radius: 22,
            backgroundImage: photoUrl != null ? NetworkImage(photoUrl!) : null,
            backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
            child: photoUrl == null
                ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: const TextStyle(
                        color: ModernTheme.accentGreen, fontWeight: FontWeight.bold))
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
            Text(email, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ])),
        ]),
      );
}

void _showAbout(BuildContext context) {
  showAboutDialog(
    context: context,
    applicationName: 'Pickleball Pro',
    applicationVersion: '1.0.0',
    applicationIcon: Container(
      width: 48, height: 48,
      decoration: BoxDecoration(
          gradient: ModernTheme.primaryGradient,
          borderRadius: BorderRadius.circular(12)),
      child: const Icon(Icons.sports_tennis, color: Colors.white, size: 26)),
    children: const [
      Text('Connect with players, find courts, and compete\nin your local pickleball community.'),
    ],
  );
}

class _InfoTile extends StatelessWidget {
  final IconData icon; final String label; final String? subtitle;
  final VoidCallback onTap;
  const _InfoTile(this.icon, this.label, this.subtitle, this.onTap);
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
            color: ModernTheme.brand.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: ModernTheme.brand, size: 18),
        ),
        title: Text(label, style: const TextStyle(fontSize: 14,
            fontWeight: FontWeight.w500)),
        subtitle: subtitle != null ? Text(subtitle!,
            style: const TextStyle(fontSize: 12)) : null,
        trailing: const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        onTap: onTap,
        dense: true,
      );
}

class _SwitchTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchTile({required this.icon, required this.label,
      required this.subtitle, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
            color: ModernTheme.brand.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: ModernTheme.brand, size: 18),
        ),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: Switch.adaptive(
          value: value, onChanged: onChanged,
          activeColor: ModernTheme.accentGreen,
        ),
      );
}

class _SelectTile extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final VoidCallback onTap;
  const _SelectTile({required this.icon, required this.label,
      required this.value, required this.onTap});
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
            color: ModernTheme.brand.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: ModernTheme.brand, size: 18),
        ),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(value, style: const TextStyle(color: Colors.grey, fontSize: 13)),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
        ]),
        onTap: onTap,
      );
}

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;
  const _NavTile({required this.icon, required this.label,
      this.color, this.trailing, this.onTap});
  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, color: color ?? ModernTheme.accentGreen, size: 20),
        title: Text(label,
            style: TextStyle(fontWeight: FontWeight.w500, color: color)),
        trailing: trailing ?? (onTap != null
            ? const Icon(Icons.chevron_right, color: Colors.grey, size: 18)
            : null),
        onTap: onTap,
      );
}

class _LangOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _LangOption({required this.label, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: selected ? ModernTheme.accentGreen.withValues(alpha: 0.1) : Colors.grey.shade50,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? ModernTheme.accentGreen : Colors.grey.shade200,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(children: [
            Text(label, style: TextStyle(
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? ModernTheme.accentGreen : ModernTheme.textPremiumDark)),
            const Spacer(),
            if (selected) const Icon(Icons.check_circle, color: ModernTheme.accentGreen, size: 20),
          ]),
        ),
      );
}
