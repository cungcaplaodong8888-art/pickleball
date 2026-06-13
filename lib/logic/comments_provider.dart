import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/post_comment_model.dart';

class CommentsProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  // We store the hierarchical tree in _comments
  final Map<String, List<PostComment>> _comments = {};
  // We keep a flat list version in _flatComments for easy total count calculation
  final Map<String, List<PostComment>> _flatComments = {};
  final Map<String, bool> _loading = {};
  final Map<String, String?> _errors = {};

  List<PostComment> commentsFor(String postId) => _comments[postId] ?? [];
  bool isLoading(String postId) => _loading[postId] ?? false;
  String? errorFor(String postId) => _errors[postId];
  // Requirement: Fix logic đếm bình luận (Total Count)
  int countFor(String postId) => _flatComments[postId]?.length ?? 0;

  Future<T> _withRetry<T>(Future<T> Function() action,
      {int maxRetries = 2, String? context}) async {
    int attempts = 0;
    while (attempts <= maxRetries) {
      try {
        return await action();
      } catch (e) {
        attempts++;
        if (attempts > maxRetries) {
          debugPrint('[Comments] $context failed after $attempts attempts: $e');
          rethrow;
        }
        final delay = Duration(milliseconds: 500 * attempts);
        debugPrint(
            '[Comments] $context retry $attempts/$maxRetries after ${delay.inMilliseconds}ms due to: $e');
        await Future.delayed(delay);
      }
    }
    throw Exception('Retry loop failed unexpectedly');
  }

  Future<void> loadComments(String postId) async {
    _loading[postId] = true;
    _errors[postId] = null;
    notifyListeners();

    final myId = _supabase.auth.currentUser?.id;

    try {
      await _withRetry(() async {
        // 1. Fetch comments
        final data = await _supabase
            .from('post_comments')
            .select(
                '*, profiles(display_name, avatar_url), comment_likes(count)')
            .eq('post_id', postId)
            .order('created_at', ascending: true);

        final List<Map<String, dynamic>> rows =
            List<Map<String, dynamic>>.from(data);

        // 2. Fetch my likes
        Set<String> myLikedIds = {};
        if (myId != null) {
          final likeData = await _supabase
              .from('comment_likes')
              .select('comment_id')
              .eq('user_id', myId);
          myLikedIds =
              (likeData as List).map((l) => l['comment_id'].toString()).toSet();
        }

        final flatList = rows.map((j) {
          final commentId = j['id'].toString();
          final counts = j['comment_likes'] as List?;
          final count = (counts != null && counts.isNotEmpty)
              ? counts[0]['count'] as int
              : 0;

          return PostComment.fromJson({
            ...j,
            'like_count': count,
            'is_liked': myLikedIds.contains(commentId),
          });
        }).toList();

        _flatComments[postId] = flatList;
        _comments[postId] = _buildTree(flatList);
      }, context: 'loadComments');
    } catch (e) {
      _errors[postId] = e.toString();
    } finally {
      _loading[postId] = false;
      notifyListeners();
    }
  }

  /// Organizes flat list into a recursive tree structure
  List<PostComment> _buildTree(List<PostComment> flat) {
    final Map<String, PostComment> map = {
      for (var c in flat) c.id: c.copyWith(replies: [])
    };
    final List<PostComment> roots = [];

    for (var c in flat) {
      final node = map[c.id]!;
      if (c.parentCommentId == null) {
        roots.add(node);
      } else {
        final parent = map[c.parentCommentId];
        if (parent != null) {
          parent.replies = [...parent.replies, node];
        } else {
          // Parent might be missing (deleted?), treat as root
          roots.add(node);
        }
      }
    }
    return roots;
  }

  Future<PostComment?> addComment({
    required String postId,
    required String userId,
    required String text,
    String? parentCommentId,
  }) async {
    if (text.trim().isEmpty) return null;
    try {
      final data = await _supabase
          .from('post_comments')
          .insert({
            'post_id': postId,
            'user_id': userId,
            'content': text.trim(),
            if (parentCommentId != null) 'parent_id': parentCommentId,
          })
          .select('*, profiles(display_name, avatar_url)')
          .single();

      final comment = PostComment.fromJson(data);

      // Update local state immediately
      final allFlat = [...(_flatComments[postId] ?? <PostComment>[]), comment];
      _flatComments[postId] = allFlat;
      _comments[postId] = _buildTree(allFlat);

      notifyListeners();
      return comment;
    } catch (e, stack) {
      debugPrint('[Comments] add error: $e');
      debugPrint(stack.toString());
      rethrow;
    }
  }

  Future<void> toggleLike(String postId, PostComment comment) async {
    final myId = _supabase.auth.currentUser?.id;
    if (myId == null) return;

    final originalIsLiked = comment.isLiked;
    final originalLikeCount = comment.likeCount;

    // Optimistic UI
    _updateCommentLocally(
        postId,
        comment.id,
        (c) => c.copyWith(
              isLiked: !originalIsLiked,
              likeCount: originalIsLiked
                  ? originalLikeCount - 1
                  : originalLikeCount + 1,
            ));

    try {
      if (originalIsLiked) {
        await _supabase
            .from('comment_likes')
            .delete()
            .match({'comment_id': comment.id, 'user_id': myId});
      } else {
        await _supabase
            .from('comment_likes')
            .insert({'comment_id': comment.id, 'user_id': myId});

        // Notify owner if not self
        if (comment.userId != myId) {
          final myName =
              _supabase.auth.currentUser?.userMetadata?['display_name'] ??
                  'Ai đó';
          await _supabase.from('notifications').insert({
            'user_id': comment.userId,
            'type': 'new_comment_like',
            'title': '❤️ Lượt thích mới',
            'message':
                '$myName đã thích bình luận của bạn: "${comment.content.length > 30 ? "${comment.content.substring(0, 30)}..." : comment.content}"',
            'read': false,
          });
        }
      }
    } catch (e) {
      debugPrint('[Comments] toggleLike error: $e');
      // Rollback on error
      _updateCommentLocally(
          postId,
          comment.id,
          (c) => c.copyWith(
                isLiked: originalIsLiked,
                likeCount: originalLikeCount,
              ));
      rethrow;
    }
  }

  void _updateCommentLocally(String postId, String commentId,
      PostComment Function(PostComment) updater) {
    if (!_flatComments.containsKey(postId)) return;

    final index = _flatComments[postId]!.indexWhere((c) => c.id == commentId);
    if (index != -1) {
      final oldComment = _flatComments[postId]![index];
      final newComment = updater(oldComment);
      _flatComments[postId]![index] = newComment;

      // Also update in the recursive tree (easier to just rebuild for consistency)
      _comments[postId] = _buildTree(_flatComments[postId]!);
      notifyListeners();
    }
  }

  Future<void> deleteComment(String postId, String commentId) async {
    try {
      // Find all affected IDs (comment + descendants) for total count update
      final List<String> toRemove = _getAllDescendantIds(postId, commentId);
      toRemove.add(commentId);

      _flatComments[postId]?.removeWhere((c) => toRemove.contains(c.id));
      _comments[postId] = _buildTree(_flatComments[postId] ?? []);
      notifyListeners();

      await _supabase.from('post_comments').delete().eq('id', commentId);
    } catch (e, stack) {
      debugPrint('[Comments] delete error: $e');
      debugPrint(stack.toString());
    }
  }

  List<String> _getAllDescendantIds(String postId, String parentId) {
    final List<String> ids = [];
    final all = _flatComments[postId] ?? [];
    void find(String pId) {
      final children = all.where((c) => c.parentCommentId == pId).toList();
      for (var child in children) {
        ids.add(child.id);
        find(child.id);
      }
    }

    find(parentId);
    return ids;
  }

  /// Subscribe to realtime new comments for a post
  RealtimeChannel? _channel;

  void subscribeToPost(String postId) {
    if (_channel != null) unsubscribe();

    _channel = _supabase
        .channel('comments:$postId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'post_comments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'post_id',
            value: postId,
          ),
          callback: (payload) async {
            final newId = payload.newRecord['id']?.toString();
            if (newId == null) return;

            // Avoid duplicates
            if (_flatComments[postId]?.any((c) => c.id == newId) ?? false) {
              return;
            }

            try {
              final comment = await _withRetry(() async {
                final data = await _supabase
                    .from('post_comments')
                    .select('*, profiles(display_name, avatar_url)')
                    .eq('id', newId)
                    .single();
                return PostComment.fromJson(data);
              }, context: 'Realtime fetch');

              // Final check after async
              if (!(_flatComments[postId]?.any((c) => c.id == comment.id) ??
                  false)) {
                final allFlat = [
                  ...(_flatComments[postId] ?? <PostComment>[]),
                  comment
                ];
                _flatComments[postId] = allFlat;
                _comments[postId] = _buildTree(allFlat);
                notifyListeners();
              }
            } catch (e) {
              debugPrint('[Comments] Realtime sync suppressed: $e');
            }
          },
        )
        .subscribe();
  }

  void unsubscribe() {
    _channel?.unsubscribe();
    _channel = null;
  }
}
