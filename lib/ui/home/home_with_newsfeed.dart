import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/modern_theme.dart';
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

  bool _isUsableUserId(String? value) {
    final String normalized = (value ?? '').trim().toLowerCase();
    return normalized.isNotEmpty && normalized != 'null';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final String? userId = Provider.of<AuthProvider>(context).user?.id;
    debugPrint('[HomeWithNewsfeed] current user id: ${userId ?? 'null'}');

    if (!HomeWithNewsfeed.useMockFeed && !_isUsableUserId(userId)) {
      return;
    }

    if (_lastRequestedUserId == userId) {
      return;
    }
    _lastRequestedUserId = userId;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<FeedProvider>().loadFeed(
            useMockFeed: HomeWithNewsfeed.useMockFeed,
            forceRefresh:
                false, // cache layer decides: serve instantly or fetch
          );
    });
  }

  Future<void> _retry() {
    return context.read<FeedProvider>().refreshFeed(
          useMockFeed: HomeWithNewsfeed.useMockFeed,
        );
  }

  Future<void> _openCreatePostComposer() async {
    final auth = context.read<AuthProvider>();
    final String userId = auth.user?.id.trim() ?? '';
    if (!_isUsableUserId(userId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Vui l\u00f2ng \u0111\u0103ng nh\u1eadp \u0111\u1ec3 t\u1ea1o b\u00e0i vi\u1ebft.',
          ),
        ),
      );
      return;
    }

    final FeedProvider feedProvider = context.read<FeedProvider>();
    final TextEditingController controller = TextEditingController();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        bool isSubmitting = false;

        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            Future<void> submit() async {
              final String content = controller.text.trim();
              if (content.isEmpty || isSubmitting) {
                return;
              }

              setSheetState(() => isSubmitting = true);
              final String? error = await feedProvider.createPost(
                userId: userId,
                content: content,
              );

              if (!mounted) {
                return;
              }

              if (error != null) {
                setSheetState(() => isSubmitting = false);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      'Kh\u00f4ng th\u1ec3 t\u1ea1o b\u00e0i vi\u1ebft: $error',
                    ),
                  ),
                );
                return;
              }

              Navigator.of(sheetContext).pop();
              messenger.showSnackBar(
                const SnackBar(
                  content: Text('\u0110\u00e3 t\u1ea1o b\u00e0i vi\u1ebft.'),
                ),
              );
              await _retry();
            }

            final EdgeInsets inset = EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom);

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
                    const Text(
                      'T\u1ea1o b\u00e0i vi\u1ebft',
                      style: TextStyle(
                        color: ModernTheme.textPremiumDark,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      maxLines: 5,
                      minLines: 4,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hintText:
                            'B\u1ea1n mu\u1ed1n chia s\u1ebb \u0111i\u1ec1u g\u00ec?',
                        filled: true,
                        fillColor: ModernTheme.ivory,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: isSubmitting ? null : submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ModernTheme.mossGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          isSubmitting
                              ? '\u0110ang \u0111\u0103ng...'
                              : '\u0110\u0103ng b\u00e0i',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    controller.dispose();
  }

  List<Widget> _buildFeedChildren(_FeedViewState feed) {
    // ── DIAGNOSTIC: log every build decision ─────────────────────────────────
    debugPrint(
      '[HWN] _buildFeedChildren → '
      'isLoading=${feed.isLoading} hasLoaded=${feed.hasLoaded} '
      'items=${feed.items.length} error=${feed.error} '
      'usingMock=${feed.usingMockFallback}',
    );
    // ─────────────────────────────────────────────────────────────────────────
    final AuthProvider auth = context.read<AuthProvider>();
    final List<Widget> children = <Widget>[
      QuickBookingBanner(
        key: const ValueKey<String>('quick_booking_banner'),
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Quick booking is ready.'),
              duration: Duration(seconds: 2),
            ),
          );
        },
      ),
      CreatePostHeader(
        key: const ValueKey<String>('create_post_header'),
        avatarUrl: auth.user?.photoUrl,
        placeholder: 'Ban dang nghi gi?',
        onTap: () {
          _openCreatePostComposer();
        },
      ),
    ];

    if (feed.error != null) {
      children.add(
        _FeedMessageCard(
          key: const ValueKey<String>('feed_error'),
          icon: Icons.cloud_off_rounded,
          title: feed.usingMockFallback
              ? 'Feed unavailable. Showing fallback posts.'
              : (feed.error ?? 'Feed unavailable.'),
          actionLabel: 'Retry',
          onPressed: _retry,
        ),
      );
    }

    if (feed.isLoading && !feed.hasLoaded && feed.items.isEmpty) {
      children.addAll(
        List<Widget>.generate(
          3,
          (int index) => _FeedSkeletonCard(
            key: ValueKey<String>('feed_loading_$index'),
          ),
        ),
      );
      return children;
    }

    if (!feed.isLoading && feed.items.isEmpty) {
      children.add(
        _FeedMessageCard(
          key: const ValueKey<String>('feed_empty'),
          icon: Icons.dynamic_feed_outlined,
          title:
              'Ch\u01b0a c\u00f3 b\u00e0i \u0111\u0103ng n\u00e0o. H\u00e3y l\u00e0 ng\u01b0\u1eddi \u0111\u1ea7u ti\u00ean chia s\u1ebb!',
          actionLabel: 'T\u1ea1o b\u00e0i vi\u1ebft',
          onPressed: _openCreatePostComposer,
        ),
      );
      return children;
    }

    children.addAll(
      feed.items.map(
        (FeedItem item) => Container(
          key: ValueKey<String>('post_${item.id}'),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.authorName,
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 8),
              Text(item.content ?? '', style: const TextStyle(fontSize: 14)),
            ],
          ),
        ),
      ),
    );

    if (feed.isLoadingMore) {
      children.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    } else {
      children.add(const SizedBox(height: 4));
    }

    return children;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<FeedProvider>(
      builder: (BuildContext context, FeedProvider provider, _) {
        final items = provider.feedItems;
        debugPrint('[HWN] TEST BUILD → items=${items.length}');

        return Container(
          color: const Color(0xFFF5F5DC),
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 80),
            itemCount: items.length,
            itemBuilder: (context, index) {
              debugPrint('[HWN] itemBuilder i=${index + 1} → Post chuẩn user');
              return PostCard(item: items[index]);
            },
          ),
        );
      },
    );
  }
}

