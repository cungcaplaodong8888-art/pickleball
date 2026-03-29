import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/feed_item_model.dart';
import '../core/services/app_sound_service.dart';

class FeedProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  List<FeedItem> _feedItems = [];
  bool _isLoading = false;
  bool _hasMore = true;
  bool _isLoadingMore = false;
  String? _error;
  RealtimeChannel? _channel;
  RealtimeChannel? _commentChannel;
  static const _pageSize = 15;

  List<FeedItem> get feedItems => _feedItems;
  bool get isLoading => _isLoading;
  bool get hasMore => _hasMore;
  bool get isLoadingMore => _isLoadingMore;
  String? get error => _error;

  Future<void> loadFeed() async {
    _isLoading = true;
    _hasMore = true;
    _error = null;
    notifyListeners();

    try {
      // 🔥 THÊM ĐOẠN NÀY
      final user = Supabase.instance.client.auth.currentUser;
      print('User hiện tại: $user');

      // Step 1: fetch posts
      final data = await _supabase.from('feed_posts').select('''
          *,
          thumbnail_url,
          feed_image_url,
          profiles (
            display_name,
            avatar_url
          ),
          post_likes (id),
          post_comments (id)
        ''').order('created_at', ascending: false).limit(_pageSize);

      final posts = (data as List).cast<Map<String, dynamic>>();
      _feedItems = posts.map((json) => FeedItem.fromJson(json)).toList();
      _hasMore = posts.length == _pageSize;
      _subscribeRealtime();
    } catch (e, stack) {
      _error = _friendlyError(e.toString());
      debugPrint('[Feed] load error: $e');
      debugPrint(stack.toString());
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _subscribeRealtime() {
    _channel?.unsubscribe();
    _channel = _supabase
        .channel('feed_realtime_${DateTime.now().millisecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'feed_posts',
          callback: (payload) async {
            try {
              final row = payload.newRecord;
              final uid = row['user_id'] as String?;
              Map<String, dynamic>? profile;
              if (uid != null) {
                final p = await _supabase
                    .from('profiles')
                    .select('id, display_name, avatar_url')
                    .eq('id', uid)
                    .maybeSingle();
                profile = p;
              }
              final newItem = FeedItem.fromJson({...row, 'profiles': profile});
              if (!_feedItems.any((i) => i.id == newItem.id)) {
                _feedItems.insert(0, newItem);
                notifyListeners();
              }
            } catch (e, stack) {
              debugPrint('[Feed] realtime insert error: $e');
              debugPrint(stack.toString());
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'feed_posts',
          callback: (payload) {
            final id = payload.oldRecord['id'] as String?;
            if (id != null) {
              _feedItems.removeWhere((i) => i.id == id);
              notifyListeners();
            }
          },
        )
        .subscribe();

    _commentChannel?.unsubscribe();
    _commentChannel = _supabase
        .channel('comment_counts_${DateTime.now().millisecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'post_comments',
          callback: (payload) {
            final postId = payload.newRecord['post_id']?.toString();
            if (postId != null) updateCommentCountLocally(postId, 1);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'post_comments',
          callback: (payload) {
            final postId = payload.oldRecord['post_id']?.toString();
            if (postId != null) updateCommentCountLocally(postId, -1);
          },
        )
        .subscribe();
  }

  Future<void> loadMore() async {
    if (_isLoadingMore || !_hasMore || _feedItems.isEmpty) return;
    _isLoadingMore = true;
    notifyListeners();
    try {
      final oldest = _feedItems.last.createdAt;
      final data = await _supabase
          .from('feed_posts')
          .select('''
            *,
            thumbnail_url,
            feed_image_url,
            profiles (
              display_name,
              avatar_url
            ),
            post_likes (id),
            post_comments (id)
          ''')
          .lt('created_at', oldest.toIso8601String())
          .order('created_at', ascending: false)
          .limit(_pageSize);
      final posts = (data as List).cast<Map<String, dynamic>>();
      final enriched = posts.map((json) => FeedItem.fromJson(json)).toList();
      _feedItems.addAll(enriched);
      _hasMore = posts.length == _pageSize;
    } catch (e, stack) {
      debugPrint('[Feed] loadMore error: $e');
      debugPrint(stack.toString());
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  Future<String?> createPost({
    required String userId,
    required String content,
    String? imageUrl,
    String? thumbnailUrl,
    String? feedImageUrl,
  }) async {
    try {
      await _supabase.from('feed_posts').insert({
        'user_id': userId,
        'content': content,
        if (imageUrl != null) 'image_url': imageUrl,
        if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
        if (feedImageUrl != null) 'feed_image_url': feedImageUrl,
      });
      return null; // success
    } catch (e, stack) {
      debugPrint('[Feed] create error: $e');
      debugPrint(stack.toString());
      return e.toString();
    }
  }

  Future<bool> deletePost(String postId, String userId) async {
    final idx = _feedItems.indexWhere((i) => i.id == postId);
    if (idx == -1) return false;
    final removed = _feedItems.removeAt(idx);
    notifyListeners();
    try {
      await _supabase
          .from('feed_posts')
          .delete()
          .eq('id', postId)
          .eq('user_id', userId);
      return true;
    } catch (e, stack) {
      debugPrint('[Feed] deletePost error: $e');
      debugPrint(stack.toString());
      _feedItems.insert(idx, removed);
      notifyListeners();
      return false;
    }
  }

  Future<void> toggleLike(
      String postId, String userId, bool currentlyLiked) async {
    final idx = _feedItems.indexWhere((i) => i.id == postId);
    if (idx == -1) return;
    final item = _feedItems[idx];
    final newCount = currentlyLiked
        ? (item.likeCount - 1).clamp(0, 99999)
        : item.likeCount + 1;
    _feedItems[idx] =
        item.copyWith(likedByMe: !currentlyLiked, likeCount: newCount);
    notifyListeners();
    try {
      if (currentlyLiked) {
        await _supabase
            .from('post_likes')
            .delete()
            .match({'user_id': userId, 'post_id': postId});
        await _supabase
            .from('feed_posts')
            .update({'like_count': newCount}).eq('id', postId);
        AppSoundService.play(AppSound.postUnliked);
      } else {
        await _supabase
            .from('post_likes')
            .insert({'user_id': userId, 'post_id': postId});
        await _supabase
            .from('feed_posts')
            .update({'like_count': newCount}).eq('id', postId);
        AppSoundService.play(AppSound.postLiked);
      }
    } catch (e, stack) {
      debugPrint('[Feed] toggleLike error: $e');
      debugPrint(stack.toString());
      _feedItems[idx] = item;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> loadLikeStatus(String userId) async {
    if (_feedItems.isEmpty) return;
    try {
      final ids = _feedItems.map((i) => i.id).toList();
      final data = await _supabase
          .from('post_likes')
          .select('post_id')
          .eq('user_id', userId)
          .inFilter('post_id', ids);
      final liked = (data as List).map((r) => r['post_id'] as String).toSet();
      _feedItems = _feedItems
          .map((i) => i.copyWith(likedByMe: liked.contains(i.id)))
          .toList();
      notifyListeners();
    } catch (e, stack) {
      debugPrint('[Feed] loadLikeStatus error: $e');
      debugPrint(stack.toString());
    }
  }

  void updateCommentCountLocally(String postId, int delta) {
    final idx = _feedItems.indexWhere((i) => i.id == postId);
    if (idx != -1) {
      final item = _feedItems[idx];
      _feedItems[idx] = item.copyWith(
          commentCount: (item.commentCount + delta).clamp(0, 999999));
      notifyListeners();
    }
  }

  String _friendlyError(String raw) {
    if (raw.contains('Failed to fetch') || raw.contains('network')) {
      return 'Network error. Check your connection.';
    }
    if (raw.contains('permission') ||
        raw.contains('policy') ||
        raw.contains('row-level')) {
      return 'Access denied. Check Supabase RLS policies.';
    }
    return 'Could not load feed. Tap Retry.';
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _commentChannel?.unsubscribe();
    super.dispose();
  }
}
