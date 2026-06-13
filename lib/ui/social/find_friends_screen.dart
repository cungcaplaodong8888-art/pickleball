import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../logic/auth_provider.dart';
import '../../logic/friend_provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/utils/presence_helper.dart';

class FindFriendsScreen extends StatefulWidget {
  const FindFriendsScreen({super.key});

  @override
  State<FindFriendsScreen> createState() => _FindFriendsScreenState();
}

class _FindFriendsScreenState extends State<FindFriendsScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _results = [];
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final myId = context.read<AuthProvider>().user?.id;
      if (myId != null) {
        context.read<FriendProvider>().loadAll(myId);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (query.isNotEmpty) {
        _performSearch(query);
      } else {
        setState(() {
          _results = [];
          _isSearching = false;
        });
      }
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() => _isSearching = true);
    try {
      final supabase = Supabase.instance.client;
      final myId = context.read<AuthProvider>().user?.id;

      final PostgrestFilterBuilder queryBuilder = supabase
          .from('profiles')
          .select(
              'id, display_name, avatar_url, elo_rating, wins, phone, skill_level, updated_at')
          .or('display_name.ilike.%$query%,phone.ilike.%$query%');
      var data = await queryBuilder.neq('id', myId ?? '').limit(20);

      setState(() {
        _results = List<Map<String, dynamic>>.from(data);
        _isSearching = false;
      });
    } catch (e) {
      debugPrint('[FindFriends] Search error: $e');
      setState(() => _isSearching = false);
    }
  }

  Future<void> _handleSendRequest(String friendId) async {
    final myId = context.read<AuthProvider>().user?.id;
    final friendProvider = context.read<FriendProvider>();
    if (myId == null) return;

    final success = await friendProvider.sendRequest(myId, friendId);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(success ? 'ÄÃ£ gá»­i lá»i má»i káº¿t báº¡n!' : 'CÃ³ lá»—i xáº£y ra.'),
        backgroundColor: success ? ModernTheme.teal : ModernTheme.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildSearchBar(),
        Expanded(child: _buildResultsList()),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        decoration: InputDecoration(
          hintText: 'Tìm theo tên hoặc số điện thoại...',
          prefixIcon:
              const Icon(Icons.search_rounded, color: ModernTheme.brand),
          suffixIcon: _isSearching
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: ModernTheme.brand),
                  ),
                )
              : _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchController.clear();
                        _onSearchChanged('');
                      },
                    )
                  : const Icon(Icons.search_rounded),
          filled: true,
          fillColor: ModernTheme.brand.withValues(alpha: 0.05),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildResultsList() {
    final friendProv = context.watch<FriendProvider>();
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _results.length,
      itemBuilder: (context, index) {
        final profile = _results[index];
        final id = profile['id'] as String;
        final name = profile['display_name'] as String? ?? 'Unknown';
        final avatar = profile['avatar_url'] as String?;
        final elo = profile['elo_rating'] as int? ?? 1000;
        final skill = profile['skill_level'] as String? ?? 'N/A';

        final lastActiveStr = profile['last_active_at'] as String?;
        final lastActive =
            lastActiveStr != null ? DateTime.tryParse(lastActiveStr) : null;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              _buildAvatar(avatar, lastActive),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text('Level: $skill â€¢ ELO: $elo',
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 12)),
                  ],
                ),
              ),
              _buildFriendshipAction(id, friendProv),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFriendshipAction(String userId, FriendProvider provider) {
    final friendship = provider.getFriendship(userId);
    final myId = context.read<AuthProvider>().user?.id;

    if (friendship == null) {
      return FilledButton(
        onPressed: () => _handleSendRequest(userId),
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          minimumSize: const Size(0, 36),
          backgroundColor: ModernTheme.brand,
        ),
        child: const Text('Káº¿t báº¡n', style: TextStyle(fontSize: 13)),
      );
    }

    if (friendship.status == 'accepted') {
      return const Chip(
        label:
            Text('Báº¡n bÃ¨', style: TextStyle(fontSize: 11, color: Colors.white)),
        backgroundColor: ModernTheme.teal,
        side: BorderSide.none,
      );
    }

    if (friendship.status == 'pending') {
      if (friendship.actionUserId == myId) {
        return Chip(
          label: const Text('ÄÃ£ gá»­i', style: TextStyle(fontSize: 11)),
          backgroundColor: Colors.grey.shade200,
          side: BorderSide.none,
        );
      } else {
        return FilledButton(
          onPressed: () => _handleSendRequest(userId),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            minimumSize: const Size(0, 36),
            backgroundColor: ModernTheme.teal,
          ),
          child: const Text('Cháº¥p nháº­n', style: TextStyle(fontSize: 13)),
        );
      }
    }

    return const SizedBox.shrink();
  }

  Widget _buildAvatar(String? url, DateTime? lastActiveAt) {
    final isOnline = PresenceHelper.isUserOnline(lastActiveAt);

    return Stack(
      children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                ModernTheme.brand.withValues(alpha: 0.1),
                ModernTheme.brand.withValues(alpha: 0.2)
              ],
            ),
            image: url != null
                ? DecorationImage(image: NetworkImage(url), fit: BoxFit.cover)
                : null,
          ),
          child: url == null
              ? const Icon(Icons.person_rounded, color: ModernTheme.brand)
              : null,
        ),
        if (isOnline)
          Positioned(
            right: 2,
            bottom: 2,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );
  }
}

