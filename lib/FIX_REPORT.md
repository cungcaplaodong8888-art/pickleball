# Pickleball App - Fix Report

## ✅ Files đã fix (thay thế vào project của bạn)

### 1. Compile errors → ĐÃ FIX trong lib.zip của bạn
- `home_screen_updated.dart` - lỗi `missing_identifier` tại line 308 ✅
- `notifications_screen.dart` - lỗi `expected_token` tại line 174 ✅

### 2. Deprecated API (withOpacity → withValues)
| File | Số chỗ fix |
|------|-----------|
| `tier_badge.dart` | 1 |
| `leaderboard_screen.dart` (social/) | 6 |
| `friends_screen.dart` | 6 |
| `find_friends_screen.dart` | 5 |

### 3. Broken override annotations
**`messages_inbox_screen.dart`**
- Xóa `@override` sai trên `_timeLabel()` trong `_MessagesInboxScreenState`
- Thêm `@override` đúng trên `build()` trong `_MessagesInboxScreenState`  
- Xóa `@override` sai trên `_timeLabel()` trong `_NewChatSheet`
- Thêm `@override` đúng trên `build()` trong `_NewChatSheet`

### 4. BuildContext async gap
**`notifications_screen.dart`**
- Thêm `if (!context.mounted) return;` trước `_confirmClearAll(context, ...)` sau await

### 5. Deprecated Color.value usage
**`onboarding_screen.dart`**
- Thay `Color(gradient[0].value)` → `gradient[0]` (3 chỗ)
- gradient đã là `List<Color>`, không cần wrap lại

### 6. Unused imports đã xóa
**`court_detail_screen.dart`**: 3 imports
**`settings_screen.dart`**: 1 import (go_router)
**`onboarding_screen.dart`**: 1 import (modern_theme)

### 7. FriendsScreen search fix (bonus!)
**`friends_screen.dart`**
- Ô search phía trên KHÔNG hoạt động → đã fix: wire `_searchController` vào `_FriendsList`
- Thêm filter theo tên
- Thêm nút clear (X) khi có text
- Empty state message thay đổi theo context (search vs chưa có bạn)

---

## 🔧 Fix Gradle Build (byte-buddy incompatible)

### Lỗi:
```
Unsupported class file major version 68 (Java 24)
```

### Cách fix:
**Bước 1**: Thay file `android/gradle/wrapper/gradle-wrapper.properties`:
```
distributionUrl=https\://services.gradle.org/distributions/gradle-8.10.2-bin.zip
```
→ File đã có trong output: `gradle-wrapper.properties`

**Bước 2**: Thay file `android/gradle.properties`:
```
org.gradle.jvmargs=-Xmx4G -XX:MaxMetaspaceSize=2G
android.useAndroidX=true
android.enableJetifier=false
```
→ File đã có trong output: `gradle.properties`

> **Lý do**: Jetifier cố gắng transform byte-buddy-1.17.5.jar (compiled với Java 24)
> nhưng version Gradle cũ không hỗ trợ. Nâng Gradle lên 8.10.2 + tắt Jetifier
> (không cần thiết khi dùng AndroidX hoàn toàn) là giải pháp sạch nhất.

---

## 📋 Còn lại (warnings - không block build)
- ~15 `use_build_context_synchronously` warnings trong owner/, matches/ screens
- Các `unused_element` (private classes chưa dùng đến)
- `curly_braces_in_flow_control_structures` informational hints

Những cái này không block build hay runtime, có thể clean dần.

---

## ✅ TODO.md — FriendsScreen Chat: DONE

**`friends_screen.dart`** — `_FriendTile` đã được implement đầy đủ:

### Thay đổi:
- Chuyển `_FriendTile` từ `StatelessWidget` → `StatefulWidget`
- Thêm `_messageController` với `initState`/`dispose` đúng chuẩn
- Thêm state: `_showQuickReply`, `_isSending`

### UX mới:
- Nút 💬 (chat bubble) → toggle panel quick-reply ngay trong tile
- Nút ↗ (open_in_new) → mở full ChatScreen  
- Panel quick-reply dùng `AnimatedSize` — expand/collapse mượt mà
- Gõ xong nhấn Enter hoặc nút Send → gọi `MessagesProvider.sendMessage()`
- Nút Send fade khi chưa có text, hiện `CircularProgressIndicator` khi đang gửi
- Sau gửi thành công: clear text, đóng panel, hiện SnackBar xác nhận
- Nếu lỗi: hiện SnackBar báo lỗi, giữ nguyên text để user thử lại
- Avatar/tên bạn bè tap → mở full ChatScreen

### Checklist TODO.md:
- [x] 1. initState/dispose cho _messageController
- [x] 2. TextField dùng _messageController
- [x] 3. IconButton onPressed: lấy text, gửi, clear
- [x] 4. onSubmitted: logic giống onPressed
- [x] 5. Không bị overflow (dùng AnimatedSize + Column thay vì Row)
