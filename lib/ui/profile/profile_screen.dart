import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/user_provider.dart';
import '../../logic/match_provider.dart';
import '../../data/models/user_model.dart';
import '../../data/models/match_model.dart';
import '../matches/match_result_detail_screen.dart';
import '../settings/settings_screen.dart';
import '../community/elo_history_screen.dart';
import '../../core/utils/image_helper.dart';
import '../../core/services/social_activity_service.dart';
import 'rank_card_share.dart';
import 'album_tab.dart';
import '../widgets/tier_badge.dart';
import '../../utils/tier_helper.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;

  @override
  void initState() {
    super.initState();
    final role = context.read<AuthProvider>().user?.role ?? UserRole.player;
    _tab = TabController(length: role == UserRole.owner ? 3 : 4, vsync: this);
    Future.microtask(() {
      if (!mounted) return;
      final userId = context.read<AuthProvider>().user?.id;
      if (userId != null) {
        context.read<UserProvider>().loadCurrentUser(userId);
        context.read<MatchProvider>().loadMyMatches(userId);
      }
    });
  }

  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.user == null) return const _GuestView();
    final user = context.watch<UserProvider>().currentUser ?? auth.user!;
    final matches = context.watch<MatchProvider>().myMatches;

    return Scaffold(
      backgroundColor: ModernTheme.bg_(context),
      body: RefreshIndicator(
        onRefresh: () async {
          await context.read<UserProvider>().loadCurrentUser(user.id);
          await context.read<MatchProvider>().loadMyMatches(user.id);
        },
        child: NestedScrollView(
          headerSliverBuilder: (_, __) => [
            SliverToBoxAdapter(child: _Header(user: user, onEdit: () => _showEdit(context, user))),
            if (user.role == UserRole.player)
              SliverToBoxAdapter(child: _Stats(user: user, matchCount: matches.length)),
            SliverPersistentHeader(pinned: true, delegate: _TabDelegate(_tab, user.role)),
          ],
          body: TabBarView(
            controller: _tab,
            children: user.role == UserRole.owner
                ? [
                    const _OwnerPlaceholderTab(),
                    AlbumTab(userId: user.id, displayName: user.displayName, isOwnProfile: true),
                    _AccountTab(user: user),
                  ]
                : [
                    _MatchesTab(matches: matches),
                    _BadgesTab(user: user, matchCount: matches.length),
                    AlbumTab(userId: user.id, displayName: user.displayName, isOwnProfile: true),
                    _AccountTab(user: user),
                  ],
          ),
        ),
      ),
    );
  }

  void _showEdit(BuildContext context, AppUser user) {
    final nameCtrl = TextEditingController(text: user.displayName);
    bool uploading = false;
    String? avatarUrl = user.photoUrl;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(24, 24, 24,
              MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(AppLocalizations.of(context)!.editProfile,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold,
                    color: ModernTheme.textPremiumDark)),
            const SizedBox(height: 20),
            // Avatar
            Center(
              child: GestureDetector(
                onTap: () async {
                  try {
                    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
                    if (file == null) return;
                    setS(() => uploading = true);

                    final resizedBytes = await ImageHelper.resizeAvatar(file);
                    if (resizedBytes == null) {
                      setS(() => uploading = false);
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(content: Text('Ảnh quá lớn (max 500KB sau nén)'), backgroundColor: Colors.red));
                      }
                      return;
                    }

                    final storagePath = '${user.id}/avatar.jpg';
                    await Supabase.instance.client.storage
                        .from('avatars')
                        .uploadBinary(
                          storagePath, resizedBytes,
                          fileOptions: const FileOptions(
                              upsert: true,
                              contentType: 'image/jpeg'),
                        );

                    // Force cache-bust with timestamp v
                    final ts = DateTime.now().millisecondsSinceEpoch;
                    final url = Supabase.instance.client.storage
                        .from('avatars')
                        .getPublicUrl(storagePath);
                    setS(() {
                      avatarUrl = '$url?v=$ts';
                      uploading = false;
                    });
                  } catch (e, stack) {
                    debugPrint("ERROR: $e");
                    debugPrint(stack.toString());
                    setS(() => uploading = false);
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(content: Text('Network error. Please try again.'),
                              backgroundColor: Colors.red));
                    }
                  }
                },
                child: Stack(alignment: Alignment.bottomRight, children: [
                  CircleAvatar(
                    radius: 40,
                    backgroundImage: avatarUrl != null
                        ? CachedNetworkImageProvider(
                            avatarUrl!,
                            cacheKey: avatarUrl, // timestamp already in URL as cache-buster
                          )
                        : null,
                    backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
                    child: uploading
                        ? const CircularProgressIndicator(strokeWidth: 2)
                        : avatarUrl == null
                            ? Text(user.displayName[0].toUpperCase(),
                                style: const TextStyle(fontSize: 28,
                                    color: ModernTheme.accentGreen,
                                    fontWeight: FontWeight.bold))
                            : null,
                  ),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: ModernTheme.accentGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: const Icon(Icons.camera_alt, color: Colors.white, size: 14),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 6),
            Center(child: Text(AppLocalizations.of(context)!.tapToChangeAvatar,
                style: const TextStyle(color: Colors.grey, fontSize: 12))),
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.displayName,
                  prefixIcon: const Icon(Icons.person_outline)),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: uploading ? null : () async {
                final updated = user.copyWith(
                    displayName: nameCtrl.text.trim(),
                    photoUrl: avatarUrl);
                await context.read<UserProvider>().updateUser(updated);
                // Also update avatar_url in DB + trigger real-time auto-post
                if (avatarUrl != null && avatarUrl != user.photoUrl) {
                  try {
                    await Supabase.instance.client.from('profiles')
                        .update({'avatar_url': avatarUrl}).eq('id', user.id);
                    // Auto-post new avatar to social feed
                    await SocialActivityService.onAvatarUpdated(
                      userId: user.id,
                      displayName: nameCtrl.text.trim().isNotEmpty
                          ? nameCtrl.text.trim() : user.displayName,
                      avatarUrl: avatarUrl!,
                    );
                  } catch (e, stack) {
                    debugPrint("ERROR: $e");
                    debugPrint(stack.toString());
                  }
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text(AppLocalizations.of(context)!.saveChanges,
                  style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────
class _Header extends StatelessWidget {
  final AppUser user;
  final VoidCallback onEdit;
  const _Header({required this.user, required this.onEdit});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 52, 20, 24),
        decoration: const BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0D1B2A), Color(0xFF1A2E45), Color(0xFF0F2438)],
            begin: Alignment.topLeft, end: Alignment.bottomRight,
          ),
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
        ),
        child: Column(children: [
          Stack(alignment: Alignment.bottomRight, children: [
            CircleAvatar(
              radius: 46,
              backgroundImage: user.photoUrl != null
                  ? CachedNetworkImageProvider('${user.photoUrl}${user.photoUrl!.contains('?') ? '&' : '?'}v=${DateTime.now().millisecondsSinceEpoch}') : null,
              backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.2),
              child: user.photoUrl == null
                  ? Text(user.displayName.isNotEmpty ? user.displayName[0].toUpperCase() : '?',
                      style: const TextStyle(fontSize: 36, color: ModernTheme.accentGreen,
                          fontWeight: FontWeight.bold))
                  : null,
            ),
            GestureDetector(
              onTap: onEdit,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: ModernTheme.accentGreen, shape: BoxShape.circle,
                  border: Border.all(color: ModernTheme.textPremiumDark, width: 2),
                ),
                child: const Icon(Icons.edit, color: Colors.white, size: 14),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Text(user.displayName,
              style: const TextStyle(color: Colors.white, fontSize: 20,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(user.email, style: const TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            TierBadge(xp: user.xpTotal, showLabel: true),
            const SizedBox(width: 8),
            _Chip('${user.xpTotal} XP', ModernTheme.accentGreen),
          ]),
          const SizedBox(height: 16),
          // --- XP Progress Bar ---
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${TierHelper.getCurrentTierMinXp(user.xpTotal)}', style: const TextStyle(color: Colors.white70, fontSize: 10)),
                    Text('${TierHelper.getNextTierMinXp(user.xpTotal)}', style: const TextStyle(color: Colors.white70, fontSize: 10)),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: TierHelper.getProgress(user.xpTotal),
                    backgroundColor: Colors.white24,
                    valueColor: AlwaysStoppedAnimation<Color>(TierHelper.getTierColor(TierHelper.getTier(user.xpTotal))),
                    minHeight: 6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => EloHistoryScreen(
                  userId: user.id, displayName: user.displayName))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.trending_up, size: 14, color: Colors.white54),
              const SizedBox(width: 4),
              Text(AppLocalizations.of(context)!.viewEloHistory,
                  style: const TextStyle(color: Colors.white54, fontSize: 12,
                      decoration: TextDecoration.underline,
                      decorationColor: Colors.white54)),
            ]),
          ),
          const SizedBox(height: 12),
          // Share rank card button
          ElevatedButton.icon(
            onPressed: () => showRankCardSheet(
              context,
              userId: user.id,
              displayName: user.displayName,
              avatarUrl: user.photoUrl,
              elo: user.eloRating,
              wins: user.wins,
              winStreak: 0, // basic profile share
            ),
            icon: const Icon(Icons.share_rounded, size: 16),
            label: Text(AppLocalizations.of(context)!.shareRankCard),
            style: ElevatedButton.styleFrom(
              backgroundColor: _rankColor(user.rankTitle).withValues(alpha: 0.85),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              elevation: 0,
              textStyle: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
        ]),
      );

  Color _rankColor(String r) {
    switch (r) {
      case 'Diamond': return Colors.cyan;
      case 'Platinum': return Colors.blueGrey;
      case 'Gold': return const Color(0xFFFFD700);
      case 'Silver': return Colors.grey;
      default: return const Color(0xFFCD7F32);
    }
  }
}

