import 'dart:convert';
import 'package:flutter/material.dart';
import '../core/services/app_sound_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/notification_model.dart';

/// NotificationProvider v3
/// ─────────────────────────────────────────────────────────────
/// ✅ Versioned cache (tránh data cũ lỗi sau update)
/// ✅ Slim serialize (chỉ lưu fields cần thiết)
/// ✅ FCM dedup (ignore nếu đã có trong list)
/// ✅ Notification grouping display text
/// ✅ Selector-friendly (chỉ notify khi thật sự thay đổi)
class NotificationProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;

  // Cache versioning: tăng số này khi thay đổi schema cache
  // → tự động xoá cache cũ, tránh crash
  static const _cacheKey = 'notif_cache_v3';
  static const _cacheLimit = 50;

  List<AppNotification> _notifications = [];
  bool _isLoading = false;
  bool _hasLoadedCache = false;
  RealtimeChannel? _channel;
  String? _subscribedUserId;
  bool _hasNewRealtime = false;
  bool _hasNewMatchEvent = false;

  List<AppNotification> get notifications => _notifications;
  bool get isLoading => _isLoading && !_hasLoadedCache;
  int get unreadCount => _notifications.where((n) => !n.isRead).length;
  bool get hasNewRealtime => _hasNewRealtime;
  bool get hasNewMatchEvent => _hasNewMatchEvent;

  void clearNewRealtimeFlag() {
    if (!_hasNewRealtime) return;
    _hasNewRealtime = false;
    notifyListeners();
  }

  void clearMatchEventFlag() {
    if (!_hasNewMatchEvent) return;
    _hasNewMatchEvent = false;
    notifyListeners();
  }

  // ── Cache: slim serialize ─────────────────────────────────────
  // Chỉ lưu fields cần thiết → tránh SharedPreferences phình to

  static Map<String, dynamic> _slimSerialize(AppNotification n) => {
        'id': n.id,
        'title': n.title,
        'body': n.body,
        'type': n.type.name,
        'is_read': n.isRead,
        'user_id': n.userId,
        'created_at': n.createdAt.toIso8601String(),
        'entity_type': n.entityType,
        'entity_id': n.entityId,
        'actor_id': n.actorId,
        'actor_name': n.actorName,
        // actor_avatar intentionally omitted — heavy, fetch on demand
        'group_count': n.groupCount,
        'read_at': n.readAt?.toIso8601String(),
      };

  Future<void> _loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return;
      final list = (jsonDecode(raw) as List)
          .map((j) => AppNotification.fromJson(j as Map<String, dynamic>))
          .toList();
      if (list.isNotEmpty) {
        _notifications = list;
        _hasLoadedCache = true;
        notifyListeners();
      }
    } catch (e) {
      // Cache corrupt → xoá đi, không crash
      debugPrint('[NotificationProvider] loadCache corrupt, clearing: $e');
      await _clearCache();
    }
  }

  Future<void> _saveCache(List<AppNotification> notifs) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final slim = notifs.take(_cacheLimit).map(_slimSerialize).toList();
      await prefs.setString(_cacheKey, jsonEncode(slim));
    } catch (e) {
      debugPrint('[NotificationProvider] saveCache: $e');
    }
  }

  Future<void> _clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cacheKey);
    // Xoá luôn version cũ nếu còn sót
    await prefs.remove('notif_cache_v1');
    await prefs.remove('notif_cache_v2');
  }

  // ── Load ──────────────────────────────────────────────────────

  Future<void> loadNotifications(String userId) async {
    if (!_hasLoadedCache) await _loadCache(); // Instant show từ cache

    _isLoading = true;
    notifyListeners();
    try {
      final data = await _supabase
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(60);

      final seen = <String>{};
      _notifications = (data as List)
          .map((j) => AppNotification.fromJson(j))
          .where((n) => seen.add(n.id))
          .toList();

      await _saveCache(_notifications);
      _subscribeRealtime(userId);
    } catch (e) {
      debugPrint('[NotificationProvider] load: $e');
      // Giữ cache nếu offline
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ── Realtime ──────────────────────────────────────────────────

  void _subscribeRealtime(String userId) {
    if (_subscribedUserId == userId) return;
    _channel?.unsubscribe();
    _subscribedUserId = userId;

    _channel = _supabase
        .channel('notifications:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            final notif = AppNotification.fromJson(payload.newRecord);
            _insertIfNotExists(notif, source: 'realtime');
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            final updated = AppNotification.fromJson(payload.newRecord);
            final idx = _notifications.indexWhere((n) => n.id == updated.id);
            if (idx != -1) {
              _notifications[idx] = updated;
              _saveCache(_notifications);
              notifyListeners();
            }
          },
        )
        // ── Realtime: auto-insert notifications for new messages ──
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'receiver_id',
            value: userId,
          ),
          callback: (payload) async {
            final row = payload.newRecord;
            final senderId = row['sender_id'] as String;
            final text = row['message'] as String? ?? 'Bạn có tin nhắn mới';
            
            // Avoid duplicate notifications via client-side logic (RPC handles dedup/rate-limit)
            await NotificationProvider.addNotification(
              userId: userId,
              type: 'message',
              title: '💬 Tin nhắn mới',
              body: text,
              actorId: senderId,
              entityType: 'message',
              entityId: row['id']?.toString(),
            );
          },
        )
        // ── Realtime: auto-insert notifications for new friendships ──
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'friendships',
          callback: (payload) async {
            final row = payload.newRecord;
            final u1 = row['user_id_1'] as String;
            final u2 = row['user_id_2'] as String;
            final status = row['status'] as String?;
            
            if (status == 'accepted') {
              final isMeU1 = u1 == userId;
              final isMeU2 = u2 == userId;
              if (isMeU1 || isMeU2) {
                final friendId = isMeU1 ? u2 : u1;
                await NotificationProvider.addNotification(
                  userId: userId,
                  type: 'friend',
                  title: '🤝 Bạn mới',
                  body: 'Bạn đã có thêm một người bạn mới!',
                  actorId: friendId,
                  entityType: 'profile',
                  entityId: friendId,
                );
              }
            }
          },
        )
        .subscribe();
  }

  void unsubscribe() {
    _channel?.unsubscribe();
    _channel = null;
    _subscribedUserId = null;
  }

  // ── FCM dedup ─────────────────────────────────────────────────
  // Gọi từ PushNotificationService khi FCM message đến
  // → tránh hiển thị 2 lần (realtime + FCM)

  void insertFromFcm(Map<String, dynamic> data) {
    try {
      final notif = AppNotification.fromJson(data);
      _insertIfNotExists(notif, source: 'fcm');
    } catch (e) {
      debugPrint('[NotificationProvider] insertFromFcm parse error: $e');
    }
  }

  /// Central insert với dedup — dùng cho cả realtime và FCM
  void _insertIfNotExists(AppNotification notif,
      {required String source}) {
    final exists = _notifications.any((n) => n.id == notif.id);
    if (exists) {
      debugPrint('[NotificationProvider] dedup [$source]: ${notif.id}');
      return;
    }
    _notifications.insert(0, notif);
    _hasNewRealtime = true;
    if (notif.entityType == 'match') {
      _hasNewMatchEvent = true;
    }
    AppSoundService.play(AppSound.notificationPop); // Kích hoạt badge pulse
    _saveCache(_notifications);
    notifyListeners();
  }

  // ── Create via RPC ────────────────────────────────────────────

  static Future<void> addNotification({
    required String userId,
    required String type,
    String? title,
    String? body,
    Map<String, dynamic>? data,
    String? entityType,
    String? entityId,
    String? actorId,
    String? actorName,
    String? actorAvatar,
  }) async {
    try {
      final supabase = Supabase.instance.client;
      final finalBody = body ?? '';
      
      // Call canonical RPC with exactly 10 parameters and guaranteed non-nulls
      final result = await supabase.rpc('create_notification', params: {
        'p_user_id': userId,
        'p_type': type,
        'p_entity_type': entityType ?? 'system',
        'p_entity_id': entityId?.toString() ?? '',
        'p_actor_id': actorId,
        'p_actor_name': actorName ?? '',
        'p_actor_avatar': actorAvatar ?? '',
        'p_title': title ?? '',
        'p_body': finalBody,
        'p_data': data ?? {},
      });

      if (result == null) {
        debugPrint('[NotificationProvider] RPC returned null - possibly insert failed or rate-limited.');
      } else {
        debugPrint('[NotificationProvider] Notification created: $result');
      }
    } catch (e) {
      debugPrint('[NotificationProvider] CRITICAL: addNotification failed: $e');
      // We do not rethrow here to keep the parent transaction (like payment) alive
    }
  }

  // ── Grouping display text ─────────────────────────────────────
  // Gọi từ UI để lấy display text đúng cho grouped notifications

  static String buildGroupedBody(AppNotification n) {
    if (n.groupCount <= 1) return n.body;
    final others = n.groupCount - 1;
    final actor = n.actorName ?? 'Ai đó';
    switch (n.type) {
      case NotificationType.match:
        return '$actor và $others người khác đã tham gia trận đấu';
      case NotificationType.friend:
        return '$actor và $others người khác đã gửi lời mời kết bạn';
      case NotificationType.achievement:
        return n.body; // Achievement không group
      case NotificationType.booking:
        return '$actor và $others người khác đã đặt sân';
      case NotificationType.system:
        return n.body;
      case NotificationType.like:
        return buildLikeBody(n);
      case NotificationType.comment:
        return '${n.actorName ?? 'Ai đó'} đã bình luận bài viết của bạn';
      case NotificationType.message:
        return '$actor đã gửi cho bạn một tin nhắn mới';
    }
  }

  // Overload cho like/comment (thường dùng nhất)
  static String buildLikeBody(AppNotification n) {
    if (n.groupCount <= 1) {
      return '${n.actorName ?? 'Ai đó'} đã thích bài viết của bạn';
    }
    final others = n.groupCount - 1;
    return '${n.actorName ?? 'Ai đó'} và $others người khác đã thích bài viết của bạn';
  }

  // ── Mark as read ──────────────────────────────────────────────

  Future<void> markByEntityAsRead(String entityType, String entityId) async {
    if (_subscribedUserId == null) return;
    
    final now = DateTime.now();
    bool changed = false;

    // Local update
    for (var i = 0; i < _notifications.length; i++) {
      final n = _notifications[i];
      if (!n.isRead && n.entityType == entityType && n.entityId == entityId) {
        _notifications[i] = n.copyWith(isRead: true, readAt: now);
        changed = true;
      }
    }

    if (changed) {
      notifyListeners();
      await _saveCache(_notifications);

      try {
        await _supabase
            .from('notifications')
            .update({
              'is_read': true, 
              'read': true, 
              'read_at': now.toIso8601String()
            })
            .eq('user_id', _subscribedUserId!)
            .eq('entity_type', entityType)
            .eq('entity_id', entityId)
            .eq('is_read', false);
      } catch (e) {
        debugPrint('[NotificationProvider] markByEntityAsRead DB error: $e');
      }
    }
  }

  Future<void> markAsRead(String notificationId) async {
    final idx = _notifications.indexWhere((n) => n.id == notificationId);
    if (idx == -1 || _notifications[idx].isRead) return;

    final now = DateTime.now();
    final original = _notifications[idx];
    _notifications[idx] = original.copyWith(isRead: true, readAt: now);
    notifyListeners();

    try {
      await _supabase.from('notifications').update({
        'is_read': true,
        'read': true,
        'read_at': now.toIso8601String(),
      }).eq('id', notificationId);
      await _saveCache(_notifications);
    } catch (e) {
      debugPrint('[NotificationProvider] markAsRead: $e');
      _notifications[idx] = original; // Rollback
      notifyListeners();
    }
  }

  Future<void> markAllAsRead(String userId) async {
    final hasUnread = _notifications.any((n) => !n.isRead);
    if (!hasUnread) return;

    final now = DateTime.now();
    for (var i = 0; i < _notifications.length; i++) {
      if (!_notifications[i].isRead) {
        _notifications[i] = _notifications[i].copyWith(isRead: true, readAt: now);
      }
    }
    notifyListeners();

    try {
      await _supabase
          .from('notifications')
          .update({'is_read': true, 'read': true, 'read_at': now.toIso8601String()})
          .eq('user_id', userId)
          .eq('is_read', false);
      await _saveCache(_notifications);
    } catch (e) {
      debugPrint('[NotificationProvider] markAllAsRead: $e');
    }
  }

  // ── Delete ────────────────────────────────────────────────────

  Future<void> deleteNotification(String notificationId) async {
    _notifications.removeWhere((n) => n.id == notificationId);
    notifyListeners();
    await _saveCache(_notifications);
    try {
      await _supabase.from('notifications').delete().eq('id', notificationId);
    } catch (e) {
      debugPrint('[NotificationProvider] delete: $e');
    }
  }

  Future<void> deleteAllNotifications(String userId) async {
    _notifications.clear();
    notifyListeners();
    await _clearCache();
    try {
      await _supabase.from('notifications').delete().eq('user_id', userId);
    } catch (e) {
      debugPrint('[NotificationProvider] deleteAll: $e');
    }
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}
