import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/push_notification_service.dart';
import 'notification_provider.dart';

class BookingModel {
  final String id;
  final String courtId;
  final String userId;
  final DateTime bookingDate;
  final String startTime;
  final String endTime;
  final int durationMinutes;
  final double totalPrice;
  final String status;
  final String? courtName;
  final DateTime createdAt;

  BookingModel({
    required this.id,
    required this.courtId,
    required this.userId,
    required this.bookingDate,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
    required this.totalPrice,
    required this.status,
    this.courtName,
    required this.createdAt,
  });

  factory BookingModel.fromJson(Map<String, dynamic> j) {
    final court = j['courts'] as Map<String, dynamic>?;
    final bookingTime =
        DateTime.tryParse(j['booking_time'] ?? '') ?? DateTime.now();
    final durationMinutes = (j['duration_minutes'] as num?)?.toInt() ?? 60;
    final resolvedEndTime = DateTime.tryParse(j['end_time'] ?? '') ??
        bookingTime.add(Duration(minutes: durationMinutes));
    return BookingModel(
      id: j['id']?.toString() ?? '',
      courtId: j['court_id']?.toString() ?? '',
      userId: j['user_id']?.toString() ?? j['owner_id']?.toString() ?? '',
      bookingDate: bookingTime,
      startTime: '${bookingTime.hour.toString().padLeft(2, '0')}:00',
      endTime:
          '${resolvedEndTime.hour.toString().padLeft(2, '0')}:${resolvedEndTime.minute.toString().padLeft(2, '0')}',
      durationMinutes: durationMinutes,
      totalPrice: (j['price'] as num?)?.toDouble() ?? 0,
      status: j['status'] as String? ?? 'pending',
      courtName: court?['name'] as String? ?? j['court_name'] as String?,
      createdAt: bookingTime,
    );
  }
}

class BookingProvider extends ChangeNotifier {
  final SupabaseClient _supabase = Supabase.instance.client;
  static const int _maxSupportedDurationMinutes = 180;

  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;
  List<BookingModel> _myBookings = [];

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String? get successMessage => _successMessage;
  List<BookingModel> get myBookings => _myBookings;

  void clearMessages() {
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
  }

  void clearError() { _errorMessage = null; notifyListeners(); }
  void clearSuccess() { _successMessage = null; notifyListeners(); }

  bool _overlaps(
    DateTime existingStart,
    DateTime existingEnd,
    DateTime newStart,
    DateTime newEnd,
  ) {
    return existingStart.isBefore(newEnd) && existingEnd.isAfter(newStart);
  }

  Future<List<DateTimeRange>> _getBusyIntervals(
      String courtId, DateTime date) async {
    final dayStart = DateTime(date.year, date.month, date.day);
    final windowStart =
        dayStart.subtract(const Duration(minutes: _maxSupportedDurationMinutes));
    final windowEnd =
        dayStart.add(const Duration(days: 1, minutes: _maxSupportedDurationMinutes));

    final bookingRows = await _supabase
        .from('bookings')
        .select('booking_time, end_time, duration_minutes')
        .eq('court_id', courtId)
        .lt('booking_time', windowEnd.toIso8601String())
        .gte('booking_time', windowStart.toIso8601String())
        .inFilter('status', ['pending', 'confirmed']);

    final matchRows = await _supabase
        .from('matches')
        .select('match_time, metadata, status')
        .eq('court_id', courtId)
        .lt('match_time', windowEnd.toIso8601String())
        .gte('match_time', windowStart.toIso8601String())
        .inFilter('status', [
      'open',
      'full',
      'in_progress',
      'pending_confirmation',
    ]);

    final intervals = <DateTimeRange>[];

    for (final row in bookingRows as List) {
      final booking = Map<String, dynamic>.from(row as Map);
      final start = DateTime.tryParse(booking['booking_time'] as String? ?? '');
      if (start == null) continue;
      final durationMinutes =
          (booking['duration_minutes'] as num?)?.toInt() ?? 60;
      final end = DateTime.tryParse(booking['end_time'] as String? ?? '') ??
          start.add(Duration(minutes: durationMinutes));
      intervals.add(DateTimeRange(start: start, end: end));
    }

    for (final row in matchRows as List) {
      final match = Map<String, dynamic>.from(row as Map);
      final start = DateTime.tryParse(match['match_time'] as String? ?? '');
      if (start == null) continue;
      final metadata =
          Map<String, dynamic>.from((match['metadata'] as Map?) ?? const {});
      final durationMinutes =
          (metadata['duration_minutes'] as num?)?.toInt() ?? 60;
      intervals.add(
        DateTimeRange(
          start: start,
          end: start.add(Duration(minutes: durationMinutes)),
        ),
      );
    }

    return intervals;
  }

