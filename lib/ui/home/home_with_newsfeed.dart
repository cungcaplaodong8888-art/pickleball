import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/feed_provider.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

import 'feed_card.dart';
import '../widgets/skeleton_loader.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:geolocator/geolocator.dart';
import '../../core/utils/image_helper.dart';
import '../../logic/court_provider.dart';
import '../../logic/match_provider.dart';
import '../widgets/empty_state.dart';
import '../../data/models/feed_item_model.dart';
import '../../data/models/court_model.dart';

class HomeWithNewsfeed extends StatefulWidget {
  const HomeWithNewsfeed({super.key});
  @override
  State<HomeWithNewsfeed> createState() => _HomeWithNewsfeedState();
}

class _HomeWithNewsfeedState extends State<HomeWithNewsfeed> {
  final _postCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _composerExpanded = false;
  String? _pendingImageUrl;
  String? _pendingThumbUrl;
  String? _pendingFeedUrl;
  bool _uploadingImage = false;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_onScroll);
    Future.microtask(() {
      if (!mounted) return;
      context.read<FeedProvider>().loadFeed();
      final uid = context.read<AuthProvider>().user?.id;
      if (uid != null) context.read<FeedProvider>().loadLikeStatus(uid);
    });
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >=
        _scrollCtrl.position.maxScrollExtent - 300) {
      context.read<FeedProvider>().loadMore();
    }
  }

  @override
  void dispose() {
    _postCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final file = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 80);
      if (file == null) return;
      setState(() => _uploadingImage = true);
      // Generate Feed & Thumbnail
      final feedBytes = await ImageHelper.resizePostImage(file);
      final thumbBytes = await ImageHelper.resizeThumbnail(file);

      if (feedBytes == null || thumbBytes == null) {
        throw 'Compression failed. Please try another image.';
      }

      // Check limit (5MB)
      if (!ImageHelper.isWithinLimit(feedBytes, limitMb: 5)) {
        throw 'Image too large. Please choose a smaller photo.';
      }

      String ext = 'jpg'; // We use jpeg for compressed
      final uid = context.read<AuthProvider>().user?.id ?? 'anon';
      final timestamp = DateTime.now().millisecondsSinceEpoch;

      final feedPath = 'posts/$uid/feed/$timestamp.$ext';
      final thumbPath = 'posts/$uid/thumb/$timestamp.$ext';

      // Parallel upload
      await Future.wait([
        Supabase.instance.client.storage.from('post-images').uploadBinary(
            feedPath, feedBytes,
            fileOptions:
                const FileOptions(upsert: true, contentType: 'image/jpeg')),
        Supabase.instance.client.storage.from('post-images').uploadBinary(
            thumbPath, thumbBytes,
            fileOptions:
                const FileOptions(upsert: true, contentType: 'image/jpeg')),
      ]);

      final feedUrl = Supabase.instance.client.storage
          .from('post-images')
          .getPublicUrl(feedPath);
      final thumbUrl = Supabase.instance.client.storage
          .from('post-images')
          .getPublicUrl(thumbPath);

      if (mounted) {
        setState(() {
          _pendingImageUrl = feedUrl; // fallback
          _pendingFeedUrl = feedUrl;
          _pendingThumbUrl = thumbUrl;
          _uploadingImage = false;
        });
      }
    } catch (e) {
      debugPrint('[Feed] upload error: $e');
      if (mounted) {
        setState(() => _uploadingImage = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString()), backgroundColor: ModernTheme.error));
      }
    }
  }

  Future<void> _submitPost() async {
    final text = _postCtrl.text.trim();
    if (text.isEmpty && _pendingImageUrl == null) return;
    if (text.length > 280) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Post is too long (max 280 chars)'),
          backgroundColor: ModernTheme.error));
      return;
    }
    final uid = context.read<AuthProvider>().user?.id;
    if (uid == null) return;
    final error = await context.read<FeedProvider>().createPost(
          userId: uid,
          content: text,
          imageUrl: _pendingImageUrl,
          thumbnailUrl: _pendingThumbUrl,
          feedImageUrl: _pendingFeedUrl,
        );
    if (!mounted) return;
    if (error == null) {
      _postCtrl.clear();
      setState(() {
        _composerExpanded = false;
        _pendingImageUrl = null;
        _pendingThumbUrl = null;
        _pendingFeedUrl = null;
      });
      HapticFeedback.lightImpact();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Failed to post: $error'),
          backgroundColor: ModernTheme.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Consumer<FeedProvider>(
      builder: (ctx, feed, _) => Scaffold(
        backgroundColor: ModernTheme.bg_(context),
        floatingActionButton: auth.user != null && !_composerExpanded
            ? _ComposeFAB(onTap: () {
                setState(() => _composerExpanded = true);
                _scrollCtrl.animateTo(0,
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutCubic);
              })
            : null,
        body: RefreshIndicator(
          color: ModernTheme.brand,
          backgroundColor: isDark ? ModernTheme.surfaceD2 : Colors.white,
          onRefresh: () async {
            await feed.loadFeed();
            if (!mounted) return;
            final uid = auth.user?.id;
            if (uid != null) await feed.loadLikeStatus(uid);
          },
          child: CustomScrollView(
            controller: _scrollCtrl,
            slivers: [
              // ── Composer ─────────────────────────────────────
              if (auth.user != null)
                SliverToBoxAdapter(
                  child: _Composer(
                    ctrl: _postCtrl,
                    expanded: _composerExpanded,
                    user: auth.user!,
                    pendingImageUrl: _pendingImageUrl,
                    uploadingImage: _uploadingImage,
                    isDark: isDark,
                    onTap: () => setState(() => _composerExpanded = true),
                    onPickImage: _pickImage,
                    onRemoveImage: () =>
                        setState(() => _pendingImageUrl = null),
                    onSubmit: _submitPost,
                    onCancel: () => setState(() {
                      _composerExpanded = false;
                      _postCtrl.clear();
                      _pendingImageUrl = null;
                    }),
                  ),
                ),

              // ── Quick Booking Card ───────────────────────────
              if (auth.user != null)
                SliverToBoxAdapter(
                  child: _QuickBookingCard(isDark: isDark),
                ),

              // ── Loading skeletons ─────────────────────────────
              if (feed.isLoading && feed.feedItems.isEmpty)
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, __) => const Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        child: SkeletonFeedCard()),
                    childCount: 3,
                  ),
                ),

              // ── Error ─────────────────────────────────────────
              if (feed.error != null && feed.feedItems.isEmpty)
                SliverFillRemaining(
                  child: EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: AppLocalizations.of(context)!.couldNotLoadFeed,
                    subtitle: AppLocalizations.of(context)!.checkConnection,
                    actionLabel: AppLocalizations.of(context)!.retry,
                    onAction: feed.loadFeed,
                  ),
                ),

              // ── Empty ─────────────────────────────────────────
              if (!feed.isLoading &&
                  feed.feedItems.isEmpty &&
                  feed.error == null)
                SliverFillRemaining(
                  child: EmptyState(
                    icon: Icons.dynamic_feed_rounded,
                    title: AppLocalizations.of(context)!.nothingHereYet,
                    subtitle: AppLocalizations.of(context)!.beTheFirstToPost,
                    actionLabel: auth.user != null ? AppLocalizations.of(context)!.writeAPost : null,
                    onAction: auth.user != null
                        ? () => setState(() => _composerExpanded = true)
                        : null,
                  ),
                ),

              // ── Feed cards ────────────────────────────────────
              SliverPadding(
                padding: const EdgeInsets.only(bottom: 100),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      if (i >= feed.feedItems.length) {
                        if (feed.isLoadingMore) {
                          return const Padding(
                              padding: EdgeInsets.all(20),
                              child: Center(
                                  child: CircularProgressIndicator(
                                      color: ModernTheme.brand,
                                      strokeWidth: 2)));
                        }
                        if (!feed.hasMore && feed.feedItems.isNotEmpty) {
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  Icon(Icons.check_circle_outline_rounded,
                                      size: 15, color: Colors.grey.shade400),
                                  const SizedBox(width: 6),
                                  Text(AppLocalizations.of(context)!.allCaughtUp,
                                      style: TextStyle(
                                          color: Colors.grey.shade400,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500)),
                                ])),
                          );
                        }
                        return const SizedBox.shrink();
                      }
                      return FeedCard(
                        item: feed.feedItems[i],
                        currentUserId: auth.user?.id,
                        isDark: isDark,
                      );
                    },
                    childCount: feed.feedItems.length + 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Compose FAB ───────────────────────────────────────────────────
