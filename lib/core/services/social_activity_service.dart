import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

/// Shared helper to create social activity posts from anywhere in the app.
/// These auto-posts appear in the community feed.
class SocialActivityService {
  static final _supabase = Supabase.instance.client;

  /// Creates a post in the feed when a user does a social action.
  /// [type] examples: 'avatar_updated', 'album_photo_added', 'rank_achieved'
  static Future<void> createSocialActivity({
    required String userId,
    required String displayName,
    required String type,
    required String content,
    String? imageUrl,
  }) async {
    try {
      await _supabase.from('feed_posts').insert({
        'user_id': userId,
        'content': content,
        'image_url': imageUrl,
        'post_type': type,
        'created_at': DateTime.now().toIso8601String(),
      });
      debugPrint('[SocialActivity] Created post: $type for $displayName');
    } catch (e) {
      // Non-fatal: social auto-posts are best-effort
      debugPrint('[SocialActivity] Failed to create post: $e');
    }
  }

  /// Auto-post when a user updates their avatar.
  static Future<void> onAvatarUpdated({
    required String userId,
    required String displayName,
    required String avatarUrl,
  }) async {
    await createSocialActivity(
      userId: userId,
      displayName: displayName,
      type: 'avatar_updated',
      content: '$displayName đã cập nhật ảnh đại diện mới. 📸',
      imageUrl: avatarUrl,
    );
  }

  /// Auto-post when a user adds a photo to their album.
  static Future<void> onAlbumPhotoAdded({
    required String userId,
    required String displayName,
    required String imageUrl,
    String? caption,
  }) async {
    await createSocialActivity(
      userId: userId,
      displayName: displayName,
      type: 'album_photo_added',
      content: caption != null && caption.isNotEmpty
          ? '$displayName vừa thêm ảnh mới: "$caption" 🖼️'
          : '$displayName vừa thêm một ảnh mới vào album. 🖼️',
      imageUrl: imageUrl,
    );
  }
}
