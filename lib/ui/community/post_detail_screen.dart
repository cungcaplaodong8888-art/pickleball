import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../logic/auth_provider.dart';
import '../../data/models/feed_item_model.dart';
import 'widgets/comment_section_widget.dart';
import 'player_profile_screen.dart';

class PostDetailScreen extends StatefulWidget {
  final FeedItem post;
  const PostDetailScreen({super.key, required this.post});

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myId = context.read<AuthProvider>().user?.id;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Chi tiết bài viết',
            style: TextStyle(
                color: ModernTheme.textPremiumDark,
                fontWeight: FontWeight.bold,
                fontSize: 18)),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: ModernTheme.textPremiumDark, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        controller: _scrollCtrl,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // --- Post Content ---
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              GestureDetector(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            PlayerProfileScreen(playerId: widget.post.userId))),
                child: CircleAvatar(
                  radius: 20,
                  backgroundImage: widget.post.authorPhotoUrl != null
                      ? NetworkImage(widget.post.authorPhotoUrl!)
                      : null,
                  backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.1),
                  child: widget.post.authorPhotoUrl == null
                      ? Text(
                          widget.post.authorName.isNotEmpty
                               ? widget.post.authorName[0].toUpperCase()
                               : '?',
                          style: const TextStyle(
                               color: ModernTheme.accentGreen,
                               fontWeight: FontWeight.bold,
                               fontSize: 14))
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.post.authorName,
                          style: const TextStyle(
                               fontWeight: FontWeight.bold, fontSize: 15)),
                      Text(DateFormat('MMM d · h:mm a').format(widget.post.createdAt),
                          style:
                               const TextStyle(fontSize: 12, color: Colors.grey)),
                    ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(widget.post.content ?? '',
                style: const TextStyle(fontSize: 16, height: 1.5)),
          ),
          if (widget.post.imageUrl != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: CachedNetworkImage(
                  imageUrl: widget.post.imageUrl!,
                  width: double.infinity,
                  fit: BoxFit.cover),
            ),

          const Divider(height: 32, thickness: 1),

          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Bình luận',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          const SizedBox(height: 8),

          // --- Unified Comments Section ---
          CommentSectionWidget(
            postId: widget.post.id,
            currentUserId: myId,
            autofocus: false, // Don't autofocus on entry to prevent keyboard jump
          ),
          
          const SizedBox(height: 20),
        ]),
      ),
    );
  }
}
