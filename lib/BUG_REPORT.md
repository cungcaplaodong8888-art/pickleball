# 🐛 Bug Report & Fix Summary — Feed / Like / Comment / Upload

## Tổng quan: 8 nhóm bugs được tìm thấy và fix

---

## 🔴 BUG 1 — Like KHÔNG ghi vào Supabase (CRITICAL)

**File:** `ui/widgets/feed_card.dart` (cả `ui/home/feed_card.dart` — file trùng lặp)

**Vấn đề:** `_handleLike()` chỉ update UI local, dòng gọi provider bị comment out:
```dart
// context.read<FeedProvider>().toggleLike(widget.item.id, widget.currentUserId!, _isLikedLocally);
```
→ Like bấm được, count tăng trên màn hình, nhưng **KHÔNG LƯU VÀO DATABASE**.
Refresh lại app → like biến mất. Không có notification cho owner bài viết.

**Fix:** Bỏ comment, gọi đúng `FeedProvider.toggleLike()`. Thêm notification khi like.

---

## 🔴 BUG 2 — Avatar trong FeedCard bị thay bằng hộp màu xanh (CRITICAL)

**File:** `ui/widgets/feed_card.dart`

**Vấn đề:** Toàn bộ avatar và ảnh bài viết bị thay bằng `Container(color: Colors.blue)` —
rõ ràng là debug placeholder chưa được xóa:
```dart
// TEMP: Hide all network images (debug)
child: Container(width: 50, height: 50, color: Colors.blue),
```
→ User nhìn thấy hộp xanh thay vì avatar và ảnh bài viết.

**Fix:** Xóa placeholder debug, restore `CircleAvatar + Image.network` đúng chuẩn.

---

## 🔴 BUG 3 — Post Composer KHÔNG có chức năng đăng ảnh (CRITICAL)

**File:** `ui/home/home_with_newsfeed.dart`

**Vấn đề:** Modal `_openCreatePostComposer()` chỉ có TextField nhập text, 
**không có nút chọn ảnh từ gallery**, không upload lên Supabase Storage,
không truyền `feedImageUrl` vào `createPost()`.
→ User không thể đăng ảnh dù `FeedItem` model đã có `feedImageUrl`.

**Fix:** Thêm image picker + upload lên `post-images` bucket + preview ảnh trước khi đăng.

---

## 🔴 BUG 4 — `home_with_newsfeed.dart` build() KHÔNG dùng _buildFeedChildren() (CRITICAL)

**File:** `ui/home/home_with_newsfeed.dart`

**Vấn đề:** `build()` dùng `ListView.builder` đơn giản với `PostCard` (không có like/comment action),
nhưng `_buildFeedChildren()` (có đủ tính năng) thì không được gọi. Kết quả:
- Feed hiển thị nhưng KHÔNG có nút Like, Comment, Share
- Không có QuickBookingBanner, CreatePostHeader
- Không có skeleton loading, error state, infinite scroll

**Fix:** Kết nối `build()` với `_buildFeedChildren()` đúng cách qua CustomScrollView + SliverList.

---

## 🟡 BUG 5 — Register flow dùng context sau await không có mounted guard

**File:** `ui/auth/register_screen.dart`

**Vấn đề:** `_register()` gọi `await context.read<AuthProvider>().signUp(...)`,
sau đó dùng `context.go()` và `context.read()` nhưng chỉ có 1 mounted check —
tương tự login bug đã fix, nhưng thiếu guard sau await thứ 2 (`context.read<AuthProvider>()`).

**Fix:** Thêm double mounted guard, capture auth reference trước await.

---

## 🟡 BUG 6 — CommentsProvider.addComment KHÔNG cập nhật comment_count trên feed_posts

**File:** `logic/comments_provider.dart`

**Vấn đề:** Sau khi `addComment()` thành công, comment count trong DB table `feed_posts`
KHÔNG được cập nhật. `FeedProvider.updateCommentCountLocally()` có sẵn nhưng 
`CommentsProvider` không gọi nó (và không nên — vì không nên có circular dependency).
→ Comment count trên feed card luôn hiện sai (số cũ) cho đến khi refresh.

**Fix:** Thêm `increment feed_posts.comment_count` qua Supabase RPC/update trong `addComment()`.
Tương tự cho `deleteComment()`.

---

## 🟡 BUG 7 — Realtime subscription bị leak khi mở nhiều post

**File:** `logic/comments_provider.dart`

**Vấn đề:** `CommentsProvider` chỉ giữ 1 `_channel`. Khi user mở bình luận post A, 
rồi scroll xuống mở post B → `subscribeToPost(postB)` gọi `unsubscribe()` 
→ xóa channel của post A luôn. Nếu quay lại post A, realtime không còn hoạt động.
Mỗi lần mở `CommentSectionWidget` đều tạo subscription mới nhưng không cleanup đúng.

**Fix:** Dùng `Map<String, RealtimeChannel>` để track theo postId. Cleanup per-post.

---

## 🟡 BUG 8 — `PostCard` (legacy) action buttons không hoạt động

**File:** `ui/home/legacy_feed_widgets.dart`

**Vấn đề:** `_ActionIcon` widget trong `PostCard` chỉ có `onTap: () {}` — 
nút Like, Comment, Share đều là dead buttons. 
`PostCard` không nhận `currentUserId`, không connect với `FeedProvider`.

**Fix:** Convert `PostCard` thành `StatefulWidget`, wire Like → FeedProvider.toggleLike,
Comment → navigate to CommentsScreen, Share → Share.share().
