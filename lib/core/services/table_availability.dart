import 'package:supabase_flutter/supabase_flutter.dart';

class TableAvailability {
  // NOTE: 2 bảng này đang bị 404 ở môi trường hiện tại → tạm vô hiệu hóa để
  // không spam Network. Khi DB đã tạo đủ bảng, chỉ cần xóa 2 tên này là xong.
  static final Set<String> _missingTables = <String>{};

  static bool isDisabled(String table) => _missingTables.contains(table);

  static bool markMissingIfNeeded(dynamic error, String table) {
    if (_missingTables.contains(table)) return true;
    if (_isMissingTableError(error, table)) {
      _missingTables.add(table);
      return true;
    }
    return false;
  }

  static bool _isMissingTableError(dynamic error, String table) {
    if (error is PostgrestException) {
      if (error.code == '42P01') return true; // undefined_table
      final msg = (error.message).toLowerCase();
      if (msg.contains(table.toLowerCase())) return true;
      if (msg.contains('does not exist') && msg.contains('relation')) return true;
      if (msg.contains('schema cache') && msg.contains('could not find')) {
        return true;
      }
    }

    final raw = error.toString().toLowerCase();
    if (raw.contains('42p01')) return true;
    if (raw.contains(table.toLowerCase())) {
      if (raw.contains('does not exist') ||
          raw.contains('could not find') ||
          raw.contains('schema cache') ||
          raw.contains('not found')) {
        return true;
      }
    }
    return false;
  }
}
