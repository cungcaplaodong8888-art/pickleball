import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../data/models/post_comment_model.dart';
import '../../../core/theme/modern_theme.dart';

class CommentTree extends StatelessWidget {
  final PostComment comment;
  final String? myId;
  final int level;
  final String? highlightId;
  final Set<String> expandedIds;
  final Function(PostComment) onReply;
  final Function(PostComment) onLike;
  final Function(PostComment) onDelete;
  final Function(String) onToggleExpand;

  const CommentTree({
    super.key,
    required this.comment,
    this.myId,
    required this.level,
    this.highlightId,
    required this.expandedIds,
    required this.onReply,
    required this.onLike,
    required this.onDelete,
    required this.onToggleExpand,
  });

  @override
  Widget build(BuildContext context) {
    final bool isExpanded = expandedIds.contains(comment.id);
    final bool hasReplies = comment.replies.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CommentTile(
          comment: comment,
          isMe: comment.userId == myId,
          level: level,
          isHighlighted: highlightId == comment.id,
          onReply: () => onReply(comment),
          onLike: () => onLike(comment),
          onDelete: comment.userId == myId ? () => onDelete(comment) : null,
        ),
        if (hasReplies)
          Container(
            margin: EdgeInsets.only(left: (level < 2 ? 34.0 : 16.0)),
            decoration: BoxDecoration(
              border: level < 2 ? Border(
                left: BorderSide(
                  color: ModernTheme.accentGreen,
                  width: 3.0,
                ),
              ) : null,
            ),
            padding: EdgeInsets.only(left: level < 2 ? 10.0 : 0.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isExpanded)
                  GestureDetector(
                    onTap: () => onToggleExpand(comment.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                      child: Text(
                        'Xem thêm ${comment.replies.length} câu trả lời',
                        style: const TextStyle(
                          fontSize: 12,
                          color: ModernTheme.accentGreen,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                else
                  AnimatedSize(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                    child: Column(
                      children: comment.replies.map((reply) => CommentTree(
                        comment: reply,
                        myId: myId,
                        level: level + 1,
                        highlightId: highlightId,
                        expandedIds: expandedIds,
                        onReply: onReply,
                        onLike: onLike,
                        onDelete: onDelete,
                        onToggleExpand: onToggleExpand,
                      )).toList(),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class CommentTile extends StatelessWidget {
  final PostComment comment;
  final bool isMe;
  final int level;
  final bool isHighlighted;
  final VoidCallback onReply;
  final VoidCallback onLike;
  final VoidCallback? onDelete;

  const CommentTile({
    super.key,
    required this.comment,
    required this.isMe,
    required this.level,
    this.isHighlighted = false,
    required this.onReply,
    required this.onLike,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final double horizontalPadding = level > 1 ? 0 : 16;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      decoration: BoxDecoration(
        color: isHighlighted 
            ? Colors.yellow.withValues(alpha: 0.2)
            : Colors.transparent,
      ),
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CircleAvatar(
          radius: 18,
          backgroundImage: comment.authorPhotoUrl != null
              ? NetworkImage(comment.authorPhotoUrl!)
              : null,
          backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
          child: comment.authorPhotoUrl == null
              ? Text(
                  comment.authorName.isNotEmpty ? comment.authorName[0].toUpperCase() : '?',
                  style: const TextStyle(
                      color: ModernTheme.accentGreen,
                      fontWeight: FontWeight.bold,
                      fontSize: 13))
              : null,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isMe
                    ? ModernTheme.accentGreen.withValues(alpha: 0.08)
                    : Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4)
                ],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(comment.authorName,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: ModernTheme.textPremiumDark)),
                const SizedBox(height: 2),
                RichText(
                  text: TextSpan(
                    style: const TextStyle(fontSize: 14, color: ModernTheme.textPremiumDark, height: 1.4),
                    children: [
                      if (level > 1 && comment.parentCommentId != null)
                        const TextSpan(
                          text: 'Trả lời: ',
                          style: TextStyle(color: Colors.grey, fontSize: 13),
                        ),
                      TextSpan(text: comment.content),
                    ],
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 3),
              child: Row(children: [
                Text(
                  DateFormat('HH:mm · dd/MM').format(comment.createdAt),
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: onReply,
                  child: const Text('Trả lời',
                      style: TextStyle(fontSize: 11, color: ModernTheme.accentGreen, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 16),
                GestureDetector(
                  onTap: onLike,
                  child: Row(
                    children: [
                      Icon(
                        comment.isLiked ? Icons.favorite_rounded : Icons.favorite_outline_rounded,
                        size: 14,
                        color: comment.isLiked ? Colors.red : Colors.grey,
                      ),
                      if (comment.likeCount > 0) ...[
                        const SizedBox(width: 4),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          transitionBuilder: (Widget child, Animation<double> animation) {
                            return ScaleTransition(scale: animation, child: child);
                          },
                          child: Text(
                            '${comment.likeCount}',
                            key: ValueKey<int>(comment.likeCount),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: comment.isLiked ? Colors.red : Colors.grey,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onDelete != null) ...[
                  const SizedBox(width: 16),
                  GestureDetector(
                    onTap: onDelete,
                    child: Text('Xóa',
                        style: TextStyle(fontSize: 11, color: Colors.red.withValues(alpha: 0.7))),
                  ),
                ],
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}
