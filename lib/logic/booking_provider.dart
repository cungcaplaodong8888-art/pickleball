import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BookingProvider extends ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;

  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get successMessage => _successMessage;

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void clearSuccess() {
    _successMessage = null;
    notifyListeners();
  }

  Future<void> createBooking(String courtId, dynamic timeSlot) async {
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      // TODO: gọi Supabase khi có bảng bookings
      debugPrint('[Booking] createBooking → courtId: $courtId');
      _successMessage = 'Đặt sân thành công!';
    } catch (e) {
      _errorMessage = _handleSupabaseError(e, 'đặt sân');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> cancelBooking(String bookingId) async {
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      debugPrint('[Booking] cancelBooking → id: $bookingId');
      // TODO: gọi Supabase khi có bảng bookings
      _successMessage = 'Đã huỷ đặt sân thành công.';
    } catch (e) {
      _errorMessage = _handleSupabaseError(e, 'huỷ đặt sân');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  String _handleSupabaseError(dynamic error, String action) {
    debugPrint('[Booking Error] $action: $error');
    if (error is PostgrestException) {
      switch (error.code) {
        case '23505': return 'Khung giờ này đã được đặt trước.';
        case '42P01': return 'Lỗi hệ thống: Không tìm thấy bảng dữ liệu.';
        case 'PGRST116': return 'Không tìm thấy thông tin đặt sân.';
        case '42703': return 'Lỗi cấu trúc: Cột dữ liệu không tồn tại trong DB.';
        case '23503': return 'Không thể thực hiện do dữ liệu liên quan đang được sử dụng.';
        default: return 'Lỗi từ hệ thống (${error.code}): ${error.message}';
      }
    }
    return 'Lỗi không xác định khi $action. Vui lòng kiểm tra kết nối.';
  }
}
