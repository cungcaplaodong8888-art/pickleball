import 'package:supabase/supabase.dart';

void main() async {
  final supabaseUrl = 'https://myhfcedurddjfkpketfg.supabase.co';
  final supabaseKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im15aGZjZWR1cmRkamZrcGtldGZnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI2MzQzODMsImV4cCI6MjA4ODIxMDM4M30.1sO6XjTLfj2rjkvEvT1j4DL65CoriQlF-tEIEkdx9Lc';
  
  final client = SupabaseClient(supabaseUrl, supabaseKey);
  
  try {
    print("--- Tìm kiếm user testchudan1@gmail.com ---");
    
    // Tìm trong profiles
    final profileRes = await client.from('profiles').select().eq('email', 'testchudan1@gmail.com').maybeSingle();
    
    if (profileRes != null) {
      final String uid = profileRes['id'];
      print("✅ Tìm thấy User ID: $uid");
      
      final deleted = await client.from('courts').delete().eq('owner_id', uid).select();
      print("✅ Đã xóa ${deleted.length} sân.");
    } else {
      print("⚠️ Không tìm thấy profile với email testchudan1@gmail.com");
      
      // Tìm tất cả các profile xem có thằng nào giống tên không
      final List<dynamic> allProfiles = await client.from('profiles').select('id, email, full_name');
      print("Danh sách email trong profiles: ${allProfiles.map((p) => p['email']).toList()}");
      
      // Thử tìm sân có owner_id không nằm trong profiles (vãng lai)
      final List<dynamic> allCourts = await client.from('courts').select();
      print("Số lượng sân trong table 'courts': ${allCourts.length}");
      if (allCourts.isNotEmpty) {
        // Nếu có sân, in 1 cái ra xem owner_id là gì
        print("Sân đầu tiên: ${allCourts.first}");
      }
    }
  } catch (e) {
    print("❌ Lỗi: $e");
  }
}
