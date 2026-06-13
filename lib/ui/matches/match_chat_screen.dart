import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';

/// Group chat among all players in a match.
/// Uses the messages table with receiver_id = matchId (match acts as group room).
/// Convention: sender_id = user, receiver_id = match UUID (repurposed as group key).
class MatchChatScreen extends StatefulWidget {
  final String matchId;
  final String matchTitle;
  const MatchChatScreen({super.key, required this.matchId, required this.matchTitle});
  @override
  State<MatchChatScreen> createState() => _MatchChatScreenState();
}

class _MatchChatScreenState extends State<MatchChatScreen> {
  final _supabase = Supabase.instance.client;
  final _ctrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  List<_ChatEntry> _messages = [];
  bool _sending = false;
  RealtimeChannel? _channel;
  String? _myId;
  String? _myName;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _myId = _supabase.auth.currentUser?.id;
    if (_myId != null) {
      try {
        final p = await _supabase.from('profiles').select('display_name')
            .eq('id', _myId!).single();
        _myName = p['display_name'] as String? ?? 'Tôi';
      } catch (_) {}
    }
    await _load();
    _subscribeRealtime();
  }

  Future<void> _load() async {
    try {
      // Use messages table: receiver_id = matchId as group key
      final data = await _supabase
          .from('messages')
          .select('*, profiles!messages_sender_id_fkey(display_name, avatar_url)')
          .eq('receiver_id', widget.matchId)
          .order('created_at', ascending: true);
      if (mounted) {
        setState(() {
          _messages = (data as List).map((j) => _ChatEntry.fromJson(j)).toList();
        });
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint('MatchChat load: $e');
    }
  }

  void _subscribeRealtime() {
    _channel = _supabase
        .channel('match_chat:${widget.matchId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'receiver_id',
            value: widget.matchId,
          ),
          callback: (payload) async {
            final row = payload.newRecord;
            if (row['sender_id'] == _myId) return; // already added locally
            // Load with profile
            try {
              final full = await _supabase
                  .from('messages')
                  .select('*, profiles!messages_sender_id_fkey(display_name, avatar_url)')
                  .eq('id', row['id'] as String)
                  .single();
              if (mounted) {
                setState(() => _messages.add(_ChatEntry.fromJson(full)));
                _scrollToBottom();
              }
            } catch (_) {}
          },
        )
        .subscribe();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _myId == null) return;
    setState(() => _sending = true);
    _ctrl.clear();
    try {
      await _supabase.from('messages').insert({
        'sender_id': _myId,
        'receiver_id': widget.matchId,
        'content': text,
      });
      // Optimistic add
      setState(() {
        _messages.add(_ChatEntry(
          id: DateTime.now().toIso8601String(),
          senderId: _myId!,
          senderName: _myName ?? 'Tôi',
          message: text,
          createdAt: DateTime.now(),
        ));
      });
      _scrollToBottom();
    } catch (e) {
      debugPrint('MatchChat send: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _ctrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        titleSpacing: 0,
        title: Row(children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: ModernTheme.accentGreen.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.sports_tennis,
                color: ModernTheme.accentGreen, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.matchTitle,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14,
                    color: ModernTheme.textPremiumDark),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            const Text('Nhóm trò chuyện trận đấu',
                style: TextStyle(fontSize: 11, color: Colors.grey)),
          ])),
        ]),
      ),
      body: Column(children: [
        Expanded(
          child: _messages.isEmpty
              ? const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.chat_outlined, size: 52, color: Colors.grey),
                  SizedBox(height: 10),
                  Text('Chưa có tin nhắn nào.', style: TextStyle(color: Colors.grey)),
                  Text('Hãy nói điều gì đó với đồng đội của bạn!',
                      style: TextStyle(color: Colors.grey, fontSize: 12)),
                ]))
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  itemCount: _messages.length,
                  itemBuilder: (_, i) {
                    final msg = _messages[i];
                    final isMe = msg.senderId == _myId;
                    final showName = !isMe && (i == 0 ||
                        _messages[i - 1].senderId != msg.senderId);
                    return _GroupBubble(msg: msg, isMe: isMe, showName: showName);
                  },
                ),
        ),
        SafeArea(
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: TextField(
                    controller: _ctrl,
                    maxLines: null,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Nhắn tin cho đồng đội…',
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      border: InputBorder.none, filled: false,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _sending ? null : _send,
                child: Container(
                  width: 42, height: 42,
                  decoration: BoxDecoration(
                    color: ModernTheme.accentGreen,
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(
                        color: ModernTheme.accentGreen.withValues(alpha: 0.4),
                        blurRadius: 8)],
                  ),
                  child: _sending
                      ? const Padding(padding: EdgeInsets.all(11),
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _ChatEntry {
  final String id, senderId, senderName, message;
  final String? senderPhotoUrl;
  final DateTime createdAt;

  _ChatEntry({
    required this.id, required this.senderId, required this.senderName,
    required this.message, this.senderPhotoUrl, required this.createdAt,
  });

  factory _ChatEntry.fromJson(Map<String, dynamic> j) {
    final profile = j['profiles'] as Map<String, dynamic>?;
    return _ChatEntry(
      id: j['id']?.toString() ?? '',
      senderId: j['sender_id']?.toString() ?? '',
      senderName: profile?['display_name'] as String? ?? 'Player',
      senderPhotoUrl: profile?['avatar_url'] as String?,
      message: j['content'] as String? ?? j['message'] as String? ?? '',
      createdAt: DateTime.tryParse(j['created_at'] ?? '') ?? DateTime.now(),
    );
  }
}

class _GroupBubble extends StatelessWidget {
  final _ChatEntry msg;
  final bool isMe, showName;
  const _GroupBubble({required this.msg, required this.isMe, required this.showName});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: 4, left: isMe ? 60 : 0, right: isMe ? 0 : 60),
      child: Column(crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
        if (showName && !isMe)
          Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 2),
            child: Text(msg.senderName,
                style: const TextStyle(fontSize: 11, color: Colors.grey,
                    fontWeight: FontWeight.bold)),
          ),
        Row(
          mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isMe) ...[
              CircleAvatar(
                radius: 14,
                backgroundImage: msg.senderPhotoUrl != null
                    ? NetworkImage(msg.senderPhotoUrl!) : null,
                backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
                child: msg.senderPhotoUrl == null
                    ? Text(msg.senderName.isNotEmpty ? msg.senderName[0].toUpperCase() : '?',
                        style: const TextStyle(fontSize: 11, color: ModernTheme.accentGreen,
                            fontWeight: FontWeight.bold))
                    : null,
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isMe ? ModernTheme.accentGreen : Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(isMe ? 18 : 4),
                    bottomRight: Radius.circular(isMe ? 4 : 18),
                  ),
                  boxShadow: [BoxShadow(
                      color: Colors.black.withValues(alpha: 0.07), blurRadius: 4)],
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(msg.message,
                      style: TextStyle(
                        color: isMe ? Colors.white : ModernTheme.textPremiumDark,
                        fontSize: 14, height: 1.3,
                      )),
                  const SizedBox(height: 2),
                  Text(DateFormat('h:mm a').format(msg.createdAt),
                      style: TextStyle(
                        fontSize: 10,
                        color: isMe ? Colors.white60 : Colors.grey,
                      )),
                ]),
              ),
            ),
          ],
        ),
      ]),
    );
  }
}