class _Chip extends StatelessWidget {
  final String text; final Color color;
  const _Chip(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(text, style: TextStyle(color: color,
            fontWeight: FontWeight.bold, fontSize: 12)),
      );
}

// ── Stats bar ─────────────────────────────────────────────────────
class _Stats extends StatelessWidget {
  final AppUser user; final int matchCount;
  const _Stats({required this.user, required this.matchCount});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          _Tile('$matchCount', AppLocalizations.of(context)!.tabMatches),
          _Tile('${user.wins}', AppLocalizations.of(context)!.wins),
          _Tile('${user.losses}', AppLocalizations.of(context)!.losses),
          _Tile('${(user.winRate * 100).toStringAsFixed(0)}%', AppLocalizations.of(context)!.winRate),
        ]),
      );
}

class _Tile extends StatefulWidget {
  final String v, l;
  const _Tile(this.v, this.l);
  @override State<_Tile> createState() => _TileState();
}
class _TileState extends State<_Tile> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
    Future.delayed(const Duration(milliseconds: 200), () { if (mounted) _ctrl.forward(); });
  }
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Expanded(
        child: ScaleTransition(
          scale: _scale,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 3),
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: ModernTheme.surface(context),
              borderRadius: BorderRadius.circular(12),
              boxShadow: ModernTheme.cardShadow,
              border: Border.all(color: Theme.of(context).brightness == Brightness.dark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFEDF0F4)),
            ),
            child: Column(children: [
              Text(widget.v, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold,
                  color: ModernTheme.text(context))),
              const SizedBox(height: 2),
              Text(widget.l, style: const TextStyle(fontSize: 10, color: Colors.grey)),
            ]),
          ),
        ),
      );
}

