class FeedItem {
  final String id;
  final String userId;
  final String? content;
  final String? imageUrl;
  final String? thumbnailUrl;
  final String? feedImageUrl;
  final int likeCount;
  final int commentCount;
  final DateTime createdAt;
  final String authorName;
  final String? authorPhotoUrl;
  final String? postType;
  final bool likedByMe;

  FeedItem({
    required this.id,
    required this.userId,
    this.content,
    this.imageUrl,
    this.thumbnailUrl,
    this.feedImageUrl,
    this.likeCount = 0,
    this.commentCount = 0,
    required this.createdAt,
    required this.authorName,
    this.authorPhotoUrl,
    this.postType,
    this.likedByMe = false,
  });

  factory FeedItem.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    return FeedItem(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      content: json['content'] as String?,
      imageUrl: json['image_url'] as String?,
      thumbnailUrl: json['thumbnail_url'] as String?,
      feedImageUrl: json['feed_image_url'] as String?,
      likeCount: json['like_count'] as int? ?? (json['post_likes'] as List?)?.length ?? 0,
      commentCount: json['comment_count'] as int? ?? (json['post_comments'] as List?)?.length ?? 0,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      authorName: profile?['display_name'] as String? ?? 'User',
      authorPhotoUrl: profile?['avatar_url'] as String?,
      postType: json['post_type'] as String?,
    );
  }

  Map<String, dynamic> toInsertJson() => {
        'user_id': userId,
        'content': content,
        if (imageUrl != null) 'image_url': imageUrl,
        if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
        if (feedImageUrl != null) 'feed_image_url': feedImageUrl,
        if (postType != null) 'post_type': postType,
      };

  FeedItem copyWith({int? likeCount, bool? likedByMe, int? commentCount}) =>
      FeedItem(
        id: id,
        userId: userId,
        content: content,
        imageUrl: imageUrl,
        thumbnailUrl: thumbnailUrl,
        feedImageUrl: feedImageUrl,
        likeCount: likeCount ?? this.likeCount,
        commentCount: commentCount ?? this.commentCount,
        createdAt: createdAt,
        authorName: authorName,
        authorPhotoUrl: authorPhotoUrl,
        postType: postType,
        likedByMe: likedByMe ?? this.likedByMe,
      );
}
