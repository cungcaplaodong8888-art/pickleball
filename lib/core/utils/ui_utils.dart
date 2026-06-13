String sanitizeText(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';

  final trimmed = raw.trim();
  final text = trimmed.toLowerCase();

  if (text.contains('_target') ||
      text.contains('_fallback') ||
      text.contains('_seed') ||
      text.contains('_guard') ||
      text.contains('active_') ||
      text.contains('join_') ||
      text.contains('leave_') ||
      text.contains('court image fallback') ||
      text.contains('unnamed match')) {
    return 'Kèo giao lưu';
  }

  if (text.startsWith('match at')) {
    return trimmed.replaceFirst(
      RegExp(r'Match at', caseSensitive: false),
      'Trận tại',
    );
  }

  return _directLocalization(text) ?? trimmed;
}

String sanitizeMatchTitle(String? title, {String? courtName, String? fallbackId}) {
  final safeTitle = sanitizeText(title);
  if (safeTitle.isNotEmpty) return safeTitle;

  final safeCourt = sanitizeText(courtName);
  if (safeCourt.isNotEmpty) return 'Trận tại $safeCourt';

  if (fallbackId != null && fallbackId.isNotEmpty) {
    final shortId = fallbackId.length > 6 ? fallbackId.substring(0, 6) : fallbackId;
    return 'Kèo giao lưu #$shortId';
  }

  return 'Kèo giao lưu';
}

String localizeMatchStatus(String? status) {
  switch ((status ?? '').trim().toLowerCase()) {
    case 'open':
      return 'Đang mở';
    case 'full':
      return 'Đã đầy';
    case 'completed':
      return 'Đã kết thúc';
    case 'in progress':
    case 'in_progress':
      return 'Đang diễn ra';
    case 'cancelled':
      return 'Đã hủy';
    case 'pending payment':
    case 'pending_payment':
      return 'Chờ thanh toán';
    case 'confirmed':
      return 'Đã xác nhận';
    case 'waitlist':
      return 'Danh sách chờ';
    case 'main':
      return 'Đã giữ chỗ';
    case 'pending_confirmation':
      return 'Chờ xác nhận';
    case 'disputed':
      return 'Đang tranh chấp';
    default:
      return sanitizeText(status);
  }
}

String localizeMatchType(String? matchType) {
  switch ((matchType ?? '').trim().toLowerCase()) {
    case 'friendly':
      return 'Giao lưu';
    case 'competitive':
      return 'Thi đấu';
    default:
      final sanitized = sanitizeText(matchType);
      return sanitized.isEmpty ? 'Giao lưu' : sanitized;
  }
}

String localizeSkillLevel(String? skillLevel) {
  final sanitized = sanitizeText(skillLevel);
  return sanitized.isEmpty || sanitized.toLowerCase() == 'open'
      ? 'Mọi trình độ'
      : sanitized;
}

String localizeSocialSlotStatus(String? status) {
  switch ((status ?? '').trim().toLowerCase()) {
    case 'pending_payment':
      return 'Chờ thanh toán';
    case 'confirmed':
      return 'Đã xác nhận';
    case 'main':
      return 'Đã giữ chỗ';
    case 'waitlist':
      return 'Danh sách chờ';
    default:
      return 'Đã giữ chỗ';
  }
}

String formatPeopleJoined(int count) {
  if (count <= 0) return 'Chưa có người tham gia';
  if (count == 1) return '1 người đã tham gia';
  return '$count người đã tham gia';
}

String formatCapacityLabel(int current, int capacity, {String unit = 'chỗ'}) {
  return '$current/$capacity $unit';
}

String formatCurrency(dynamic amount) {
  if (amount == null) return '0 ₫';
  final val = amount is num ? amount : double.tryParse(amount.toString()) ?? 0;
  return '${val.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => "${m[1]}.")} ₫';
}

String? _directLocalization(String text) {
  switch (text) {
    case 'friendly':
      return 'Giao lưu';
    case 'competitive':
      return 'Thi đấu';
    case 'open':
      return 'Đang mở';
    case 'full':
      return 'Đã đầy';
    case 'completed':
      return 'Đã kết thúc';
    case 'in progress':
    case 'in_progress':
      return 'Đang diễn ra';
    case 'cancelled':
      return 'Đã hủy';
    case 'pending payment':
    case 'pending_payment':
      return 'Chờ thanh toán';
    case 'confirmed':
      return 'Đã xác nhận';
    case 'waitlist':
      return 'Danh sách chờ';
    case 'main':
      return 'Đã giữ chỗ';
    default:
      return null;
  }
}
String formatRelativeTime(DateTime? dt) {
  if (dt == null) return '';
  final now = DateTime.now();
  final diff = now.difference(dt);

  if (diff.inSeconds < 60) return 'Vừa xong';
  if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
  if (diff.inHours < 24) return '${diff.inHours} giờ trước';
  if (diff.inDays < 7) return '${diff.inDays} ngày trước';

  return '${dt.day}/${dt.month}/${dt.year}';
}