// ── Tab delegate ──────────────────────────────────────────────────
class _TabDelegate extends SliverPersistentHeaderDelegate {
  final TabController tab;
  final UserRole role;
  const _TabDelegate(this.tab, this.role);
  @override double get minExtent => 46;
  @override double get maxExtent => 46;
  @override
  Widget build(BuildContext context, __, ___) => Container(
        color: ModernTheme.lightBg,
        child: TabBar(
          controller: tab,
          labelColor: ModernTheme.accentGreen,
          unselectedLabelColor: ModernTheme.textPremiumGray,
          indicatorColor: ModernTheme.accentGreen,
          isScrollable: true,
          tabs: role == UserRole.owner
              ? [
                  const Tab(text: 'Chủ sân'),
                  Tab(text: AppLocalizations.of(context)!.album),
                  Tab(text: AppLocalizations.of(context)!.account),
                ]
              : [
                  Tab(text: AppLocalizations.of(context)!.tabMatches),
                  Tab(text: AppLocalizations.of(context)!.badges),
                  Tab(text: AppLocalizations.of(context)!.album),
                  Tab(text: AppLocalizations.of(context)!.account),
                ],
        ),
      );
  @override bool shouldRebuild(_) => false;
}

// ── Matches Tab ───────────────────────────────────────────────────
class _MatchesTab extends StatelessWidget {
  final List<MatchModel> matches;
  const _MatchesTab({required this.matches});
  @override
  Widget build(BuildContext context) {
    if (matches.isEmpty) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.sports_tennis, size: 56, color: Colors.grey),
        const SizedBox(height: 12),
        Text(AppLocalizations.of(context)!.noMatchesYet, style: const TextStyle(color: Colors.grey, fontSize: 15)),
        Text(AppLocalizations.of(context)!.joinOrCreate, style: const TextStyle(color: Colors.grey)),
      ]));
    }
    final fmt = DateFormat('d MMM');
    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: matches.length,
      itemBuilder: (ctx, i) {
        final m = matches[i];
        final statusColor = _sc(m.status);
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => Navigator.push(ctx, MaterialPageRoute(
                builder: (_) => MatchResultDetailScreen(match: m))),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.sports_tennis, size: 20, color: statusColor),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(m.courtName ?? 'Match',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  Text('Host: ${m.hostName ?? "?"}  ·  ${m.playerCount}/4',
                      style: const TextStyle(color: Colors.grey, fontSize: 11)),
                ])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(m.status.toUpperCase(),
                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold,
                            color: statusColor)),
                  ),
                  if (m.matchTime != null) ...[
                    const SizedBox(height: 3),
                    Text(fmt.format(m.matchTime!),
                        style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  ],
                ]),
              ]),
            ),
          ),
        );
      },
    );
  }
  Color _sc(String s) {
    switch (s) {
      case 'open': return ModernTheme.accentGreen;
      case 'full': return Colors.orange;
      case 'completed': return Colors.blue;
      default: return Colors.grey;
    }
  }
}

