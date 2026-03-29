import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/supabase_config.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';

class OwnerStaffManagementScreen extends StatefulWidget {
  const OwnerStaffManagementScreen({super.key});

  Future<String> _requireAccessToken() async {
    final accessToken = _supabase.auth.currentSession?.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      throw Exception('PhiÃªn Ä‘Äƒng nháº­p Ä‘Ã£ háº¿t háº¡n. HÃ£y Ä‘Äƒng nháº­p láº¡i.');
    }
    return accessToken;
  }

  Future<void> manageStaff({
    required String action,
    required String staffId,
    List<String>? permissions,
    bool? isActive,
  }) async {
    final accessToken = await _requireAccessToken();
    final response = await _supabase.functions.invoke(
      'manage-staff-action',
      headers: {
        'Authorization': 'Bearer $accessToken',
      },
      body: {
        'action': action,
        'staff_id': staffId,
        if (permissions != null) 'permissions': permissions,
        if (isActive != null) 'is_active': isActive,
      },
    );

    if ((response.status ?? 500) != 200) {
      throw Exception('Lá»—i tá»« há»‡ thá»‘ng: ${response.data}');
    }
  }

  @override
  State<OwnerStaffManagementScreen> createState() =>
      _OwnerStaffManagementScreenState();
}

class _OwnerStaffManagementScreenState extends State<OwnerStaffManagementScreen> {
  final _supabase = Supabase.instance.client;
  static const int _maxStaff = 5;
  static const List<Map<String, String>> _permissionOptions = [
    {'key': 'can_manage_courts', 'label': 'Quáº£n lÃ½ sÃ¢n'},
    {'key': 'can_manage_bookings', 'label': 'Duyá»‡t/Há»§y lá»‹ch'},
    {'key': 'can_view_revenue', 'label': 'Xem doanh thu'},
    {'key': 'can_check_in', 'label': 'QuÃ©t mÃ£ Check-in'},
  ];
  List<Map<String, dynamic>> _staff = [];
  bool _loading = true;
  bool _creating = false;

  String? get _ownerId => context.read<AuthProvider>().user?.id;
  bool get _reachedStaffLimit => _staff.length >= _maxStaff;
  int get _remainingSlots => (_maxStaff - _staff.length).clamp(0, _maxStaff);

  Color get _quotaColor {
    if (_reachedStaffLimit) return Colors.red.shade700;
    if (_remainingSlots <= 2) return Colors.orange.shade800;
    return ModernTheme.mossGreen;
  }

  String get _quotaLabel {
    if (_reachedStaffLimit) return 'ÄÃ£ dÃ¹ng $_maxStaff/$_maxStaff suáº¥t nhÃ¢n sá»±';
    return 'CÃ²n $_remainingSlots/$_maxStaff suáº¥t nhÃ¢n sá»±';
  }

  @override
  void initState() {
    super.initState();
    _loadStaff();
  }

