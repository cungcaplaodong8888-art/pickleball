import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/user_provider.dart';
import '../../logic/court_provider.dart';
import '../../logic/auth_provider.dart';
import '../../data/models/user_model.dart';
import '../community/player_profile_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});
  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  final _searchOwnerCtrl  = TextEditingController();
  final _searchAdminCtrl  = TextEditingController();
  final _searchPlayerCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
    Future.microtask(() async {
      if (!mounted) return;
      context.read<UserProvider>().loadPlayers();
      context.read<CourtProvider>().loadCourts();

      // ── DEBUG ──────────────────────────────────────────────────
      final user = Supabase.instance.client.auth.currentUser;
      debugPrint('USER: $user');
      try {
        final data = await Supabase.instance.client.from('profiles').select();
        debugPrint('DATA (${(data as List).length} rows): $data');
      } catch (e) {
        debugPrint('DATA ERROR: $e');
      }
      try {
        final posts = await Supabase.instance.client.from('feed_posts').select();
        debugPrint('FEED RAW: $posts');
        debugPrint('FEED_POSTS (${(posts as List).length} rows): $posts');
      } catch (e) {
        debugPrint('FEED_POSTS ERROR: $e');
      }
      // ───────────────────────────────────────────────────────────
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    _searchOwnerCtrl.dispose();
    _searchAdminCtrl.dispose();
    _searchPlayerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Bảng điều khiển Admin',
            style: TextStyle(fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Tải lại',
            onPressed: () {
              context.read<UserProvider>().loadPlayers();
              context.read<CourtProvider>().loadCourts();
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.red),
            tooltip: 'Đăng xuất',
            onPressed: () => context.read<AuthProvider>().signOut(),
          ),
        ],
        bottom: TabBar(
          controller: _tab,
          labelColor: ModernTheme.accentGreen,
          unselectedLabelColor: ModernTheme.textPremiumGray,
          indicatorColor: ModernTheme.accentGreen,
          isScrollable: true,
          labelPadding: const EdgeInsets.symmetric(horizontal: 12),
          tabs: const [
            Tab(icon: Icon(Icons.store_outlined, size: 18), text: 'Chủ sân'),
            Tab(icon: Icon(Icons.verified_user_outlined, size: 18), text: 'Phê duyệt'),
            Tab(icon: Icon(Icons.admin_panel_settings, size: 18), text: 'Quản trị'),
            Tab(icon: Icon(Icons.sports_tennis_outlined, size: 18), text: 'Người chơi'),
            Tab(icon: Icon(Icons.location_on_outlined, size: 18), text: 'Sân'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          // Tab 1: Chủ sân — role == 'owner'
          _UsersTab(searchCtrl: _searchOwnerCtrl,  roleFilter: 'owner'),
          // Tab 2: Phê duyệt — chỉ owner chưa được xác minh
          const _ApprovalTab(),
          // Tab 3: Quản trị — role == 'admin'
          _UsersTab(searchCtrl: _searchAdminCtrl, roleFilter: 'admin'),
          // Tab 4: Người chơi — role == 'player'
          _UsersTab(searchCtrl: _searchPlayerCtrl, roleFilter: 'player'),
          // Tab 5: Sân
          const _CourtsTab(),
        ],
      ),
    );
  }
}

