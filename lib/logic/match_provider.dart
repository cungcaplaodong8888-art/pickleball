import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import '../data/models/match_model.dart';
import '../core/utils/proximity_helper.dart';
import '../../utils/tier_helper.dart';
import 'notification_provider.dart';
import '../core/services/app_sound_service.dart';
import '../core/services/table_availability.dart';
import 'package:flutter/foundation.dart';

class MatchProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  List<MatchModel> _openMatches = [];
  List<MatchModel> _myMatches = [];
  bool _isLoading = false;
  bool _isSimulatingDispute = false;
  String? _error;
  RealtimeChannel? _matchesSubscription;

  // Proximity State
  Position? _currentPosition;
  double? _discoveryRadius; // null, 5, 10, 20
  bool _isLocationLoading = false;

  Position? get currentPosition => _currentPosition;
  double? get discoveryRadius => _discoveryRadius;
  bool get isLocationLoading => _isLocationLoading;

  List<MatchModel> get openMatches => _openMatches;
  List<MatchModel> get myMatches => _myMatches;
  bool get isLoading => _isLoading;
  bool get isSimulatingDispute => _isSimulatingDispute;
  String? get error => _error;

  String _openMatchesSelect({required bool includePlayers}) {
    final playersPart = includePlayers
        ? ', match_players(*, profiles(display_name, avatar_url))'
        : '';
    return '*, profiles!matches_host_id_fkey(display_name), courts!inner(id, name, image_url, latitude, longitude, owner_id)$playersPart, match_results(team_a_score, team_b_score, sets_played)';
  }

  String _myMatchesSelect({required bool includePlayers}) {
    final playersPart = includePlayers
        ? ', match_players(*, profiles(display_name, avatar_url))'
        : '';
    return '*, profiles!matches_host_id_fkey(display_name), courts(id, name, image_url, latitude, longitude, owner_id)$playersPart, match_results(team_a_score, team_b_score, sets_played)';
  }

  // ── Proximity Actions ──────────────────────────────────────────

  Future<void> initLocation() async {
    if (_isLocationLoading) return;
    _isLocationLoading = true;
    notifyListeners();
    try {
      final pos = await ProximityHelper.determinePosition();
      _currentPosition = pos;
    } finally {
      _isLocationLoading = false;
      notifyListeners();
    }
  }

  void setDiscoveryRadius(double? radius) {
    _discoveryRadius = radius;
    notifyListeners();
  }

  Future<void> loadOpenMatches({String? ownerId}) async {
    _isLoading = true;
    notifyListeners();
    try {
      final includePlayers = !TableAvailability.isDisabled('match_players');
      var query = _supabase
          .from('matches')
          .select(_openMatchesSelect(includePlayers: includePlayers));
      
      if (ownerId != null) {
        query = query.eq('courts.owner_id', ownerId);
      }
      
      try {
        final data = await query
            .inFilter('status', [
              'open',
              'full',
              'in_progress',
              'disputed',
              'pending_confirmation'
            ])
            .order('match_time', ascending: true)
            .limit(30);
        _openMatches = (data as List).map((j) => MatchModel.fromJson(j)).toList();
      } catch (e) {
        if (includePlayers &&
            TableAvailability.markMissingIfNeeded(e, 'match_players')) {
          final fallback = await _supabase
              .from('matches')
              .select(_openMatchesSelect(includePlayers: false))
              .inFilter('status', [
                'open',
                'full',
                'in_progress',
                'disputed',
                'pending_confirmation'
              ])
              .order('match_time', ascending: true)
              .limit(30);
          _openMatches =
              (fallback as List).map((j) => MatchModel.fromJson(j)).toList();
        } else {
          rethrow;
        }
      }
    } catch (e) {
      _error = e.toString();
      debugPrint('[Match] loadOpen: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMyMatches(String userId) async {
    try {
      final includePlayers = !TableAvailability.isDisabled('match_players');
      final hosted = await _supabase
          .from('matches')
          .select(_myMatchesSelect(includePlayers: includePlayers))
          .eq('host_id', userId)
          .order('created_at', ascending: false)
          .limit(20);

      List<dynamic> joined = [];
      if (!TableAvailability.isDisabled('match_players')) {
        try {
          final joinedRows = await _supabase
              .from('match_players')
              .select('match_id')
              .eq('user_id', userId);

          final matchIds =
              (joinedRows as List).map((r) => r['match_id'] as String).toList();
          if (matchIds.isNotEmpty) {
            joined = await _supabase
                .from('matches')
                .select(_myMatchesSelect(includePlayers: includePlayers))
                .inFilter('id', matchIds)
                .order('created_at', ascending: false);
          }
        } catch (e) {
          TableAvailability.markMissingIfNeeded(e, 'match_players');
        }
      }

      final all = [...(hosted as List), ...joined];
      final seen = <String>{};
      _myMatches = all
          .where((j) => seen.add((j as Map)['id'] as String))
          .map((j) => MatchModel.fromJson(j as Map<String, dynamic>))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      notifyListeners();
    } catch (e) {
      debugPrint('[Match] loadMy: $e');
    }
  }

  Future<bool> createMatch({
    required String hostId,
    String? courtId,
    required DateTime matchTime,
    String? title,
    String? matchType,
    String? skillLevel,
    String? notes,
    String? imageUrl,
    int capacity = 2,
    double pricePerSlot = 0.0,
  }) async {

    try {
      // Role Guard: Player cannot create matches
      final user = _supabase.auth.currentUser;
      final role = (user?.userMetadata?['role'] as String?)?.toLowerCase().trim() ?? 'player';
      if (role == 'player') {
        debugPrint('[MatchProvider] Unauthorized createMatch attempt by player $hostId');
        return false;
      }

      final data = await _supabase
          .from('matches')
          .insert({
            'host_id': hostId,
            'court_id': courtId,
            'match_time': matchTime.toIso8601String(),
            'status': 'open',
            'capacity': capacity,
            'price_per_slot': pricePerSlot,
            'metadata': {
              'title': title,
              'match_type': matchType,
              'skill_level': skillLevel,
              'notes': notes,
              if (imageUrl != null) 'image_url': imageUrl,
            },
          })

          .select()
          .single();

      if (!TableAvailability.isDisabled('match_players')) {
        try {
          await _supabase
              .from('match_players')
              .insert({'match_id': data['id'], 'user_id': hostId});
        } catch (e) {
          TableAvailability.markMissingIfNeeded(e, 'match_players');
        }
      }

      await loadOpenMatches();
      AppSoundService.play(AppSound.matchCreated);
      return true;

    } catch (e) {
      debugPrint('[Match] create: $e');
      return false;
    }
  }

  Future<bool> updateMatch({
    required String matchId,
    String? title,
    String? matchType,
    String? skillLevel,
    String? notes,
    String? imageUrl,
    int? capacity,
    double? pricePerSlot,
    DateTime? matchTime,
  }) async {
    try {
      final updates = <String, dynamic>{};
      if (matchTime != null) updates['match_time'] = matchTime.toIso8601String();
      if (capacity != null) updates['capacity'] = capacity;
      if (pricePerSlot != null) updates['price_per_slot'] = pricePerSlot;

      final existing = await _supabase
          .from('matches')
          .select('metadata')
          .eq('id', matchId)
          .single();
      final metadata = Map<String, dynamic>.from(
        (existing['metadata'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
      if (title != null) metadata['title'] = title;
      if (matchType != null) metadata['match_type'] = matchType;
      if (skillLevel != null) metadata['skill_level'] = skillLevel;
      if (notes != null) metadata['notes'] = notes;
      if (imageUrl != null) {
        metadata['image_url'] = imageUrl;
      } else {
        metadata.remove('image_url');
      }
      updates['metadata'] = metadata;

      await _supabase.from('matches').update(updates).eq('id', matchId);
      await loadOpenMatches();
      return true;
    } catch (e) {
      debugPrint('[Match] updateMatch: $e');
      return false;
    }
  }


  Future<bool> joinMatch(String matchId, String userId) async {
    if (TableAvailability.isDisabled('match_players')) return false;
    _error = null;
    
    try {
      // 1. Fetch current match state and player profile
      final matchRes = await _supabase
          .from('matches')
          .select('*, match_players(user_id)')
          .eq('id', matchId)
          .single();
      
      final profileRes = await _supabase
          .from('profiles')
          .select('elo_rating')
          .eq('id', userId)
          .single();

      final matchData = matchRes as Map<String, dynamic>;
      final playerElo = (profileRes['elo_rating'] as num?)?.toInt() ?? 1000;
      final capacity = (matchData['capacity'] as num?)?.toInt() ?? 4;
      final players = (matchData['match_players'] as List? ?? []);
      final currentCount = players.length;
      final status = matchData['status'] as String;
      
      final metadata = matchData['metadata'] as Map<String, dynamic>? ?? {};
      final reqLevel = metadata['skill_level'] as String?;

      // 2. Validations
      
      // Role Check (already handled in UI mostly, but good for safety)
      final user = _supabase.auth.currentUser;
      final role = (user?.userMetadata?['role'] as String?)?.toLowerCase().trim() ?? 'player';
      if (role != 'player' && role != 'owner' && role != 'admin') {
        _error = 'Châm nhận: Chỉ người dùng hợp lệ mới có thể tham gia.';
        return false;
      }

      // Already Joined
      if (players.any((p) => p['user_id'] == userId) || matchData['host_id'] == userId) {
        _error = 'Bạn đã tham gia trận đấu này rồi.';
        return false;
      }

      // Status Check
      if (status != 'open') {
        _error = 'Trận đấu này hiện không còn nhận người tham gia.';
        return false;
      }

      // Capacity Check
      if (currentCount >= capacity) {
        _error = 'Trận đấu đã đủ người.';
        return false;
      }

      // Level Check
      if (!_canJoinLevel(playerElo, reqLevel)) {
        _error = 'Trình độ của bạn không phù hợp với trận đấu này ($reqLevel).';
        return false;
      }

      // 3. Perform Join
      await _supabase
          .from('match_players')
          .insert({'match_id': matchId, 'user_id': userId});

      // 4. Update status if full
      if (currentCount + 1 >= capacity) {
        await _supabase
            .from('matches')
            .update({'status': 'full'}).eq('id', matchId);
      }
      
      await _notifyMatchJoin(matchId, userId);
      await loadOpenMatches();
      AppSoundService.play(AppSound.matchJoined);
      return true;
    } catch (e) {
      _error = 'Lỗi tham gia: $e';
      debugPrint('[Match] join: $e');
      return false;
    }
  }

  bool _canJoinLevel(int elo, String? skillLevel) {
    if (skillLevel == null || skillLevel == 'Open' || skillLevel.isEmpty) return true;
    
    // Mapping rules from User:
    // Nghiệp dư: < 1200
    // Trung bình: 1200 - 1499
    // Khá: 1500 - 1799
    // Chuyên nghiệp: >= 1800
    
    if (skillLevel == 'Nghiệp dư') return elo < 1200;
    if (skillLevel == 'Trung bình') return elo >= 1200 && elo < 1500;
    if (skillLevel == 'Khá') return elo >= 1500 && elo < 1800;
    if (skillLevel == 'Chuyên nghiệp') return elo >= 1800;
    
    return true; 
  }

  /// Returns (canJoin, reason)
  (bool, String) canJoinMatch(MatchModel match, {int? playerElo, String? userId}) {
    if (match.status == 'completed' || match.status == 'cancelled') {
       return (false, 'Trận đấu đã kết thúc hoặc bị hủy.');
    }
    if (match.isFull) {
      return (false, 'Trận đấu đã đầy.');
    }
    if (userId != null && (match.hostId == userId || match.playerIds.contains(userId))) {
      return (false, 'Bạn đã tham gia trận này.');
    }
    if (playerElo != null && !match.isSocial) { // Social match has its own waitlist logic
        final reqLevel = match.skillLevel;
        if (!_canJoinLevel(playerElo, reqLevel)) {
           return (false, 'Trình độ không phù hợp ($reqLevel).');
        }
    }
    return (true, '');
  }

  Future<Map<String, dynamic>> joinSocialMatch({
    required String matchId,
    required String userId,
    int? slotNumber,
  }) async {
    _error = null;
    try {
      // 1. Level & Capacity Pre-check (Fast check before RPC)
      final matchRes = await _supabase
          .from('matches')
          .select('metadata, status')
          .eq('id', matchId)
          .single();
      
      final profileRes = await _supabase
          .from('profiles')
          .select('elo_rating')
          .eq('id', userId)
          .single();

      final matchData = matchRes as Map<String, dynamic>;
      final playerElo = (profileRes['elo_rating'] as num?)?.toInt() ?? 1000;
      final metadata = matchData['metadata'] as Map<String, dynamic>? ?? {};
      final reqLevel = metadata['skill_level'] as String?;

      if (!_canJoinLevel(playerElo, reqLevel)) {
        return {'success': false, 'message': 'Trình độ của bạn không phù hợp với trận này ($reqLevel).'};
      }

      if (matchData['status'] == 'completed' || matchData['status'] == 'cancelled') {
        return {'success': false, 'message': 'Trận đấu đã kết thúc hoặc bị hủy.'};
      }

      // 2. Call RPC for atomic join
      final response = await _supabase.rpc(
        'join_social_match',
        params: {
          'p_match_id': matchId,
          'p_user_id': userId,
          'p_slot_number': slotNumber,
        },
      );
      
      final result = response.toString();
      if (result == 'slot_conflict') {
        return {'success': false, 'message': 'Vị trí này vừa bị người khác chọn. Hệ thống đã thêm bạn vào danh sách chờ.'};
      } else if (result == 'waitlist') {
        await loadOpenMatches();
        return {'success': true, 'message': 'Đã tham gia dự bị (Waitlist).', 'status': 'waitlist'};
      } else if (result == 'main') {
        await loadOpenMatches();
        AppSoundService.play(AppSound.matchJoined);
        return {'success': true, 'message': 'Chiếm vị trí thành công!', 'status': 'main'};
      }
      return {'success': false, 'message': 'Failed: $result'};
    } catch (e) {
      debugPrint('[Match] joinSocialMatch error: $e');
      return {'success': false, 'message': 'Lỗi kết nối: $e'};
    }
  }


  Future<bool> leaveMatch(String matchId, String userId) async {
    if (TableAvailability.isDisabled('match_players')) return false;
    try {
      await _supabase
          .from('match_players')
          .delete()
          .eq('match_id', matchId)
          .eq('user_id', userId);
      
      final matchRes = await _supabase
          .from('matches')
          .select('status')
          .eq('id', matchId)
          .single();
      
      if ((matchRes['status'] as String) == 'full') {
        await _supabase
            .from('matches')
            .update({'status': 'open'}).eq('id', matchId);
      }
      _myMatches.removeWhere((m) => m.id == matchId);
      notifyListeners();
      await loadOpenMatches();
      return true;
    } catch (e) {
      debugPrint('[Match] leave: $e');
      return false;
    }
  }


  Future<bool> cancelMatch(String matchId, String hostId) async {
    try {
      final row = await _supabase
          .from('matches')
          .select('host_id')
          .eq('id', matchId)
          .single();
      if ((row['host_id'] as String) != hostId) return false;

      // Notify players (skip if DB missing match_players)
      if (!TableAvailability.isDisabled('match_players')) {
        try {
          final players = await _supabase
              .from('match_players')
              .select('user_id')
              .eq('match_id', matchId);
          for (final p in (players as List)) {
            final pid = p['user_id'] as String?;
            if (pid == null || pid == hostId) continue;
            await NotificationProvider.addNotification(
              userId: pid,
              type: 'match',
              title: '❌ Trận đấu bị hủy',
              body: 'A match you joined has been cancelled.',
              entityType: 'match',
              entityId: matchId,
            );
          }
        } catch (e) {
          TableAvailability.markMissingIfNeeded(e, 'match_players');
        }
      }
      // Mark as cancelled instead of deleting
      await _supabase
          .from('matches')
          .update({'status': 'cancelled'}).eq('id', matchId);
      _openMatches.removeWhere((m) => m.id == matchId);
      _myMatches.removeWhere((m) => m.id == matchId);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('[Match] cancel: $e');
      return false;
    }
  }

  /// Report result + update ELO for ALL players in both teams
  /// [winnerIds] = list of winning team player IDs
  /// [loserIds] = list of losing team player IDs
  Future<bool> reportResult({
    required String matchId,
    required String reporterId,
    required List<int> teamAScore,
    required List<int> teamBScore,
    required int setsPlayed,
    String? winnerId,
    String? loserId,
    List<String> winnerIds = const [],
    List<String> loserIds = const [],
  }) async {
    try {
      // 1. Save results (unconfirmed)
      await _supabase.from('match_results').insert({
        'match_id': matchId,
        // Insert as JSON arrays
        'team_a_score': teamAScore,
        'team_b_score': teamBScore,
        'sets_played': setsPlayed,
        'winner_id': winnerId ?? (winnerIds.isNotEmpty ? winnerIds.first : null),
        'reported_by': reporterId,
        'is_confirmed': false,
      });

      // 2. Set match to pending confirmation
      await _supabase.from('matches').update({
        'status': 'pending_confirmation',
        'reported_by': reporterId,
      }).eq('id', matchId);

      await _notifyMatchPending(matchId, reporterId);
      await loadMyMatches(reporterId);
      return true;
    } catch (e) {
      debugPrint('[Match] report: $e');
      return false;
    }
  }

  Future<bool> confirmMatchResult(String matchId, String userId) async {
    try {
      // 1. Mark as confirmed
      await _supabase.from('match_results')
          .update({'is_confirmed': true})
          .eq('match_id', matchId);

      // 2. Mark match as completed
      await _supabase.from('matches')
          .update({'status': 'completed'})
          .eq('id', matchId);

      // 3. Trigger ELO calculation
      final resultData = await _supabase.from('match_results').select('sets_played').eq('match_id', matchId).single();
      final setsPlayed = resultData['sets_played'] as int;
      await _calculateAndApplyElo(matchId, setsPlayed);
      
      await _notifyMatchComplete(matchId);
      await loadMyMatches(userId);
      AppSoundService.play(AppSound.matchCompleted);
      return true;
    } catch (e) {
      debugPrint('[Match] confirm: $e');
      return false;
    }
  }

  Future<bool> disputeMatchResult(String matchId, String reason, String userId) async {
    try {
      // 1. Set status to disputed and save reason
      await _supabase.from('matches').update({
        'status': 'disputed',
        'dispute_reason': reason,
      }).eq('id', matchId);

      await _notifyMatchDisputed(matchId, reason, userId);
      await loadMyMatches(userId);
      return true;
    } catch (e) {
      debugPrint('[Match] dispute: $e');
      return false;
    }
  }

  Future<bool> resolveDispute({
    required String matchId,
    required String resolverId,
    required List<int> scoreA,
    required List<int> scoreB,
    required int setsPlayed,
  }) async {
    try {
      // 1. Update result with final score
      debugPrint('[Match] Resolving dispute for $matchId by $resolverId');
      
      await _supabase.from('match_results').update({
        'team_a_score': scoreA,
        'team_b_score': scoreB,
        'sets_played': setsPlayed,
        'is_confirmed': true,
      }).eq('match_id', matchId);

      // 2. Complete match
      await _supabase.from('matches').update({
        'status': 'completed',
        'dispute_reason': null,
        'resolved_by': resolverId,
      }).eq('id', matchId);

      // 3. Trigger ELO
      await _calculateAndApplyElo(matchId, setsPlayed);

      // 4. Real-time broadcast for UI update
      try {
        (_supabase.channel('matches:$matchId') as dynamic).send(
          type: 'broadcast',
          event: 'match_resolved',
          payload: {'status': 'completed', 'scoreA': scoreA, 'scoreB': scoreB},
        );
      } catch (e) {
        debugPrint('[Match] Broadcast error: $e');
      }

      await _notifyMatchResolved(matchId, resolverId);
      
      // Update local state
      await loadOpenMatches();
      
      return true;
    } catch (e) {
      debugPrint('[Match] resolveDispute: $e');
      return false;
    }
  }

  Future<void> simulateScoreDispute(String userId) async {
    _isSimulatingDispute = true;
    notifyListeners();
    try {
      debugPrint('[Match] Starting forced simulation for $userId');
      
      // 1. Tìm Sân
      final ownerCourts = await _supabase
          .from('courts')
          .select('id')
          .eq('owner_id', userId)
          .limit(1);
      
      if ((ownerCourts as List).isEmpty) {
        debugPrint('[Match] No court found for user $userId, cannot simulate.');
        return;
      }
      final targetCourtId = ownerCourts.first['id'] as String;
      debugPrint('[Match] Found existing court: $targetCourtId');

      // 2. Tạo Trận đấu mới (Cưỡng chế)
      final newMatch = await _supabase.from('matches').insert({
        'host_id': userId,
        'court_id': targetCourtId,
        'status': 'open',
        'match_time': DateTime.now().add(const Duration(hours: 2)).toIso8601String(),
      }).select().single();
      final mid = newMatch['id'];
      debugPrint('[Match] Created new match: $mid');

      // 3. Gây Tranh chấp (status: disputed)
      await _supabase.from('matches').update({
        'status': 'disputed',
        'dispute_reason': 'Đội A báo 11-8, Đội B báo 11-0',
        'reported_by': userId,
      }).eq('id', mid);
      debugPrint('[Match] Applied dispute status to $mid');

      // 4. Play sound
      AppSoundService.play(AppSound.notificationPop);
      debugPrint('[Match] Notification sound played');
      
      // 5. Refresh local state
      await loadOpenMatches(ownerId: userId);
      debugPrint('[Match] Force simulation complete for match $mid');
    } catch (e) {
      debugPrint('[Match] simulateDispute error: $e');
    } finally {
      _isSimulatingDispute = false;
      notifyListeners();
    }
  }

  RealtimeChannel? _participantsSub;

  void subscribeToMatches({String? ownerId}) {
    _unsubscribeFromMatches();
    
    // Subscribe to all match changes
    _matchesSubscription = _supabase
        .channel('public:matches')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'matches',
          callback: (payload) {
            debugPrint('[Match] Real-time loop detected: matches');
            loadOpenMatches(ownerId: ownerId);
          },
        )
        .subscribe();
        
    if (!TableAvailability.isDisabled('match_players')) {
      _participantsSub = _supabase
          .channel('public:match_players')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'match_players',
            callback: (payload) {
              debugPrint('[Match] Real-time update detected: match_players');
              // Someone joined a slot
              loadOpenMatches(ownerId: ownerId);
            },
          )
          .subscribe();
    }
  }

  void _unsubscribeFromMatches() {
    _matchesSubscription?.unsubscribe();
    _matchesSubscription = null;
    _participantsSub?.unsubscribe();
    _participantsSub = null;
  }

  @override
  void dispose() {
    _unsubscribeFromMatches();
    super.dispose();
  }

  // ── XP Calculation Engine ───────────────────────────
  Future<List<String>> _calculateAndApplyElo(String matchId, int setsPlayed) async {
    if (TableAvailability.isDisabled('match_players')) return const [];
    final List<String> levelUpMessages = [];
    try {
      final teamData = await _supabase.from('match_results').select('team_a_score, team_b_score').eq('match_id', matchId).single();
      
      final scoreA = List<int>.from(teamData['team_a_score'] ?? [0]);
      final scoreB = List<int>.from(teamData['team_b_score'] ?? [0]);
      
      int teamAWins = 0;
      int teamBWins = 0;
      final maxSets = setsPlayed;
      
      for (int i = 0; i < maxSets; i++) {
        final a = i < scoreA.length ? scoreA[i] : 0;
        final b = i < scoreB.length ? scoreB[i] : 0;
        if (a > b) {
          teamAWins++;
        } else if (b > a) teamBWins++;
      }
      final bool teamAWon = teamAWins > teamBWins;
      
      final playersData = await _supabase.from('match_players').select('user_id, team').eq('match_id', matchId);
      final List<String> teamAIds = [];
      final List<String> teamBIds = [];
      
      for (final p in (playersData as List)) {
        final id = p['user_id'] as String;
        final team = p['team'] as String? ?? 'A'; 
        if (team == 'A' || team == 'Team A') {
          teamAIds.add(id);
        } else {
          teamBIds.add(id);
        }
      }
      
      // If team field is missing, split first 2 as A, last 2 as B
      if (teamAIds.isEmpty && teamBIds.isEmpty) {
        final allIds = (playersData as List).map((e) => e['user_id'] as String).toList();
        teamAIds.addAll(allIds.take((allIds.length / 2).round()));
        teamBIds.addAll(allIds.skip(teamAIds.length));
      }

      final allIds = [...teamAIds, ...teamBIds];
      final profiles = await _supabase.from('profiles').select('id, display_name, elo_rating, xp_total, wins, total_matches').inFilter('id', allIds);
      final profileMap = { for (final p in (profiles as List)) p['id'] as String: p };

      for (final id in allIds) {
        final p = profileMap[id];
        if (p == null) continue;
        
        final currentElo = (p['elo_rating'] as int? ?? 1000);
        final currentXp = (p['xp_total'] as int? ?? currentElo);
        final matchesPlayed = (p['total_matches'] as int? ?? 0);
        final isWinner = (teamAIds.contains(id) && teamAWon) || (teamBIds.contains(id) && !teamAWon);
        
        // --- NEW XP LOGIC ---
        // (Win 10 / Loss 5) * sets_played
        final int xpDelta = (isWinner ? 10 : 5) * setsPlayed;
        int newElo = currentElo + xpDelta;
        int newXp = currentXp + xpDelta;

        debugPrint('[XP] Player $id: XP $currentXp -> $newXp (+$xpDelta)');
        
        // Level up detection
        final currentTier = TierHelper.getTier(currentXp);
        final newTier = TierHelper.getTier(newXp);
        if (newTier.index > currentTier.index) {
          final name = p['display_name'] as String? ?? 'Người chơi';
          levelUpMessages.add('🌟 $name đã thăng hạng lên ${TierHelper.getTierName(newTier)}!');
        }
        
        await _supabase.from('profiles').update({
          'elo_rating': newElo,
          'xp_total': newXp,
          'total_matches': matchesPlayed + 1,
          'wins': (p['wins'] as int? ?? 0) + (isWinner ? 1 : 0),
        }).eq('id', id);
        
        if (isWinner) await _checkAchievements(id);
      }
    } catch (e) {
      debugPrint('[XP Engine] Error: $e');
    }
    return levelUpMessages;
  }

  // ── Achievement auto-trigger ──────────────────────────────────
  Future<void> _checkAchievements(String userId) async {
    try {
      final profile = await _supabase
          .from('profiles')
          .select('wins, elo_rating')
          .eq('id', userId)
          .single();
      final wins = (profile['wins'] as int?) ?? 0;
      final elo = (profile['elo_rating'] as int?) ?? 1000;

      // Milestone notifications
      final milestones = <int, String>{
        1: '🎉 First Win! You won your first match!',
        10: '🏅 10 Wins! You\'re on a roll!',
        25: '🔥 25 Wins! Incredible streak!',
        50: '🏆 50 Wins! Legendary player!',
      };
      if (milestones.containsKey(wins)) {
        await NotificationProvider.addNotification(
          userId: userId,
          type: 'achievement',
          title: '🏅 Thành tích mới',
          body: milestones[wins],
          entityType: 'profile',
          entityId: userId,
        );
      }

      final eloMilestones = <int, String>{
        1100: '🥈 Silver Rank achieved! ELO 1100+',
        1200: '🥇 Gold Rank! ELO 1200+ reached!',
        1400: '💎 Platinum Rank! ELO 1400+',
        1600: '💠 Diamond Rank! You\'re elite!',
      };
      for (final entry in eloMilestones.entries) {
        // Only fire once (check range to avoid spam)
        if (elo >= entry.key && elo < entry.key + 20) {
          await NotificationProvider.addNotification(
            userId: userId,
            type: 'achievement',
            title: '🏆 Thứ hạng mới',
            body: entry.value,
            entityType: 'profile',
            entityId: userId,
          );
          break;
        }
      }
    } catch (e) {
      debugPrint('[Match] achievements: $e');
    }
  }

  // ── Private helpers ──────────────────────────────────────────
  Future<void> _notifyMatchJoin(String matchId, String joinerUserId) async {
    try {
      final match = await _supabase
          .from('matches')
          .select('host_id')
          .eq('id', matchId)
          .single();
      final hostId = match['host_id'] as String?;
      if (hostId == null || hostId == joinerUserId) return;
      final joiner = await _supabase
          .from('profiles')
          .select('display_name, avatar_url')
          .eq('id', joinerUserId)
          .maybeSingle();
      final name = joiner?['display_name'] as String? ?? 'Someone';
      final avatar = joiner?['avatar_url'] as String?;

      await NotificationProvider.addNotification(
        userId: hostId,
        type: 'match',
        title: '🏓 Thách đấu',
        body: '$name đã tham gia trận đấu của bạn!',
        actorId: joinerUserId,
        actorName: name,
        actorAvatar: avatar,
        entityType: 'match',
        entityId: matchId,
      );
    } catch (e) {
      debugPrint('[Match] notifyJoin: $e');
    }
  }

  Future<void> _notifyMatchComplete(String matchId) async {
    if (TableAvailability.isDisabled('match_players')) return;
    try {
      final players = await _supabase
          .from('match_players')
          .select('user_id')
          .eq('match_id', matchId);
      for (final p in (players as List)) {
        final pid = p['user_id'] as String?;
        if (pid == null) continue;
        await NotificationProvider.addNotification(
          userId: pid,
          type: 'match',
          title: '✅ Trận đấu hoàn thành',
          body: 'Trận đấu đã kết thúc! Chỉ số ELO của bạn đã được cập nhật.',
          entityType: 'match',
          entityId: matchId,
        );
      }
    } catch (e) {
      debugPrint('[Match] notifyComplete: $e');
    }
  }

  Future<void> _notifyMatchPending(String matchId, String reporterId) async {
    if (TableAvailability.isDisabled('match_players')) return;
    try {
      final players = await _supabase.from('match_players').select('user_id').eq('match_id', matchId);
      for (final p in (players as List)) {
        final pid = p['user_id'] as String?;
        if (pid == null || pid == reporterId) continue;
        await NotificationProvider.addNotification(
          userId: pid,
          type: 'match',
          title: '⏳ Chờ xác nhận tỉ số',
          body: 'Đối thủ đã báo cáo kết quả. Vui lòng vào kiểm tra và xác nhận hoặc khiếu nại.',
          entityType: 'match',
          entityId: matchId,
        );
      }
    } catch (_) {}
  }

  Future<void> _notifyMatchDisputed(String matchId, String reason, String disputerId) async {
    try {
      // 1. Notify reporter
      final match = await _supabase.from('matches').select('reported_by, court_id').eq('id', matchId).single();
      final reporterId = match['reported_by'] as String?;
      if (reporterId != null) {
        await NotificationProvider.addNotification(
          userId: reporterId,
          type: 'match',
          title: '⚠️ Trận đấu bị khiếu nại',
          body: 'Đối thủ không đồng ý với tỉ số bạn báo. Lý do: $reason',
          entityType: 'match',
          entityId: matchId,
        );
      }

      // 2. Notify Court Owner
      final courtId = match['court_id'] as String?;
      if (courtId != null) {
        final court = await _supabase.from('courts').select('owner_id').eq('id', courtId).single();
        final ownerId = court['owner_id'] as String?;
        if (ownerId != null) {
          await NotificationProvider.addNotification(
            userId: ownerId,
            type: 'admin',
            title: '⚖️ Cần trọng tài',
            body: 'Có một trận đấu tại sân của bạn đang bị tranh chấp tỉ số.',
            entityType: 'match',
            entityId: matchId,
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _notifyMatchResolved(String matchId, String resolverId) async {
    if (TableAvailability.isDisabled('match_players')) return;
    try {
      final players = await _supabase.from('match_players').select('user_id').eq('match_id', matchId);
      for (final p in (players as List)) {
        final pid = p['user_id'] as String?;
        if (pid == null) continue;
        await NotificationProvider.addNotification(
          userId: pid,
          type: 'match',
          title: '🏁 Đã có phán quyết',
          body: 'Chủ sân đã đưa ra phán quyết cuối cùng cho trận đấu của bạn.',
          entityType: 'match',
          entityId: matchId,
        );
      }
    } catch (_) {}
  }

  Future<bool> updateMatchStatus(String matchId, String newStatus) async {
    try {
      await _supabase.from('matches').update({'status': newStatus}).eq('id', matchId);
      await loadOpenMatches();
      return true;
    } catch (e) {
      debugPrint('[Match] updateMatchStatus: $e');
      return false;
    }
  }
}
