import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import '../data/models/match_model.dart';
import '../core/utils/proximity_helper.dart';
import '../../utils/tier_helper.dart';
import 'notification_provider.dart';
import '../core/services/app_sound_service.dart';
import '../core/services/table_availability.dart';
import 'package:flutter/foundation.dart';
import '../core/constants/app_strings.dart';
import 'dart:async';

class MatchProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  static const Set<String> _activePlayerStatuses = {
    'main',
    'pending_payment',
    'confirmed',
    'payment_rejected',
  };
  static const Set<String> _activeMatchStatuses = {
    'open',
    'full',
    'pending_confirmation',
    'in_progress',
  };

  void _logActiveMatchBlock(String source, Map<String, dynamic> payload) {
    debugPrint('[Match][active-block][$source] $payload');
  }
  List<MatchModel> _openMatches = [];
  List<MatchModel> _myMatches = [];
  bool _isLoading = false;
  bool _isLoadingOpenMatches = false;
  bool _isLoadingMyMatches = false;
  bool _isSimulatingDispute = false;
  String? _error;
  RealtimeChannel? _matchesSubscription;
  RealtimeChannel? _participantsSub;
  Timer? _realtimeDebounce;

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

  String _openMatchesSelect() {
    return '*, profiles!matches_host_id_fkey(display_name), courts!inner(id, name, image_url, latitude, longitude, owner_id), match_results(team_a_score, team_b_score, sets_played)';
  }

  String _myMatchesSelect() {
    return '*, profiles!matches_host_id_fkey(display_name), courts(id, name, image_url, latitude, longitude, owner_id), match_results(team_a_score, team_b_score, sets_played)';
  }

  void _debugLogMatchRows(
    String label,
    List rows, {
    String? ownerId,
  }) {
    final sample = rows.take(5).map((raw) {
      final row = Map<String, dynamic>.from(raw as Map);
      final metadata =
          Map<String, dynamic>.from((row['metadata'] as Map?) ?? const {});
      final players = (row['match_players'] as List? ?? const [])
          .map((playerRaw) {
            final player = Map<String, dynamic>.from(playerRaw as Map);
            return {
              'user_id': player['user_id']?.toString(),
              'status': player['status']?.toString(),
              'slot_number': player['slot_number'],
            };
          })
          .toList();
      return {
        'id': row['id']?.toString(),
        'host_id': row['host_id']?.toString(),
        'owner_id': (row['courts'] as Map?)?['owner_id']?.toString(),
        'title': metadata['title']?.toString(),
        'status': row['status']?.toString(),
        'players_count': players.length,
        'players': players,
      };
    }).toList();
    print('[Match][$label] ownerId=$ownerId rows=${rows.length} sample=$sample');
  }

  Future<List<Map<String, dynamic>>> _hydrateMatchPlayers(
    List<Map<String, dynamic>> matches,
  ) async {
    if (matches.isEmpty || TableAvailability.isDisabled('match_players')) {
      return matches;
    }

    final matchIds = matches
        .map((match) => match['id']?.toString())
        .whereType<String>()
        .toList();
    if (matchIds.isEmpty) return matches;

    try {
      final rows = await _supabase
          .from('match_players')
          .select('*, profiles(display_name, avatar_url)')
          .inFilter('match_id', matchIds);
      final grouped = <String, List<Map<String, dynamic>>>{};
      int totalFound = 0;
      int pendingFound = 0;
      for (final row in (rows as List)) {
        final player = Map<String, dynamic>.from(row as Map);
        final matchId = player['match_id']?.toString();
        if (matchId == null || matchId.isEmpty) continue;
        
        totalFound++;
        if ((player['status']?.toString() ?? '').toLowerCase() == 'pending_payment') {
          pendingFound++;
        }
        
        grouped.putIfAbsent(matchId, () => <Map<String, dynamic>>[]).add(player);
      }
      debugPrint('[Match] Hydrated $totalFound players across ${matchIds.length} matches. Pending: $pendingFound');

      return matches.map((match) {
        final id = match['id']?.toString();
        return {
          ...match,
          'match_players': id == null ? const [] : (grouped[id] ?? const []),
        };
      }).toList();
    } catch (e) {
      TableAvailability.markMissingIfNeeded(e, 'match_players');
      debugPrint('[Match] _hydrateMatchPlayers failed: $e');
      return matches;
    }
  }

  Future<Map<String, String?>> _loadMatchStakeholders(String matchId) async {
    final row = await _supabase
        .from('matches')
        .select('host_id, courts(owner_id)')
        .eq('id', matchId)
        .single();
    final court = Map<String, dynamic>.from((row['courts'] as Map?) ?? const {});
    return {
      'host_id': row['host_id']?.toString(),
      'owner_id': court['owner_id']?.toString(),
    };
  }

  Future<bool> _canManageMatch(String matchId, String userId) async {
    final stakeholders = await _loadMatchStakeholders(matchId);
    return stakeholders['host_id'] == userId || stakeholders['owner_id'] == userId;
  }

  bool canManageMatchForUser(MatchModel match, String? userId) {
    if (userId == null) return false;
    return match.hostId == userId || match.courtOwnerId == userId;
  }

  Future<bool> _hasCourtTimeConflict(
    String? courtId,
    DateTime matchTime, {
    int durationMinutes = 60,
    String? excludeMatchId,
  }) async {
    if (courtId == null) return false;
    final newStart = matchTime;
    final newEnd = matchTime.add(Duration(minutes: durationMinutes));
    final lookupStart = newStart.subtract(const Duration(hours: 6));

    final bookingRows = await _supabase
        .from('bookings')
        .select('id, booking_time, end_time, duration_minutes')
        .eq('court_id', courtId)
        .lt('booking_time', newEnd.toIso8601String())
        .gte('booking_time', lookupStart.toIso8601String())
        .inFilter('status', ['pending', 'confirmed'])
        .limit(20);
    for (final row in bookingRows as List) {
      final booking = Map<String, dynamic>.from(row as Map);
      final bookingStart =
          DateTime.tryParse(booking['booking_time'] as String? ?? '');
      if (bookingStart == null) continue;
      final bookingDuration =
          (booking['duration_minutes'] as num?)?.toInt() ?? 60;
      final bookingEnd =
          DateTime.tryParse(booking['end_time'] as String? ?? '') ??
              bookingStart.add(Duration(minutes: bookingDuration));
      if (bookingStart.isBefore(newEnd) && bookingEnd.isAfter(newStart)) {
        return true;
      }
    }

    var matchQuery = _supabase
        .from('matches')
        .select('id, match_time, metadata')
        .eq('court_id', courtId)
        .lt('match_time', newEnd.toIso8601String())
        .gte('match_time', lookupStart.toIso8601String())
        .inFilter('status', [
      'open',
      'full',
      'in_progress',
      'pending_confirmation',
    ]);
    if (excludeMatchId != null) {
      matchQuery = matchQuery.neq('id', excludeMatchId);
    }
    final matchRows = await matchQuery.limit(20);
    for (final row in matchRows as List) {
      final match = Map<String, dynamic>.from(row as Map);
      final existingStart =
          DateTime.tryParse(match['match_time'] as String? ?? '');
      if (existingStart == null) continue;
      final metadata =
          Map<String, dynamic>.from((match['metadata'] as Map?) ?? const {});
      final existingDuration =
          (metadata['duration_minutes'] as num?)?.toInt() ?? 60;
      final existingEnd =
          existingStart.add(Duration(minutes: existingDuration));
      if (existingStart.isBefore(newEnd) && existingEnd.isAfter(newStart)) {
        return true;
      }
    }
    return false;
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
    if (_isLoadingOpenMatches) return;
    _isLoadingOpenMatches = true;
    _isLoading = true;
    notifyListeners();
    try {
      var query = _supabase
          .from('matches')
          .select(_openMatchesSelect());

      if (ownerId != null) {
        query = query.eq('courts.owner_id', ownerId);
      }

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
      final rows = (data as List)
          .map((j) => Map<String, dynamic>.from(j as Map))
          .toList();
      if (ownerId != null) {
        _debugLogMatchRows('loadOpenMatches.raw', rows, ownerId: ownerId);
      }
      final hydrated = await _hydrateMatchPlayers(rows);
      if (ownerId != null) {
        _debugLogMatchRows(
          'loadOpenMatches.hydrated',
          hydrated,
          ownerId: ownerId,
        );
      }
      _openMatches = hydrated.map(MatchModel.fromJson).toList();
    } catch (e) {
      _error = e.toString();
      debugPrint('[Match] loadOpen: $e');
    } finally {
      _isLoadingOpenMatches = false;
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMyMatches(String userId) async {
    if (_isLoadingMyMatches) return;
    _isLoadingMyMatches = true;
    try {
      debugPrint('[Match] loadMyMatches using host_id for user=$userId');
      final hosted = await _supabase
          .from('matches')
          .select(_myMatchesSelect())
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
                .select(_myMatchesSelect())
                .inFilter('id', matchIds)
                .order('created_at', ascending: false);
          }
        } catch (e) {
          TableAvailability.markMissingIfNeeded(e, 'match_players');
        }
      }

      final all = [...(hosted as List), ...joined];
      final seen = <String>{};
      final deduped = all
          .where((j) => seen.add((j as Map)['id'] as String))
          .map((j) => Map<String, dynamic>.from(j as Map))
          .toList();
      final hydrated = await _hydrateMatchPlayers(deduped);
      _debugLogMatchRows('loadMyMatches.hydrated', hydrated, ownerId: userId);
      final pendingCount = hydrated.fold<int>(
        0,
        (sum, match) =>
            sum +
            ((match['match_players'] as List? ?? const [])
                .where((player) =>
                    (player as Map)['status']?.toString() == 'pending_payment')
                .length),
      );
      debugPrint(
        '[Match] loadMyMatches host_id=$userId hosted=${(hosted as List).length} joined=${joined.length} total=${hydrated.length} pending_payment=$pendingCount',
      );
      _myMatches = hydrated
          .map(MatchModel.fromJson)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      notifyListeners();
    } catch (e) {
      debugPrint('[Match] loadMy: $e');
    } finally {
      _isLoadingMyMatches = false;
    }
  }

  Future<MatchModel?> fetchMatchById(String matchId) async {
    try {
      final row = await _supabase
          .from('matches')
          .select(_myMatchesSelect())
          .eq('id', matchId)
          .maybeSingle();
      if (row == null) return null;
      final hydrated = await _hydrateMatchPlayers(
        [Map<String, dynamic>.from(row as Map)],
      );
      if (hydrated.isEmpty) return null;
      return MatchModel.fromJson(hydrated.first);
    } catch (e) {
      debugPrint('[Match] fetchMatchById: $e');
      return null;
    }
  }

  Future<bool> createMatch({
    required String hostId,
    String? courtId,
    required DateTime matchTime,
    String? title,
    String? matchType,
    String? skillLevel,
    String? genderRule,
    String? mode,
    String? notes,
    String? imageUrl,
    int capacity = 2,
    double pricePerSlot = 0.0,
    int durationMinutes = 120,
  }) async {
    try {
      if (await _hasCourtTimeConflict(
        courtId,
        matchTime,
        durationMinutes: durationMinutes,
      )) {
        _error = 'Khung gio nay da duoc dat hoac co room khac su dung.';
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
              'gender_rule': genderRule,
              'mode': mode ?? _inferModeFromCapacity(capacity),
              'notes': notes,
              'duration_minutes': durationMinutes,
              'min_required_players': capacity >= 2 ? 2 : 1,
              if (imageUrl != null) 'image_url': imageUrl,
            },
          })
          .select()
          .single();

      if (!TableAvailability.isDisabled('match_players')) {
        try {
          await _supabase
              .from('match_players')
              .insert({
                'match_id': data['id'],
                'user_id': hostId,
                'slot_number': 1, // Host always gets slot 1 by default
                'status': 'main'
              });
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
    String? genderRule,
    String? mode,
    String? notes,
    String? imageUrl,
    int? capacity,
    double? pricePerSlot,
    DateTime? matchTime,
    int? durationMinutes,
  }) async {
    try {
      final updates = <String, dynamic>{};
      if (matchTime != null) {
        updates['match_time'] = matchTime.toIso8601String();
      }
      if (capacity != null) updates['capacity'] = capacity;
      if (pricePerSlot != null) updates['price_per_slot'] = pricePerSlot;

      final existing = await _supabase
          .from('matches')
          .select('court_id, match_time, metadata')
          .eq('id', matchId)
          .single();
      final currentMatchTime =
          DateTime.tryParse(existing['match_time'] as String? ?? '');
      final metadata = Map<String, dynamic>.from(
        (existing['metadata'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
      final effectiveMatchTime = matchTime ?? currentMatchTime;
      final effectiveDurationMinutes =
          durationMinutes ?? (metadata['duration_minutes'] as num?)?.toInt() ?? 60;
      if (effectiveMatchTime != null &&
          await _hasCourtTimeConflict(
            existing['court_id'] as String?,
            effectiveMatchTime,
            durationMinutes: effectiveDurationMinutes,
            excludeMatchId: matchId,
          )) {
        _error = 'Khung gio nay da duoc dat hoac co room khac su dung.';
        return false;
      }
      if (title != null) metadata['title'] = title;
      if (matchType != null) metadata['match_type'] = matchType;
      if (skillLevel != null) metadata['skill_level'] = skillLevel;
      if (genderRule != null) metadata['gender_rule'] = genderRule;
      if (mode != null) metadata['mode'] = mode;
      if (notes != null) metadata['notes'] = notes;
      if (durationMinutes != null) {
        metadata['duration_minutes'] = durationMinutes;
      }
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

      final matchData = matchRes;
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
      final role =
          (user?.userMetadata?['role'] as String?)?.toLowerCase().trim() ??
              'player';
      if (role != 'player' && role != 'owner' && role != 'admin') {
        _error = 'Châm nhận: Chỉ người dùng hợp lệ mới có thể tham gia.';
        return false;
      }

      // Already Joined
      if (players.any((p) => p['user_id'] == userId)) {
        _error = 'Bạn đã tham gia trận đấu này rồi.';
        return false;
      }

      final remoteBlockingMatch = await _findRemoteActiveBlockingMatch(
        userId,
        exceptMatchId: matchId,
      );
      if (remoteBlockingMatch != null) {
        _logActiveMatchBlock('joinMatch.remote-precheck', {
          'currentMatchId': matchId,
          'userId': userId,
          ...remoteBlockingMatch,
        });
        _error = AppStrings.alreadyInOtherMatch;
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

      // 3. Perform Join using the Social RPC to ensure slot assignment and waitlist logic
      final result = await joinSocialMatch(
        matchId: matchId,
        userId: userId,
        slotNumber: null, // Auto-assign slot
      );

      if (result['success'] != true) {
        _error = result['message'] as String? ?? 'Could not join match.';
        return false;
      }

      await loadOpenMatches();
      await loadMyMatches(userId);
      AppSoundService.play(AppSound.matchJoined);
      return true;
    } catch (e) {
      _error = 'Lỗi tham gia: $e';
      debugPrint('[Match] join: $e');
      return false;
    }
  }

  bool _canJoinLevel(int elo, String? skillLevel) {
    if (skillLevel == null || skillLevel == 'Open' || skillLevel.isEmpty) {
      return true;
    }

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
  (bool, String) canJoinMatch(MatchModel match,
      {int? playerElo, String? userId}) {
    if (match.status == 'completed' || match.status == 'cancelled') {
      return (false, 'Trận đấu đã kết thúc hoặc bị hủy.');
    }
    if (match.isFull && !match.isSocial) {
      return (false, 'Trận đấu đã đầy.');
    }
    if (userId != null) {
      final status = getUserMatchStatus(match, userId);
      if (status != null) {
        return (false, 'Bạn đã ở trong trận này');
      }
    }
    if (playerElo != null && !match.isSocial) {
      // Social match has its own waitlist logic
      final reqLevel = match.skillLevel;
      if (!_canJoinLevel(playerElo, reqLevel)) {
        return (false, 'Trình độ không phù hợp ($reqLevel).');
      }
    }
    return (true, '');
  }

  String? getUserMatchStatus(MatchModel match, String userId) {
    if (match.playerProfiles.isEmpty) return null;
    int waitlistIndex = 0;
    for (final p in match.playerProfiles) {
      final status = p['status'] as String? ?? 'main';
      final pUserId = (p['user_id'] ?? (p['profiles'] as Map?)?['id'])?.toString();
      
      if (status == 'waitlist') {
        waitlistIndex++;
        if (pUserId == userId) return 'waitlist_$waitlistIndex';
      } else if (pUserId == userId) {
        return status;
      }
    }
    return null;
  }

  (bool, String) joinActionState(MatchModel match,
      {int? playerElo, String? userId}) {
    if (match.status != 'open') {
      return switch (match.status) {
        'full' => match.isSocial ? (true, '') : (false, 'Đã đầy'),
        'in_progress' => (false, 'Đang diễn ra'),
        'pending_confirmation' => (false, 'Chờ xác nhận'),
        'disputed' => (false, 'Đang tranh chấp'),
        'cancelled' => (false, 'Đã hủy'),
        'completed' => (false, 'Đã kết thúc'),
        _ => (false, 'Không khả dụng'),
      };
    }
    if (match.isFull && !match.isSocial) {
      return (false, 'Đã đầy');
    }
    if (userId != null) {
      final status = getUserMatchStatus(match, userId);
      if (status != null) {
        return (false, 'Bạn đã ở trong trận này');
      }
    }
    if (userId != null) {
      final blockingLocalMatch =
          _findLocalActiveBlockingMatch(userId, exceptMatchId: match.id);
      if (blockingLocalMatch != null) {
        _logActiveMatchBlock('joinActionState.local', {
          'currentMatchId': match.id,
          'currentMatchTitle': match.title,
          'userId': userId,
          ...blockingLocalMatch,
        });
        return (false, 'Bạn đang ở trận khác');
      }
    }
    if (playerElo != null && !_canJoinLevel(playerElo, match.skillLevel)) {
      return (false, 'Không phù hợp trình độ');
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

      final matchData = matchRes;
      final playerElo = (profileRes['elo_rating'] as num?)?.toInt() ?? 1000;
      final metadata = matchData['metadata'] as Map<String, dynamic>? ?? {};
      final reqLevel = metadata['skill_level'] as String?;

      if (!_canJoinLevel(playerElo, reqLevel)) {
        return {
          'success': false,
          'message': 'Trình độ của bạn không phù hợp với trận này ($reqLevel).'
        };
      }

      if (matchData['status'] == 'completed' ||
          matchData['status'] == 'cancelled') {
        return {
          'success': false,
          'message': 'Trận đấu đã kết thúc hoặc bị hủy.'
        };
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
        return {
          'success': false,
          'message':
              'Vị trí này vừa bị người khác chọn. Hệ thống đã thêm bạn vào danh sách chờ.'
        };
      } else if (result == 'waitlist') {
        await loadOpenMatches();
        return {
          'success': true,
          'message': 'Đã tham gia dự bị (Waitlist).',
          'status': 'waitlist'
        };
      } else if (result == 'main') {
        await loadOpenMatches();
        AppSoundService.play(AppSound.matchJoined);
        return {
          'success': true,
          'message': 'Chiếm vị trí thành công!',
          'status': 'main'
        };
      }
      return {'success': false, 'message': 'Failed: $result'};
    } catch (e) {
      debugPrint('[Match] joinSocialMatch error: $e');
      final errStr = e.toString();
      // Map known backend business rule errors (P0001) to readable messages
      if (errStr.contains('Player already in active match') ||
          errStr.contains('already in active match')) {
        _logActiveMatchBlock('joinSocialMatch.backend', {
          'currentMatchId': matchId,
          'userId': userId,
          'error': errStr,
        });
        return {
          'success': false,
          'message': 'Bạn đang tham gia một trận khác. Hãy rời trận đó trước.'
        };
      }
      if (errStr.contains('already joined') || errStr.contains('already in this match')) {
        return {'success': false, 'message': 'Bạn đã tham gia trận đấu này rồi.'};
      }
      if (errStr.contains('match is full') || errStr.contains('capacity')) {
        return {'success': false, 'message': 'Trận đấu đã đầy.'};
      }
      if (errStr.contains('match not found') || errStr.contains('does not exist')) {
        return {'success': false, 'message': 'Trận đấu không tồn tại.'};
      }
      // Generic fallback only for true network/server errors
      return {'success': false, 'message': 'Không thể tham gia. Vui lòng thử lại.'};
    }
  }

  Future<bool> leaveMatch(String matchId, String userId) async {
    if (TableAvailability.isDisabled('match_players')) return false;
    _error = null;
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
      await _notifyMatchLeave(matchId, userId);
      // Loop promote to fill all free slots from waitlist
      String? promoted;
      do {
        promoted = await _tryPromoteWaitlist(matchId);
      } while (promoted != null);
      await loadOpenMatches();
      await loadMyMatches(userId);
      return true;
    } catch (e) {
      _error = _friendlyJoinLeaveError(
        e,
        fallback: 'Không thể rời trận lúc này.',
      );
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

  bool _hasLocalActiveMatch(String userId, {String? exceptMatchId}) {
    final blockingMatch =
        _findLocalActiveBlockingMatch(userId, exceptMatchId: exceptMatchId);
    if (blockingMatch != null) {
      _logActiveMatchBlock('local-check', {
        'userId': userId,
        'currentMatchId': exceptMatchId,
        ...blockingMatch,
      });
    }
    return blockingMatch != null;
  }


  // ─── WAITLIST: Auto-Promote ────────────────────────────────────────────────
  // Calls the DB RPC that atomically promotes the first waitlist user
  // to the lowest free main slot.
  Future<String?> _tryPromoteWaitlist(String matchId) async {
    try {
      final result = await _supabase.rpc(
        'promote_waitlist_slot',
        params: {'p_match_id': matchId},
      );
      final promoted = result?.toString();
      debugPrint('[Waitlist] promote result: $promoted');

      if (promoted != null &&
          !['match_not_found', 'still_full', 'no_free_slot', 'no_waitlist', 'conflict']
              .contains(promoted)) {
        // promoted is the UUID of the user who got the slot
        await NotificationProvider.addNotification(
          userId: promoted,
          type: 'match',
          title: 'Bạn đã được lên slot!',
          body: 'Bạn đã được chuyển lên slot chính trong trận đấu.',
          entityType: 'match',
          entityId: matchId,
        );
        return promoted;
      }
    } catch (e) {
      debugPrint('[Waitlist] promote error: $e');
    }
    return null;
  }

  // ─── WAITLIST: Stale Timeout ───────────────────────────────────────────────
  // Call on match-screen entry / refresh. Removes timed-out rows then
  // triggers auto-promote for freed main slots.
  //
  // Thresholds:  main=15min  pending_payment=30min  waitlist=120min
  static const int _kMainStaleMin     = 15;
  static const int _kPendingStaleMin  = 30;
  static const int _kWaitlistStaleMin = 120;
  static const int _kRejectedStaleMin = 15;

  // Throttle: only run stale check once per 60s per match
  final _staleCheckCache = <String, DateTime>{};

  Future<void> checkAndExpireStaleSlots(String matchId) async {
    final last = _staleCheckCache[matchId];
    if (last != null && DateTime.now().difference(last).inSeconds < 60) return;
    _staleCheckCache[matchId] = DateTime.now();

    try {
      final now  = DateTime.now().toUtc();
      final rows = await _supabase
          .from('match_players')
          .select('user_id, status, joined_at')
          .eq('match_id', matchId);

      bool anyMainFreed = false;

      for (final row in (rows as List)) {
        final status   = row['status']    as String? ?? 'main';
        final joinedAt = row['joined_at'] != null
            ? DateTime.tryParse(row['joined_at'] as String)?.toUtc()
            : null;

        if (joinedAt == null) continue;

        final ageMin = now.difference(joinedAt).inMinutes;
        final int threshold;
        switch (status) {
          case 'main':             threshold = _kMainStaleMin;     break;
          case 'pending_payment':  threshold = _kPendingStaleMin;  break;
          case 'payment_rejected': threshold = _kRejectedStaleMin; break;
          case 'waitlist':         threshold = _kWaitlistStaleMin; break;
          default: continue;
        }

        if (ageMin >= threshold) {
          debugPrint('[Stale] Removing $status row for ${row['user_id']} (${ageMin}min old)');
          await _supabase
              .from('match_players')
              .delete()
              .eq('match_id', matchId)
              .eq('user_id', row['user_id'] as String)
              .eq('status', status); // guard: only delete if status unchanged

          if (status == 'main' || status == 'pending_payment' || status == 'payment_rejected') {
            anyMainFreed = true;
          }
        }
      }

      if (anyMainFreed) {
        String? promoted;
        do {
          promoted = await _tryPromoteWaitlist(matchId);
        } while (promoted != null);
        await loadOpenMatches();
      }
    } catch (e) {
      debugPrint('[Stale] checkAndExpireStaleSlots error: $e');
    }
  }

  String _inferModeFromCapacity(int capacity) {
    if (capacity <= 2) return '1v1';
    if (capacity <= 4) return '2v2';
    if (capacity <= 6) return '3v3';
    return '4v4';
  }

  Future<bool> _hasRemoteActiveMatch(String userId,
      {String? exceptMatchId}) async {
    final blockingMatch = await _findRemoteActiveBlockingMatch(
      userId,
      exceptMatchId: exceptMatchId,
    );
    if (blockingMatch != null) {
      _logActiveMatchBlock('remote-check', {
        'userId': userId,
        'currentMatchId': exceptMatchId,
        ...blockingMatch,
      });
    }
    return blockingMatch != null;
  }

  Map<String, dynamic>? _findLocalActiveBlockingMatch(String userId,
      {String? exceptMatchId}) {
    for (final match in _myMatches) {
      if (match.id == exceptMatchId) continue;
      final matchedPlayer = match.playerProfiles.cast<Map?>().firstWhere(
            (player) => player?['user_id']?.toString() == userId,
            orElse: () => null,
          );
      if (matchedPlayer == null) continue;
      final playerStatus = matchedPlayer['status']?.toString() ?? 'main';
      final matchStatus = match.status;
      if (!_activePlayerStatuses.contains(playerStatus) ||
          !_activeMatchStatuses.contains(matchStatus)) {
        continue;
      }
      return {
        'blockingMatchId': match.id,
        'blockingMatchStatus': matchStatus,
        'blockingPlayerStatus': playerStatus,
        'blockingMatchTitle': match.title,
      };
    }
    return null;
  }

  Future<Map<String, dynamic>?> _findRemoteActiveBlockingMatch(String userId,
      {String? exceptMatchId}) async {
    final joined = await _supabase
        .from('match_players')
        .select('match_id,status,matches!inner(id,status,metadata)')
        .eq('user_id', userId)
        .inFilter('status', _activePlayerStatuses.toList())
        .limit(10);
    for (final rawRow in (joined as List)) {
      final row = Map<String, dynamic>.from(rawRow as Map);
      final matchId = row['match_id']?.toString();
      final playerStatus = row['status']?.toString();
      final match = row['matches'];
      final matchMap =
          match is Map ? Map<String, dynamic>.from(match) : null;
      final matchStatus = matchMap?['status']?.toString();
      if (matchId == null || matchId == exceptMatchId) {
        continue;
      }
      if (_activeMatchStatuses.contains(matchStatus)) {
        return {
          'blockingMatchId': matchId,
          'blockingMatchStatus': matchStatus,
          'blockingPlayerStatus': playerStatus,
          'blockingMatchTitle': matchMap?['metadata'] is Map
              ? (matchMap?['metadata'] as Map)['title']?.toString()
              : null,
        };
      }
    }
    return null;
  }

  bool _isUserAlreadyInMatch(MatchModel match, String userId) {
    return getUserMatchStatus(match, userId) != null;
  }

  bool _matchHasActivePlayer(MatchModel match, String userId) {
    return match.playerProfiles.any((player) {
      final playerId = player['user_id']?.toString();
      final status = player['status']?.toString() ?? 'main';
      return playerId == userId && _activePlayerStatuses.contains(status);
    });
  }

  int _confirmedPlayerCount(MatchModel match) {
    return match.playerProfiles.where((player) {
      final status = player['status']?.toString() ?? 'main';
      return status == 'confirmed';
    }).length;
  }

  int _pendingPaymentCount(MatchModel match) {
    return match.playerProfiles.where((player) {
      final status = player['status']?.toString() ?? 'main';
      return status == 'pending_payment';
    }).length;
  }

  bool canStartMatch(MatchModel match) {
    if (match.status == 'in_progress' ||
        match.status == 'completed' ||
        match.status == 'cancelled') {
      return false;
    }
    if (_pendingPaymentCount(match) > 0) return false;
    return _confirmedPlayerCount(match) >= match.minRequiredPlayers;
  }

  Future<bool> startMatch(String matchId) async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null || !await _canManageMatch(matchId, userId)) {
        return false;
      }
      final match = await fetchMatchById(matchId);
      if (match == null || !canStartMatch(match)) return false;
      await _supabase
          .from('matches')
          .update({'status': 'in_progress'}).eq('id', matchId);
      await loadOpenMatches();
      await loadMyMatches(userId);
          return true;
    } catch (e) {
      debugPrint('[Match] startMatch: $e');
      return false;
    }
  }

  String _friendlyJoinLeaveError(Object error, {required String fallback}) {
    final raw = error.toString().toLowerCase();
    if (raw.contains('duplicate key') || raw.contains('23505')) {
      return AppStrings.alreadyJoined;
    }
    if (raw.contains('permission') || raw.contains('row-level security')) {
      return 'Ban khong co quyen thuc hien thao tac nay.';
    }
    if (raw.contains('network') ||
        raw.contains('socket') ||
        raw.contains('timeout')) {
      return 'Ket noi dang khong on dinh. Vui long thu lai.';
    }
    return fallback;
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
        'winner_id':
            winnerId ?? (winnerIds.isNotEmpty ? winnerIds.first : null),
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
      await _supabase
          .from('match_results')
          .update({'is_confirmed': true}).eq('match_id', matchId);

      // 2. Mark match as completed
      await _supabase
          .from('matches')
          .update({'status': 'completed'}).eq('id', matchId);

      // 3. Trigger ELO calculation
      final resultData = await _supabase
          .from('match_results')
          .select('sets_played')
          .eq('match_id', matchId)
          .single();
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

  Future<bool> disputeMatchResult(
      String matchId, String reason, String userId) async {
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
      final newMatch = await _supabase
          .from('matches')
          .insert({
            'host_id': userId,
            'court_id': targetCourtId,
            'status': 'open',
            'match_time':
                DateTime.now().add(const Duration(hours: 2)).toIso8601String(),
          })
          .select()
          .single();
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



  void _scheduleRealtimeReload(String? ownerId) {
    debugPrint('[Match] Scheduling realtime reload. ownerId=$ownerId');
    _realtimeDebounce?.cancel();
    _realtimeDebounce = Timer(const Duration(milliseconds: 600), () async {
      debugPrint('[Match] Realtime reload executing now...');
      await loadOpenMatches(ownerId: ownerId);
      if (ownerId != null) {
        await loadMyMatches(ownerId);
      }
      debugPrint('[Match] Realtime reload complete.');
    });
  }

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
            _scheduleRealtimeReload(ownerId);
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
              _scheduleRealtimeReload(ownerId);
            },
          )
          .subscribe();
    }
  }

  void _unsubscribeFromMatches() {
    _realtimeDebounce?.cancel();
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
  Future<List<String>> _calculateAndApplyElo(
      String matchId, int setsPlayed) async {
    if (TableAvailability.isDisabled('match_players')) return const [];
    final List<String> levelUpMessages = [];
    try {
      final teamData = await _supabase
          .from('match_results')
          .select('team_a_score, team_b_score')
          .eq('match_id', matchId)
          .single();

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

      final playersData = await _supabase
          .from('match_players')
          .select('user_id, team')
          .eq('match_id', matchId);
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
        final allIds =
            (playersData as List).map((e) => e['user_id'] as String).toList();
        teamAIds.addAll(allIds.take((allIds.length / 2).round()));
        teamBIds.addAll(allIds.skip(teamAIds.length));
      }

      final allIds = [...teamAIds, ...teamBIds];
      final profiles = await _supabase
          .from('profiles')
          .select('id, display_name, elo_rating, xp_total, wins, total_matches')
          .inFilter('id', allIds);
      final profileMap = {
        for (final p in (profiles as List)) p['id'] as String: p
      };

      for (final id in allIds) {
        final p = profileMap[id];
        if (p == null) continue;

        final currentElo = (p['elo_rating'] as int? ?? 1000);
        final currentXp = (p['xp_total'] as int? ?? currentElo);
        final isWinner = (teamAIds.contains(id) && teamAWon) ||
            (teamBIds.contains(id) && !teamAWon);

        // --- NEW XP LOGIC ---
        // (Win 10 / Loss 5) * sets_played
        final int eloDelta = (isWinner ? 10 : 5) * setsPlayed;
        final int xpDelta = (isWinner ? 10 : 5) * setsPlayed;
        int newXp = currentXp + xpDelta;

        debugPrint('[XP] Player $id: XP $currentXp -> $newXp (+$xpDelta)');

        // Level up detection
        final currentTier = TierHelper.getTier(currentXp);
        final newTier = TierHelper.getTier(newXp);
        if (newTier.index > currentTier.index) {
          final name = p['display_name'] as String? ?? 'Người chơi';
          levelUpMessages.add(
              '🌟 $name đã thăng hạng lên ${TierHelper.getTierName(newTier)}!');
        }

        await _supabase.rpc('rpc_increment_player_stats', params: {
          'p_user_id': id,
          'p_elo_delta': eloDelta,
          'p_xp_delta': xpDelta,
          'p_win_delta': isWinner ? 1 : 0,
          'p_match_delta': 1,
        });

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
      final players = await _supabase
          .from('match_players')
          .select('user_id')
          .eq('match_id', matchId);
      for (final p in (players as List)) {
        final pid = p['user_id'] as String?;
        if (pid == null || pid == reporterId) continue;
        await NotificationProvider.addNotification(
          userId: pid,
          type: 'match',
          title: '⏳ Chờ xác nhận tỉ số',
          body:
              'Đối thủ đã báo cáo kết quả. Vui lòng vào kiểm tra và xác nhận hoặc khiếu nại.',
          entityType: 'match',
          entityId: matchId,
        );
      }
    } catch (_) {}
  }

  Future<void> _notifyMatchDisputed(
      String matchId, String reason, String disputerId) async {
    try {
      // 1. Notify reporter
      final match = await _supabase
          .from('matches')
          .select('reported_by, court_id')
          .eq('id', matchId)
          .single();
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
        final court = await _supabase
            .from('courts')
            .select('owner_id')
            .eq('id', courtId)
            .single();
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
          title: '🏁 Đã có phán quyết',
          body: 'Chủ sân đã đưa ra phán quyết cuối cùng cho trận đấu của bạn.',
          entityType: 'match',
          entityId: matchId,
        );
      }
    } catch (_) {}
  }



  Future<void> _notifyMatchLeave(String matchId, String userId) async {
    try {
      final stakeholders = await _loadMatchStakeholders(matchId);
      final player = await _supabase
          .from('profiles')
          .select('display_name')
          .eq('id', userId)
          .maybeSingle();
      final name = player?['display_name'] as String? ?? 'Nguoi choi';

      final recipients = <String>{
        if (stakeholders['host_id'] != null) stakeholders['host_id']!,
        if (stakeholders['owner_id'] != null) stakeholders['owner_id']!,
      }..remove(userId);

      for (final recipient in recipients) {
        await NotificationProvider.addNotification(
          userId: recipient,
          type: 'match',
          title: 'Player roi match',
          body: '$name da roi tran dau tren san cua ban.',
          actorId: userId,
          actorName: name,
          entityType: 'match',
          entityId: matchId,
        );
      }
    } catch (e) {
      debugPrint('[Match] notifyLeave: $e');
    }
  }

  Future<void> _notifyMatchFull(String matchId) async {
    try {
      final stakeholders = await _loadMatchStakeholders(matchId);
      final recipients = <String>{
        if (stakeholders['host_id'] != null) stakeholders['host_id']!,
        if (stakeholders['owner_id'] != null) stakeholders['owner_id']!,
      };

      for (final recipient in recipients) {
        await NotificationProvider.addNotification(
          userId: recipient,
          type: 'match',
          title: 'Match da du nguoi',
          body: 'Tran dau tren san cua ban da du nguoi va san sang xu ly.',
          entityType: 'match',
          entityId: matchId,
        );
      }
    } catch (e) {
      debugPrint('[Match] notifyFull: $e');
    }
  }

  Future<bool> submitSlotPayment(String matchId, String userId) async {
    try {
      // 1. CRITICAL ACTION: Update Database status
      await _supabase.rpc('rpc_update_match_payment_status', params: {
        'p_match_id': matchId,
        'p_user_id': userId,
        'p_new_status': 'pending_payment',
        'p_notes': 'Player submitted payment'
      });

      // 2. BEST-EFFORT: Notification
      try {
        await _notifyOwnerPaymentSubmitted(matchId, userId);
      } catch (e) {
        debugPrint('[Match] Notification best-effort failed: $e');
      }

      // 3. BEST-EFFORT: Reloading Data
      try {
        await loadOpenMatches();
        await loadMyMatches(userId);
      } catch (e) {
        debugPrint('[Match] Post-payment reload best-effort failed: $e');
      }
      
      return true;
    } catch (e) {
      debugPrint('[Match] submitSlotPayment CRITICAL ERROR: $e');
      return false;
    }
  }

  Future<bool> confirmSlotPayment(String matchId, String playerUserId) async {
    try {
      final ownerId = _supabase.auth.currentUser?.id;
      if (ownerId == null) return false;
      if (!await _canManageMatch(matchId, ownerId)) return false;

      await _supabase.rpc('rpc_update_match_payment_status', params: {
        'p_match_id': matchId,
        'p_user_id': playerUserId,
        'p_new_status': 'confirmed',
        'p_notes': 'Owner confirmed payment'
      });

      await loadOpenMatches(ownerId: ownerId);
      await loadMyMatches(ownerId);
      return true;
    } catch (e) {
      debugPrint('[Match] confirmSlotPayment: $e');
      return false;
    }
  }

  Future<bool> rejectSlotPayment(String matchId, String playerUserId) async {
    try {
      final ownerId = _supabase.auth.currentUser?.id;
      if (ownerId == null) return false;
      final canManage = await _canManageMatch(matchId, ownerId);
      debugPrint(
        '[Match][rejectSlotPayment] request matchId=$matchId playerUserId=$playerUserId ownerId=$ownerId canManage=$canManage targetStatus=main',
      );
      if (!canManage) return false;

      await _supabase.rpc('rpc_update_match_payment_status', params: {
        'p_match_id': matchId,
        'p_user_id': playerUserId,
        'p_new_status': 'payment_rejected',
        'p_notes': 'Owner rejected payment'
      });

      await NotificationProvider.addNotification(
        userId: playerUserId,
        type: 'match',
        title: 'Thanh toan can kiem tra lai',
        body: 'Chu phong yeu cau ban kiem tra lai thanh toan cua match.',
        entityType: 'match',
        entityId: matchId,
      );

      await loadOpenMatches(ownerId: ownerId);
      await loadMyMatches(ownerId);
      return true;
    } catch (e) {
      debugPrint('[Match][rejectSlotPayment] error=$e');
      return false;
    }
  }

  Future<bool> updateMatchStatus(String matchId, String newStatus) async {
    try {
      await _supabase
          .from('matches')
          .update({'status': newStatus}).eq('id', matchId);
      await loadOpenMatches();
      return true;
    } catch (e) {
      debugPrint('[Match] updateMatchStatus: $e');
      return false;
    }
  }
  final Set<String> _inflightNotifications = {};

  Future<void> _notifyOwnerPaymentSubmitted(String matchId, String userId) async {
    final dedupeKey = '$matchId:$userId';
    if (_inflightNotifications.contains(dedupeKey)) return;
    _inflightNotifications.add(dedupeKey);

    try {
      final match = await fetchMatchById(matchId);
      if (match == null) return;

      // Prevent self-notification
      if (match.hostId == userId) return;

      final player = await _supabase
          .from('profiles')
          .select('display_name, avatar_url')
          .eq('id', userId)
          .maybeSingle();

      final playerName = player?['display_name'] ?? 'Người chơi';

      await NotificationProvider.addNotification(
        userId: match.hostId,
        type: 'match',
        title: 'Thông báo chuyển khoản',
        body: '$playerName đã chuyển tiền cho trận ${match.title ?? "của bạn"}.',
        actorId: userId,
        actorName: playerName,
        actorAvatar: player?['avatar_url'],
        entityType: 'match',
        entityId: matchId,
        data: {
          'match_id': matchId,
          'user_id': userId,
          'action': 'payment_submitted'
        },
      );
      debugPrint('[Match] Notification sent to host: ${match.hostId}');
    } catch (e) {
      debugPrint('[Match] WARNING: _notifyOwnerPaymentSubmitted failed (best-effort): $e');
    } finally {
      // Clear dedupe key after some time
      Future.delayed(const Duration(minutes: 2), () => _inflightNotifications.remove(dedupeKey));
    }
  }
}