// ── Badges Tab ────────────────────────────────────────────────────
class _BadgesTab extends StatelessWidget {
  final AppUser user; final int matchCount;
  const _BadgesTab({required this.user, required this.matchCount});

  List<_BadgeData> get _badges => [
    _BadgeData('First Match', 'Play your first match', Icons.sports_tennis, matchCount >= 1, Colors.blue),
    _BadgeData('First Win', 'Win your first match', Icons.emoji_events, user.wins >= 1, const Color(0xFFFFD700)),
    _BadgeData('Veteran', 'Play 10 matches', Icons.military_tech, matchCount >= 10, Colors.purple),
    _BadgeData('Champion', 'Win 10 matches', Icons.workspace_premium, user.wins >= 10, Colors.orange),
    _BadgeData('Silver Rank', 'Reach 1100 ELO', Icons.star_half, user.eloRating >= 1100, Colors.grey),
    _BadgeData('Gold Rank', 'Reach 1200 ELO', Icons.star, user.eloRating >= 1200, const Color(0xFFFFD700)),
    _BadgeData('Platinum', 'Reach 1400 ELO', Icons.diamond_outlined, user.eloRating >= 1400, Colors.cyan),
    _BadgeData('Diamond', 'Reach 1600 ELO', Icons.diamond, user.eloRating >= 1600, Colors.blueAccent),
  ];

