import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/user_model.dart';

class UserProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  static const int _pageSize = 100;
  List<AppUser> _players = [];
  List<AppUser> _searchResults = [];
  AppUser? _currentUser;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _isSearching = false;
  String _searchQuery = '';
  int _nextOffset = 0;
  bool _hasMorePlayers = true;

  List<AppUser> get players => _players;
  List<AppUser> get searchResults => _searchResults;
  AppUser? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasMorePlayers => _hasMorePlayers;
  bool get isSearching => _isSearching;
  String get searchQuery => _searchQuery;

  AppUser? getUser(String id) =>
      _players.cast<AppUser?>().firstWhere((p) => p?.id == id, orElse: () => null);

  Future<void> loadPlayers({bool reset = true}) async {
    if (reset) {
      _isLoading = true;
      _nextOffset = 0;
      _hasMorePlayers = true;
    } else {
      if (_isLoadingMore || !_hasMorePlayers) return;
      _isLoadingMore = true;
    }
    notifyListeners();
    try {
      final data = await _supabase
          .from('profiles')
          .select(
              'id, display_name, avatar_url, elo_rating, wins, phone, skill_level, updated_at')
          .order('updated_at', ascending: false)
          .range(_nextOffset, _nextOffset + _pageSize - 1);

      final incoming = (data as List).map((j) => AppUser.fromJson(j)).toList();
      if (reset) {
        _players = incoming;
      } else {
        _players = [..._players, ...incoming];
      }

      _nextOffset += incoming.length;
      _hasMorePlayers = incoming.length == _pageSize;
    } catch (e) {
      debugPrint('[UserProvider] loadPlayers: $e');
    } finally {
      _isLoading = false;
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  Future<void> loadMorePlayers() => loadPlayers(reset: false);

  Future<void> searchPlayers(String query) async {
    _searchQuery = query;
    if (query.trim().isEmpty) {
      _searchResults = [];
      notifyListeners();
      return;
    }
    _isSearching = true;
    notifyListeners();
    try {
      final data = await _supabase
          .from('profiles')
          .select(
              'id, display_name, avatar_url, elo_rating, wins, phone, skill_level, updated_at')
          .ilike('display_name', '%${query.trim()}%')
          .limit(30);
      _searchResults = (data as List).map((j) => AppUser.fromJson(j)).toList();
    } catch (e) {
      debugPrint('[UserProvider] search: $e');
    } finally {
      _isSearching = false;
      notifyListeners();
    }
  }

  Future<void> loadCurrentUser(String userId) async {
    if (userId.trim().isEmpty) return;
    try {
      final data = await _supabase
          .from('profiles')
          .select(
              'id, display_name, avatar_url, elo_rating, wins, phone, skill_level, updated_at')
          .eq('id', userId)
          .maybeSingle();
      if (data != null) {
        _currentUser = AppUser.fromJson({
          ...data,
          'email': _supabase.auth.currentUser?.email ?? '',
        });
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[UserProvider] loadCurrentUser: $e');
    }
  }

  Future<void> updateUser(AppUser user) async {
    try {
      await _supabase.from('profiles').update({
        'display_name': user.displayName,
        'avatar_url': user.photoUrl,
      }).eq('id', user.id);
      _currentUser = user;
      // Update in players list too
      final idx = _players.indexWhere((p) => p.id == user.id);
      if (idx != -1) _players[idx] = user;
      notifyListeners();
    } catch (e) {
      debugPrint('[UserProvider] updateUser: $e');
    }
  }

  // Admin: delete a user's profile (not the auth user)
  Future<bool> deleteUserProfile(String userId) async {
    try {
      await _supabase.from('profiles').delete().eq('id', userId);
      _players.removeWhere((p) => p.id == userId);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('[UserProvider] delete: $e');
      return false;
    }
  }
}