class _ComposeFAB extends StatefulWidget {
  final VoidCallback onTap;
  const _ComposeFAB({required this.onTap});
  @override
  State<_ComposeFAB> createState() => _ComposeFABState();
}

class _ComposeFABState extends State<_ComposeFAB>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _scale = CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut);
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
        scale: _scale,
        child: Container(
          decoration: BoxDecoration(
            gradient: ModernTheme.brandGradient,
            borderRadius: BorderRadius.circular(16),
            boxShadow: ModernTheme.glowShadow(ModernTheme.brand),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(16),
              child: const Padding(
                padding: EdgeInsets.all(14),
                child: Icon(Icons.edit_outlined, color: Colors.white, size: 22),
              ),
            ),
          ),
        ),
      );
}

// ── Composer ──────────────────────────────────────────────────────
class _Composer extends StatelessWidget {
  final TextEditingController ctrl;
  final bool expanded, uploadingImage, isDark;
  final dynamic user;
  final String? pendingImageUrl;
  final VoidCallback onTap, onSubmit, onCancel, onPickImage, onRemoveImage;
  const _Composer({
    required this.ctrl,
    required this.expanded,
    required this.uploadingImage,
    required this.isDark,
    required this.user,
    this.pendingImageUrl,
    required this.onTap,
    required this.onSubmit,
    required this.onCancel,
    required this.onPickImage,
    required this.onRemoveImage,
  });

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(14, 14, 14, 6),
        decoration: BoxDecoration(
          color: ModernTheme.surface(context),
          borderRadius: BorderRadius.circular(20),
          boxShadow: ModernTheme.cardShadow,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : const Color(0xFFE2E8F0),
          ),
        ),
        padding: const EdgeInsets.all(14),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 20,
              backgroundImage: user.photoUrl != null
                  ? NetworkImage(user.photoUrl!)
                  : null,
              backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.1),
              child: user.photoUrl == null
                  ? Text(
                      user.displayName != null && user.displayName!.isNotEmpty
                          ? user.displayName![0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                          color: ModernTheme.accentGreen,
                          fontWeight: FontWeight.bold,
                          fontSize: 14))
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: expanded
                  ? TextField(
                      controller: ctrl,
                      autofocus: true,
                      maxLines: 4,
                      minLines: 2,
                      style: TextStyle(
                          color: ModernTheme.text(context),
                          fontSize: 15,
                          height: 1.45),
                      decoration: InputDecoration(
                        hintText: AppLocalizations.of(context)!.whatsHappening,
                        hintStyle: TextStyle(
                            color: ModernTheme.textGray(context), fontSize: 15),
                        border: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                        isDense: true,
                      ),
                    )
                  : GestureDetector(
                      onTap: onTap,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : const Color(0xFFE2E8F0)),
                        ),
                        child: Text(AppLocalizations.of(context)!.whatsOnYourMind,
                            style: TextStyle(
                                color: ModernTheme.textGray(context),
                                fontSize: 14)),
                      ),
                    ),
            ),
          ]),

          // Image preview
          if (pendingImageUrl != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(alignment: Alignment.topRight, children: [
                CachedNetworkImage(
                  imageUrl: pendingImageUrl!,
                  height: 160,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  placeholder: (_, __) =>
                      Container(color: Colors.grey.withValues(alpha: 0.1)),
                ),
                GestureDetector(
                  onTap: onRemoveImage,
                  child: Container(
                    margin: const EdgeInsets.all(6),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        shape: BoxShape.circle),
                    child: const Icon(Icons.close_rounded,
                        color: Colors.white, size: 14),
                  ),
                ),
              ]),
            ),
          ],

          if (expanded) ...[
            const SizedBox(height: 10),
            Row(children: [
              // Image pick
              _ComposerAction(
                icon: Icons.image_outlined,
                color: Colors.blue,
                active: pendingImageUrl != null,
                loading: uploadingImage,
                onTap: uploadingImage ? null : onPickImage,
              ),
              const Spacer(),
              // Char counter
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: ctrl,
                builder: (_, val, __) {
                  final count = val.text.length;
                  final near = count > 240;
                  final over = count > 280;
                  return TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: count / 280.0),
                    duration: const Duration(milliseconds: 200),
                    builder: (_, pct, __) => SizedBox(
                      width: 26,
                      height: 26,
                      child: Stack(alignment: Alignment.center, children: [
                        CircularProgressIndicator(
                          value: pct.clamp(0, 1),
                          strokeWidth: 2.5,
                          backgroundColor: Colors.grey.withValues(alpha: 0.2),
                          valueColor: AlwaysStoppedAnimation(over
                              ? ModernTheme.error
                              : near
                                  ? ModernTheme.warning
                                  : ModernTheme.brand),
                        ),
                        if (near)
                          Text('${280 - count}',
                              style: TextStyle(
                                  fontSize: 8,
                                  color: over
                                      ? ModernTheme.error
                                      : ModernTheme.warning,
                                  fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              // Cancel
              TextButton(
                onPressed: onCancel,
                style: TextButton.styleFrom(
                    foregroundColor: ModernTheme.textGray(context),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(0, 36)),
                child: Text(AppLocalizations.of(context)!.cancel),
              ),
              const SizedBox(width: 6),
              // Post
              FilledButton.icon(
                onPressed: onSubmit,
                icon: const Icon(Icons.send_rounded, size: 15),
                label: Text(AppLocalizations.of(context)!.post,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                style: FilledButton.styleFrom(
                    backgroundColor: ModernTheme.brand,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 0)),
              ),
            ]),
          ],
        ]),
      );
}

class _ComposerAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool active, loading;
  final VoidCallback? onTap;
  const _ComposerAction(
      {required this.icon,
      required this.color,
      required this.active,
      required this.loading,
      this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: active ? color.withValues(alpha: 0.12) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: loading
              ? Padding(
                  padding: const EdgeInsets.all(8),
                  child:
                      CircularProgressIndicator(strokeWidth: 2, color: color))
              : Icon(icon,
                  size: 20,
                  color: active ? color : ModernTheme.textGray(context)),
        ),
      );
}


// ── Quick Booking Card ──────────────────────────────────────────
class _QuickBookingCard extends StatelessWidget {
  final bool isDark;
  const _QuickBookingCard({required this.isDark});

  Future<Court?> _getRecommendation(BuildContext context) async {
    try {
      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 2))
        );
      } catch (_) {}
      
      if (!context.mounted) return null;
      
      final matches = context.read<MatchProvider>().myMatches;
      final lastMatch = matches.where((m) => m.status == 'completed').firstOrNull;
      
      return await context.read<CourtProvider>().getRecommendedCourt(
        pos?.latitude, 
        pos?.longitude,
        lastPlayedMatch: lastMatch,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Court?>(
      future: _getRecommendation(context),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data == null) return const SizedBox.shrink();
        final court = snapshot.data!;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            gradient: ModernTheme.brandGradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: ModernTheme.glowShadow(ModernTheme.brand),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đang mở lịch đặt sân tại ${court.name}...'))
                );
              },
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Container(
                    width: 44, height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocalizations.of(context)!.quickBooking,
                          style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1),
                        ),
                        Text(
                          court.name,
                          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Sân gần nhất · ${court.address}',
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 16),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
