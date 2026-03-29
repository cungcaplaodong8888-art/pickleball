import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';
import '../widgets/skeleton_loader.dart';
import '../../logic/auth_provider.dart';
import '../../logic/messages_provider.dart';
import '../../logic/friend_provider.dart';
import 'chat_screen.dart';
import '../../data/models/message_model.dart';
import '../../core/utils/presence_helper.dart';
class MessagesInboxScreen extends StatefulWidget {
  const MessagesInboxScreen({super.key});
  @override
  State<MessagesInboxScreen> createState() => _MessagesInboxScreenState();
}

class _MessagesInboxScreenState extends State<MessagesInboxScreen> {
  String _searchQuery = '';
  bool _isFirstLoad = true;
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      final myId = context.read<AuthProvider>().user?.id;
      if (myId != null) {
        context.read<MessagesProvider>().loadInbox(myId);
        context.read<FriendProvider>().loadAll(myId);
      }
    });
  }

  @override
  String _timeLabel(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) return DateFormat('h:mm a').format(dt);
    if (diff.inDays < 7) return DateFormat('EEE').format(dt);
    return DateFormat('MMM d').format(dt);
  }

  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Messages',
            style: TextStyle(fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        actions: [
          // New Chat button
          IconButton(
            icon: const Icon(Icons.edit_outlined, color: ModernTheme.accentGreen),
            tooltip: 'New Message',
            onPressed: () => _showNewChatSheet(context),
          ),
        ],
      ),
      body: Column(children: [
        // Search bar
        Padding(
          padding: const EdgeInsets.all(10),
          child: _SearchBar(
            onChanged: (q) => setState(() => _searchQuery = q),
          ),
        ),
        Expanded(
          child: Consumer<MessagesProvider>(
            builder: (ctx, provider, _) {
              final filtered = _searchQuery.isEmpty 
                ? provider.inbox 
                : provider.inbox.where((c) => 
                    c.friendName.toLowerCase().contains(_searchQuery.toLowerCase()) || 
                    (c.lastMessage?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false) 
                  ).toList();

              // ✅ FREEZE LOADING LOGIC: Chỉ hiện Skeleton ở lần load đầu tiên
              if (provider.isLoading && _isFirstLoad && filtered.isEmpty) {
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: 6,
                  itemBuilder: (_, __) => const SkeletonFriendTile(),
                );
              }

              // Tắt trạng thái first load sau khi có dữ liệu hoặc đã load xong lần đầu
              if (!provider.isLoading && _isFirstLoad) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) setState(() => _isFirstLoad = false);
                });
              }

              if (filtered.isEmpty) {
                return Center(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100, shape: BoxShape.circle),
                      child: Icon(Icons.chat_bubble_outline,
                          size: 52, color: Colors.grey.shade400),
                    ),
                    const SizedBox(height: 16),
                    const Text('No messages yet.',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500,
                            color: ModernTheme.textPremiumDark)),
                    const SizedBox(height: 6),
                    const Text('Start a conversation with a friend.',
                        style: TextStyle(color: Colors.grey)),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: () => _showNewChatSheet(context),
                      icon: const Icon(Icons.person_add_outlined, size: 16),
                      label: const Text('New Message'),
                      style: ElevatedButton.styleFrom(minimumSize: const Size(0, 40)),
                    ),
                  ]),
                );
              }

              return RefreshIndicator(
                color: ModernTheme.accentGreen,
                onRefresh: () async {
                  final myId = context.read<AuthProvider>().user?.id;
                  if (myId != null) await provider.loadInbox(myId);
                },
                child: ListView.builder(
                  padding: const EdgeInsets.only(bottom: 20, top: 4),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) {
                    final conv = filtered[i];
                    return _ConvTile(conv: conv);
                  },
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  void _showNewChatSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => const _NewChatSheet(),
    );
  }
}

class _SearchBar extends StatelessWidget {
  final ValueChanged<String> onChanged;
  const _SearchBar({required this.onChanged});

  @override
  Widget build(BuildContext context) => TextField(
    onChanged: onChanged,
    decoration: InputDecoration(
      hintText: 'Search conversations…',
      prefixIcon: const Icon(Icons.search, size: 18),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
      filled: true, fillColor: Colors.grey.shade100,
    ),
  );
}

