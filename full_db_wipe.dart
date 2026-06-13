import 'package:supabase/supabase.dart';

void main() async {
  final supabaseUrl = 'https://myhfcedurddjfkpketfg.supabase.co';
  final supabaseKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im15aGZjZWR1cmRkamZrcGtldGZnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI2MzQzODMsImV4cCI6MjA4ODIxMDM4M30.1sO6XjTLfj2rjkvEvT1j4DL65CoriQlF-tEIEkdx9Lc';
  
  final client = SupabaseClient(supabaseUrl, supabaseKey);
  
  try {
    print("--- KIỂM TRA VÀ XÓA TOÀN BỘ SÂN TRÊN DATABASE ---");
    
    // 1. SELECT ALL
    final List<dynamic> allCourts = await client.from('courts').select('id, name, owner_id, is_active');
    print("Số lượng sân tìm thấy trước khi xóa: ${allCourts.length}");
    
    if (allCourts.isNotEmpty) {
      print("Danh sách ID sân: ${allCourts.map((c) => c['id']).toList()}");
      
      // 2. DELETE ALL (No filter meant to match everything current user can see)
      // Note: Postgrest delete usually requires a filter. We'll try to match all IDs we found.
      final List<String> ids = allCourts.map((c) => c['id'] as String).toList();
      print("Đang xóa ${ids.length} sân...");
      
      final deleted = await client.from('courts').delete().inFilter('id', ids).select();
      print("✅ Đã xóa thành công ${deleted.length} dòng.");
    } else {
      print("⚠️ Không tìm thấy bất kỳ sân nào trong bảng 'courts' (có thể do RLS hoặc bảng trống).");
    }
    
    // 3. Re-verify
    final finalCheck = await client.from('courts').select('id');
    print("\n[KẾT QUẢ CUỐI CÙNG]");
    print("Số lượng sân hiện tại trong DB: ${finalCheck.length}");
    
    if (finalCheck.isNotEmpty) {
      print("CẢNH BÁO: Vẫn còn sân trong DB! Có thể RLS đang chặn quyền DELETE của anon key.");
    } else {
      print("XÁC NHẬN: Bảng 'courts' hiện đang sạch bóng.");
    }
    
  } catch (e) {
    print("❌ LỖI NGHIÊM TRỌNG: $e");
  }
}
