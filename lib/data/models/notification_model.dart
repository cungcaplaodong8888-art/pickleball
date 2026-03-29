// lib/data/models/notification_model.dart
// ✅ Đã fix: bỏ 'message' column (không tồn tại trong DB)
// ✅ Đã thêm: like, comment types (SQL function mới hỗ trợ)
// ✅ Đã fix: toInsertJson không còn gửi 'message' field

enum NotificationType { booking, match, friend, system, achievement, like, comment, message }

class AppNotification {
  final String id;
  final String title;
  final String body;
  final NotificationType type;
  final bool isRead;
  final String userId;
  final Map<String, dynamic>? data;
  final DateTime createdAt;
  final String? entityType; // 'post' | 'profile' | 'match' | 'court'
  final String? entityId;
  final String? actorId;
  final String? actorName;
  final String? actorAvatar;
  final int groupCount;
  final DateTime? readAt;

  AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.isRead = false,
    required this.userId,
    this.data,
    required this.createdAt,
    this.entityType,
    this.entityId,
    this.actorId,
    this.actorName,
    this.actorAvatar,
    this.groupCount = 1,
    this.readAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type'] as String? ?? 'system';
    final type = NotificationType.values.firstWhere(
      (e) => e.name == typeStr,
      orElse: () => NotificationType.system,
    );

    String title = json['title'] as String? ?? '';
    if (title.isEmpty) {
      switch (type) {
        case NotificationType.booking:     title = 'Đặt sân'; break;
        case NotificationType.match:       title = 'Trận đấu'; break;
        case NotificationType.friend:      title = 'Kết bạn'; break;
        case NotificationType.achievement: title = 'Thành tích mới!'; break;
        case NotificationType.like:        title = 'Lượt thích'; break;
        case NotificationType.comment:     title = 'Bình luận mới'; break;
        case NotificationType.message:     title = 'Tin nhắn mới'; break;
        case NotificationType.system:      title = 'Thông báo hệ thống'; break;
      }
    }

    // ✅ Chỉ đọc 'body' — 'message' column không tồn tại trong DB
    final body = json['body'] as String? ?? '';

    return AppNotification(
      id:          json['id']?.toString() ?? '',
      title:       title,
      body:        body,
      type:        type,
      isRead:      json['is_read'] as bool? ?? json['read'] as bool? ?? false,
      userId:      json['user_id']?.toString() ?? '',
      createdAt:   DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      data:        json['data'] as Map<String, dynamic>?,
      entityType:  json['entity_type'] as String?,
      entityId:    json['entity_id']?.toString(),
      actorId:     json['actor_id']?.toString(),
      actorName:   json['actor_name'] as String?,
      actorAvatar: json['actor_avatar'] as String?,
      groupCount:  json['group_count'] as int? ?? 1,
      readAt:      json['read_at'] != null
                     ? DateTime.tryParse(json['read_at'] as String)
                     : null,
    );
  }

  // ✅ Bỏ 'message' field khỏi toInsertJson (column không tồn tại)
  Map<String, dynamic> toInsertJson() => {
        'user_id':      userId,
        'type':         type.name,
        'title':        title,
        'body':         body,
        'read':         isRead,
        'is_read':      isRead,
        'entity_type':  entityType,
        'entity_id':    entityId,
        'actor_id':     actorId,
        'actor_name':   actorName,
        'actor_avatar': actorAvatar,
        'group_count':  groupCount,
        'read_at':      readAt?.toIso8601String(),
      };

  AppNotification copyWith({
    bool? isRead,
    int? groupCount,
    String? body,
    DateTime? readAt,
  }) => AppNotification(
        id:          id,
        title:       title,
        body:        body ?? this.body,
        type:        type,
        isRead:      isRead ?? this.isRead,
        userId:      userId,
        data:        data,
        createdAt:   createdAt,
        entityType:  entityType,
        entityId:    entityId,
        actorId:     actorId,
        actorName:   actorName,
        actorAvatar: actorAvatar,
        groupCount:  groupCount ?? this.groupCount,
        readAt:      readAt ?? this.readAt,
      );
}
