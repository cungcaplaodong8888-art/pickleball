import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../data/models/friend_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/friend_provider.dart';
import '../../logic/messages_provider.dart';
import '../../logic/user_provider.dart';
import '../social/chat_screen.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    Future.microtask(() {
      final myId = context.read<AuthProvider>().user?.id;
      if (myId != null) {
        context.read<FriendProvider>().loadAll(myId);
        context.read<UserProvider>().loadPlayers();
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final friendProvider = context.watch<FriendProvider>();
    final incomingCount = friendProvider.incomingRequests.length;
    final myId = context.read<AuthProvider>().user?.id ?? '';

    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: Text(
          AppLocalizations.of(context)!.tabFriends,
          style: const TextStyle(
              fontWeight: FontWeight.bold, color: ModernTheme.textPremiumDark),
        ),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(96),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: AppLocalizations.of(context)!.searchFriends,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  suffixIcon: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _searchController,
                    builder: (_, value, __) => value.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : const SizedBox.shrink(),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  filled: true,
                  fillColor: Colors.grey.shade100,
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            TabBar(
              controller: _tabController,
              labelColor: ModernTheme.accentGreen,
              unselectedLabelColor: ModernTheme.textPremiumGray,
              indicatorColor: ModernTheme.accentGreen,
              tabs: [
                Tab(text: AppLocalizations.of(context)!.tabFriends),
                Tab(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(AppLocalizations.of(context)!.requests),
                    if (incomingCount > 0) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$incomingCount',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ]),
                ),
                const Tab(text: 'Find Players'),
              ],
            ),
          ]),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _FriendsList(
            friendProvider: friendProvider,
            myId: myId,
            searchQuery: _searchController.text.toLowerCase(),
          ),
          _RequestsTab(friendProvider: friendProvider, myId: myId),
          _FindPlayersTab(),
        ],
      ),
    );
  }
}

class _FriendsList extends StatelessWidget {
  final FriendProvider friendProvider;
  final String myId;
  final String searchQuery;

  const _FriendsList({
    required this.friendProvider,
    required this.myId,
    this.searchQuery = '',
  });

  @override
  Widget build(BuildContext context) {
    final allFriends = friendProvider.friends;
    final isLoading = friendProvider.isLoading;
    final friends = searchQuery.isEmpty
        ? allFriends
        : allFriends
            .where((f) =>
                f.friendName.toLowerCase().contains(searchQuery))
            .toList();

    if (isLoading && friends.isEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: 6,
        itemBuilder: (_, __) => const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: SkeletonFriendTile(),
        ),
      );
    }

    if (friends.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => friendProvider.loadAll(myId),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.7,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  searchQuery.isNotEmpty
                      ? Icons.search_off_rounded
                      : Icons.people_outline,
                  size: 64,
                  color: Colors.grey,
                ),
                const SizedBox(height: 12),
                Text(
                  searchQuery.isNotEmpty
                      ? 'No friends match "$searchQuery"'
                      : 'No friends yet',
                  style: const TextStyle(fontSize: 16, color: Colors.grey),
                ),
                Text(
                  searchQuery.isNotEmpty
                      ? 'Try a different name'
                      : 'Search players to connect!',
                  style: const TextStyle(color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => friendProvider.loadAll(myId),
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: friends.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _FriendTile(
          friend: friends[i],
          myId: myId,
        ),
      ),
    );
  }
}

class _FriendTile extends StatefulWidget {
  final Friend friend;
  final String myId;

  const _FriendTile({
    required this.friend,
    required this.myId,
  });

  @override
  State<_FriendTile> createState() => _FriendTileState();
}

class _FriendTileState extends State<_FriendTile> {
  final TextEditingController _messageController = TextEditingController();
  bool _showQuickReply = false;
  bool _isSending = false;

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    final messenger = ScaffoldMessenger.of(context);

    final result = await context.read<MessagesProvider>().sendMessage(
          senderId: widget.myId,
          receiverId: widget.friend.friendId,
          text: text,
        );

    if (!mounted) return;
    setState(() {
      _isSending = false;
      if (result != null) {
        _messageController.clear();
        _showQuickReply = false;
      }
    });

