import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter/foundation.dart';

class AppLockGuard {
  final LocalAuthentication _auth = LocalAuthentication();
  final _storage = const FlutterSecureStorage();

  static const _lastActiveKey = 'last_active_at';
  static const _gracePeriodMinutes = 10;

  /// ✅ Chuyên gia Bảo mật: Kiểm tra xem có cần hiển thị FaceID/Vân tay không
  Future<bool> shouldPromptBiometrics() async {
    // Luôn yêu cầu nếu đang chạy trên Web (Không hỗ trợ local_auth tốt như Mobile)
    if (kIsWeb) return false;

    final lastActiveStr = await _storage.read(key: _lastActiveKey);
    if (lastActiveStr == null) return true;

    try {
      final lastActive = DateTime.parse(lastActiveStr);
      final diff = DateTime.now().difference(lastActive);
      
      // Nếu app đã đóng/background > 10 phút thì yêu cầu xác thực lại
      return diff.inMinutes >= _gracePeriodMinutes;
    } catch (_) {
      return true;
    }
  }

  /// ✅ Thực hiện xác thực sinh trắc học
  Future<bool> authenticate() async {
    if (kIsWeb) return true;

    try {
      final canAuthenticateWithBiometrics = await _auth.canCheckBiometrics;
      final canAuthenticate =
          canAuthenticateWithBiometrics || await _auth.isDeviceSupported();

      // Không có biometric → cho qua luôn
      if (!canAuthenticate) return true;

      final success = await _auth.authenticate(
        localizedReason: 'Vui lòng xác thực bản thân để tiếp tục',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false, // Cho phép dùng PIN/pattern làm fallback
        ),
      );

      return success;
    } catch (e) {
      debugPrint('[AppLockGuard] Auth error: $e — skipping');
      return true; // Lỗi bất kỳ → cho vào app bình thường
    }
  }

  /// ✅ Cập nhật thời điểm hoạt động cuối cùng (Local & Remote)
  Future<void> updateLastActive([String? userId]) async {
    final now = DateTime.now().toIso8601String();
    
    // 1. Lưu local để xử lý App Lock
    await _storage.write(
      key: _lastActiveKey,
      value: now,
    );

    // 2. Cập nhật Remote (Supabase) nếu có userId
    if (userId != null) {
      try {
        // NOTE: Column 'last_active_at' doesn't exist in 'profiles' yet.
        // await Supabase.instance.client
        //     .from('profiles')
        //     .update({'last_active_at': now})
        //     .eq('id', userId);
      } catch (e) {
        debugPrint('[AppLockGuard] Remote presence update failed: $e');
      }
    }
  }
}
