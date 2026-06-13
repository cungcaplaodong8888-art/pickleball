# Hệ thống Quản lý Sân Pickleball — Status Report

_Cập nhật: 2026-03-30_

## Giao diện Owner

- Đã đồng bộ font **Be Vietnam Pro**, fix lỗi **encoding tiếng Việt**.
- Đã có nút **Đăng xuất** bảo mật tại **AppBar** (có xác nhận).
- Màn hình **Nhân sự** đã tích hợp gọi **Edge Function** để: **Tạm dừng**, **Xóa**, và **Phân quyền Realtime**.
- Đã có màn hình **Báo cáo doanh thu nhân viên** với phong cách **Retro Indochina**.

## Giao diện Staff

- Đã áp dụng **RBAC (Role-Based Access Control)**:
  - Ẩn/hiện Tab dựa trên quyền từ bảng `staff_permissions`.
  - Khóa nút bấm theo quyền (ví dụ: **Check-in**, **Bán hàng**).

## Backend (Supabase)

- Edge Function: `manage-staff-action` đã deploy thành công, hỗ trợ **CORS** cho Web.
- Database: đã có hàm SQL `has_permission` để bảo mật tầng sâu (RLS).

## Pending / Next steps

- (Chưa ghi) — bổ sung checklist khi chốt scope sprint/release.

## Notes

- Khi cập nhật status, giữ format bullet ngắn gọn, ghi rõ tên màn hình / bảng / function để dễ truy vết.