  @override
  Widget build(BuildContext context) {
    final earned = _badges.where((b) => b.earned).length;
    return Column(children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('$earned/${_badges.length} badges',
                style: const TextStyle(fontWeight: FontWeight.bold,
                    color: ModernTheme.textPremiumDark)),
            const Spacer(),
            Text('${(earned / _badges.length * 100).toStringAsFixed(0)}% complete',
                style: const TextStyle(color: ModernTheme.accentGreen,
                    fontWeight: FontWeight.bold, fontSize: 13)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: earned / _badges.length,
              backgroundColor: Colors.grey.shade200,
              valueColor: const AlwaysStoppedAnimation(ModernTheme.accentGreen),
              minHeight: 8,
            ),
          ),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: GridView.builder(
          padding: const EdgeInsets.all(14),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10,
            childAspectRatio: 1.2,
          ),
          itemCount: _badges.length,
          itemBuilder: (_, i) {
            final b = _badges[i];
            return AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              decoration: BoxDecoration(
                color: b.earned
                    ? b.color.withValues(alpha: 0.1)
                    : Theme.of(context).brightness == Brightness.dark
                        ? Colors.white.withValues(alpha: 0.04)
                        : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: b.earned
                      ? b.color.withValues(alpha: 0.4)
                      : Colors.grey.shade200,
                  width: b.earned ? 1.5 : 1,
                ),
                boxShadow: b.earned ? [
                  BoxShadow(
                    color: b.color.withValues(alpha: 0.2),
                    blurRadius: 12, spreadRadius: 1),
                ] : null,
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(b.icon, size: 34, color: b.earned ? b.color : Colors.grey.shade300),
                const SizedBox(height: 6),
                Text(b.name, textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12,
                        color: b.earned ? ModernTheme.textPremiumDark : Colors.grey)),
                const SizedBox(height: 3),
                Text(b.desc, textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                if (b.earned) ...[
                  const SizedBox(height: 5),
                  const Icon(Icons.check_circle, color: ModernTheme.accentGreen, size: 16),
                ],
              ]),
            );
          },
        ),
      ),
    ]);
  }
}

class _BadgeData {
  final String name, desc; final IconData icon; final bool earned; final Color color;
  const _BadgeData(this.name, this.desc, this.icon, this.earned, this.color);
}

