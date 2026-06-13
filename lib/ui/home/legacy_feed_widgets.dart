// ════════════════════════════════════════════════════════════════════════════
// lib/ui/home/legacy_feed_widgets.dart  — FIXED
// ════════════════════════════════════════════════════════════════════════════
//
// BUG-FIX LOG (BUG-8):
//  PostCard had dead _ActionIcon buttons (onTap: () {}) — Like, Comment,
//  and Share all did nothing. The stat chips showed counts but tapping them
//  had no effect.
//
//  Fix: Convert PostCard to StatefulWidget with:
//   - Like  → FeedProvider.toggleLike() with optimistic UI + sound
//   - Comment → navigates to CommentsScreen
//   - Share → Share.share() via share_plus
//   - Delete → FeedProvider.deletePost() (own posts only, via long-press menu)
//
//  QuickBookingBanner and CreatePostHeader are unchanged.
// ════════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../../core/services/app_sound_service.dart';
import '../../core/theme/modern_theme.dart';
import '../../data/models/feed_item_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/feed_provider.dart';
import '../community/widgets/comment_section_widget.dart';

// ── QuickBookingBanner (unchanged) ────────────────────────────────────────

class QuickBookingBanner extends StatelessWidget {
  final VoidCallback onTap;
  const QuickBookingBanner({required this.onTap, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Ink(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: <Color>[
                  ModernTheme.mossGreen,
                  ModernTheme.mossGreen.withValues(alpha: 0.88),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.calendar_month_rounded,
                      color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text('Đặt sân nhanh',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w900)),
                        SizedBox(height: 2),
                        Text('Chọn sân · chọn giờ · xác nhận',
                            style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                      ]),
                ),
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(
                      minWidth: 92,
                      maxWidth: 120,
                      minHeight: 40,
                      maxHeight: 40),
                  child: ElevatedButton(
                    onPressed: onTap,
                    style: ElevatedButton.styleFrom(
                      foregroundColor: ModernTheme.mossGreen,
                      backgroundColor: Colors.white,
                      elevation: 0,
                      minimumSize: const Size(92, 40),
                      maximumSize: const Size(120, 40),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                      textStyle: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w900),
                    ),
                    child: const FittedBox(
                        fit: BoxFit.scaleDown, child: Text('ĐẶT SÂN')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── CreatePostHeader (unchanged) ──────────────────────────────────────────

class CreatePostHeader extends StatelessWidget {
  final String? avatarUrl;
  final String placeholder;
  final VoidCallback onTap;

  const CreatePostHeader({
    required this.avatarUrl,
    required this.placeholder,
    required this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ModernTheme.ivory,
        borderRadius: BorderRadius.circular(18),
        border:
            Border.all(color: ModernTheme.goldAccent.withValues(alpha: 0.18)),
      ),
      child: Row(children: <Widget>[
        _Avatar(imageUrl: avatarUrl, size: 40),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: ModernTheme.text300.withValues(alpha: 0.5)),
              ),
              child: Text(placeholder,
                  style: const TextStyle(
                      color: ModernTheme.text500,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: onTap,
          tooltip: 'Thêm ảnh',
          icon: const Icon(Icons.image_outlined, color: ModernTheme.mossGreen),
        ),
      ]),
    );
  }
}

// ── PostCard — BUG-8 FIX ─────────────────────────────────────────────────
// Was StatelessWidget with dead onTap: () {} buttons.
// Now StatefulWidget with working Like / Comment / Share / Delete.

class PostCard extends StatefulWidget {
  final FeedItem item;
  const PostCard({required this.item, super.key});

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  // Optimistic like state
  late bool _liked;
  late int _likeCount;
  bool _showComments = false;

  @override
  void initState() {
    super.initState();
    _liked = widget.item.likedByMe;
    _likeCount = widget.item.likeCount;
  }

  @override
  void didUpdateWidget(PostCard old) {
    super.didUpdateWidget(old);
    if (old.item.id != widget.item.id) {
      _liked = widget.item.likedByMe;
      _likeCount = widget.item.likeCount;
    }
  }

  // ── Like ──────────────────────────────────────────────────────