  Future<bool> _hasCourtTimeConflict(
    String courtId,
    DateTime newStart,
    DateTime newEnd,
  ) async {
    final busyIntervals = await _getBusyIntervals(courtId, newStart);
    return busyIntervals.any(
      (range) => _overlaps(range.start, range.end, newStart, newEnd),
    );
  }

  Future<void> loadMyBookings(String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      final data = await _supabase
          .from('bookings')
          .select('*, courts(name)')
          .eq('user_id', userId)
          .order('booking_time', ascending: false)
          .limit(30);
      
      final parsed = <BookingModel>[];
      for (var j in (data as List)) {
        try {
          parsed.add(BookingModel.fromJson(j));
        } catch (je) {
          debugPrint('[Booking] PARSE ERROR: $je. JSON: $j');
        }
      }
      _myBookings = parsed;
    } catch (e) {
      debugPrint('[Booking] loadMyBookings: $e');
      _errorMessage = 'Có lỗi khi hiển thị giao diện: Không thể tải lịch đặt sân.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<String>> getBookedSlots(
    String courtId,
    DateTime date, {
    int durationMinutes = 60,
  }) async {
    try {
      final busyIntervals = await _getBusyIntervals(courtId, date);
      final blockedSlots = <String>[];
      for (int hour = 6; hour < 22; hour++) {
        final slotStart = DateTime(date.year, date.month, date.day, hour);
        final slotEnd = slotStart.add(Duration(minutes: durationMinutes));
        final overlaps = busyIntervals.any(
          (range) => _overlaps(range.start, range.end, slotStart, slotEnd),
        );
        if (overlaps) {
          blockedSlots.add('${hour.toString().padLeft(2, '0')}:00');
        }
      }
      return blockedSlots;
    } catch (e) {
      debugPrint('[Booking] getBookedSlots: $e');
      return [];
    }
  }

