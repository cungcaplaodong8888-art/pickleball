import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/message_model.dart';
import '../core/services/app_sound_service.dart';

class MessagesProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  final Map<String, List<ChatMessage>> _conversations = {};
  List<Conversation> _inbox = [];
  bool _isLoading = false;
  bool _isConversationLoading = false;
  int _unreadCount = 0;
  RealtimeChannel? _channel;

  List<Conversation> get inbox => _inbox;
  bool get isLoading => _isLoading;
  bool get isConversationLoading => _isConversationLoading;
  int get unreadCount => _unreadCount;
  List<ChatMessage> messagesWith(String friendId) =>
      _conversations[friendId] ?? [];

  Future<void> loadInbox(String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      final data = await _supabase
          .from('messages')
          .select()
          .or('sender_id.eq.$userId,receiver_id.eq.$userId')
          .order('created_at', ascending: false)
          .limit(200);

      // Group by partner - keep latest
      final Map<String, Map<String, dynamic>> latestByPartner = {};
      for (final row in (data as List)) {
        final senderId = row['sender_id'] as String;
        final receiverId = row['receiver_id'] as String;
        final partnerId = senderId == userId ? receiverId : senderId;
        if (!latestByPartner.containsKey(partnerId)) {
          latestByPartner[partnerId] = row;
        }
      }

      final partnerIds = latestByPartner.keys.toList();
      final List<Conversation> convs = [];
      if (partnerIds.isNotEmpty) {
        final profiles = await _supabase
            .from('profiles')
            .select('id, display_name, avatar_url')
            .inFilter('id', partnerIds);
        final profileMap = <String, Map<String, dynamic>>{
          for (final p in (profiles as List).cast<Map<String, dynamic>>())
            p['id'] as String: p
        };
        for (final partnerId in partnerIds) {
          final profile = profileMap[partnerId];
          final lastMsg = latestByPartner[partnerId]!;
          convs.add(Conversation(
            friendId: partnerId,
            friendName: profile?['display_name'] as String? ?? 'User',
            friendPhotoUrl: profile?['avatar_url'] as String?,
            lastMessage: lastMsg['content'] as String?,
            lastMessageAt:
                DateTime.tryParse(lastMsg['created_at'] as String? ?? ''),
          ));
        }
        convs.sort((a, b) => (b.lastMessageAt ?? DateTime(0))
            .compareTo(a.lastMessageAt ?? DateTime(0)));
      }
      _inbox = convs;

      // Count unread: messages received but not yet opened
      // We approximate with: messages received in last 24h from others
      _unreadCount = await _countUnread(userId);
    } catch (e) {
      debugPrint('[Messages] loadInbox: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<int> _countUnread(String userId) async {
    try {
      final cutoff =
          DateTime.now().subtract(const Duration(hours: 48)).toIso8601String();
      final data = await _supabase
          .from('messages')
          .select('id')
          .eq('receiver_id', userId)
          .gte('created_at', cutoff);
      return (data as List).length;
    } catch (_) {
      return 0;
    }
  }

  void clearUnread() {
    _unreadCount = 0;
    notifyListeners();
  }

  Future<void> loadConversation(String myId, String friendId) async {
    _isConversationLoading = true;
    notifyListeners();
    try {
      final data = await _supabase
          .from('messages')
          .select()
          .or('and(sender_id.eq.$myId,receiver_id.eq.$friendId),'
              'and(sender_id.eq.$friendId,receiver_id.eq.$myId)')
          .order('created_at', ascending: true);
      _conversations[friendId] =
          (data as List).map((j) => ChatMessage.fromJson(j)).toList();
    } catch (e) {
      debugPrint('[Messages] loadConv: $e');
    } finally {
      _isConversationLoading = false;
      notifyListeners();
    }
  }

  bool get isSending => _isSending;

  bool _isSending = false;

  Future<ChatMessage?> sendMessage({
    required String senderId,
    required String receiverId,
    required String text,
  }) async {
    _isSending = true;
    notifyListeners();
    debugPrint(
        '[Messages] Sending from $senderId to $receiverId | text: ${text.length > 50 ? text.substring(0, 50) + '...' : text}');

    if (text.trim().isEmpty) {
      _isSending = false;
      notifyListeners();
      return null;
    }

    try {
      final response = await _supabase
          .from('messages')
          .insert({
            'sender_id': senderId,
            'receiver_id': receiverId,
            'content': text.trim(),
            // omitted conversation_id to avoid UUID error; add DB-side if needed
          })
          .select()
          .single();
      debugPrint('[Messages] Kết quả gửi: $response');
      final data = response;
      final msg = ChatMessage.fromJson(data);
      _conversations[receiverId] = [...(messagesWith(receiverId)), msg];

      // Reload conversation to show new message
      await loadConversation(senderId, receiverId);

      // Update inbox preview
      final idx = _inbox.indexWhere((c) => c.friendId == receiverId);
      final updated = Conversation(
        friendId: receiverId,
        friendName: idx >= 0 ? _inbox[idx].friendName : 'User',
        friendPhotoUrl: idx >= 0 ? _inbox[idx].friendPhotoUrl : null,
        lastMessage: text.trim(),
        lastMessageAt: msg.createdAt,
      );
      if (idx >= 0) {
        _inbox[idx] = updated;
      } else {
        _inbox.insert(0, updated);
      }
      notifyListeners();
      AppSoundService.play(AppSound.messageSent);
      return msg;
    } catch (e) {
      debugPrint('[Messages] send: $e');
      return null;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  void subscribeToConversation(String myId, String friendId) {
    _channel?.unsubscribe();
    _channel = _supabase
        .channel('msgs:${myId.substring(0, 8)}:${friendId.substring(0, 8)}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'receiver_id',
            value: myId,
          ),
          callback: (payload) {
            final row = payload.newRecord;
            if (row['sender_id'] == friendId) {
              final msg = ChatMessage.fromJson(row);
              _conversations[friendId] = [...(messagesWith(friendId)), msg];
              notifyListeners();
            }
          },
        )
        .subscribe();
  }

  void unsubscribe() {
    _channel?.unsubscribe();
    _channel = null;
  }

  @override
  void dispose() {
    unsubscribe();
    super.dispose();
  }
}