  Future<void> _handleLike() async {
    final String? uid = context.read<AuthProvider>().user?.id;
    if (uid == null) return;

    final bool wasLiked = _liked;
    setState(() {
      _liked = !wasLiked;
      _likeCount += wasLiked ? -1 : 1;
    });
    AppSoundService.play(_liked ? AppSound.postLiked : AppSound.postUnliked);
    HapticFeedback.lightImpact();

    final feed = context.read<FeedProvider>();
    try {
      await feed.toggleLike(widget.item.id, uid, wasLiked);
    } catch (_) {
      if (mounted) {
        setState(() {
          _liked = wasLiked;
          _likeCount = widget.item.likeCount;
        });
      }
    }
  }

  // ── Comment ───────────────────────────────────────────────────

  void _openComments() {
    setState(() => _showComments = !_showComments);
  }

  // ── Share ─────────────────────────────────────────────────────

  Future<void> _share() async {
    HapticFeedback.mediumImpact();
    try {
      await Share.share(
        'Xem bài viết này trên Pickleball Pro!\n\n'
        '${widget.item.authorName}: ${widget.item.content ?? ''}\n\n'
        'Mở app để xem chi tiết 👇',
      );
    } catch (e) {
      debugPrint('[PostCard] Share error: $e');
    }
  }

  // ── Delete ────────────────────────────────────────────────────

  Future<void> _deletePost() async {
    final String? uid = context.read<AuthProvider>().user?.id;
    if (uid == null || uid != widget.item.userId) return;

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá bài viết?'),
        content: const Text('Bài viết sẽ bị xoá vĩnh viễn.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Huỷ')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xoá', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm != true) return;
    if (!mounted) return;

    final feedProvider = context.read<FeedProvider>();
    final ok = await feedProvider.deletePost(widget.item.id, uid);
    if (mounted && !ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể xoá bài viết.')),
      );
    }
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final String content = (item.content ?? '').trim();
    final String authorName = _safeAuthorName(item.authorName);
    final String? imageUrl = _safeImageUrl(item.feedImageUrl ?? item.imageUrl);
    final bool hasContent = content.isNotEmpty;
    final bool hasImage = imageUrl != null;
    final String? uid = context.read<AuthProvider>().user?.id;
    final bool isMyPost = uid != null && uid == item.userId;

    return RepaintBoundary(
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        decoration: BoxDecoration(
          color: ModernTheme.surfaceD2, // Forced dark surface for Neon Noir
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.1),
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            )
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // ── Main Body (Image + Header Overlay) ────────────────
            if (hasImage)
              Stack(
                children: [
                  _PostImage(imageUrl: imageUrl),
                  // Top Gradient Protector for text visibility
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 80,
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16)),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.8),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                  // User Info Overlay
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                    child: _buildHeader(item, isMyPost, showOnImage: true),
                  ),
                ],
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                child: _buildHeader(item, isMyPost, showOnImage: false),
              ),

            // Content text spacing
            if (hasContent)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                child: Text(
                  content,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                    height: 1.4,
                  ),
                ),
              ),

            // ── Action bar ────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(children: <Widget>[
                // Like
                _ActionBtn(
                  icon: _liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: '$_likeCount',
                  color: _liked ? Colors.red : ModernTheme.text500,
                  onTap: _handleLike,
                ),
                const SizedBox(width: 4),
                // Comment
                _ActionBtn(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: '${widget.item.commentCount}',
                  color: _showComments
                      ? ModernTheme.mossGreen
                      : ModernTheme.text500,
                  onTap: _openComments,
                ),
                const Spacer(),
                // Share
                _ActionBtn(
                  icon: Icons.share_outlined,
                  label: '',
                  color: ModernTheme.text500,
                  onTap: _share,
                ),
              ]),
            ),

            // ── Inline comments ───────────────────────────────────
            if (_showComments)
              CommentSectionWidget(
                postId: widget.item.id,
                currentUserId: context.read<AuthProvider>().user?.id,
                maxInitialComments: 3,
                autofocus: true,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(FeedItem item, bool isMyPost,
      {required bool showOnImage}) {
    final String authorName = _safeAuthorName(item.authorName);
    return Row(children: <Widget>[
      _Avatar(imageUrl: item.authorPhotoUrl, size: 40),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              authorName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
                shadows: showOnImage
                    ? [
                        const Shadow(
                            color: Colors.black54,
                            blurRadius: 4,
                            offset: Offset(0, 1))
                      ]
                    : null,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _timeAgo(item.createdAt),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      if (isMyPost)
        PopupMenuButton<String>(
          icon: Icon(Icons.more_horiz_rounded,
              color: Colors.white.withValues(alpha: 0.6)),
          onSelected: (v) {
            if (v == 'delete') _deletePost();
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'delete',
              child: Row(children: [
                Icon(Icons.delete_outline_rounded, color: Colors.red, size: 18),
                SizedBox(width: 8),
                Text('Xoá bài viết', style: TextStyle(color: Colors.red)),
              ]),
            ),
          ],
        )
      else
        Icon(Icons.more_horiz_rounded,
            color: Colors.white.withValues(alpha: 0.4)),
    ]);
  }

  String _safeAuthorName(String? value) {
    final String name = (value ?? '').trim();
    return name.isEmpty ? 'Người dùng Pickleball' : name;
  }

  String? _safeImageUrl(String? value) {
    final String url = (value ?? '').trim();
    return url.isEmpty ? null : url;
  }

  static String _timeAgo(DateTime value) {
    final Duration diff = DateTime.now().difference(value);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24) return '${diff.inHours} giờ trước';
    return '${diff.inDays} ngày trước';
  }
}

