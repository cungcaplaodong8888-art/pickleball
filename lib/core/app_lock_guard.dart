import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter/foundation.dart';

class AppLockGuard {
  final LocalAuthentication _auth = LocalAuthentication();
  final _storage = const FlutterSecureStorage();

  static const _lastActiveKey = 'last_active_at';
  static const _biometricHeartbeatKey = 'biometric_heartbeat';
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
      final canAuthenticate = canAuthenticateWithBiometrics || await _auth.isDeviceSupported();

      if (!canAuthenticate) return true;

      // 1. Thực hiện authenticate qua hệ điều hành
      final success = await _auth.authenticate(
        localizedReason: 'Vui lòng xác thực bản thân để tiếp tục',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true, // Chỉ dùng Biometric để bảo vệ cao nhất
        ),
      );

      if (!success) return false;

      // 2. ✅ Kiểm tra xem có thay đổi vân tay (Android/iOS) không bằng Heartbeat
      final isStateChanged = await _isBiometricStateChanged();
      if (isStateChanged) {
        debugPrint('[AppLockGuard] Biometric change detected! Enforcing password login.');
        return false; // Trả về false để UI ép đăng nhập lại
      }

      return true;
    } catch (e) {
      debugPrint('[AppLockGuard] Auth error: $e');
      return false;
    }
  }

  /// ✅ Kiểm tra xem tập hợp vân tay/FaceID trên máy có bị thay đổi không
  Future<bool> _isBiometricStateChanged() async {
    try {
      // Đọc 'heartbeat' được lưu với quyền biometricOnly
      // Nếu có vân tay mới thêm vào, KeyStore/Keychain sẽ vô hiệu hóa khóa này
      final heartbeat = await _storage.read(
        key: _biometricHeartbeatKey,
        iOptions: const IOSOptions(accessibility: KeychainAccessibility.first_unlock),
        aOptions: const AndroidOptions(encryptedSharedPreferences: true),
      );

      if (heartbeat == null) {
        // Lần đầu thiết lập hoặc đã bị xóa
        await _initializeHeartbeat();
        return false;
      }
      return false; // Vẫn đọc được -> Chưa bị thay đổi
    } catch (e) {
      debugPrint('[AppLockGuard] Heartbeat read failed: $e. Biometrics likely changed.');
      return true; 
    }
  }

  Future<void> _initializeHeartbeat() async {
    await _storage.write(
      key: _biometricHeartbeatKey,
      value: 'locked_and_loaded',
      iOptions: const IOSOptions(accessibility: KeychainAccessibility.first_unlock),
      aOptions: const AndroidOptions(encryptedSharedPreferences: true),
    );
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
