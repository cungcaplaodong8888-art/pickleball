import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/modern_theme.dart';
import '../../../logic/comments_provider.dart';
import '../../../logic/auth_provider.dart';
import '../../../data/models/post_comment_model.dart';
import '../comments_screen.dart';
import 'comment_widgets.dart';

class CommentSectionWidget extends StatefulWidget {
  final String postId;
  final String? currentUserId;
  final int? maxInitialComments;
  final bool autofocus;

  const CommentSectionWidget({
    super.key,
    required this.postId,
    this.currentUserId,
    this.maxInitialComments,
    this.autofocus = false,
  });

  @override
  State<CommentSectionWidget> createState() => _CommentSectionWidgetState();
}

class _CommentSectionWidgetState extends State<CommentSectionWidget> {
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _commentFocus = FocusNode();
  final Set<String> _expandedIds = {};
  String? _replyToId;
  String? _replyToName;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<CommentsProvider>();
      provider.loadComments(widget.postId);
      provider.subscribeToPost(widget.postId);
      
      if (widget.autofocus) {
        _commentFocus.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocus.dispose();
    // Note: unsubscribe is handled by the provider's logic 
    // but we should be careful if multiple widgets use the same provider.
    // The current CommentsProvider unsubscribe() clears the channel.
    super.dispose();
  }

  void _onReplyRequested(PostComment comment) {
    setState(() {
      _replyToId = comment.id;
      _replyToName = comment.authorName;
    });
    _commentFocus.requestFocus();
  }

  void _clearReply() {
    setState(() {
      _replyToId = null;
      _replyToName = null;
    });
  }

  Future<void> _submit() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    final userId = widget.currentUserId ?? context.read<AuthProvider>().user?.id;
    final commentsProvider = context.read<CommentsProvider>();
    if (userId == null) return;

    setState(() => _sending = true);
    try {
      await commentsProvider.addComment(
            postId: widget.postId,
            userId: userId,
            text: text,
            parentCommentId: _replyToId,
          );

      if (_replyToId != null) {
        setState(() {
          _expandedIds.add(_replyToId!);
        });
      }

      _commentController.clear();
      _clearReply();
      HapticFeedback.lightImpact();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<CommentsProvider>(
      builder: (context, provider, _) {
        final allRoots = provider.commentsFor(widget.postId);
        final isLoading = provider.isLoading(widget.postId);
        
        // Handle maxInitialComments for Feed view
        List<PostComment> displayedRoots = allRoots;
        bool showExpandButton = false;
        if (widget.maxInitialComments != null && allRoots.length > widget.maxInitialComments!) {
          displayedRoots = allRoots.take(widget.maxInitialComments!).toList();
          showExpandButton = true;
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isLoading && allRoots.isEmpty)
              const Center(child: Padding(
                padding: EdgeInsets.all(16.0),
                child: CircularProgressIndicator(strokeWidth: 2, color: ModernTheme.accentGreen),
              ))
            else if (provider.errorFor(widget.postId) != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.red, size: 32),
                      const SizedBox(height: 8),
                      Text(
                        'Không thể tải bình luận. Vui lòng thử lại.',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                      TextButton(
                        onPressed: () => provider.loadComments(widget.postId),
                        child: const Text('Thử lại', style: TextStyle(color: ModernTheme.accentGreen)),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              // Comment Tree List
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: displayedRoots.length,
                itemBuilder: (context, index) => CommentTree(
                  comment: displayedRoots[index],
                  myId: widget.currentUserId,
                  level: 0,
                  expandedIds: _expandedIds,
                  onReply: _onReplyRequested,
                  onLike: (c) => provider.toggleLike(widget.postId, c),
                  onDelete: (c) => provider.deleteComment(widget.postId, c.id),
                  onToggleExpand: (id) => setState(() {
                    if (_expandedIds.contains(id)) {
                      _expandedIds.remove(id);
                    } else {
                      _expandedIds.add(id);
                    }
                  }),
                ),
              ),
              
              if (showExpandButton)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => CommentsScreen(postId: widget.postId),
                        ),
                      );
                    },
                    child: Text(
                      'Xem tất cả ${allRoots.length} bình luận...',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
            ],

            // Input Section
            if (widget.currentUserId != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  children: [
                    if (_replyToName != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: ModernTheme.accentGreen.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.reply_rounded, size: 16, color: ModernTheme.accentGreen),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Đang trả lời @$_replyToName',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ModernTheme.accentGreen),
                              ),
                            ),
                            GestureDetector(
                              onTap: _clearReply,
                              child: const Icon(Icons.close, size: 18, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _commentController,
                            focusNode: _commentFocus,
                            maxLines: null,
                            decoration: InputDecoration(
                              hintText: 'Viết bình luận...',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              filled: true,
                              fillColor: Colors.grey.shade100,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onSubmitted: (_) => _submit(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _sending
                            ? const SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 2, color: ModernTheme.accentGreen))
                            : IconButton(
                                icon: const Icon(Icons.send_rounded, color: ModernTheme.accentGreen),
                                onPressed: _submit,
                              ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
