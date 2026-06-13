// ════════════════════════════════════════════════════════════════════════════
// lib/ui/home/home_with_newsfeed.dart  — FULLY FIXED
// ════════════════════════════════════════════════════════════════════════════
//
// BUG-FIX LOG:
//  BUG-3  Post composer had no image picker/upload → FIXED
//         Added ImagePicker + Supabase Storage upload + preview in composer.
//  BUG-4  build() used a bare ListView that bypassed _buildFeedChildren()
//         so Like/Comment/Share buttons never showed → FIXED
//         build() now uses CustomScrollView + SliverList driven by
//         _buildFeedChildren() for correct skeleton/error/empty/post states.
//  MISC   Async gaps in _openCreatePostComposer guarded with mounted checks.
// ════════════════════════════════════════════════════════════════════════════

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/modern_theme.dart';
import '../../core/utils/image_helper.dart';
import '../../data/models/feed_item_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/feed_provider.dart';
import 'legacy_feed_widgets.dart';

class HomeWithNewsfeed extends StatefulWidget {
  const HomeWithNewsfeed({super.key});

  static const bool useMockFeed = false;

  @override
  State<HomeWithNewsfeed> createState() => _HomeWithNewsfeedState();
}

class _HomeWithNewsfeedState extends State<HomeWithNewsfeed> {
  String? _lastRequestedUserId;
  final _scrollCtrl = ScrollController();

