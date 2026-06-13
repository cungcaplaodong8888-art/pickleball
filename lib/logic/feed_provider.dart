import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/services/app_sound_service.dart';
import '../data/models/feed_item_model.dart';

class FeedProvider extends ChangeNotifier {
  FeedProvider();

  static const int _pageSize = 15;
  static const String _feedTable = 'feed_posts';

  final SupabaseClient _supabase = Supabase.instance.client;

  List<FeedItem> _feedItems = const <FeedItem>[];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _hasLoaded = false;
  bool _hasMore = true;
  bool _usingMockFallback = false;
  String? _error;
  Future<void>? _activeLoad;
  String? _loadedForUserId;
  RealtimeChannel? _realtimeChannel;

  // ─── In-memory feed cache (per userId) ───────────────────────────────────
  // Cache survives tab switches and screen rebuilds within the same app session.
  // It is intentionally NOT persisted to disk — a fresh session always
  // fetches at least once (TTL expired), so stale data is never shown cold.
  static const Duration _cacheTtl = Duration(minutes: 5);
  final Map<String, List<FeedItem>> _feedCache = {};
  final Map<String, DateTime> _cacheTimestamps = {};

  /// Returns true when a valid (non-expired) cache entry exists for [userId].
  bool _isCacheValid(String userId) {
    if (!_feedCache.containsKey(userId)) return false;
    final DateTime? ts = _cacheTimestamps[userId];
    if (ts == null) return false;
    return DateTime.now().difference(ts) < _cacheTtl;
  }

  /// Writes fetched posts into the per-user cache with a fresh timestamp.
  /// Used by the initial load path — always replaces the cache entry.
  void _writeCache(String userId, List<FeedItem> items) {
    if (userId.isEmpty) return;
    _feedCache[userId] = List<FeedItem>.unmodifiable(items);
    _cacheTimestamps[userId] = DateTime.now();
    debugPrint('[Feed] cache written — userId=$userId items=${items.length}');
  }

  /// Appends [newItems] to the existing cache entry for [userId], deduplicating
  /// by post id and preserving newest-first order.
  ///
  /// Called after every successful loadMore() or mutation that changes
  /// _feedItems, so the cache always represents the FULL feed, not just
  /// the first page.
  ///
  /// The timestamp is intentionally NOT refreshed here — pagination extends
  /// the cache without resetting the TTL clock. Only a fresh first-page
  /// fetch (via _writeCache) resets the TTL.
  void _appendToCache(String userId, List<FeedItem> newItems) {
    if (userId.isEmpty || newItems.isEmpty) return;

    final List<FeedItem> existing =
        List<FeedItem>.from(_feedCache[userId] ?? const <FeedItem>[]);

    // Merge: existing first so that newest-first order is preserved when
    // newItems are older posts coming from pagination.
    final Map<String, FeedItem> seen = <String, FeedItem>{};
    for (final FeedItem post in existing) {
      seen[post.id] = post;
    }
    for (final FeedItem post in newItems) {
      seen.putIfAbsent(post.id, () => post); // existing entry wins (has fresh likedByMe)
    }

    // Sort newest-first to match Supabase query order
    final List<FeedItem> merged = seen.values.toList()
      ..sort((FeedItem a, FeedItem b) => b.createdAt.compareTo(a.createdAt));

    _feedCache[userId] = List<FeedItem>.unmodifiable(merged);
    // Timestamp intentionally not updated — TTL still tracks first-page freshness
    debugPrint(
      '[Feed] cache appended — userId=$userId '
      'existing=${existing.length} new=${newItems.length} merged=${merged.length}',
    );
  }

  /// Syncs the cache to exactly match the current [_feedItems] state.
  ///
  /// Used after mutations (delete, inject) that modify _feedItems in-place
  /// without going through _appendToCache or _writeCache, so the cache
  /// never drifts from what the UI is showing.
  void _syncCacheToCurrentItems(String userId) {
    if (userId.isEmpty) return;
    _feedCache[userId] = List<FeedItem>.unmodifiable(_feedItems);
    debugPrint('[Feed] cache synced — userId=$userId items=${_feedItems.length}');
  }

