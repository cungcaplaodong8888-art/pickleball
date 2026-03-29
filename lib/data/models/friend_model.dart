class Friend {
  final String friendId;
  final String friendName;
  final String? friendPhotoUrl;
  final int eloRating;
  final int wins;
  final bool isOnline;
  final String status;
  final String? actionUserId;
  final DateTime? lastActiveAt;

  Friend({
    required this.friendId,
    required this.friendName,
    this.friendPhotoUrl,
    this.eloRating = 1000,
    this.wins = 0,
    this.isOnline = false,
    this.status = 'none',
    this.actionUserId,
    this.lastActiveAt,
  });

  // Schema: friendships(user_id_1, user_id_2, status, action_user_id)
  factory Friend.fromJson(Map<String, dynamic> json, String currentUserId) {
    final profile = json['profiles'] as Map<String, dynamic>? ?? json;
    
    // Determine friend ID from user1/user2 OR user_id_1/user_id_2
    final u1 = json['user1'] ?? json['user_id_1'];
    final u2 = json['user2'] ?? json['user_id_2'];
    
    final String friendId = u1 == currentUserId
        ? (u2?.toString() ?? '')
        : (u1?.toString() ?? '');
        
    return Friend(
      friendId: friendId.isNotEmpty ? friendId : json['id']?.toString() ?? '',
      friendName: profile['display_name'] as String? ?? 'Friend',
      friendPhotoUrl: profile['avatar_url'] as String?,
      eloRating: profile['elo_rating'] as int? ?? 1000,
      wins: profile['wins'] as int? ?? 0,
      status: json['status'] as String? ?? 'none',
      actionUserId: json['action_user_id'] as String?,
      lastActiveAt: profile['last_active_at'] != null 
          ? DateTime.tryParse(profile['last_active_at'] as String) 
          : null,
    );
  }

  Friend copyWith({
    String? friendId,
    String? friendName,
    String? friendPhotoUrl,
    int? eloRating,
    int? wins,
    bool? isOnline,
    String? status,
    String? actionUserId,
    DateTime? lastActiveAt,
  }) {
    return Friend(
      friendId: friendId ?? this.friendId,
      friendName: friendName ?? this.friendName,
      friendPhotoUrl: friendPhotoUrl ?? this.friendPhotoUrl,
      eloRating: eloRating ?? this.eloRating,
      wins: wins ?? this.wins,
      isOnline: isOnline ?? this.isOnline,
      status: status ?? this.status,
      actionUserId: actionUserId ?? this.actionUserId,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
    );
  }
}

class FriendRequest {
  final String id;
  final String senderId;
  final String receiverId;
  final String status;
  final DateTime createdAt;
  // Joined
  final String? senderName;
  final String? senderPhotoUrl;

  FriendRequest({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.status,
    required this.createdAt,
    this.senderName,
    this.senderPhotoUrl,
  });

  // Schema: friend_requests(id, sender, receiver, status, created_at)
  factory FriendRequest.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    return FriendRequest(
      id: json['id']?.toString() ?? '',
      senderId: json['sender']?.toString() ?? '',
      receiverId: json['receiver']?.toString() ?? '',
      status: json['status'] as String? ?? 'pending',
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      senderName: profile?['display_name'] as String?,
      senderPhotoUrl: profile?['avatar_url'] as String?,
    );
  }
}