  Future<void> _loadStaff() async {
    final ownerId = _ownerId;
    if (ownerId == null) return;
    setState(() => _loading = true);
    try {
      final data = await _supabase
          .from('profiles')
          .select(
              'id, display_name, email, phone, created_at, role, is_verified, is_active, managed_by_id')
          .eq('role', 'staff')
          .eq('managed_by_id', ownerId)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _staff = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('KhÃ´ng táº£i Ä‘Æ°á»£c danh sÃ¡ch nhÃ¢n sá»±: $e')),
      );
    }
  }

  Future<void> _openCreateDialog() async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: const Text('ThÃªm nhÃ¢n sá»± má»›i'),
          content: Form(
            key: formKey,
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'TÃªn nhÃ¢n viÃªn',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Nháº­p tÃªn nhÃ¢n viÃªn' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Nháº­p email';
                      if (!v.contains('@')) return 'Email khÃ´ng há»£p lá»‡';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Máº­t kháº©u',
                      prefixIcon: Icon(Icons.lock_outline),
                    ),
                    validator: (v) {
                      if (v == null || v.length < 6) {
                        return 'Máº­t kháº©u tá»‘i thiá»ƒu 6 kÃ½ tá»±';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: _creating ? null : () => Navigator.pop(ctx),
              child: const Text('Há»§y'),
            ),
            FilledButton(
              onPressed: _creating
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      final ownerId = _ownerId;
                      if (ownerId == null) return;
                      if (_reachedStaffLimit) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Báº¡n Ä‘Ã£ Ä‘áº¡t giá»›i háº¡n tá»‘i Ä‘a 5 nhÃ¢n viÃªn.'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        return;
                      }
                      final accessToken =
                          _supabase.auth.currentSession?.accessToken;
                      if (accessToken == null || accessToken.isEmpty) {
                        throw Exception('PhiÃªn Ä‘Äƒng nháº­p Ä‘Ã£ háº¿t háº¡n. HÃ£y Ä‘Äƒng nháº­p láº¡i.');
                      }
                      final tokenParts = accessToken.split('.');
                      final encodedPayload =
                          tokenParts.length > 1 ? tokenParts[1] : '';
                      String decodedPayload = '';
                      String tokenIssuer = '';
                      String tokenAudience = '';
                      String tokenExpiry = '';
                      if (encodedPayload.isNotEmpty) {
                        try {
                          final normalized = base64Url.normalize(encodedPayload);
                          decodedPayload =
                              utf8.decode(base64Url.decode(normalized));
                          final payloadMap =
                              jsonDecode(decodedPayload) as Map<String, dynamic>;
                          tokenIssuer = payloadMap['iss']?.toString() ?? '';
                          tokenAudience = payloadMap['aud']?.toString() ?? '';
                          final expValue = payloadMap['exp'];
                          if (expValue is num) {
                            tokenExpiry = DateTime.fromMillisecondsSinceEpoch(
                              expValue.toInt() * 1000,
                            ).toIso8601String();
                          }
                        } catch (_) {
                          decodedPayload = '<decode_failed>';
                        }
                      }
                      debugPrint('[StaffDebug] Project URL: ${SupabaseConfig.url}');
                      debugPrint('[StaffDebug] User ID: ${_supabase.auth.currentUser?.id}');
                      debugPrint('[StaffDebug] Now: ${DateTime.now().toIso8601String()}');
                      debugPrint('[StaffDebug] JWT iss: $tokenIssuer');
                      debugPrint('[StaffDebug] JWT aud: $tokenAudience');
                      debugPrint('[StaffDebug] JWT exp: $tokenExpiry');
                      debugPrint('[StaffDebug] JWT Payload Encoded: $encodedPayload');
                      debugPrint('[StaffDebug] JWT Payload Decoded: $decodedPayload');
                      setLocalState(() => _creating = true);
                      try {
                        final response = await _supabase.functions.invoke(
                          'create-staff-user',
                          headers: {
                            'Authorization': 'Bearer $accessToken',
                          },
                          body: {
                            'display_name': nameCtrl.text.trim(),
                            'email': emailCtrl.text.trim().toLowerCase(),
                            'password': passCtrl.text,
                            'managed_by_id': ownerId,
                          },
                        );

                        if (!mounted) return;
                        if ((response.status ?? 500) >= 400) {
                          throw response.data ?? 'Edge Function create-staff-user lá»—i';
                        }

                        Navigator.pop(ctx);
                        await _loadStaff();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('ÄÃ£ táº¡o tÃ i khoáº£n nhÃ¢n sá»±.'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      } catch (e) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'KhÃ´ng táº¡o Ä‘Æ°á»£c tÃ i khoáº£n staff: $e\n'
                              'Cáº§n deploy Edge Function "create-staff-user" báº±ng service role.',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      } finally {
                        if (mounted) {
                          setLocalState(() => _creating = false);
                        }
                      }
                    },
              child: const Text('XÃ¡c nháº­n'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleActive(Map<String, dynamic> staff) async {
    final bool current = staff['is_active'] as bool? ?? true;
    try {
      await manageStaff(
        action: 'toggle_status',
        staffId: staff['id'] as String,
        isActive: !current,
      );
      await _loadStaff();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(!current ? 'Đã mở lại tài khoản nhân sự.' : 'Đã tạm dừng tài khoản nhân sự.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không cập nhật được trạng thái: $e')),
      );
    }
  }

  Future<void> _deleteStaff(Map<String, dynamic> staff) async {
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Xóa nhân sự'),
            content: Text(
              'Xóa hẳn tài khoản "${staff['display_name'] ?? 'Nhân sự'}"?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Xóa'),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirmed) return;

    try {
      await manageStaff(
        action: 'delete',
        staffId: staff['id'] as String,
      );
      await _loadStaff();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã xóa tài khoản nhân sự.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không xóa được tài khoản staff: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openPermissionsSheet(Map<String, dynamic> staff) async {
    final staffId = staff['id'] as String;
    final selected = <String>{};

    try {
      final rows = await _supabase
          .from('staff_permissions')
          .select('permission_type')
          .eq('staff_id', staffId);
      for (final row in rows) {
        final key = (row['permission_type'] as String?)?.trim();
        if (key != null && key.isNotEmpty) {
          selected.add(key);
        }
      }
    } catch (_) {}

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text('Phân quyền cho ${staff['display_name'] ?? 'Nhân sự'}'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ..._permissionOptions.map((permission) {
                  final key = permission['key']!;
                  final label = permission['label']!;
                  return CheckboxListTile(
                    value: selected.contains(key),
                    title: Text(label),
                    onChanged: (value) {
                      setModalState(() {
                        if (value == true) {
                          selected.add(key);
                        } else {
                          selected.remove(key);
                        }
                      });
                    },
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  await manageStaff(
                    action: 'update_permissions',
                    staffId: staffId,
                    permissions: selected.toList(),
                  );
                  if (!mounted) return;
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Cập nhật quyền thành công!'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                } catch (e) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Không cập nhật được quyền hạn: $e'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              child: const Text('Cập nhật'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final quotaChip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _quotaColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: _quotaColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _reachedStaffLimit
                ? Icons.block_outlined
                : _remainingSlots <= 2
                    ? Icons.warning_amber_rounded
                    : Icons.groups_2_outlined,
            size: 16,
            color: _quotaColor,
          ),
          const SizedBox(width: 8),
          Text(
            _quotaLabel,
            style: TextStyle(
              color: _quotaColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: ModernTheme.ivory,
      appBar: AppBar(
        title: const Text('NhÃ¢n sá»± cá»§a tÃ´i'),
        backgroundColor: ModernTheme.ivory,
        foregroundColor: ModernTheme.mossGreen,
        elevation: 0,
        actions: [
          IconButton(
            onPressed: _loadStaff,
            icon: const Icon(Icons.refresh),
            tooltip: 'Táº£i láº¡i',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _reachedStaffLimit ? null : _openCreateDialog,
        backgroundColor:
            _reachedStaffLimit ? Colors.grey.shade400 : ModernTheme.mossGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('ThÃªm nhÃ¢n sá»± má»›i'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadStaff,
              child: _staff.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        quotaChip,
                        const SizedBox(height: 120),
                        const Icon(Icons.groups_2_outlined,
                            size: 56, color: Colors.grey),
                        const SizedBox(height: 12),
                        const Center(
                          child: Text(
                            'ChÆ°a cÃ³ nhÃ¢n sá»± nÃ o.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        quotaChip,
                        const SizedBox(height: 12),
                        ..._staff.map((item) {
                          final isActive = item['is_active'] as bool? ?? true;
                          final createdAt =
                              (item['created_at'] as String? ?? '').split('T').first;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: ModernTheme.mossGreen
                                              .withValues(alpha: 0.12),
                                          child: Text(
                                            (((item['display_name'] as String?) ?? 'S')
                                                        .isNotEmpty
                                                    ? (item['display_name'] as String)[0]
                                                    : 'S')
                                                .toUpperCase(),
                                            style: const TextStyle(
                                              color: ModernTheme.mossGreen,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item['display_name'] as String? ??
                                                    'NhÃ¢n sá»±',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 16,
                                                ),
                                              ),
                                              if ((item['email'] as String?)
                                                      ?.isNotEmpty ==
                                                  true)
                                                Text(
                                                  item['email'] as String,
                                                  style: const TextStyle(
                                                      color: Colors.grey),
                                                ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: (isActive
                                                    ? Colors.green
                                                    : Colors.orange)
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            isActive
                                                ? 'Äang hoáº¡t Ä‘á»™ng'
                                                : 'Táº¡m dá»«ng',
                                            style: TextStyle(
                                              color: isActive
                                                  ? Colors.green.shade700
                                                  : Colors.orange.shade800,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    if ((item['phone'] as String?)?.isNotEmpty ==
                                        true)
                                      Text('SÄT: ${item['phone']}'),
                                    if (createdAt.isNotEmpty)
                                      Text(
                                        'NgÃ y táº¡o: $createdAt',
                                        style: const TextStyle(
                                            color: Colors.grey),
                                      ),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              _openPermissionsSheet(item),
                                          icon: const Icon(Icons.shield_outlined),
                                          label: const Text('Phân quyền'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _toggleActive(item),
                                          icon: Icon(isActive
                                              ? Icons.pause_circle_outline
                                              : Icons.play_circle_outline),
                                          label: Text(isActive
                                              ? 'Táº¡m dá»«ng'
                                              : 'KÃ­ch hoáº¡t'),
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _deleteStaff(item),
                                          icon:
                                              const Icon(Icons.delete_outline),
                                          label: const Text('XÃ³a'),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: Colors.red,
                                            side: const BorderSide(
                                                color: Colors.red),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
            ),
    );
  }
}
