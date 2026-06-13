import 'package:flutter/material.dart';
import '../../core/services/app_sound_service.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pickleball_app/l10n/app_localizations.dart';
import '../../logic/feed_provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../data/models/feed_item_model.dart';
import '../community/player_profile_screen.dart';
import '../community/widgets/comment_section_widget.dart';
import '../widgets/smooth_interactions.dart';

class FeedCard extends StatefulWidget {
  final FeedItem item;
  final String? currentUserId;
  final bool isDark;

  const FeedCard({
    super.key,
    required this.item,
    this.currentUserId,
    required this.isDark,
  });

  @override
  State<FeedCard> createState() => _FeedCardState();
}

class _FeedCardState extends State<FeedCard>
    with SingleTickerProviderStateMixin {
  bool _showComments = false;
  bool _autofocusComment = false;

  // Double-tap heart overlay
  late AnimationController _heartCtrl;
  late Animation<double> _heartAnim;
  bool _showHeart = false;

  // Optimistic like state
  bool _isLikedLocally = false;
  int _likeCountLocally = 0;
  int _commentCountLocally = 0;

  @override
  void initState() {
    super.initState();
    _heartCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _heartAnim = TweenSequence([
      TweenSequenceItem(
          tween: Tween(begin: 0.0, end: 1.3)
              .chain(CurveTween(curve: Curves.easeOut)),
          weight: 35),
      TweenSequenceItem(
          tween: Tween(begin: 1.3, end: 1.0)
              .chain(CurveTween(curve: Curves.easeInOut)),
          weight: 25),
      TweenSequenceItem(
          tween: Tween(begin: 1.0, end: 0.0)
              .chain(CurveTween(curve: Curves.easeIn)),
          weight: 40),
    ]).animate(_heartCtrl);

    _isLikedLocally = widget.item.likedByMe;
    _likeCountLocally = widget.item.likeCount;
    _commentCountLocally = widget.item.commentCount;
  }

  @override
  void didUpdateWidget(FeedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Sync khi cùng bài nhưng likeCount/likedByMe thay đổi từ provider
    // (pull-to-refresh, realtime update, hoặc rebuild sau toggleLike)
    if (oldWidget.item.likeCount != widget.item.likeCount ||
        oldWidget.item.likedByMe != widget.item.likedByMe ||
        oldWidget.item.commentCount != widget.item.commentCount) {
      setState(() {
        _isLikedLocally = widget.item.likedByMe;
        _likeCountLocally = widget.item.likeCount;
        _commentCountLocally = widget.item.commentCount;
      });
    }
  }

  @override
  void dispose() {
    _heartCtrl.dispose();
    super.dispose();
  }

  // ── Actions ──────────────────────────────────────────────────

  void _handleLike() {
    if (widget.currentUserId == null) return;
    final bool wasLiked = _isLikedLocally;
    setState(() {
      _isLikedLocally = !wasLiked;
      _likeCountLocally += _isLikedLocally ? 1 : -1;
    });
    AppSoundService.play(_isLikedLocally ? AppSound.postLiked : AppSound.postUnliked);
    HapticFeedback.lightImpact();
    context.read<FeedProvider>().toggleLike(
          widget.item.id,
          widget.currentUserId!,
          wasLiked,
        );
  }

  void _doubleTapLike() {
    if (!_isLikedLocally) _handleLike();
    setState(() => _showHeart = true);
    _heartCtrl.forward(from: 0).then((_) {
      if (mounted) setState(() => _showHeart = false);
    });
  }

  void _toggleComments({bool shouldFocus = false}) {
    setState(() {
      _showComments = !_showComments;
      _autofocusComment = shouldFocus;
    });
  }

  Future<void> _sharePost() async {
    HapticFeedback.mediumImpact();
    final item = widget.item;
    try {
      await Share.share(
        'Xem bài viết này trên Pickleball Pro!\n\n'
        '${item.authorName}: ${item.content ?? ''}\n\n'
        'Mở app để xem chi tiết 👇',
      );
    } catch (e) {
      debugPrint('[FeedCard] Share error: $e');
    }
  }

  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      decoration: BoxDecoration(
        color: ModernTheme.surfaceD2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.1),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ((item.feedImageUrl?.isNotEmpty == true) ||
              (item.imageUrl?.isNotEmpty == true))
            Stack(
              children: [
                _buildImage(item),
                // Top Gradient Protector
                Positioned(
                  top: 0, left: 0, right: 0,
                  child: Container(
                    height: 80,
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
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
                _buildHeader(item, showOnImage: true),
              ],
            )
          else
            _buildHeader(item, showOnImage: false),
          if (item.content?.isNotEmpty == true) _buildContent(item),
          _buildActionBar(),
          if (_showComments) _buildCommentsSection(),
        ],
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────

  Widget _buildHeader(FeedItem item, {required bool showOnImage}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Row(children: [
        GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlayerProfileScreen(playerId: item.userId),
            ),
          ),
          child: CircleAvatar(
            radius: 21,
            backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.18),
            backgroundImage: (item.authorPhotoUrl?.isNotEmpty == true)
                ? NetworkImage(item.authorPhotoUrl!)
                : null,
            child: (item.authorPhotoUrl?.isNotEmpty != true)
                ? Text(
                    item.authorName.isNotEmpty
                        ? item.authorName[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                      color: ModernTheme.accentGreen,
                      fontWeight: FontWeight.bold,
                    ),
                  )
                : null,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.authorName,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  shadows: showOnImage ? [const Shadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1))] : null,
                ),
              ),
              Text(
                _timeAgo(item.createdAt),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.7),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ]),
    );
  }

  // ── Content ───────────────────────────────────────────────────

  Widget _buildContent(FeedItem item) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        child: Text(
          item.content!,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            height: 1.45,
          ),
        ),
      );

  // ── Image ─────────────────────────────────────────────────────

  Widget _buildImage(FeedItem item) {
    // Ưu tiên feedImageUrl (cột mới), fallback sang imageUrl (cột cũ)
    final String? imageUrl = (item.feedImageUrl?.isNotEmpty == true)
        ? item.feedImageUrl
        : (item.imageUrl?.isNotEmpty == true)
            ? item.imageUrl
            : null;

    if (imageUrl == null) return const SizedBox.shrink();

    return GestureDetector(
      onDoubleTap: _doubleTapLike,
      onTap: () {
        if (item.postType == 'avatar_updated' ||
            item.postType == 'album_photo_added') {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlayerProfileScreen(playerId: item.userId),
            ),
          );
        }
      },
      child: Stack(alignment: Alignment.center, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(
            imageUrl,
            width: double.infinity,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => Container(
              height: 200,
              color: Colors.grey.shade200,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
            ),
            loadingBuilder: (_, child, progress) {
              if (progress == null) return child;
              return Container(
                height: 200,
                color: Colors.grey.shade100,
                alignment: Alignment.center,
                child: const CircularProgressIndicator(strokeWidth: 2),
              );
            },
          ),
        ),
        if (_showHeart)
          ScaleTransition(
            scale: _heartAnim,
            child: const Icon(Icons.favorite_rounded,
                color: Colors.red, size: 80),
          ),
      ]),
    );
  }

  // ── Action bar ────────────────────────────────────────────────

  Widget _buildActionBar() {
    final l = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(children: [
        // Like button — TapScaleButton + AnimatedCounter
        _ActionBtn(
          icon: _isLikedLocally
              ? Icons.favorite_rounded
              : Icons.favorite_border_rounded,
          count: _likeCountLocally,
          // ✅ Localization
          label: _isLikedLocally ? l.labelLiked : l.labelLike,
          activeColor: Colors.red,
          active: _isLikedLocally,
          onTap: _handleLike,
        ),
        // Comment button
        _ActionBtn(
          icon: Icons.chat_bubble_outline_rounded,
          count: _commentCountLocally,
          label: l.labelComment,
          activeColor: ModernTheme.brand,
          active: _showComments,
          onTap: () => _toggleComments(shouldFocus: true),
        ),
        const Spacer(),
        // Share button
        _ActionBtn(
          icon: Icons.share_outlined,
          label: l.labelShare,
          activeColor: ModernTheme.brand,
          active: false,
          onTap: _sharePost,
        ),
      ]),
    );
  }

  Widget _buildCommentsSection() => CommentSectionWidget(
        postId: widget.item.id,
        currentUserId: widget.currentUserId,
        maxInitialComments: 2,
        autofocus: _autofocusComment,
      );

  // ── Helpers ───────────────────────────────────────────────────

  String _timeAgo(DateTime time) {
    final d = DateTime.now().difference(time);
    if (d.inDays > 7) return '${time.day}/${time.month}/${time.year}';
    if (d.inDays > 0) return '${d.inDays}d';
    if (d.inHours > 0) return '${d.inHours}h';
    if (d.inMinutes > 0) return '${d.inMinutes}m';
    return 'vừa xong';
  }
}

// ── _ActionBtn ────────────────────────────────────────────────────
// ✅ TapScaleButton thay InkWell → có scale + haptic khi nhấn
// ✅ AnimatedCounter cho count → số trượt khi thay đổi
// ✅ label từ AppLocalizations

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final int count;
  final String label;
  final Color activeColor;
  final bool active;
  final VoidCallback onTap;

  const _ActionBtn({
    required this.icon,
    this.count = 0,
    this.label = '',
    required this.activeColor,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final iconColor = active ? activeColor : Colors.grey.shade500;

    return TapScaleButton(
      scaleTo: 0.88,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          // Icon với animated switch liked ↔ unliked
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, anim) => ScaleTransition(
              scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
              child: FadeTransition(opacity: anim, child: child),
            ),
            child: Icon(icon,
                key: ValueKey(icon), size: 20, color: iconColor),
          ),
          // Count — AnimatedCounter trượt khi thay đổi
          if (count > 0) ...[
            const SizedBox(width: 5),
            AnimatedCounter(
              value: count,
              style: TextStyle(
                color: iconColor,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ] else if (label.isNotEmpty) ...[
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: iconColor,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
