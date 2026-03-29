import 'package:flutter/material.dart';
import '../../core/services/app_sound_service.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';
import '../../logic/auth_provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../data/models/feed_item_model.dart';
import '../community/player_profile_screen.dart';
import '../community/widgets/comment_section_widget.dart';
import '../widgets/smooth_interactions.dart';
import '../widgets/skeleton_loader.dart';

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
  }

  @override
  void dispose() {
    _heartCtrl.dispose();
    super.dispose();
  }

  // ── Actions ──────────────────────────────────────────────────

  void _handleLike() {
    if (widget.currentUserId == null) return;
    setState(() {
      _isLikedLocally = !_isLikedLocally;
      _likeCountLocally += _isLikedLocally ? 1 : -1;
    });
    AppSoundService.play(_isLikedLocally ? AppSound.postLiked : AppSound.postUnliked);
    // context.read<FeedProvider>().toggleLike(widget.item.id, widget.currentUserId!, _isLikedLocally);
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
        color: ModernTheme.surface(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: ModernTheme.cardShadow,
        border: Border.all(
          color: widget.isDark
              ? Colors.white.withValues(alpha: 0.05)
              : const Color(0xFFEDF0F4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(item),
          if (item.content?.isNotEmpty == true) _buildContent(item),
          if (item.imageUrl != null) _buildImage(item),
          _buildActionBar(),
          if (_showComments) _buildCommentsSection(),
        ],
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────

  Widget _buildHeader(FeedItem item) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Row(children: [
        Consumer<AuthProvider>(
          builder: (context, auth, _) {
            // ✅ Avatar sync: ?v=timestamp để bust cache khi avatar đổi
            final raw = item.authorPhotoUrl;
            final photoUrl = raw != null && raw.isNotEmpty
                ? '$raw${raw.contains('?') ? '&' : '?'}v=${auth.avatarVersion}'
                : '';
            return GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PlayerProfileScreen(playerId: item.userId),
                ),
              ),
              child: CircleAvatar(
                radius: 21,
                backgroundImage: photoUrl.isNotEmpty
                    ? CachedNetworkImageProvider(photoUrl)
                    : null,
                backgroundColor: ModernTheme.brand.withValues(alpha: 0.15),
                child: photoUrl.isEmpty
                    ? Text(
                        item.authorName.isNotEmpty
                            ? item.authorName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: ModernTheme.brand),
                      )
                    : null,
              ),
            );
          },
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.authorName,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(_timeAgo(item.createdAt),
                  style: const TextStyle(color: Colors.grey, fontSize: 12)),
            ],
          ),
        ),
      ]),
    );
  }

  // ── Content ───────────────────────────────────────────────────

  Widget _buildContent(FeedItem item) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Text(item.content!,
            style: const TextStyle(fontSize: 15, height: 1.45)),
      );

  // ── Image ─────────────────────────────────────────────────────

  Widget _buildImage(FeedItem item) {
    // ✅ Avatar post: bust cache với timestamp
    final imgUrl =
        '${item.imageUrl!}${item.imageUrl!.contains('?') ? '&' : '?'}v=${DateTime.now().millisecondsSinceEpoch}';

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
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: item.postType == 'avatar_updated'
              ? Center(
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: ModernTheme.accentGreen.withValues(alpha: 0.3),
                          width: 3),
                    ),
                    child: CircleAvatar(
                      radius: 100,
                      backgroundImage: CachedNetworkImageProvider(imgUrl),
                      backgroundColor: Colors.grey[200],
                    ),
                  ),
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CachedNetworkImage(
                    imageUrl: imgUrl,
                    fit: BoxFit.cover,
                    placeholder: (_, __) => Container(
                      height: 200,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const SkeletonBox(
                          width: double.infinity, height: 200, borderRadius: 12),
                    ),
                    errorWidget: (_, __, ___) => Container(
                      height: 180,
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.image_not_supported_outlined,
                                color: Colors.grey.shade400, size: 40),
                            const SizedBox(height: 8),
                            Text('Không thể tải ảnh',
                                style: TextStyle(
                                    color: Colors.grey.shade500,
                                    fontSize: 13)),
                          ]),
                    ),
                  ),
                ),
        ),
        // Double-tap heart overlay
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
          count: widget.item.commentCount,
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
