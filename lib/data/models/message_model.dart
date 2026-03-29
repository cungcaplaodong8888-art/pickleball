class ChatMessage {
  final String id;
  final String senderId;
  final String receiverId;
  final String content;
  String get message => content; // getter for backward compatibility
  final DateTime createdAt;
  // joined
  final String? senderName;
  final String? senderPhotoUrl;

  ChatMessage({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.content,
    required this.createdAt,
    this.senderName,
    this.senderPhotoUrl,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    return ChatMessage(
      id: json['id']?.toString() ?? '',
      senderId: json['sender_id']?.toString() ?? '',
      receiverId: json['receiver_id']?.toString() ?? '',
      content: json['content'] as String? ?? '',
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      senderName: profile?['display_name'] as String?,
      senderPhotoUrl: profile?['avatar_url'] as String?,
    );
  }

  Map<String, dynamic> toInsertJson() => {
        'sender_id': senderId,
        'receiver_id': receiverId,
        'content': content,
      };
}

class Conversation {
  final String friendId;
  final String friendName;
  final String? friendPhotoUrl;
  final String? lastMessage;
  final DateTime? lastMessageAt;
  final int unreadCount;

  Conversation({
    required this.friendId,
    required this.friendName,
    this.friendPhotoUrl,
    this.lastMessage,
    this.lastMessageAt,
    this.unreadCount = 0,
  });
}