    messenger.showSnackBar(SnackBar(
      content: Text(
        result != null
            ? '✅ Đã gửi tin nhắn đến ${widget.friend.friendName}'
            : '❌ Không gửi được, thử lại sau',
      ),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ));
  }

  void _openChat(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          friendId: widget.friend.friendId,
          friendName: widget.friend.friendName,
          friendPhotoUrl: widget.friend.friendPhotoUrl,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final friend = widget.friend;
    return Card(
      clipBehavior: Clip.hardEdge,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            leading: GestureDetector(
              onTap: () => _openChat(context),
              child: CircleAvatar(
                backgroundImage: friend.friendPhotoUrl != null
                    ? NetworkImage(friend.friendPhotoUrl!)
                    : null,
                backgroundColor:
                    ModernTheme.accentGreen.withValues(alpha: 0.15),
                child: friend.friendPhotoUrl == null
                    ? Text(
                        friend.friendName.isNotEmpty
                            ? friend.friendName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          color: ModernTheme.accentGreen,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
              ),
            ),
            title: GestureDetector(
              onTap: () => _openChat(context),
              child: Text(
                friend.friendName,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            subtitle: Text(
              '${friend.eloRating} ELO · ${friend.wins} wins',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(
                    _showQuickReply
                        ? Icons.keyboard_hide_rounded
                        : Icons.chat_bubble_outline,
                    color: ModernTheme.accentGreen,
                    size: 22,
                  ),
                  tooltip: _showQuickReply ? 'Ẩn' : 'Gửi tin nhanh',
                  onPressed: () {
                    setState(() => _showQuickReply = !_showQuickReply);
                    if (!_showQuickReply) _messageController.clear();
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.open_in_new_rounded,
                      size: 18, color: Colors.grey),
                  tooltip: 'Mở chat',
                  onPressed: () => _openChat(context),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'unfriend') {
                      context
                          .read<FriendProvider>()
                          .unfriend(widget.myId, friend.friendId);
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'unfriend',
                      child: Row(
                        children: [
                          Icon(Icons.person_remove,
                              size: 16, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Unfriend',
                              style: TextStyle(color: Colors.red)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            child: _showQuickReply
                ? Container(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            enabled: !_isSending,
                            autofocus: true,
                            maxLines: 1,
                            textInputAction: TextInputAction.send,
                            decoration: InputDecoration(
                              hintText: 'Nhắn cho ${friend.friendName}…',
                              hintStyle: const TextStyle(fontSize: 13),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                              filled: true,
                              fillColor: Colors.grey.shade100,
                              isDense: true,
                            ),
                            onSubmitted: (_) => _sendMessage(),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _messageController,
                          builder: (_, value, __) {
                            final hasText = value.text.trim().isNotEmpty;
                            return AnimatedOpacity(
                              opacity: hasText ? 1.0 : 0.4,
                              duration: const Duration(milliseconds: 150),
                              child: _isSending
                                  ? const SizedBox(
                                      width: 36,
                                      height: 36,
                                      child: Padding(
                                        padding: EdgeInsets.all(8),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: ModernTheme.accentGreen,
                                        ),
                                      ),
                                    )
                                  : IconButton(
                                      onPressed:
                                          hasText ? _sendMessage : null,
                                      icon: const Icon(
                                        Icons.send_rounded,
                                        color: ModernTheme.accentGreen,
                                        size: 22,
                                      ),
                                      style: IconButton.styleFrom(
                                        backgroundColor: ModernTheme
                                            .accentGreen
                                            .withValues(alpha: 0.1),
                                        padding: const EdgeInsets.all(8),
                                      ),
                                    ),
                            );
                          },
                        ),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _RequestsTab extends StatelessWidget {
  final FriendProvider friendProvider;
  final String myId;

  const _RequestsTab({
    required this.friendProvider,
    required this.myId,
  });

  @override
  Widget build(BuildContext context) {
    final incoming = friendProvider.incomingRequests;
    final outgoing = friendProvider.outgoingRequests;

    if (incoming.isEmpty && outgoing.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.person_add_outlined, size: 64, color: Colors.grey),
            SizedBox(height: 12),
            Text('No pending requests.', style: TextStyle(color: Colors.grey)),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (incoming.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 8, left: 4),
            child: Text(
              'Incoming Requests',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: ModernTheme.textPremiumDark),
            ),
          ),
          ...incoming.map((req) => _RequestCard(
                request: req,
                isIncoming: true,
                onAccept: () => friendProvider.acceptRequest(myId, req.senderId),
                onDecline: () => friendProvider.declineRequest(req.id),
              )),
          const SizedBox(height: 16),
        ],
        if (outgoing.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 8, left: 4),
            child: Text(
              'Sent Requests',
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: ModernTheme.textPremiumDark),
            ),
          ),
          ...outgoing
              .map((req) => _RequestCard(request: req, isIncoming: false)),
        ],
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  final FriendRequest request;
  final bool isIncoming;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;

  const _RequestCard({
    required this.request,
    required this.isIncoming,
    this.onAccept,
    this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(
              backgroundImage: request.senderPhotoUrl != null
                  ? NetworkImage(request.senderPhotoUrl!)
                  : null,
              backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
              child: request.senderPhotoUrl == null
                  ? Text(
                      (request.senderName ?? 'U')[0].toUpperCase(),
                      style: const TextStyle(
                        color: ModernTheme.accentGreen,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    request.senderName ?? 'User',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    isIncoming
                        ? 'Wants to be your friend'
                        : 'Request sent · ${request.status}',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (isIncoming) ...[
              _FriendActionBtn(
                label: 'Accept',
                icon: Icons.check_rounded,
                color: ModernTheme.brand,
                onTap: onAccept!,
              ),
              const SizedBox(width: 6),
              _FriendActionBtn(
                label: 'Decline',
                icon: Icons.close_rounded,
                color: ModernTheme.error,
                onTap: onDecline!,
              ),
            ] else
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  request.status,
                  style: const TextStyle(
                    color: Colors.orange,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FindPlayersTab extends StatefulWidget {
  const _FindPlayersTab({super.key});

  @override
  State<_FindPlayersTab> createState() => _FindPlayersTabState();
}

class _FindPlayersTabState extends State<_FindPlayersTab> {
  final TextEditingController _controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final myId = context.read<AuthProvider>().user?.id ?? '';
    final users = context.watch<UserProvider>().players;
    final friendProvider = context.watch<FriendProvider>();
    final query = _controller.text.toLowerCase();
    final filtered = users.where((p) {
      if (p.id == myId) return false;
      if (query.isEmpty) return true;
      return p.displayName.toLowerCase().contains(query);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _controller,
            decoration: InputDecoration(
              hintText: 'Search players…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _controller.clear();
                      },
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: filtered.length,
            itemBuilder: (context, i) {
              final player = filtered[i];
              final isFriend = friendProvider.isFriend(player.id);
              final hasPending = friendProvider.hasPendingRequest(player.id);
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundImage: player.photoUrl != null
                        ? NetworkImage(player.photoUrl!)
                        : null,
                    backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
                    child: player.photoUrl == null
                        ? Text(
                            player.displayName[0].toUpperCase(),
                            style: const TextStyle(
                              color: ModernTheme.accentGreen,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
                  title: Text(
                    player.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${player.eloRating} ELO · ${player.rankTitle}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: isFriend
                      ? const Icon(Icons.check_circle,
                          color: ModernTheme.accentGreen, size: 20)
                      : hasPending
                          ? const Text(
                              'Sent',
                              style: TextStyle(
                                  color: Colors.orange,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold),
                            )
                          : ElevatedButton(
                              onPressed: () => context
                                  .read<FriendProvider>()
                                  .sendRequest(myId, player.id),
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                              ),
                              child: const Text('Add',
                                  style: TextStyle(fontSize: 12)),
                            ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FriendActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _FriendActionBtn({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color.withValues(alpha: 0.12),
          foregroundColor: color,
          side: BorderSide(color: color.withValues(alpha: 0.3)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SkeletonFriendTile extends StatelessWidget {
  const SkeletonFriendTile({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const CircleAvatar(backgroundColor: Colors.grey),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 12,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    height: 10,
                    width: 80,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
