import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// ✅ Chuyên gia Bảo mật: Sử dụng Keychain (iOS) và Keystore (Android) thay cho SharedPrefs
class SecureLocalStorage extends LocalStorage {
  const SecureLocalStorage();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static const _sessionKey = 'supabase_session';

  @override
  Future<void> initialize() async {}

  @override
  Future<String?> accessToken() async {
    return await _storage.read(key: _sessionKey);
  }

  @override
  Future<bool> hasAccessToken() async {
    final sessionStr = await _storage.read(key: _sessionKey);
    return sessionStr != null;
  }

  @override
  Future<void> persistSession(String session) async {
    await _storage.write(key: _sessionKey, value: session);
  }

  @override
  Future<void> removePersistedSession() async {
    await _storage.delete(key: _sessionKey);
  }
}
