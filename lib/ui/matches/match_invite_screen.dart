import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/friend_provider.dart';
import '../../logic/auth_provider.dart';
import '../../data/models/friend_model.dart';

class MatchInviteScreen extends StatefulWidget {
  final String matchId;
  final String matchTitle;
  const MatchInviteScreen({super.key, required this.matchId, required this.matchTitle});
  @override
  State<MatchInviteScreen> createState() => _MatchInviteScreenState();
}

class _MatchInviteScreenState extends State<MatchInviteScreen> {
  final Set<String> _invited = {};
  final Set<String> _sending = {};
  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    final myId = context.read<AuthProvider>().user?.id;
    if (myId != null) {
      Future.microtask(() {
        if (mounted) context.read<FriendProvider>().loadAll(myId);
      });
    }
  }

  Future<void> _invite(Friend friend) async {
    final myId = context.read<AuthProvider>().user?.id;
    if (myId == null) return;
    setState(() => _sending.add(friend.friendId));
    try {
      // Send notification to friend
      await _supabase.from('notifications').insert({
        'user_id': friend.friendId,
        'type': 'match',
        'message': '${context.read<AuthProvider>().user?.displayName ?? "Ai đó"} đã mời bạn tham gia một trận đấu! Mở tab Trận đấu để xem.',
        'read': false,
      });
      setState(() {
        _invited.add(friend.friendId);
        _sending.remove(friend.friendId);
      });
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('✅ Đã gửi lời mời đến ${friend.friendName}!')));
    } catch (e) {
      setState(() => _sending.remove(friend.friendId));
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gửi lời mời thất bại: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = context.watch<FriendProvider>().friends;
    final loading = context.watch<FriendProvider>().isLoading;

    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Mời bạn bè',
            style: TextStyle(fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
      ),
      body: Column(children: [
        // Match banner
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: ModernTheme.accentGreen.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.sports_tennis,
                  color: ModernTheme.accentGreen, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.matchTitle,
                  style: const TextStyle(fontWeight: FontWeight.bold,
                      color: ModernTheme.textPremiumDark)),
              const Text('Mời bạn bè tham gia trận đấu này',
                  style: TextStyle(color: Colors.grey, fontSize: 12)),
            ])),
          ]),
        ),
        const Divider(height: 1),

        // Friends list
        Expanded(
          child: loading && friends.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : friends.isEmpty
                  ? const Center(child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.people_outline, size: 56, color: Colors.grey),
                        SizedBox(height: 12),
                        Text('Chưa có bạn bè.',
                            style: TextStyle(color: Colors.grey, fontSize: 16)),
                        Text('Thêm bạn bè để mời họ tham gia trận đấu.',
                            style: TextStyle(color: Colors.grey)),
                      ],
                    ))
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: friends.length,
                      itemBuilder: (_, i) {
                        final f = friends[i];
                        final invited = _invited.contains(f.friendId);
                        final sending = _sending.contains(f.friendId);

                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundImage: f.friendPhotoUrl != null
                                  ? NetworkImage(f.friendPhotoUrl!) : null,
                              backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
                              child: f.friendPhotoUrl == null
                                  ? Text(f.friendName.isNotEmpty ? f.friendName[0].toUpperCase() : "?",
                                      style: const TextStyle(
                                          color: ModernTheme.accentGreen,
                                          fontWeight: FontWeight.bold))
                                  : null,
                            ),
                            title: Text(f.friendName,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text('${f.eloRating} ELO',
                                style: const TextStyle(fontSize: 12)),
                            trailing: invited
                                ? const Chip(
                                    label: Text('Đã mời ✓',
                                        style: TextStyle(fontSize: 11,
                                            color: ModernTheme.accentGreen)),
                                    backgroundColor: Color(0xFFE8FAF0),
                                    side: BorderSide.none,
                                    padding: EdgeInsets.zero,
                                  )
                                : sending
                                    ? const SizedBox(width: 20, height: 20,
                                        child: CircularProgressIndicator(strokeWidth: 2))
                                    : ElevatedButton(
                                        onPressed: () => _invite(f),
                                        style: ElevatedButton.styleFrom(
                                            minimumSize: const Size(0, 32),
                                            padding: const EdgeInsets.symmetric(horizontal: 14)),
                                        child: const Text('Mời',
                                            style: TextStyle(fontSize: 12)),
                                      ),
                          ),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}