// ── Reusable widgets ──────────────────────────────────────────────────────

class _Avatar extends StatelessWidget {
  final String? imageUrl;
  final double size;
  const _Avatar({required this.imageUrl, required this.size});

  @override
  Widget build(BuildContext context) {
    final String safeUrl = (imageUrl ?? '').trim();
    if (safeUrl.isEmpty) {
      return CircleAvatar(
        radius: size / 2,
        backgroundColor: ModernTheme.text300.withValues(alpha: 0.35),
        child: const Icon(Icons.person, color: ModernTheme.text500),
      );
    }
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: ModernTheme.text300.withValues(alpha: 0.35),
      child: ClipOval(
        child: CachedNetworkImage(
          imageUrl: safeUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          fadeInDuration: const Duration(milliseconds: 200),
          errorWidget: (_, __, ___) => Container(
            width: size,
            height: size,
            color: ModernTheme.text300.withValues(alpha: 0.35),
            alignment: Alignment.center,
            child: const Icon(Icons.person, color: ModernTheme.text500),
          ),
        ),
      ),
    );
  }
}

class _PostImage extends StatelessWidget {
  final String? imageUrl;
  const _PostImage({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final String safeUrl = (imageUrl ?? '').trim();
    if (safeUrl.isEmpty) {
      return Container(
        height: 210,
        width: double.infinity,
        color: const Color(0x1A000000),
        alignment: Alignment.center,
        child:
            const Icon(Icons.image_outlined, color: Colors.black38, size: 28),
      );
    }
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 210, maxHeight: 420),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.network(
          safeUrl,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.low,
          errorBuilder: (_, __, ___) => Container(
            color: const Color(0x1A000000),
            alignment: Alignment.center,
            child: const Icon(Icons.image_outlined,
                color: Colors.black38, size: 28),
          ),
          loadingBuilder: (_, child, progress) {
            if (progress == null) return child;
            return Container(
              color: const Color(0x1A000000),
              alignment: Alignment.center,
              child: const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            );
          },
        ),
      ),
    );
  }
}

// BUG-8 FIX: was _ActionIcon (dead InkResponse with onTap: () {}).
// Now _ActionBtn with real callback, icon + optional count label.
class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: 22,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 20, color: color),
          if (label.isNotEmpty) ...[
            const SizedBox(width: 5),
            Text(label,
                style: TextStyle(
                    color: color, fontSize: 13, fontWeight: FontWeight.w700)),
          ],
        ]),
      ),
    );
  }
}
