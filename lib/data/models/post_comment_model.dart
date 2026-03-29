class PostComment {
  final String id;
  final String postId;
  final String userId;
  final String content;
  final String? parentCommentId;
  final DateTime createdAt;
  // joined from profiles
  final String authorName;
  final String? authorPhotoUrl;
  final int likeCount;
  final bool isLiked;
  
  List<PostComment> replies; // Recursive replies

  PostComment({
    required this.id,
    required this.postId,
    required this.userId,
    required this.content,
    this.parentCommentId,
    required this.createdAt,
    required this.authorName,
    this.authorPhotoUrl,
    this.replies = const [],
    this.likeCount = 0,
    this.isLiked = false,
  });

  factory PostComment.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    return PostComment(
      id: json['id']?.toString() ?? '',
      postId: json['post_id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      content: json['content'] as String? ?? '',
      parentCommentId: json['parent_id']?.toString(),
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      authorName: profile?['display_name'] as String? ?? 'User',
      authorPhotoUrl: profile?['avatar_url'] as String?,
      replies: [],
      likeCount: json['like_count'] as int? ?? 0,
      isLiked: json['is_liked'] as bool? ?? false,
    );
  }

  PostComment copyWith({
    String? id,
    String? postId,
    String? userId,
    String? content,
    String? parentCommentId,
    DateTime? createdAt,
    String? authorName,
    String? authorPhotoUrl,
    List<PostComment>? replies,
    int? likeCount,
    bool? isLiked,
  }) {
    return PostComment(
      id: id ?? this.id,
      postId: postId ?? this.postId,
      userId: userId ?? this.userId,
      content: content ?? this.content,
      parentCommentId: parentCommentId ?? this.parentCommentId,
      createdAt: createdAt ?? this.createdAt,
      authorName: authorName ?? this.authorName,
      authorPhotoUrl: authorPhotoUrl ?? this.authorPhotoUrl,
      replies: replies ?? this.replies,
      likeCount: likeCount ?? this.likeCount,
      isLiked: isLiked ?? this.isLiked,
    );
  }
}
