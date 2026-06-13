class AppStrings {
  static const full = 'Đã đầy';
  static const inProgress = 'Đang diễn ra';
  static const pendingConfirmation = 'Chờ xác nhận';
  static const disputed = 'Đang tranh chấp';
  static const alreadyInOtherMatch = 'Bạn đang ở trận khác';
  static const alreadyJoined = 'Bạn đã tham gia';
  static const invalidSkillLevel = 'Không phù hợp trình độ';
  static const open = 'Đang mở';
  static const completed = 'Đã kết thúc';
  static const cancelled = 'Đã hủy';

  static const mainStatus = 'Đã giữ chỗ';
  static const waitlistStatus = 'Danh sách chờ';
  static const pendingPaymentStatus = 'Chờ thanh toán';
  static const confirmedStatus = 'Đã xác nhận';

  static const join = 'Tham gia';
  static const leave = 'Rời trận';
  static const cancel = 'Hủy';
  static const confirm = 'Xác nhận';
  static const reject = 'Từ chối';
  static const startMatch = 'Bắt đầu trận';
  static const submitPayment = 'Đã chuyển khoản';
  static const refresh = 'Làm mới';
  static const viewResults = 'Xem kết quả';
  static const chat = 'Chat';
  static const invite = 'Mời';
  static const reportScore = 'Báo cáo tỉ số';
  static const edit = 'Sửa';
  static const delete = 'Xóa';

  static const slotUpdated = 'Bạn đã được lên slot!';
  static const movedToMain =
      'Bạn đã được chuyển lên slot chính trong trận đấu.';
  static const joinSuccess = 'Tham gia thành công!';
  static const joinWaitlistSuccess = 'Đã tham gia danh sách chờ.';
  static const leaveSuccess = 'Đã rời trận đấu.';
  static const matchNotFound = 'Trận đấu không tồn tại.';
  static const matchFull = 'Trận đấu đã đầy.';
  static const matchTimeConflict =
      'Khung giờ này đã được đặt hoặc có phòng khác sử dụng.';
  static const rolePlayerOnly =
      'Chỉ người chơi mới có thể thực hiện thao tác này.';

  static const matchLobby = 'Phòng trận đấu';
  static const matchDetails = 'Chi tiết trận đấu';
  static const myMatches = 'Trận đấu của tôi';
  static const findMatches = 'Tìm trận đấu';

  static const friendly = 'Giao lưu';
  static const competitive = 'Thi đấu';
  static const openSkill = 'Mọi trình độ';

  static const nearYou = 'Gần bạn';
  static const veryNear = 'Rất gần';

  static const court = 'Sân';
  static const pricePerHour = 'Giá/giờ';
  static const units = 'Số sân';
  static const active = 'Đang hoạt động';
  static const configure = 'Cấu hình';

  static String courtName(String name) => 'Sân $name';
  static String playerCount(int current, int max) => '$current/$max người';
  static String waitlistCount(int count) => '+$count chờ';
  static String priceCr(dynamic price) => '$price ₫';
}
