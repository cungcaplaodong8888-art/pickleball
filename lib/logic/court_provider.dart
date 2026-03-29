import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/court_model.dart';
import '../data/models/match_model.dart';
import '../data/models/court_service_model.dart';

class CourtProvider extends ChangeNotifier {
  Future<List<CourtService>> loadCourtServices(String courtId) async {
    try {
      final data = await _supabase
          .from('court_services')
          .select()
          .eq('court_id', courtId)
          .eq('is_active', true);
      return (data as List).map((j) => CourtService.fromJson(j)).toList();
    } catch (e) {
      debugPrint('[CourtProvider] loadCourtServices error: $e');
      return [];
    }
  }

  final _supabase = Supabase.instance.client;
  List<Court> _courts = [];
  bool _isLoading = false;
  String _searchQuery = '';

  List<Court> get courts => _courts;
  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;

  List<Court> get filteredCourts {
    if (_searchQuery.isEmpty) return _courts;
    final q = _searchQuery.toLowerCase();
    return _courts
        .where((c) =>
            c.name.toLowerCase().contains(q) ||
            c.address.toLowerCase().contains(q) ||
            (c.city?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  void setSearch(String query) {
    _searchQuery = query;
    notifyListeners();
  }

  Future<void> loadCourts({String? ownerId}) async {
    _isLoading = true;
    notifyListeners();
    try {
      var query = _supabase.from('courts').select();
      if (ownerId != null) {
        query = query.eq('owner_id', ownerId);
      }
      final data = await query;
      _courts = (data as List).map((j) => Court.fromJson(j)).toList();
    } catch (e) {
      debugPrint('[CourtProvider] loadCourts: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<Court?> getRecommendedCourt(double? lat, double? lng,
      {MatchModel? lastPlayedMatch}) async {
    if (_courts.isEmpty) await loadCourts();
    if (_courts.isEmpty) return null;

    // 1. Nếu có GPS, tìm sân gần nhất
    if (lat != null && lng != null) {
      _courts.sort((a, b) {
        final distA = (a.latitude - lat).abs() + (a.longitude - lng).abs();
        final distB = (b.latitude - lat).abs() + (b.longitude - lng).abs();
        return distA.compareTo(distB);
      });
      return _courts.first;
    }

    // 2. Fallback 1: Sân của trận đấu gần nhất
    if (lastPlayedMatch != null) {
      final found =
          _courts.where((c) => c.id == lastPlayedMatch.courtId).toList();
      if (found.isNotEmpty) return found.first;
    }

    // 3. Fallback 2: Sân đầu tiên trong danh sách
    return _courts.first;
  }
}
