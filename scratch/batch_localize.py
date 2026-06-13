import os
import re

replacements = {
    # Statuses
    r"'OPEN'": "'ĐANG MỞ'",
    r"'FULL'": "'ĐÃ ĐẦY'",
    r"'IN_PROGRESS'": "'ĐANG ĐẤU'",
    r"'PENDING'": "'CHỜ CHỐT'",
    r"'DISPUTED'": "'TRANH CHẤP'",
    r"'COMPLETED'": "'ĐÃ XONG'",
    r"'CANCELLED'": "'ĐÃ HỦY'",
    r"'Da day'": "'Đã đầy'",
    r"'Dang dien ra'": "'Đang diễn ra'",
    r"'Cho xac nhan'": "'Chờ xác nhận'",
    r"'Dang tranh chap'": "'Đang tranh chấp'",
    r"'Dang o tran khac'": "'Bạn đang ở trận khác'",
    r"'Da tham gia'": "'Bạn đã tham gia'",
    r"'Sai trinh do'": "'Không phù hợp trình độ'",
    r"'Da huy'": "'Đã hủy'",
    r"'Da ket thuc'": "'Đã kết thúc'",
    r"'Khong kha dung'": "'Không khả dụng'",

    # Buttons & Actions
    r"Text\('Join'\)": "Text('Tham gia')",
    r"Text\('JOIN'\)": "Text('THAM GIA')",
    r"Text\('Leave'\)": "Text('Rời trận')",
    r"Text\('Roi'\)": "Text('Rời')",
    r"Text\('Confirm'\)": "Text('Xác nhận')",
    r"Text\('Reject'\)": "Text('Từ chối')",
    r"Text\('Cancel'\)": "Text('Hủy')",
    r"Text\('Huy'\)": "Text('Hủy')",
    r"Text\('Delete'\)": "Text('Xóa')",
    r"Text\('Xac nhan'\)": "Text('Xác nhận')",
    r"Text\('Unfriend'\)": "Text('Hủy kết bạn')",
    r"Text\('Add'\)": "Text('Thêm')",
    r"Text\('Skip'\)": "Text('Bỏ qua')",
    r"Text\('Update'\)": "Text('Cập nhật')",
    r"Text\('Upload'\)": "Text('Tải lên')",
    r"Text\('Edit Profile'\)": "Text('Sửa hồ sơ')",
    r"Text\('Create Match'\)": "Text('Tạo trận')",
    r"Text\('CREATE MATCH'\)": "Text('TẠO TRẬN')",
    r"Text\('Start typing to search'\)": "Text('Nhập để tìm kiếm')",

    # Messages & Alerts
    r"'No data available'": "'Không có dữ liệu'",
    r"'No messages yet.'": "'Chưa có tin nhắn nào.'",
    r"'Messages'": "'Tin nhắn'",
    r"'New Message'": "'Tin nhắn mới'",
    r"'Network error. Please try again.'": "'Lỗi kết nối. Vui lòng thử lại.'",
    r"'Could not open Maps.'": "'Không thể mở Bản đồ.'",
    r"'Sign in to create a match.'": "'Đăng nhập để tạo trận đấu.'",
    r"'Achievement Unlocked!'": "'Đã mở khóa thành tựu!'",
    r"'wins'": "'trận thắng'",
    
    # Dashboards
    r"Text\('Staff Dashboard'\)": "Text('Bảng điều khiển nhân viên')",
    r"Text\('Revenue Dashboard'\)": "Text('Bảng điều khiển doanh thu')",
    r"Text\('Giao dịch gần đây'\)": "Text('Giao dịch gần đây')",
    
    # Non-accented cleanup
    r"Text\('Da roi tran.'\)": "Text('Đã rời trận.')",
    r"Text\('Khong the roi tran.'\)": "Text('Không thể rời trận.')",
    r"Text\('Da tham gia tran thanh cong.'\)": "Text('Đã tham gia trận thành công.')",
    r"Text\('Khong the tham gia tran.'\)": "Text('Không thể tham gia trận.')",
}

def process_file(file_path):
    with open(file_path, 'r', encoding='utf-8') as f:
        content = f.read()
    
    new_content = content
    for pattern, replacement in replacements.items():
        new_content = re.sub(pattern, replacement, new_content)
    
    if new_content != content:
        with open(file_path, 'w', encoding='utf-8') as f:
            f.write(new_content)
        return True
    return False

def main():
    lib_dir = 'lib'
    modified_files = []
    for root, dirs, files in os.walk(lib_dir):
        for file in files:
            if file.endswith('.dart'):
                file_path = os.path.join(root, file)
                if process_file(file_path):
                    modified_files.append(file_path)
    
    print(f"Modified {len(modified_files)} files.")
    for f in modified_files:
        print(f" - {f}")

if __name__ == '__main__':
    main()