@immutable
class _FeedViewState {
  const _FeedViewState({
    required this.items,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasLoaded,
    required this.usingMockFallback,
    required this.error,
  });

  final List<FeedItem> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasLoaded;
  final bool usingMockFallback;
  final String? error;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! _FeedViewState) return false;
    if (other.isLoading != isLoading) return false;
    if (other.isLoadingMore != isLoadingMore) return false;
    if (other.hasLoaded != hasLoaded) return false;
    if (other.usingMockFallback != usingMockFallback) return false;
    if (other.error != error) return false;
    if (other.items.length != items.length) return false;
    // Compare first+last item IDs — catches page changes and list replacements
    // without iterating the full list on every build.
    if (items.isNotEmpty) {
      if (other.items.first.id != items.first.id) return false;
      if (other.items.last.id != items.last.id) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        items,
        isLoading,
        isLoadingMore,
        hasLoaded,
        usingMockFallback,
        error,
      );
}

class _FeedMessageCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle = '';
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
    final String safeSubtitle = subtitle ?? '';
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
                Text(
                  title,
                  style: const TextStyle(
                    color: ModernTheme.textPremiumDark,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (safeSubtitle.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    safeSubtitle,
                    style: const TextStyle(
                      color: ModernTheme.text500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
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
        border: Border.all(
          color: ModernTheme.goldAccent.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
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
            ],
          ),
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

  Widget _skeletonLine({required double width}) {
    return Align(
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
}
