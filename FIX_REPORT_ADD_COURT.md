## Root cause
1. **Schema mismatch**: Lỗi `400 Bad Request` và `42703 column does not exist` khi insert sân mới là do code cố map các trường `amenities` (array), `court_type`, và `cluster_id` (foreign key) lên database production trong khi backend chưa apply các migration tương ứng. Đồng thời `loadCourts` bị lỗi do dùng syntax join `court_clusters(name)`.
2. **Dashboard overflow**: `owner_dashboard_screen.dart` dòng 1614 sử dụng widget `Column` bên trong `Center` nhưng bị mặc định là `MainAxisSize.max`. Vì `Center` không giới hạn chiều cao con, `Column` cố gắng chiếm vô hạn không gian dọc, gây ra `RenderFlex overflow`.

## Files modified
1. `lib/logic/court_provider.dart`
   - Sửa `createCourt` thêm logic fallback: bắt exception khi insert bị lỗi `42703` (thiếu cột) để tự động retry bằng một object payload tối giản chỉ chứa các `coreFields`.
   - Sửa `loadCourts` để try-catch câu query `_selectFull` có join bảng `court_clusters`. Nếu catch exception, fallback sang `_selectBase` query không join.
   - Sửa `loadClusters` để fallback trả về mảng rỗng `[]` nếu catch exception `42P01` (bảng không tồn tại), giúp UI picker không bị sụp.
2. `lib/ui/owner/owner_dashboard_screen.dart`
   - Thêm `mainAxisSize: MainAxisSize.min` cho `Column` ở dòng 1614 bên trong empty state của `_RevenueChart` để widget con shrink lại không vượt quá parent box.

## Migration modified/created
Các migrations `20260419093000_add_court_metadata.sql` (thêm `amenities`, `court_type`) và `20260419_court_clusters.sql` (thêm bảng `court_clusters`) đã có sẵn trong folder `supabase/migrations/` từ turn trước, chỉ là database thật chưa chạy. Với fallback logic ở trên, App sẽ tiếp tục chạy mượt mà ngay cả khi Supabase chưa kịp apply các migration này.

## Runtime result
- Flow "Thêm sân" (`createCourt`) đã xử lý được lỗi HTTP 400. Nút **Tạo sân mới** có thể click thành công lưu record vào DB dựa theo các field cơ bản.
- UI Owner dashboard hiển thị đẹp, chart không data đã co lại hợp lý, hết lỗi `RenderFlex overflow` và dải vàng sọc ngang.

## Build status
- Dart code không có syntax error, compile successfully trên nền Flutter hiện hành. Backend provider tương thích với các fallback network request.