// Tab quản lý người dùng
class _UsersTab extends StatefulWidget {
  final TextEditingController searchCtrl;
  final String roleFilter; // 'owner', 'admin' hoặc 'player'
  const _UsersTab({required this.searchCtrl, required this.roleFilter});
  @override
  State<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<_UsersTab> {
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<UserProvider>();
    final allUsers = provider.players;
    final query = widget.searchCtrl.text.toLowerCase();

    // Lọc theo role
    final roleFiltered = allUsers.where((u) {
      if (widget.roleFilter == 'owner') return u.role == 'owner';
      if (widget.roleFilter == 'admin') return u.role == 'admin';
      return u.role == 'player';
    }).toList();

    final filtered = query.isEmpty
        ? roleFiltered
        : roleFiltered.where((u) =>
            u.displayName.toLowerCase().contains(query) ||
            u.email.toLowerCase().contains(query)).toList();

    final label = switch (widget.roleFilter) {
      'owner' => 'chủ sân',
      'admin' => 'quản trị',
      _ => 'người chơi',
    };

    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: widget.searchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Tìm theo tên hoặc email...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: widget.searchCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () { widget.searchCtrl.clear(); setState(() {}); })
                : null,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(children: [
          Text('${filtered.length} $label',
              style: const TextStyle(color: Colors.grey, fontSize: 12)),
        ]),
      ),
      Expanded(
        child: provider.isLoading && allUsers.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : filtered.isEmpty
                ? const Center(
                    child: Text('Không tìm thấy.',
                        style: TextStyle(color: Colors.grey)),
                  )
                : RefreshIndicator(
                    onRefresh: () => context.read<UserProvider>().loadPlayers(),
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: filtered.length + 1,
                      itemBuilder: (_, i) {
                        if (i < filtered.length) {
                          return _UserTile(user: filtered[i]);
                        }

                        if (!provider.hasMorePlayers) {
                          return const SizedBox(height: 16);
                        }

                        return Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 16),
                          child: Center(
                            child: provider.isLoadingMore
                                ? const Padding(
                                    padding: EdgeInsets.all(8),
                                    child: CircularProgressIndicator(),
                                  )
                                : OutlinedButton.icon(
                                    onPressed: () => context.read<UserProvider>().loadMorePlayers(),
                                    icon: const Icon(Icons.expand_more),
                                    label: const Text('Tải thêm'),
                                  ),
                          ),
                        );
                      },
                    ),
                  ),
      ),
    ]);
  }
}

class _UserTile extends StatelessWidget {
  final AppUser user;
  const _UserTile({required this.user});

