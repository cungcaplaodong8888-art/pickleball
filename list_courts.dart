import 'package:supabase/supabase.dart';

void main() async {
  final supabaseUrl = 'https://myhfcedurddjfkpketfg.supabase.co';
  final supabaseKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im15aGZjZWR1cmRkamZrcGtldGZnIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI2MzQzODMsImV4cCI6MjA4ODIxMDM4M30.1sO6XjTLfj2rjkvEvT1j4DL65CoriQlF-tEIEkdx9Lc';
  
  final client = SupabaseClient(supabaseUrl, supabaseKey);
  try {
    print("Fetching ALL courts (ignoring filters)...");
    final List<dynamic> res = await client.from('courts').select('id, name, latitude, longitude, is_active');
    
    print("Total courts found: ${res.length}");
    
    if (res.isNotEmpty) {
      print("COURT_DATA_START");
      for (var row in res) {
        print("${row['id']} | ${row['name']} | ${row['latitude']} | ${row['longitude']} | Active: ${row['is_active']}");
      }
      print("COURT_DATA_END");
    } else {
      print("No courts found in database. Checking profiles to see if API works...");
      final prof = await client.from('profiles').select('id').limit(1);
      print("Profiles found: ${prof.length}");
    }
  } catch (e) {
    print('Error: $e');
  }
}