class _ConvTile extends StatelessWidget {
  final Conversation conv;
  const _ConvTile({required this.conv});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: ModernTheme.surface(context),
        borderRadius: BorderRadius.circular(16),
        boxShadow: ModernTheme.cardShadow,
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFEDF0F4)),
      ),
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => ChatScreen(
            friendId: conv.friendId,
            friendName: conv.friendName,
            friendPhotoUrl: conv.friendPhotoUrl,
          ),
        )),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Consumer<FriendProvider>(
              builder: (context, friendProv, _) {
                final friend = friendProv.getFriendship(conv.friendId);
                final isOnline = PresenceHelper.isUserOnline(friend?.lastActiveAt);
                return Stack(children: [
                  CircleAvatar(
                    radius: 27,
                    backgroundImage: conv.friendPhotoUrl != null
                        ? NetworkImage(conv.friendPhotoUrl!) : null,
                    backgroundColor: ModernTheme.brand.withValues(alpha: 0.12),
                    child: conv.friendPhotoUrl == null
                        ? Text(conv.friendName.isNotEmpty
                                ? conv.friendName[0].toUpperCase() : '?',
                            style: const TextStyle(color: ModernTheme.brand,
                                fontWeight: FontWeight.w700, fontSize: 18))
                        : null,
                  ),
                  Positioned(right: 0, bottom: 0,
                    child: Container(
                      width: 14, height: 14,
                      decoration: BoxDecoration(
                        color: isOnline ? Colors.green : Colors.grey, shape: BoxShape.circle,
                        border: Border.all(color: ModernTheme.surface(context), width: 2.5)),
                    )),
                ]);
              },
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(conv.friendName,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15,
                        color: ModernTheme.text(context)))),
                if (conv.lastMessageAt != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.07) : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8)),
                    child: Text(_fmtTime(conv.lastMessageAt!),
                        style: TextStyle(color: ModernTheme.textGray(context),
                            fontSize: 10, fontWeight: FontWeight.w600)),
                  ),
              ]),
              const SizedBox(height: 4),
              Text(
                conv.lastMessage?.startsWith('📷 [image]') == true
                    ? '📷 Photo'
                    : conv.lastMessage ?? 'Start a conversation...',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: conv.lastMessage != null
                      ? ModernTheme.textGray(context) : Colors.grey.shade400,
                  fontStyle: conv.lastMessage == null ? FontStyle.italic : FontStyle.normal,
                )),
            ])),
          ]),
        ),
      ),
    );
  }

  String _fmtTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) return DateFormat('h:mm a').format(dt);
    if (diff.inDays < 7) return DateFormat('EEE').format(dt);
    return DateFormat('MMM d').format(dt);
  }
}


class _NewChatSheet extends StatelessWidget {
  const _NewChatSheet();
  @override
  String _timeLabel(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) return DateFormat('h:mm a').format(dt);
    if (diff.inDays < 7) return DateFormat('EEE').format(dt);
    return DateFormat('MMM d').format(dt);
  }

  Widget build(BuildContext context) {
    final friends = context.watch<FriendProvider>().friends;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('New Message',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
        const SizedBox(height: 16),
        if (friends.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Column(children: [
              Icon(Icons.people_outline, size: 44, color: Colors.grey),
              SizedBox(height: 12),
              Text('Add friends first to start\na conversation.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey)),
            ]),
          )
        else
          ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.5),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: friends.length,
              itemBuilder: (_, i) {
                final f = friends[i];
                return ListTile(
                  leading: Stack(
                    children: [
                      CircleAvatar(
                        backgroundImage: f.friendPhotoUrl != null
                            ? NetworkImage(f.friendPhotoUrl!) : null,
                        backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
                        child: f.friendPhotoUrl == null
                            ? Text(f.friendName[0].toUpperCase(),
                                style: const TextStyle(
                                    color: ModernTheme.accentGreen,
                                    fontWeight: FontWeight.bold))
                            : null,
                      ),
                      if (PresenceHelper.isUserOnline(f.lastActiveAt))
                        Positioned(
                          right: 0,
                          bottom: 0,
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
                  ),
                  title: Text(f.friendName,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${f.eloRating} ELO',
                      style: const TextStyle(fontSize: 12)),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        friendId: f.friendId,
                        friendName: f.friendName,
                        friendPhotoUrl: f.friendPhotoUrl,
                      ),
                    ));
                  },
                );
              },
            ),
          ),
        const SizedBox(height: 8),
      ]),
    );
  }
}