// ── Account Tab ───────────────────────────────────────────────────
class _AccountTab extends StatelessWidget {
  final AppUser user;
  const _AccountTab({required this.user});
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _SectionLabel(AppLocalizations.of(context)!.preferences),
          _NavTile(Icons.settings_outlined, AppLocalizations.of(context)!.settings, null, () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
          const SizedBox(height: 16),
          _SectionLabel(AppLocalizations.of(context)!.account),
          _NavTile(Icons.lock_outline, AppLocalizations.of(context)!.changePassword, null, () => _changePassword(context)),
          _NavTile(Icons.logout, AppLocalizations.of(context)!.signOut, Colors.red, () => _confirmSignOut(context)),
          const SizedBox(height: 8),
          Center(child: TextButton(
            onPressed: () {},
            child: Text(AppLocalizations.of(context)!.deleteAccount,
                style: const TextStyle(color: Colors.red, fontSize: 12)),
          )),
        ],
      );

  void _changePassword(BuildContext context) {
    final ctrl = TextEditingController();
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text(AppLocalizations.of(context)!.changePassword),
      content: TextField(controller: ctrl, obscureText: true,
          decoration: InputDecoration(labelText: AppLocalizations.of(context)!.newPassword)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(onPressed: () async {
          if (ctrl.text.length < 6) return;
          try {
            await Supabase.instance.client.auth
                .updateUser(UserAttributes(password: ctrl.text));
            if (ctx.mounted) {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(AppLocalizations.of(context)!.passwordUpdated)));
            }
          } catch (e, stack) {
            debugPrint("ERROR: $e");
            debugPrint(stack.toString());
            if (ctx.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Network error. Please try again.')));
            }
          }
        }, child: const Text('Update')),
      ],
    ));
  }

  void _confirmSignOut(BuildContext context) {
    showDialog(context: context, builder: (ctx) => AlertDialog(
      title: Text(AppLocalizations.of(context)!.signOut),
      content: Text(AppLocalizations.of(context)!.confirmSignOut),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () { Navigator.pop(ctx); context.read<AuthProvider>().signOut(); },
          child: Text(AppLocalizations.of(context)!.signOut, style: const TextStyle(color: Colors.white)),
        ),
      ],
    ));
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4, top: 4),
        child: Text(text,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                color: Colors.grey, letterSpacing: 1)),
      );
}

class _NavTile extends StatelessWidget {
  final IconData icon; final String label; final Color? color; final VoidCallback onTap;
  const _NavTile(this.icon, this.label, this.color, this.onTap);
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 6),
        child: ListTile(
          leading: Icon(icon, color: color ?? ModernTheme.accentGreen, size: 20),
          title: Text(label, style: TextStyle(fontWeight: FontWeight.w500, color: color)),
          trailing: const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
          onTap: onTap,
        ),
      );
}

// ── Owner Placeholder Tab ─────────────────────────────────────────
class _OwnerPlaceholderTab extends StatelessWidget {
  const _OwnerPlaceholderTab();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: ModernTheme.accentGreen.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: ModernTheme.accentGreen.withValues(alpha: 0.2)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: ModernTheme.accentGreen.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.store_outlined,
                    color: ModernTheme.accentGreen, size: 22),
              ),
              const SizedBox(width: 12),
              const Text('Dashboard Chủ sân',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 16),
            _PlaceholderRow(Icons.location_on_outlined, 'Danh sách sân sở hữu'),
            _PlaceholderRow(Icons.bar_chart_rounded, 'Doanh thu theo kỳ'),
            _PlaceholderRow(Icons.calendar_today_outlined, 'Lịch đặt sân'),
            _PlaceholderRow(Icons.inventory_2_outlined, 'Quản lý kho hàng'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(children: [
                Icon(Icons.construction_rounded, size: 14, color: Colors.orange),
                SizedBox(width: 8),
                Text('Sẽ phát triển sau',
                    style: TextStyle(fontSize: 12, color: Colors.orange,
                        fontWeight: FontWeight.w500)),
              ]),
            ),
          ]),
        ),
      ],
    );
  }
}

class _PlaceholderRow extends StatelessWidget {
  final IconData icon;
  final String label;
  const _PlaceholderRow(this.icon, this.label);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Icon(icon, size: 16, color: Colors.grey),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey)),
        ]),
      );
}

class _GuestView extends StatelessWidget {
  const _GuestView();
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: ModernTheme.lightBg,
        body: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.person_outline, size: 72, color: Colors.grey),
          const SizedBox(height: 16),
          Text(AppLocalizations.of(context)!.notSignedIn, style: const TextStyle(fontSize: 18,
              fontWeight: FontWeight.bold, color: ModernTheme.textPremiumDark)),
          const SizedBox(height: 8),
          Text(AppLocalizations.of(context)!.signInToViewProfile,
              style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 24),
          ElevatedButton(
              onPressed: () => context.go('/login'),
              child: Text(AppLocalizations.of(context)!.signIn)),
        ])),
      );
}