  Color _roleColor(String r) {
    switch (r) {
      case 'admin':  return Colors.red;
      case 'owner':  return Colors.orange;
      case 'staff':  return Colors.indigo;
      case 'player': return ModernTheme.accentGreen;
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rc = _roleColor(user.role);
    final isSuspended = user.displayName.startsWith('[SUSPENDED]');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: null, // Không mở profile khi bấm toàn dòng
        leading: CircleAvatar(
          backgroundImage: user.photoUrl != null ? NetworkImage(user.photoUrl!) : null,
          backgroundColor: rc.withValues(alpha: 0.15),
          child: user.photoUrl == null
              ? Text(user.displayName.isNotEmpty ? user.displayName[0].toUpperCase() : '?',
                  style: TextStyle(color: rc, fontWeight: FontWeight.bold))
              : null,
        ),
        title: GestureDetector(
          onTap: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => PlayerProfileScreen(playerId: user.id))),
          child: Text(user.displayName,
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: isSuspended ? Colors.grey : ModernTheme.accentGreen,
                  decoration: TextDecoration.underline,
                  decorationColor: ModernTheme.accentGreen)),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(user.email, style: const TextStyle(fontSize: 11)),
            if (user.phoneNumber != null && user.phoneNumber!.isNotEmpty)
              Row(children: [
                const Icon(Icons.phone_outlined, size: 11, color: Colors.grey),
                const SizedBox(width: 3),
                Text(user.phoneNumber!,
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ]),
          ],
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          // Badge role
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: rc.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(user.role,
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: rc)),
          ),
          // Chỉ cho duyệt/từ chối owner chưa xác minh.
          if (user.role == 'owner' && !user.isVerified) ...[
            const SizedBox(width: 6),
            OutlinedButton(
              onPressed: () => _confirmReject(context, user),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.red,
                side: const BorderSide(color: Colors.red),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              child: const Text('Từ chối', style: TextStyle(fontSize: 11)),
            ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: () => _confirmApproveOwner(context, user),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green.shade600,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              child: const Text('Duyệt', style: TextStyle(fontSize: 11)),
            ),
          ],
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, size: 18, color: Colors.grey),
            onSelected: (v) {
              if (v == 'view') {
                Navigator.push(context,
                  MaterialPageRoute(builder: (_) => PlayerProfileScreen(playerId: user.id)));
              }
              if (v == 'suspend') _confirmSuspend(context, user);
              if (v == 'approve_owner') _confirmApproveOwner(context, user);
              if (v == 'delete') _confirmDelete(context, user);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'view',
                  child: Row(children: [Icon(Icons.person_outline, size: 16),
                      SizedBox(width: 8), Text('Xem hồ sơ')])),
              if (user.role == 'owner' && !user.isVerified)
                const PopupMenuItem(value: 'approve_owner',
                    child: Row(children: [
                      Icon(Icons.verified_user_outlined, size: 16, color: Colors.green),
                      SizedBox(width: 8),
                      Text('Phê duyệt tài khoản',
                          style: TextStyle(color: Colors.green, fontWeight: FontWeight.w600)),
                    ])),
              PopupMenuItem(value: 'suspend',
                  child: Row(children: [
                    Icon(isSuspended ? Icons.lock_open_rounded : Icons.block_rounded,
                        size: 16, color: Colors.orange),
                    const SizedBox(width: 8),
                    Text(isSuspended ? 'Mở khóa' : 'Khóa tài khoản',
                        style: const TextStyle(color: Colors.orange)),
                  ])),
              const PopupMenuItem(value: 'delete',
                  child: Row(children: [
                    Icon(Icons.delete_outline, size: 16, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Xóa', style: TextStyle(color: Colors.red)),
                  ])),
            ],
          ),
        ]),
      ),
    );
  }

  void _confirmSuspend(BuildContext context, AppUser user) {
    final isSuspended = user.displayName.startsWith('[SUSPENDED]');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isSuspended ? 'Mở khóa tài khoản' : 'Khóa tài khoản'),
        content: Text(isSuspended
            ? 'Mở khóa cho "${user.displayName.replaceFirst("[SUSPENDED] ", "")}"?'
            : 'Khóa tài khoản "${user.displayName}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: isSuspended ? Colors.green : Colors.orange),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final newName = isSuspended
                    ? user.displayName.replaceFirst('[SUSPENDED] ', '')
                    : '[SUSPENDED] ${user.displayName}';
                await Supabase.instance.client.from('profiles')
                    .update({'display_name': newName}).eq('id', user.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(isSuspended ? 'Đã mở khóa.' : 'Đã khóa tài khoản.'),
                      behavior: SnackBarBehavior.floating));
                  context.read<UserProvider>().loadPlayers();
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Lỗi: $e')));
                }
              }
            },
            child: Text(isSuspended ? 'Mở khóa' : 'Khóa',
                style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmApproveOwner(BuildContext context, AppUser user) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Phê duyệt tài khoản'),
        content: Text('Đánh dấu "${user.displayName}" là đã được phê duyệt?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.green.shade600),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await Supabase.instance.client.from('profiles').update({
                  'is_verified': true,
                }).eq('id', user.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Đã phê duyệt "${user.displayName}".'),
                    backgroundColor: Colors.green.shade700,
                    behavior: SnackBarBehavior.floating,
                  ));
                  context.read<UserProvider>().loadPlayers();
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red));
                }
              }
            },
            child: const Text('Phê duyệt'),
          ),
        ],
      ),
    );
  }

  void _confirmReject(BuildContext context, AppUser user) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Từ chối duyệt'),
        content: Text('Giữ "${user.displayName}" ở trạng thái chưa được duyệt?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await Supabase.instance.client.from('profiles')
                    .update({'is_verified': false}).eq('id', user.id);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Đã từ chối "${user.displayName}".'),
                    backgroundColor: Colors.red.shade700,
                    behavior: SnackBarBehavior.floating,
                  ));
                  context.read<UserProvider>().loadPlayers();
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red));
                }
              }
            },
            child: const Text('Từ chối'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, AppUser user) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa người dùng'),
        content: Text('Xóa "${user.displayName}"? Hành động này không thể hoàn tác.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final userProvider = context.read<UserProvider>();
              Navigator.pop(ctx);
              final ok = await userProvider.deleteUserProfile(user.id);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? 'Đã xóa.' : 'Xóa thất bại.')));
              }
            },
            child: const Text('Xóa', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

// Tab phê duyệt owner chưa xác minh
class _ApprovalTab extends StatefulWidget {
  const _ApprovalTab();
  @override
  State<_ApprovalTab> createState() => _ApprovalTabState();
}

class _ApprovalTabState extends State<_ApprovalTab> {
  List<Map<String, dynamic>> _pending = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await Supabase.instance.client
          .from('profiles')
          .select('id, display_name, email, phone, created_at, is_verified, role')
          .eq('role', 'owner')
          .eq('is_verified', false)
          .order('created_at', ascending: false);
      debugPrint('[ApprovalTab] loaded ${(data as List).length} pending');
      if (mounted) {
        setState(() {
        _pending = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
      }
    } catch (e) {
      debugPrint('[ApprovalTab] load error: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _approve(String userId, String name) async {
    try {
      await Supabase.instance.client.from('profiles').update({
        'is_verified': true,
      }).eq('id', userId);
      if (!mounted) return;
      setState(() => _pending.removeWhere((p) => p['id'] == userId));
      // Refresh UserProvider để tab Chủ sân cập nhật ngay
      context.read<UserProvider>().loadPlayers();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Đã phê duyệt "$name".'),
        backgroundColor: Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _reject(String userId, String name) async {
    try {
      await Supabase.instance.client.from('profiles').update({
        'is_verified': false,
      }).eq('id', userId);
      if (!mounted) return;
      setState(() => _pending.removeWhere((p) => p['id'] == userId));
      // Refresh UserProvider để tab Người chơi cập nhật ngay
      context.read<UserProvider>().loadPlayers();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Đã từ chối yêu cầu của "$name".'),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: $e'), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_pending.isEmpty) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.check_circle_outline, size: 56, color: Colors.green.shade300),
        const SizedBox(height: 12),
        const Text('Không có tài khoản nào đang chờ duyệt.',
            style: TextStyle(color: Colors.grey, fontSize: 15)),
      ]));
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _pending.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final p = _pending[i];
          final name = p['display_name'] as String? ?? 'Không tên';
          final rawDate = p['created_at'] as String? ?? '';
          final createdAt = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
          final email = p['email'] as String? ?? '';
          final phone = p['phone'] as String? ?? '';
          return Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                CircleAvatar(
                  backgroundColor: Colors.orange.shade100,
                  child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                      style: TextStyle(color: Colors.orange.shade800, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  if (email.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Row(children: [
                      const Icon(Icons.email_outlined, size: 12, color: Colors.grey),
                      const SizedBox(width: 4),
                      Flexible(child: Text(email,
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                          overflow: TextOverflow.ellipsis)),
                    ]),
                  ],
                  if (phone.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Row(children: [
                      const Icon(Icons.phone_outlined, size: 12, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text(phone, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    ]),
                  ],
                  if (createdAt.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Row(children: [
                      const Icon(Icons.calendar_today_outlined, size: 12, color: Colors.grey),
                      const SizedBox(width: 4),
                      Text('Đăng ký: $createdAt',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                    ]),
                  ],
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'vai trò: ${p['role'] ?? 'không xác định'}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.orange,
                      ),
                    ),
                  ),
                ])),
                const SizedBox(width: 8),
                // Nút từ chối
                OutlinedButton(
                  onPressed: () => _reject(p['id'] as String, name),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Từ chối', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
                // Nút duyệt
                FilledButton(
                  onPressed: () => _approve(p['id'] as String, name),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.green.shade600,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Duyệt', style: TextStyle(fontSize: 12)),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

// Tab quản lý sân
class _CourtsTab extends StatelessWidget {
  const _CourtsTab();

  @override
  Widget build(BuildContext context) {
    final courts = context.watch<CourtProvider>().courts;
    final loading = context.watch<CourtProvider>().isLoading;

    if (loading && courts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (courts.isEmpty) {
      return const Center(child: Text('Chưa có sân nào.',
          style: TextStyle(color: Colors.grey)));
    }

    return RefreshIndicator(
      onRefresh: () => context.read<CourtProvider>().loadCourts(),
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: courts.length,
        itemBuilder: (_, i) {
          final c = courts[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: Container(
                width: 42, height: 42,
                decoration: BoxDecoration(
                  color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.sports_tennis,
                    color: ModernTheme.accentGreen, size: 20),
              ),
              title: Text(c.name,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                [c.address, c.city].where((s) => s != null && s.isNotEmpty).join(', '),
                style: const TextStyle(fontSize: 12),
                maxLines: 1, overflow: TextOverflow.ellipsis,
              ),
              trailing: PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'delete') {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Xóa sân'),
                        content: Text('Xóa sân "${c.name}"? Hành động này không thể hoàn tác.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: Colors.red),
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('Xóa'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true && context.mounted) {
                      try {
                        await Supabase.instance.client.from('courts').delete().eq('id', c.id);
                        context.read<CourtProvider>().loadCourts();
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Đã xóa sân.'),
                                behavior: SnackBarBehavior.floating));
                      } catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Lỗi: $e')));
                      }
                    }
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'delete',
                      child: Row(children: [
                        Icon(Icons.delete_outline, size: 16, color: Colors.red),
                        SizedBox(width: 8),
                        Text('Xóa sân', style: TextStyle(color: Colors.red)),
                      ])),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