  /// Evicts the cache entry for [userId] (e.g. after logout).
  void evictCache(String userId) {
    _feedCache.remove(userId);
    _cacheTimestamps.remove(userId);
    _realtimeChannel?.unsubscribe();
    _realtimeChannel = null;
    debugPrint('[Feed] cache evicted — userId=$userId');
  }

  void _subscribeRealtime(String userId) {
    if (_realtimeChannel != null) return; // đã subscribe rồi
    _realtimeChannel = _supabase
        .channel('feed_posts:realtime')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: _feedTable,
          callback: (payload) async {
            debugPrint('[Feed] realtime INSERT: ${payload.newRecord['id']}');
            try {
              final newPost = FeedItem.fromJson(payload.newRecord);
              // Hydrate like status
              final liked = await _fetchLikedPostIds(
                userId: userId,
                postIds: [newPost.id],
              );
              final hydrated = newPost.id.isNotEmpty
                  ? newPost.copyWith(likedByMe: liked.contains(newPost.id))
                  : newPost;
              // Prepend nếu chưa có
              if (!_feedItems.any((f) => f.id == hydrated.id)) {
                _feedItems = <FeedItem>[hydrated, ..._feedItems];
                _writeCache(userId, _feedItems);
                notifyListeners();
              }
            } catch (e) {
              debugPrint('[Feed] realtime insert error: $e');
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: _feedTable,
          callback: (payload) {
            final deletedId = payload.oldRecord['id']?.toString();
            if (deletedId != null) {
              _feedItems = _feedItems.where((f) => f.id != deletedId).toList();
              _syncCacheToCurrentItems(userId);
              notifyListeners();
              debugPrint('[Feed] realtime DELETE: $deletedId');
            }
          },
        )
        .subscribe();
    debugPrint('[Feed] realtime subscribed for userId=$userId');
  }

  /// Warm the cache for [userId] without touching the active UI state.
  /// Safe to call right after login — runs in background, no spinner shown.
  Future<void> preloadForUser(String userId) async {
    if (!_isValidUserId(userId)) return;
    if (_isCacheValid(userId)) {
      debugPrint('[Feed] preload skipped — cache still valid for userId=$userId');
      return;
    }
    debugPrint('[Feed] preloading feed for userId=$userId');
    // Temporarily switch _loadedForUserId so _performLoadFeed uses correct user.
    // We only proceed if no active load is in flight.
    if (_activeLoad != null) return;
    _activeLoad = _performPreload(userId);
    try {
      await _activeLoad;
    } finally {
      _activeLoad = null;
    }
  }

  Future<void> _performPreload(String userId) async {
    try {
      final List<FeedItem> posts = await _fetchPosts(limit: _pageSize);
      final List<FeedItem> hydrated = await _hydrateLikes(posts);
      _writeCache(userId, hydrated);
      debugPrint('[Feed] preload complete — userId=$userId posts=${hydrated.length}');
    } catch (e) {
      debugPrint('[Feed] preload failed — userId=$userId error=$e');
      // Preload failures are silent — the normal load path handles errors.
    }
  }
  // ─────────────────────────────────────────────────────────────────────────

  List<FeedItem> get feedItems => _feedItems;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasLoaded => _hasLoaded;
  bool get hasMore => _hasMore;
  bool get usingMockFallback => _usingMockFallback;
  String? get error => _error;
  String get _currentUserId {
    final String candidate = _supabase.auth.currentUser?.id.trim() ?? '';
    return _isValidUserId(candidate) ? candidate : '';
  }

  bool _isValidUserId(String? value) {
    final String normalized = (value ?? '').trim().toLowerCase();
    return normalized.isNotEmpty && normalized != 'null';
  }

  Future<void> loadFeed({
    required bool useMockFeed,
    bool forceRefresh = false,
  }) async {
    final String currentUserId = _currentUserId;
    final bool userChanged = _loadedForUserId != currentUserId;
    final bool shouldForceRefresh = forceRefresh || userChanged;

    // ── Serve cache instantly ──────────────────────────────────────────────
    // If the cache is valid and the caller did not explicitly request a
    // refresh, paint the cached feed immediately and skip the network call.
    if (!useMockFeed && !forceRefresh && _isCacheValid(currentUserId)) {
      final List<FeedItem> cached = _feedCache[currentUserId]!;
      if (!_sameFeed(cached, _feedItems)) {
        _feedItems = cached;
        _hasLoaded = true;
        _loadedForUserId = currentUserId;
        _error = null;
        _usingMockFallback = false;
        notifyListeners();
        debugPrint('[Feed] served ${cached.length} posts from cache — userId=$currentUserId');
      }
      return;
    }
    // ── End cache serve ────────────────────────────────────────────────────

    if (_hasLoaded && !shouldForceRefresh) return;
    if (_activeLoad != null) return _activeLoad!;

    debugPrint(
      '[Feed] loadFeed() userId=${currentUserId.isEmpty ? 'null' : currentUserId} '
      'forceRefresh=$forceRefresh userChanged=$userChanged useMockFeed=$useMockFeed',
    );

    _activeLoad = _performLoadFeed(
      useMockFeed: useMockFeed,
      forceRefresh: shouldForceRefresh,
    );

    try {
      await _activeLoad;
    } finally {
      _activeLoad = null;
    }
  }

  Future<void> _performLoadFeed({
    required bool useMockFeed,
    required bool forceRefresh,
  }) async {
    if (_isLoading) return;

    _isLoading = true;
    final bool shouldNotifyLoading = _feedItems.isEmpty;
    if (!_hasLoaded || forceRefresh) {
      _error = null;
    }
    if (shouldNotifyLoading) {
      notifyListeners();
    }

    try {
      if (useMockFeed) {
        _setFeedItems(
          _mockPosts(),
          hasMore: false,
          usingMockFallback: true,
          error: null,
        );
        return;
      }

      if (_currentUserId.isEmpty) {
        debugPrint('[Feed] loadFeed skipped because userId is null/invalid');
        _setFeedItems(
          const <FeedItem>[],
          hasMore: false,
          usingMockFallback: false,
          error: 'Please sign in to load your newsfeed.',
        );
        return;
      }

      final List<FeedItem> posts = await _fetchPosts(limit: _pageSize);
      final List<FeedItem> hydratedPosts = await _hydrateLikes(posts);
      debugPrint('[Feed] fetched ${hydratedPosts.length} posts');

      if (hydratedPosts.isEmpty) {
        _setFeedItems(
          const <FeedItem>[],
          hasMore: false,
          usingMockFallback: false,
          error: null,
        );
        return;
      }

      _setFeedItems(
        hydratedPosts,
        hasMore: hydratedPosts.length == _pageSize,
        usingMockFallback: false,
        error: null,
      );
      _writeCache(_currentUserId, hydratedPosts);
      // Subscribe realtime sau khi load xong
      _subscribeRealtime(_currentUserId);
    } catch (error, stackTrace) {
      debugPrint('[Feed] loadFeed failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _setFeedItems(
        _mockPosts(),
        hasMore: false,
        usingMockFallback: true,
        error: _friendlyError(error.toString()),
      );
    } finally {
      _isLoading = false;
      _hasLoaded = true;
      notifyListeners();
    }
  }

  Future<void> refreshFeed({required bool useMockFeed}) {
    return loadFeed(useMockFeed: useMockFeed, forceRefresh: true);
  }

  /// DEBUG ONLY — raw query với join profiles
  Future<void> debugLoadRaw() async {
    try {
      debugPrint('🚀 START LOAD FEED');
      final data = await _supabase
          .from('feed_posts')
          .select('''
            *,
            profiles (
              display_name,
              avatar_url
            )
          ''')
          .order('created_at', ascending: false)
          .limit(20);

      debugPrint('📦 PROVIDER DATA (${(data as List).length} rows)');
      if (data.isNotEmpty) {
        debugPrint('🔑 FIRST ROW: ${data.first}');
      }

      final items = data
          .map((e) => FeedItem.fromJson(e))
          .toList();

      debugPrint('✅ FEED ITEMS LENGTH: ${items.length}');

      // Set trực tiếp vào _feedItems (mutable list)
      _feedItems = List<FeedItem>.from(items);
      _hasLoaded = true;
      _isLoading = false;
      _usingMockFallback = false;
      _error = null;
      _loadedForUserId = _currentUserId;

      notifyListeners();
      debugPrint('🔔 notifyListeners CALLED — feedItems: ${_feedItems.length}');
    } catch (e) {
      debugPrint('❌ LOAD FEED ERROR: $e');
    }
  }

  Future<void> loadMore({required bool useMockFeed}) async {
    if (useMockFeed || _isLoadingMore || !_hasMore || _feedItems.isEmpty) {
      return;
    }

    _isLoadingMore = true;
    notifyListeners();

    try {
      final DateTime oldest = _feedItems.last.createdAt;
      final List<Map<String, dynamic>> rows = await _supabase
          .from(_feedTable)
          .select(_selectQuery)
          .lt('created_at', oldest.toIso8601String())
          .order('created_at', ascending: false)
          .limit(_pageSize);

      final List<FeedItem> incoming =
          rows.map((Map<String, dynamic> row) => FeedItem.fromJson(row)).toList();
      final List<FeedItem> hydratedIncoming = await _hydrateLikes(incoming);

      if (hydratedIncoming.isNotEmpty) {
        _feedItems = <FeedItem>[..._feedItems, ...hydratedIncoming];
        // Append the new page into cache — deduplicates and preserves order.
        // This ensures returning to the screen restores the full scrolled state,
        // not just the first page.
        _appendToCache(_currentUserId, hydratedIncoming);
      }
      _hasMore = hydratedIncoming.length == _pageSize;
    } catch (error, stackTrace) {
      debugPrint('[Feed] loadMore failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  Future<void> loadLikeStatus(String userId) async {
    if (_feedItems.isEmpty || userId.trim().isEmpty) return;

    try {
      final Set<String> liked = await _fetchLikedPostIds(
        userId: userId,
        postIds: _feedItems.map((FeedItem item) => item.id).toList(growable: false),
      );
      final List<FeedItem> updated = _feedItems
          .map((FeedItem item) => item.copyWith(likedByMe: liked.contains(item.id)))
          .toList(growable: false);

      if (!_sameFeed(updated, _feedItems)) {
        _feedItems = updated;
        notifyListeners();
      }
    } catch (error, stackTrace) {
      debugPrint('[Feed] loadLikeStatus failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  void injectDummyPost({String? currentUserId}) {
    final FeedItem item = FeedItem(
      id: 'dummy_${DateTime.now().millisecondsSinceEpoch}',
      userId: currentUserId ?? 'demo_user',
      content: 'test 1234',
      likeCount: 3,
      commentCount: 1,
      createdAt: DateTime.now(),
      authorName: 'tothang123',
      authorPhotoUrl: null,
      feedImageUrl: 'https://picsum.photos/seed/pickleball_dummy/800/450',
      postType: 'dummy',
      likedByMe: false,
    );

    _feedItems = <FeedItem>[item, ..._feedItems];
    // Sync cache so the injected post survives a tab switch.
    _syncCacheToCurrentItems(_currentUserId);
    notifyListeners();
  }

  Future<String?> createPost({
    required String userId,
    required String content,
    String? imageUrl,
    String? thumbnailUrl,
    String? feedImageUrl,
  }) async {
    if (!_isValidUserId(userId)) {
      return 'Please sign in before creating a post.';
    }
    try {
      final Map<String, dynamic> payload = <String, dynamic>{
        'user_id': userId,
        'content': content,
        if (imageUrl != null) 'image_url': imageUrl,
        if (thumbnailUrl != null) 'thumbnail_url': thumbnailUrl,
        if (feedImageUrl != null) 'feed_image_url': feedImageUrl,
      };
      debugPrint('[Feed] createPost payload: $payload');
      await _supabase.from(_feedTable).insert(payload);
      debugPrint('[Feed] createPost SUCCESS — image_url=$imageUrl feed_image_url=$feedImageUrl');
      return null;
    } catch (error, stackTrace) {
      debugPrint('[Feed] createPost FAILED: $error');
      debugPrintStack(stackTrace: stackTrace);
      return error.toString();
    }
  }

  Future<bool> deletePost(String postId, String userId) async {
    if (!_isValidUserId(userId) || postId.trim().isEmpty) {
      return false;
    }
    final int index = _feedItems.indexWhere((FeedItem item) => item.id == postId);
    if (index == -1) return false;

    final FeedItem removed = _feedItems[index];
    final List<FeedItem> nextItems = List<FeedItem>.from(_feedItems)
      ..removeAt(index);
    _feedItems = nextItems;
    notifyListeners();

    try {
      await _supabase
          .from(_feedTable)
          .delete()
          .eq('id', postId)
          .eq('user_id', userId);
      // Keep cache consistent: the deleted post must not reappear on next
      // screen entry.
      _syncCacheToCurrentItems(_currentUserId);
      return true;
    } catch (error, stackTrace) {
      debugPrint('[Feed] deletePost failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _feedItems = <FeedItem>[
        ..._feedItems.take(index),
        removed,
        ..._feedItems.skip(index),
      ];
      notifyListeners();
      return false;
    }
  }

  Future<void> toggleLike(
    String postId,
    String userId,
    bool currentlyLiked,
  ) async {
    if (!_isValidUserId(userId) || postId.trim().isEmpty) {
      debugPrint('[Feed] toggleLike skipped due to invalid userId/postId');
      return;
    }
    final int index = _feedItems.indexWhere((FeedItem item) => item.id == postId);
    if (index == -1) return;

    final FeedItem original = _feedItems[index];
    final int nextCount = currentlyLiked
        ? (original.likeCount - 1).clamp(0, 99999)
        : original.likeCount + 1;

    final List<FeedItem> nextItems = List<FeedItem>.from(_feedItems);
    nextItems[index] = original.copyWith(
      likedByMe: !currentlyLiked,
      likeCount: nextCount,
    );
    _feedItems = nextItems;
    notifyListeners();

    try {
      if (currentlyLiked) {
        await _supabase
            .from('post_likes')
            .delete()
            .eq('user_id', userId)
            .eq('post_id', postId);
        AppSoundService.play(AppSound.postUnliked);
      } else {
        await _supabase
            .from('post_likes')
            .insert(<String, dynamic>{'user_id': userId, 'post_id': postId});
        AppSoundService.play(AppSound.postLiked);
      }
      // like_count được trigger DB tự cập nhật — không cần update thủ công
    } catch (error, stackTrace) {
      debugPrint('[Feed] toggleLike failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      final List<FeedItem> reverted = List<FeedItem>.from(_feedItems);
      reverted[index] = original;
      _feedItems = reverted;
      notifyListeners();
      rethrow;
    }
  }

  void updateCommentCountLocally(String postId, int delta) {
    final int index = _feedItems.indexWhere((FeedItem item) => item.id == postId);
    if (index == -1) return;

    final FeedItem current = _feedItems[index];
    final List<FeedItem> nextItems = List<FeedItem>.from(_feedItems);
    nextItems[index] = current.copyWith(
      commentCount: (current.commentCount + delta).clamp(0, 999999),
    );
    _feedItems = nextItems;
    notifyListeners();
  }

  Future<List<FeedItem>> _fetchPosts({required int limit}) async {
    final List<Map<String, dynamic>> rows = await _supabase
        .from(_feedTable)
        .select(_selectQuery)
        .order('created_at', ascending: false)
        .limit(limit);

    debugPrint('[Feed] queried table=$_feedTable rows=${rows.length} limit=$limit');

    return rows
        .map((Map<String, dynamic> row) => FeedItem.fromJson(row))
        .toList(growable: false);
  }

  Future<List<FeedItem>> _hydrateLikes(List<FeedItem> items) async {
    final String userId = _currentUserId;
    if (items.isEmpty || userId.isEmpty) {
      return items;
    }

    try {
      final Set<String> likedIds = await _fetchLikedPostIds(
        userId: userId,
        postIds: items.map((FeedItem item) => item.id).toList(growable: false),
      );
      return items
          .map(
            (FeedItem item) => item.copyWith(
              likedByMe: likedIds.contains(item.id),
            ),
          )
          .toList(growable: false);
    } catch (error, stackTrace) {
      debugPrint('[Feed] _hydrateLikes failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return items;
    }
  }

  Future<Set<String>> _fetchLikedPostIds({
    required String userId,
    required List<String> postIds,
  }) async {
    if (!_isValidUserId(userId) || postIds.isEmpty) {
      return <String>{};
    }

    final List<Map<String, dynamic>> data = await _supabase
        .from('post_likes')
        .select('post_id')
        .eq('user_id', userId)
        .inFilter('post_id', postIds);

    return data
        .map((Map<String, dynamic> row) => row['post_id'] as String)
        .toSet();
  }

  void _setFeedItems(
    List<FeedItem> items, {
    required bool hasMore,
    required bool usingMockFallback,
    required String? error,
  }) {
    _feedItems = List<FeedItem>.unmodifiable(items);
    _hasMore = hasMore;
    _usingMockFallback = usingMockFallback;
    _error = error;
    _loadedForUserId = _currentUserId;
  }

  bool _sameFeed(List<FeedItem> left, List<FeedItem> right) {
    if (identical(left, right)) return true;
    if (left.length != right.length) return false;
    for (int index = 0; index < left.length; index++) {
      if (left[index].id != right[index].id ||
          left[index].likedByMe != right[index].likedByMe ||
          left[index].likeCount != right[index].likeCount ||
          left[index].commentCount != right[index].commentCount) {
        return false;
      }
    }
    return true;
  }

  List<FeedItem> _mockPosts() {
    final DateTime now = DateTime.now();
    return <FeedItem>[
      FeedItem(
        id: 'mock_1',
        userId: 'mock_user',
        authorName: 'tothang123',
        authorPhotoUrl: null,
        content: 'test 1234',
        feedImageUrl: 'https://picsum.photos/seed/pickleball_1/800/450',
        createdAt: now.subtract(const Duration(minutes: 3)),
        likeCount: 12,
        commentCount: 2,
        postType: 'mock',
      ),
      FeedItem(
        id: 'mock_2',
        userId: 'mock_user',
        authorName: 'tothang123',
        authorPhotoUrl: null,
        content: 'test 1234',
        feedImageUrl: 'https://picsum.photos/seed/pickleball_2/800/450',
        createdAt: now.subtract(const Duration(minutes: 18)),
        likeCount: 4,
        commentCount: 0,
        postType: 'mock',
      ),
      FeedItem(
        id: 'mock_3',
        userId: 'mock_user',
        authorName: 'tothang123',
        authorPhotoUrl: null,
        content: 'test 1234',
        feedImageUrl: 'https://picsum.photos/seed/pickleball_3/800/450',
        createdAt: now.subtract(const Duration(hours: 2)),
        likeCount: 31,
        commentCount: 8,
        postType: 'mock',
      ),
    ];
  }

  String _friendlyError(String raw) {
    final String message = raw.toLowerCase();
    if (message.contains('failed to fetch') || message.contains('network')) {
      return 'Unable to load posts. Showing cached mock feed.';
    }
    if (message.contains('permission') ||
        message.contains('policy') ||
        message.contains('row-level')) {
      return 'Feed access denied. Showing fallback content.';
    }
    return 'Feed unavailable. Showing fallback content.';
  }

  static const String _selectQuery = '''
    *,
    profiles (
      display_name,
      avatar_url
    )
  ''';
}