  bool _isUsableUserId(String? value) {
    final String normalized = (value ?? '').trim().toLowerCase();
    return normalized.isNotEmpty && normalized != 'null';
  }

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    Future.microtask(() {
      if (mounted) {
        context.read<FeedProvider>().loadFeed(useMockFeed: HomeWithNewsfeed.useMockFeed);
      }
    });
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    super.dispose();
  }

  // Infinite scroll — load next page when within 300px of the bottom.
  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final double threshold = _scrollCtrl.position.maxScrollExtent - 300;
    if (_scrollCtrl.offset >= threshold) {
      final feed = context.read<FeedProvider>();
      if (!feed.isLoadingMore && feed.hasMore) {
        feed.loadMore(useMockFeed: HomeWithNewsfeed.useMockFeed);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final String? userId = Provider.of<AuthProvider>(context).user?.id;
    debugPrint('[HomeWithNewsfeed] current user id: ${userId ?? 'null'}');

    if (!HomeWithNewsfeed.useMockFeed && !_isUsableUserId(userId)) {
      return;
    }

    if (_lastRequestedUserId == userId) return;
    _lastRequestedUserId = userId;
  }

  Future<void> _retry() async {
    return context
        .read<FeedProvider>()
        .refreshFeed(useMockFeed: HomeWithNewsfeed.useMockFeed);
  }

  // ── Create-post composer ──────────────────────────────────────

  Future<void> _openCreatePostComposer() async {
    final auth = context.read<AuthProvider>();
    final String userId = auth.user?.id.trim() ?? '';
    if (!_isUsableUserId(userId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng đăng nhập để tạo bài viết.')),
      );
      return;
    }

    final FeedProvider feedProvider = context.read<FeedProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetCtx) {
        return _CreatePostSheet(
          userId: userId,
          feedProvider: feedProvider,
          messenger: messenger,
          onPosted: () => _retry(),
        );
      },
    );
  }

  // ── Feed list builder ─────────────────────────────────────────

  List<Widget> _buildFeedChildren(_FeedViewState feed) {
    debugPrint(
      '[HWN] _buildFeedChildren → '
      'isLoading=${feed.isLoading} hasLoaded=${feed.hasLoaded} '
      'items=${feed.items.length} error=${feed.error} '
      'usingMock=${feed.usingMockFallback}',
    );

    final AuthProvider auth = context.read<AuthProvider>();

    final List<Widget> children = <Widget>[
      CreatePostHeader(
        key: const ValueKey<String>('create_post_header'),
        avatarUrl: auth.user?.photoUrl,
        placeholder: 'Bạn đang nghĩ gì?',
        onTap: _openCreatePostComposer,
      ),
    ];

    if (feed.error != null) {
      children.add(
        _FeedMessageCard(
          key: const ValueKey<String>('feed_error'),
          icon: Icons.cloud_off_rounded,
          title: feed.usingMockFallback
              ? 'Feed không khả dụng. Đang hiển thị bài viết mẫu.'
              : (feed.error ?? 'Feed không khả dụng.'),
          actionLabel: 'Thử lại',
          onPressed: _retry,
        ),
      );
    }

    if (feed.isLoading && !feed.hasLoaded && feed.items.isEmpty) {
      children.addAll(
        List<Widget>.generate(
          3,
          (int index) =>
              _FeedSkeletonCard(key: ValueKey<String>('feed_loading_$index')),
        ),
      );
      return children;
    }

    if (!feed.isLoading && feed.items.isEmpty) {
      children.add(
        _FeedMessageCard(
          key: const ValueKey<String>('feed_empty'),
          icon: Icons.dynamic_feed_outlined,
          title: 'Chưa có bài đăng nào. Hãy là người đầu tiên chia sẻ!',
          actionLabel: 'Tạo bài viết',
          onPressed: _openCreatePostComposer,
        ),
      );
      return children;
    }

    children.addAll(
      feed.items.map(
        (FeedItem item) => PostCard(
          key: ValueKey<String>('post_${item.id}'),
          item: item,
        ),
      ),
    );

    if (feed.isLoadingMore) {
      children.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    } else if (!feed.hasMore && feed.items.isNotEmpty) {
      children.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: Text('Bạn đã xem hết bài viết 🎉',
                style: TextStyle(color: Colors.grey, fontSize: 13)),
          ),
        ),
      );
    } else {
      children.add(const SizedBox(height: 4));
    }

    return children;
  }



  // ── Build ─────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Consumer<FeedProvider>(
      builder: (BuildContext ctx, FeedProvider provider, _) {
        debugPrint('[HWN] build → items=${provider.feedItems.length}');

        final feed = _FeedViewState(
          items: provider.feedItems,
          isLoading: provider.isLoading,
          isLoadingMore: provider.isLoadingMore,
          hasLoaded: provider.hasLoaded,
          usingMockFallback: provider.usingMockFallback,
          error: provider.error,
          hasMore: provider.hasMore,
        );

        // _buildFeedChildren() handles ALL states:
        // skeleton loading, empty state, error banner, QuickBookingBanner,
        // CreatePostHeader, real FeedCard list, and load-more indicator.
        final List<Widget> children = _buildFeedChildren(feed);

        return RefreshIndicator(
          onRefresh: _retry,
          color: ModernTheme.accentGreen,
          child: CustomScrollView(
            controller: _scrollCtrl,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.only(top: 8),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, int index) => children[index],
                    childCount: children.length,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ════════════════════════════════════════════════════════════════════════════
// BUG-3 FIX: Create-post sheet with image picker + Supabase upload
// ════════════════════════════════════════════════════════════════════════════

class _CreatePostSheet extends StatefulWidget {
  final String userId;
  final FeedProvider feedProvider;
  final ScaffoldMessengerState messenger;
  final VoidCallback onPosted;

  const _CreatePostSheet({
    required this.userId,
    required this.feedProvider,
    required this.messenger,
    required this.onPosted,
  });

  @override
  State<_CreatePostSheet> createState() => _CreatePostSheetState();
}

class _CreatePostSheetState extends State<_CreatePostSheet> {
  final TextEditingController _textCtrl = TextEditingController();
  bool _isSubmitting = false;
  Uint8List? _imagePreviewBytes;
  String? _uploadedImageUrl;
  bool _isUploading = false;

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final XFile? picked = await ImagePicker()
        .pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (picked == null) return;

    setState(() => _isUploading = true);
    try {
      // Compress before upload
      final Uint8List? compressed = await ImageHelper.resizePostImage(picked);
      if (compressed == null) {
        widget.messenger.showSnackBar(
          const SnackBar(content: Text('Ảnh quá lớn hoặc không hợp lệ.')),
        );
        return;
      }

      // Upload to Supabase Storage
      final String fileName =
          'posts/${widget.userId}/${DateTime.now().millisecondsSinceEpoch}.jpg';
      final storage = Supabase.instance.client.storage.from('post-images');

      await storage.uploadBinary(
        fileName,
        compressed,
        fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
      );

      // Bucket post-images là Public → getPublicUrl không cần token
      final String imageUrl = storage.getPublicUrl(fileName);

      if (mounted) {
        setState(() {
          _imagePreviewBytes = compressed;
          _uploadedImageUrl = imageUrl;
        });
      }
    } catch (e) {
      debugPrint('[CreatePost] image upload error: $e');
      if (mounted) {
        widget.messenger.showSnackBar(
          SnackBar(content: Text('Không thể tải ảnh lên: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }


  void _removeImage() {
    setState(() {
      _imagePreviewBytes = null;
      _uploadedImageUrl = null;
    });
  }

  Future<void> _submit() async {
    final String content = _textCtrl.text.trim();
    if (content.isEmpty && _uploadedImageUrl == null) return;
    if (_isSubmitting) return;

    setState(() => _isSubmitting = true);

    // DEBUG: xác nhận URL ảnh trước khi gửi lên DB
    debugPrint('[CreatePost] DEBUG: Đang lưu vào DB với image_url = $_uploadedImageUrl');

    final String? error = await widget.feedProvider.createPost(
      userId: widget.userId,
      content: content,
      // Gán vào CẢ HAI cột để tương thích với mọi schema DB
      imageUrl: _uploadedImageUrl,
      feedImageUrl: _uploadedImageUrl,
    );

    if (!mounted) return;

    if (error != null) {
      setState(() => _isSubmitting = false);
      widget.messenger.showSnackBar(
        SnackBar(content: Text('Không thể tạo bài viết: $error')),
      );
      return;
    }

    Navigator.of(context).pop();
    widget.messenger.showSnackBar(
      const SnackBar(content: Text('Đã đăng bài viết ✅')),
    );
    widget.onPosted();
  }

  @override
  Widget build(BuildContext context) {
    final EdgeInsets inset =
        EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom);

    return Padding(
      padding: inset,
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Header
            Row(
              children: [
                const Text(
                  'Tạo bài viết',
                  style: TextStyle(
                    color: ModernTheme.textPremiumDark,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Text input
            TextField(
              controller: _textCtrl,
              maxLines: 5,
              minLines: 3,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                hintText: 'Bạn muốn chia sẻ điều gì?',
                filled: true,
                fillColor: ModernTheme.ivory,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Image preview
            if (_imagePreviewBytes != null)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      _imagePreviewBytes!,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: _removeImage,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(Icons.close,
                            color: Colors.white, size: 18),
                      ),
                    ),
                  ),
                ],
              ),

            if (_imagePreviewBytes != null) const SizedBox(height: 12),

            // Toolbar: add image
            Row(
              children: [
                // Pick image button
                _isUploading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : IconButton(
                        onPressed: _imagePreviewBytes == null
                            ? _pickImage
                            : null, // Only one image per post
                        icon: Icon(
                          Icons.photo_library_outlined,
                          color: _imagePreviewBytes == null
                              ? ModernTheme.accentGreen
                              : Colors.grey,
                        ),
                        tooltip: 'Thêm ảnh',
                      ),
                const Spacer(),
                // Post button
                SizedBox(
                  width: 140,
                  child: ElevatedButton(
                    onPressed: (_isSubmitting || _isUploading) ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ModernTheme.mossGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(_isSubmitting ? 'Đang đăng...' : 'Đăng bài'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Supporting private types (unchanged from original) ────────────────────

@immutable
class _FeedViewState {
  const _FeedViewState({
    required this.items,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasLoaded,
    required this.usingMockFallback,
    required this.error,
    required this.hasMore,
  });

  final List<FeedItem> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasLoaded;
  final bool usingMockFallback;
  final String? error;
  final bool hasMore;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! _FeedViewState) return false;
    if (other.isLoading != isLoading) return false;
    if (other.isLoadingMore != isLoadingMore) return false;
    if (other.hasLoaded != hasLoaded) return false;
    if (other.usingMockFallback != usingMockFallback) return false;
    if (other.hasMore != hasMore) return false;
    if (other.error != error) return false;
    if (other.items.length != items.length) return false;
    if (items.isNotEmpty) {
      if (other.items.first.id != items.first.id) return false;
      if (other.items.last.id != items.last.id) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(items, isLoading, isLoadingMore, hasLoaded,
      usingMockFallback, hasMore, error);
}

class _FeedMessageCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String actionLabel;
  final Future<void> Function() onPressed;

  const _FeedMessageCard({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.onPressed,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ModernTheme.ivory,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: ModernTheme.goldAccent.withValues(alpha: 0.18),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: ModernTheme.mossGreen),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title,
                    style: const TextStyle(
                        color: ModernTheme.textPremiumDark,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                TextButton(
                  onPressed: onPressed,
                  child: Text(actionLabel),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FeedSkeletonCard extends StatelessWidget {
  const _FeedSkeletonCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ModernTheme.ivory,
        borderRadius: BorderRadius.circular(18),
        border:
            Border.all(color: ModernTheme.goldAccent.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: ModernTheme.text300.withValues(alpha: 0.25),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _skeletonLine(width: 120),
                  const SizedBox(height: 6),
                  _skeletonLine(width: 80),
                ],
              ),
            ),
          ]),
          const SizedBox(height: 12),
          _skeletonLine(width: double.infinity),
          const SizedBox(height: 6),
          _skeletonLine(width: 220),
          const SizedBox(height: 12),
          Container(
            height: 180,
            decoration: BoxDecoration(
              color: ModernTheme.text300.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _skeletonLine({required double width}) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: width,
          height: 12,
          decoration: BoxDecoration(
            color: ModernTheme.text300.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(999),
          ),
        ),
      );
}

