import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/user_model.dart';

class LeaderboardProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  List<AppUser> _topPlayers = [];
  bool _isLoading = false;
  String? _error;
  RealtimeChannel? _subscription;

  List<AppUser> get topPlayers => _topPlayers;
  bool get isLoading => _isLoading;
  String? get error => _error;

  LeaderboardProvider() {
    _initRealtime();
    fetchLeaderboard();
  }

  void _initRealtime() {
    // Listen to changes on the underlying profiles table to trigger leaderboard refresh
    _subscription = _supabase
        .channel('public:profiles_leaderboard')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'profiles',
          callback: (payload) {
            debugPrint('[Leaderboard] Profile updated, fetching fresh leaderboard...');
            fetchLeaderboard();
          },
        )
        .subscribe();
  }

  Future<void> fetchLeaderboard() async {
    _isLoading = true;
    notifyListeners();
    try {
      // Querying the 'leaderboard' View as requested by the user.
      final res = await _supabase.from('leaderboard').select().limit(10);
      
      _topPlayers = (res as List).map((j) => AppUser.fromJson(j)).toList();
      _error = null;
    } catch (e) {
      _error = e.toString();
      debugPrint('[Leaderboard] Fetch error: $_error');
      // Fallback query if 'leaderboard' view is malformed or doesn't map perfectly
      try {
         final fallback = await _supabase.from('profiles').select().order('xp_total', ascending: false).limit(10);
         _topPlayers = (fallback as List).map((j) => AppUser.fromJson(j)).toList();
         _error = null;
      } catch (fallbackErr) {
        debugPrint('[Leaderboard] Fallback fetch error: $fallbackErr');
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.unsubscribe();
    super.dispose();
  }
}