  Future<bool> createBooking({
    required String courtId,
    required String userId,
    required DateTime bookingDate,
    required String startTime,
    required String endTime,
    required int durationMinutes,
    required double totalPrice,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _successMessage = null;
    notifyListeners();
    try {
      final startParts = startTime.split(':');
      final endParts = endTime.split(':');
      final bookingTime = DateTime(
        bookingDate.year,
        bookingDate.month,
        bookingDate.day,
        int.parse(startParts[0]),
        startParts.length > 1 ? int.parse(startParts[1]) : 0,
      );
      final resolvedEndTime = DateTime(
        bookingDate.year,
        bookingDate.month,
        bookingDate.day,
        int.parse(endParts[0]),
        endParts.length > 1 ? int.parse(endParts[1]) : 0,
      );
      final hasConflict =
          await _hasCourtTimeConflict(courtId, bookingTime, resolvedEndTime);
      if (hasConflict) {
        _errorMessage = 'Khung giờ này đã được đặt hoặc có room đang sử dụng.';
        return false;
      }
      await _supabase.from('bookings').insert({
        'court_id': courtId,
        'user_id': userId,
        'booking_time': bookingTime.toIso8601String(),
        'duration_minutes': durationMinutes,
        'end_time': resolvedEndTime.toIso8601String(),
        'price': totalPrice,
        'status': 'pending',
      });
      await _notifyOwnerBookingCreated(
        courtId: courtId,
        playerUserId: userId,
        bookingTime: bookingTime,
        durationMinutes: durationMinutes,
      );
      _successMessage = '✅ Đặt sân thành công!';
      
      // 🎾 Schedule local reminder 30 mins before match
      try {
        await PushNotificationService.scheduleCourtReminder(bookingTime, 'Sân của bạn');
      } catch (e) {
        debugPrint('[Booking] Schedule reminder failed: $e');
      }

      await loadMyBookings(userId);
      return true;
    } catch (e) {
      _errorMessage = _handleError(e);
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> cancelBooking(String bookingId, String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      await _supabase
          .from('bookings')
          .update({'status': 'cancelled'})
          .eq('id', bookingId)
          .eq('user_id', userId);
      _myBookings = _myBookings.map((b) => b.id == bookingId
          ? BookingModel(
              id: b.id, courtId: b.courtId, userId: b.userId,
              bookingDate: b.bookingDate, startTime: b.startTime,
              endTime: b.endTime, durationMinutes: b.durationMinutes,
              totalPrice: b.totalPrice,
              status: 'cancelled', courtName: b.courtName,
              createdAt: b.createdAt)
          : b).toList();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('[Booking] cancel: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _notifyOwnerBookingCreated({
    required String courtId,
    required String playerUserId,
    required DateTime bookingTime,
    required int durationMinutes,
  }) async {
    try {
      final court = await _supabase
          .from('courts')
          .select('owner_id, name')
          .eq('id', courtId)
          .maybeSingle();
      final ownerId = court?['owner_id'] as String?;
      if (ownerId == null || ownerId == playerUserId) return;

      final player = await _supabase
          .from('profiles')
          .select('display_name')
          .eq('id', playerUserId)
          .maybeSingle();
      final playerName =
          player?['display_name'] as String? ?? 'Nguoi choi';
      final courtName = court?['name'] as String? ?? 'San';
      final endTime = bookingTime.add(Duration(minutes: durationMinutes));

      await NotificationProvider.addNotification(
        userId: ownerId,
        type: 'booking',
        title: 'Booking moi',
        body:
            '$playerName dat $courtName tu ${bookingTime.hour.toString().padLeft(2, '0')}:${bookingTime.minute.toString().padLeft(2, '0')} den ${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}.',
        actorId: playerUserId,
        actorName: playerName,
        entityType: 'court',
        entityId: courtId,
      );
    } catch (e) {
      debugPrint('[Booking] notifyOwnerBookingCreated: $e');
    }
  }

  Future<bool> submitBookingPayment(String bookingId) async {
    try {
      await _supabase.rpc('rpc_update_booking_payment_status', params: {
        'p_booking_id': bookingId,
        'p_new_status': 'pending_payment',
        'p_notes': 'Player submitted'
      });
      
      final userId = _supabase.auth.currentUser?.id;
      if (userId != null) await loadMyBookings(userId);
      return true;
    } catch (e) {
      debugPrint('[Booking] submitBookingPayment: $e');
      return false;
    }
  }

  Future<bool> confirmBookingPayment(String bookingId) async {
    try {
      await _supabase.rpc('rpc_update_booking_payment_status', params: {
        'p_booking_id': bookingId,
        'p_new_status': 'confirmed',
        'p_notes': 'Owner confirmed'
      });
      return true;
    } catch (e) {
      debugPrint('[Booking] confirmBookingPayment: $e');
      return false;
    }
  }

  Future<bool> rejectBookingPayment(String bookingId) async {
    try {
      await _supabase.rpc('rpc_update_booking_payment_status', params: {
        'p_booking_id': bookingId,
        'p_new_status': 'payment_rejected',
        'p_notes': 'Owner rejected'
      });
      return true;
    } catch (e) {
      debugPrint('[Booking] rejectBookingPayment: $e');
      return false;
    }
  }

  String _handleError(dynamic e) {
    if (e is PostgrestException) {
      switch (e.code) {
        case '23505': return 'Khung giờ này đã được đặt trước.';
        case '42501': return 'Không có quyền đặt sân. Vui lòng đăng nhập lại.';
        default: return 'Lỗi hệ thống (${e.code}): ${e.message}';
      }
    }
    return 'Lỗi kết nối. Vui lòng thử lại.';
  }
}
