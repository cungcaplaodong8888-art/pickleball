import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/court_model.dart';
import '../data/models/court_cluster_model.dart';
import '../data/models/match_model.dart';
import '../data/models/court_service_model.dart';

class CourtProvider extends ChangeNotifier {
  Future<List<CourtService>> loadCourtServices(String courtId) async {
    // Return mock services for mock courts
    if (courtId.startsWith('mock_')) {
      return [
        CourtService(id: 's1', courtId: courtId, name: 'Wifi Miễn Phí', unit: 'Free', price: 0, isActive: true),
        CourtService(id: 's2', courtId: courtId, name: 'Gửi Xe', unit: 'Free', price: 0, isActive: true),
        CourtService(id: 's3', courtId: courtId, name: 'Nước Suối', unit: 'Free', price: 0, isActive: true),
      ];
    }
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
  // ── Cluster state ─────────────────────────────────────────────
  List<CourtCluster> _clusters = [];
  bool _loadingClusters = false;

  List<Court> get courts => _courts;
  bool get isLoading => _isLoading;
  String get searchQuery => _searchQuery;
  List<CourtCluster> get clusters => _clusters;
  bool get loadingClusters => _loadingClusters;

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
      _courts.clear();
      // Primary query: join court_clusters if table exists
      const selectFull =
          'id, name, address, city, latitude, longitude, created_at, image_url, owner_id, '
          'sub_court_count, price_per_hour, open_time, close_time, court_type, amenities, '
          'rating, review_count, units_data, is_active, cluster_id, '
          'court_clusters(name)';
      // Fallback: no cluster join, no optional columns
      const selectBase =
          'id, name, address, city, latitude, longitude, created_at, image_url, owner_id, '
          'sub_court_count, price_per_hour, open_time, close_time, '
          'rating, review_count, units_data, is_active';

      List<dynamic> data;
      try {
        data = ownerId != null
            ? await _supabase
                .from('courts')
                .select(selectFull)
                .eq('owner_id', ownerId)
                .order('created_at', ascending: false)
            : await _supabase
                .from('courts')
                .select(selectFull)
                .eq('is_active', true)
                .order('created_at', ascending: false);
      } catch (_) {
        // Schema may not have amenities/cluster_id yet — use base fields only
        debugPrint('[CourtProvider] loadCourts: full select failed, retrying with base fields');
        data = ownerId != null
            ? await _supabase
                .from('courts')
                .select(selectBase)
                .eq('owner_id', ownerId)
                .order('created_at', ascending: false)
            : await _supabase
                .from('courts')
                .select(selectBase)
                .eq('is_active', true)
                .order('created_at', ascending: false);
      }

      final parsedCourts = (data)
          .whereType<Map>()
          .map((j) => Court.fromJson(Map<String, dynamic>.from(j)))
          .toList();
      _courts = parsedCourts.where(_hasValidCoordinates).toList();

      final droppedCount = parsedCourts.length - _courts.length;
      if (droppedCount > 0) {
        debugPrint(
          '[CourtProvider] Dropped $droppedCount court(s) with invalid coordinates.',
        );
      }

      if (_courts.isEmpty && ownerId == null) {
        seedMockData();
      }
    } catch (e) {
      debugPrint('[CourtProvider] loadCourts: $e');
      if (_courts.isEmpty && ownerId == null) seedMockData();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  bool _hasValidCoordinates(Court court) {
    return court.latitude >= -90 &&
        court.latitude <= 90 &&
        court.longitude >= -180 &&
        court.longitude <= 180 &&
        !(court.latitude == 0 && court.longitude == 0);
  }

  void seedMockData() {
    _courts = [
      Court(
        id: 'mock_1',
        name: 'PICKLEBALL VIP CẦU GIẤY',
        address: '102 Trần Thái Tông, Cầu Giấy, Hà Nội',
        latitude: 21.036, longitude: 105.790,
        rating: 4.9, reviewCount: 245,
        pricePerHour: 120000,
        createdAt: DateTime.now(),
      ),
      Court(
        id: 'mock_2',
        name: 'BA ĐÌNH ELITE TENNIS',
        address: '15 Vạn Phúc, Ba Đình, Hà Nội',
        latitude: 21.033, longitude: 105.815,
        rating: 4.8, reviewCount: 189,
        pricePerHour: 150000,
        createdAt: DateTime.now(),
      ),
      Court(
        id: 'mock_3',
        name: 'THANH XUÂN ARENA',
        address: '88 Nguyễn Xiển, Thanh Xuân, Hà Nội',
        latitude: 20.999, longitude: 105.810,
        rating: 4.7, reviewCount: 156,
        pricePerHour: 100000,
        createdAt: DateTime.now(),
      ),
      Court(
        id: 'mock_4',
        name: 'HYATT PICKLEBALL CENTER',
        address: '36 Lê Đức Thọ, Mỹ Đình, Hà Nội',
        latitude: 21.018, longitude: 105.775,
        rating: 5.0, reviewCount: 312,
        pricePerHour: 200000,
        createdAt: DateTime.now(),
      ),
      Court(
        id: 'mock_5',
        name: 'HOÀN KIẾM URBAN PICKLE',
        address: '5 Lý Thái Tổ, Hoàn Kiếm, Hà Nội',
        latitude: 21.028, longitude: 105.852,
        rating: 4.9, reviewCount: 208,
        pricePerHour: 180000,
        createdAt: DateTime.now(),
      ),
    ];
  }

  Future<bool> deleteCourt(String courtId, {String? ownerId}) async {
    try {
      // Role Guard
      final user = _supabase.auth.currentUser;
      final role = (user?.userMetadata?['role'] as String?)?.toLowerCase().trim() ?? 'player';
      if (role == 'player') {
        debugPrint('[CourtProvider] Unauthorized deleteCourt attempt by player ${user?.id}');
        return false;
      }

      await _supabase.from('courts').delete().eq('id', courtId);
      await loadCourts(ownerId: ownerId); // Atomic refresh: clear and re-fetch
      return true;
    } catch (e) {
      debugPrint('[CourtProvider] deleteCourt: $e');
      return false;
    }
  }

  Future<bool> createCourt({
    required String name,
    required String address,
    String? city,
    double latitude = 0.0,
    double longitude = 0.0,
    int subCourtCount = 1,
    int pricePerHour = 0,
    String? openTime,
    String? closeTime,
    String? courtType,
    List<String> amenities = const [],
    String? imageUrl,
    required String ownerId,
    String? clusterId,
  }) async {
    try {
      // Role Guard
      final user = _supabase.auth.currentUser;
      final role =
          (user?.userMetadata?['role'] as String?)?.toLowerCase().trim() ?? 'player';
      if (role == 'player') {
        debugPrint(
            '[CourtProvider] Unauthorized createCourt attempt by player ${user?.id}');
        return false;
      }

      final List<Map<String, dynamic>> initialUnits = [];
      for (int i = 1; i <= subCourtCount; i++) {
        initialUnits.add({
          'id': '${DateTime.now().millisecondsSinceEpoch}_$i',
          'name': 'Sân $i',
          'open_time': openTime ?? '06:00',
          'close_time': closeTime ?? '22:00',
          'price_per_hour': pricePerHour,
          'peak_prices': [],
        });
      }

      // Core fields that must exist in the schema
      final Map<String, dynamic> coreFields = {
        'name': name,
        'address': address,
        'city': city,
        'latitude': latitude,
        'longitude': longitude,
        'sub_court_count': subCourtCount,
        'price_per_hour': pricePerHour,
        'open_time': openTime,
        'close_time': closeTime,
        'image_url': imageUrl,
        'owner_id': ownerId,
        'units_data': initialUnits,
        'created_at': DateTime.now().toIso8601String(),
      };

      // Try full insert (with optional columns from migrations)
      try {
        await _supabase.from('courts').insert({
          ...coreFields,
          'court_type': courtType,
          'amenities': amenities,
          if (clusterId != null) 'cluster_id': clusterId,
        });
      } on PostgrestException catch (pe) {
        // Error code 42703 = column does not exist
        // If optional columns are missing, retry with just core fields
        final isColumnError = pe.code == '42703' ||
            (pe.message.toLowerCase().contains('column') &&
                (pe.message.contains('amenities') ||
                    pe.message.contains('cluster_id') ||
                    pe.message.contains('court_type')));
        if (isColumnError) {
          debugPrint(
              '[CourtProvider] createCourt: optional columns missing, retrying with core fields only');
          await _supabase.from('courts').insert(coreFields);
        } else {
          debugPrint('❌ PostgrestException [createCourt]: ${pe.message}');
          debugPrint('Code: ${pe.code}, Details: ${pe.details}, Hint: ${pe.hint}');
          return false;
        }
      }

      await loadCourts(ownerId: ownerId);
      return true;
    } on PostgrestException catch (e) {
      debugPrint('❌ PostgrestException [createCourt]: ${e.message}');
      debugPrint('Code: ${e.code}, Details: ${e.details}, Hint: ${e.hint}');
      return false;
    } catch (e) {
      debugPrint('❌ Error [createCourt]: $e');
      return false;
    }
  }

  Future<bool> setCourtActive(
    String courtId,
    bool isActive, {
    String? ownerId,
  }) async {
    try {
      final user = _supabase.auth.currentUser;
      final role =
          (user?.userMetadata?['role'] as String?)?.toLowerCase().trim() ??
              'player';
      if (role == 'player') {
        debugPrint(
          '[CourtProvider] Unauthorized setCourtActive attempt by player ${user?.id}',
        );
        return false;
      }

      await _supabase
          .from('courts')
          .update({'is_active': isActive}).eq('id', courtId);
      await loadCourts(ownerId: ownerId);
      return true;
    } catch (e) {
      debugPrint('[CourtProvider] setCourtActive: $e');
      return false;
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

  // ── Cluster CRUD ──────────────────────────────────────────────

  /// Load all clusters owned by [ownerId].
  /// Silently returns empty list if the court_clusters table does not yet exist.
  Future<void> loadClusters(String ownerId) async {
    _loadingClusters = true;
    notifyListeners();
    try {
      final data = await _supabase
          .from('court_clusters')
          .select('id, name, owner_id, description, created_at')
          .eq('owner_id', ownerId)
          .order('created_at', ascending: false);
      _clusters = (data as List)
          .map((j) => CourtCluster.fromJson(Map<String, dynamic>.from(j)))
          .toList();
    } on PostgrestException catch (pe) {
      // 42P01 = table does not exist
      if (pe.code == '42P01' || pe.message.contains('court_clusters')) {
        debugPrint('[CourtProvider] loadClusters: table not yet deployed — using empty list');
        _clusters = [];
      } else {
        debugPrint('[CourtProvider] loadClusters: ${pe.message}');
        _clusters = [];
      }
    } catch (e) {
      debugPrint('[CourtProvider] loadClusters: $e');
      _clusters = [];
    } finally {
      _loadingClusters = false;
      notifyListeners();
    }
  }

  /// Create a new cluster. Returns the created [CourtCluster] or null on error.
  Future<CourtCluster?> createCluster({
    required String name,
    required String ownerId,
    String? description,
  }) async {
    try {
      final result = await _supabase
          .from('court_clusters')
          .insert({
            'name': name.trim(),
            'owner_id': ownerId,
            'description': description?.trim(),
          })
          .select()
          .single();
      final cluster = CourtCluster.fromJson(Map<String, dynamic>.from(result));
      _clusters.insert(0, cluster);
      notifyListeners();
      return cluster;
    } catch (e) {
      debugPrint('[CourtProvider] createCluster: $e');
      return null;
    }
  }

  /// Update cluster_id on an existing court.
  Future<bool> setCourtCluster(String courtId, String? clusterId,
      {String? ownerId}) async {
    try {
      await _supabase
          .from('courts')
          .update({'cluster_id': clusterId}).eq('id', courtId);
      await loadCourts(ownerId: ownerId);
      return true;
    } catch (e) {
      debugPrint('[CourtProvider] setCourtCluster: $e');
      return false;
    }
  }
}
