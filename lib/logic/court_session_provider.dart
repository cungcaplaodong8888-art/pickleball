import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/court_session_model.dart';

enum CourtSessionSide { teamA, teamB }

class CourtSessionProvider extends ChangeNotifier {
  final SupabaseClient _supabase;
  final String sessionId;

  CourtSessionModel? _session;
  CourtSessionModel? get session => _session;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _error;
  String? get error => _error;

  final Map<String, Map<String, dynamic>> _profilesById = {};
  Map<String, Map<String, dynamic>> get profilesById => _profilesById;

  RealtimeChannel? _channel;
  StreamSubscription? _resubscribeTimer;

  CourtSessionProvider({
    required this.sessionId,
    SupabaseClient? supabase,
  }) : _supabase = supabase ?? Supabase.instance.client;

  Future<void> init() async {
    _setLoading(true);
    _error = null;
    try {
      await _ensureSessionRow();
      await refresh();
      _subscribeRealtime();
    } catch (e) {
      _error = e.toString();
    } finally {
      _setLoading(false);
    }
  }

  Future<void> refresh() async {
    final data = await _supabase
        .from('court_sessions')
        .select()
        .eq('id', sessionId)
        .maybeSingle();
    if (data == null) {
      _session = CourtSessionModel.empty(sessionId);
    } else {
      _session = CourtSessionModel.fromJson(Map<String, dynamic>.from(data));
    }
    await _ensureProfilesForCurrentSession();
    notifyListeners();
  }

  Future<void> joinSlot({
    required String userId,
    required CourtSessionSide side,
    required int index,
  }) async {
    if (index < 0 || index > 3) return;
    final current = await _fetchLatest();

    final normalized = _normalizedWithoutUser(current, userId);
    final next = normalized.copyWith(
      teamA: side == CourtSessionSide.teamA
          ? _setAt(normalized.teamA, index, userId)
          : normalized.teamA,
      teamB: side == CourtSessionSide.teamB
          ? _setAt(normalized.teamB, index, userId)
          : normalized.teamB,
    );

    final occupied = side == CourtSessionSide.teamA
        ? current.teamA[index]
        : current.teamB[index];
    if (occupied != null && occupied != userId) {
      throw StateError('Slot đã có người.');
    }

    await _persistAndBroadcast(next);
  }

  Future<void> leaveSlot({
    required String userId,
    required CourtSessionSide side,
    required int index,
  }) async {
    if (index < 0 || index > 3) return;
    final current = await _fetchLatest();

    final team = side == CourtSessionSide.teamA ? current.teamA : current.teamB;
    if (team[index] != userId) return;

    final updatedTeam = List<String?>.from(team);
    updatedTeam[index] = null;

    var waiting = List<String>.from(current.waitingList);
    // Auto-push from waiting list into the freed slot
    if (waiting.isNotEmpty) {
      final promoted = waiting.removeAt(0);
      updatedTeam[index] = promoted;
    }

    final next = current.copyWith(
      teamA: side == CourtSessionSide.teamA ? updatedTeam : null,
      teamB: side == CourtSessionSide.teamB ? updatedTeam : null,
      waitingList: waiting,
    );

    await _persistAndBroadcast(next);
  }

  Future<void> joinWaiting({
    required String userId,
  }) async {
    final current = await _fetchLatest();
    if (_containsUser(current, userId)) return;
    final waiting = List<String>.from(current.waitingList);
    if (waiting.contains(userId)) return;
    waiting.add(userId);
    final next = current.copyWith(waitingList: waiting);
    await _persistAndBroadcast(next);
  }

  Future<void> leaveWaiting({
    required String userId,
  }) async {
    final current = await _fetchLatest();
    if (!current.waitingList.contains(userId)) return;
    final waiting = List<String>.from(current.waitingList)..remove(userId);
    final next = current.copyWith(waitingList: waiting);
    await _persistAndBroadcast(next);
  }

  Future<void> toggleUmpire({
    required String userId,
  }) async {
    final current = await _fetchLatest();
    final already = current.umpireId == userId;
    final next = _normalizedWithoutUser(current, userId).copyWith(
      umpireId: () => already ? null : userId,
    );
    await _persistAndBroadcast(next);
  }

  bool isUmpire(String userId) => _session?.umpireId == userId;

  Future<void> setScoreA(int newScore) async {
    await _supabase
        .from('court_sessions')
        .update({'score_a': newScore}).eq('id', sessionId);
  }

  Future<void> setScoreB(int newScore) async {
    await _supabase
        .from('court_sessions')
        .update({'score_b': newScore}).eq('id', sessionId);
  }

  Future<void> incrementScoreA({required String userId}) async {
    final s = _session ?? await _fetchLatest();
    if (s.umpireId != userId) {
      throw StateError('Chỉ Trọng tài mới được ghi điểm.');
    }
    final next = s.scoreA + 1;
    _session = s.copyWith(scoreA: next);
    notifyListeners();
    await setScoreA(next);
  }

  Future<void> incrementScoreB({required String userId}) async {
    final s = _session ?? await _fetchLatest();
    if (s.umpireId != userId) {
      throw StateError('Chỉ Trọng tài mới được ghi điểm.');
    }
    final next = s.scoreB + 1;
    _session = s.copyWith(scoreB: next);
    notifyListeners();
    await setScoreB(next);
  }

  Future<void> resetScores({int? winningScore}) async {
    await _supabase.from('court_sessions').update({
      'score_a': 0,
      'score_b': 0,
      if (winningScore != null) 'winning_score': winningScore,
    }).eq('id', sessionId);
  }

  Future<void> finishMatchAndRotateQueue({required String userId}) async {
    final current = await _fetchLatest();
    if (current.umpireId != userId) {
      throw StateError('Chỉ Trọng tài mới được kết thúc trận.');
    }

    final a = List<String?>.from(current.teamA);
    final b = List<String?>.from(current.teamB);
    final waiting = List<String>.from(current.waitingList);

    void fill(List<String?> team) {
      for (var i = 0; i < team.length; i++) {
        if (team[i] == null && waiting.isNotEmpty) {
          team[i] = waiting.removeAt(0);
        }
      }
    }

    fill(a);
    fill(b);

    await _supabase.from('court_sessions').update({
      'team_a': a,
      'team_b': b,
      'waiting_list': waiting,
      'score_a': 0,
      'score_b': 0,
      'match_status': 'finished',
    }).eq('id', sessionId);
  }

  bool isInSession(String userId) {
    final s = _session;
    if (s == null) return false;
    return _containsUser(s, userId) ||
        s.waitingList.contains(userId) ||
        s.umpireId == userId;
  }

  // -------- internals --------

  Future<void> _ensureSessionRow() async {
    try {
      await _supabase.from('court_sessions').upsert({
        'id': sessionId,
        'team_a': <String?>[],
        'team_b': <String?>[],
        'umpire_id': null,
        'waiting_list': <String>[],
        'score_a': 0,
        'score_b': 0,
        'winning_score': 11,
        'match_status': 'playing',
      });
    } catch (_) {
      // If the table or policy isn't ready yet, allow UI to still render locally.
    }
  }

  Future<CourtSessionModel> _fetchLatest() async {
    final data = await _supabase
        .from('court_sessions')
        .select()
        .eq('id', sessionId)
        .maybeSingle();
    if (data == null) return CourtSessionModel.empty(sessionId);
    return CourtSessionModel.fromJson(Map<String, dynamic>.from(data));
  }

  Future<void> _persistAndBroadcast(CourtSessionModel next) async {
    await _supabase.from('court_sessions').update({
      'team_a': next.teamA,
      'team_b': next.teamB,
      'umpire_id': next.umpireId,
      'waiting_list': next.waitingList,
      'score_a': next.scoreA,
      'score_b': next.scoreB,
      'winning_score': next.winningScore,
      'match_status': next.matchStatus,
    }).eq('id', sessionId);
    _session = next;
    await _ensureProfilesForCurrentSession();
    notifyListeners();

    // Low-latency sync: broadcast the new snapshot (DB change feed still acts as source of truth).
    try {
      final channel = _channel;
      if (channel != null) {
        (channel as dynamic).send(
          type: 'broadcast',
          event: 'session_update',
          payload: {
            'session_id': sessionId,
            'session': next.toUpsertJson(),
            'ts': DateTime.now().toIso8601String(),
          },
        );
      }
    } catch (_) {}
  }

  void _subscribeRealtime() {
    _channel?.unsubscribe();
    final channel = _supabase.channel('court_session:$sessionId');

    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'court_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: sessionId,
          ),
          callback: (payload) async {
            final record = payload.newRecord;
            if (record.isEmpty) return;
            _session = CourtSessionModel.fromJson(
              Map<String, dynamic>.from(record),
            );
            await _ensureProfilesForCurrentSession();
            notifyListeners();
          },
        )
        .onBroadcast(
          event: 'session_update',
          callback: (payload) async {
            final raw = payload['session'];
            if (raw is Map) {
              _session = CourtSessionModel.fromJson(
                Map<String, dynamic>.from(raw.cast<String, dynamic>()),
              );
              await _ensureProfilesForCurrentSession();
              notifyListeners();
            }
          },
        )
        .subscribe((status, error) {
      if (error != null) {
        debugPrint('[CourtSession] subscribe error: $error');
      }
      if (status == RealtimeSubscribeStatus.closed ||
          status == RealtimeSubscribeStatus.channelError) {
        _scheduleResubscribe();
      }
    });

    _channel = channel;
  }

  void _scheduleResubscribe() {
    _resubscribeTimer?.cancel();
    _resubscribeTimer =
        Stream<void>.periodic(const Duration(seconds: 2)).take(1).listen((_) {
      _subscribeRealtime();
    });
  }

  Future<void> _ensureProfilesForCurrentSession() async {
    final s = _session;
    if (s == null) return;
    final ids = <String>{
      ...s.teamA.whereType<String>(),
      ...s.teamB.whereType<String>(),
      ...s.waitingList,
      if (s.umpireId != null) s.umpireId!,
    };
    final missing = ids.where((id) => !_profilesById.containsKey(id)).toList();
    if (missing.isEmpty) return;

    try {
      final rows = await _supabase
          .from('profiles')
          .select('id, display_name, avatar_url')
          .inFilter('id', missing);
      for (final r in (rows as List)) {
        final m = Map<String, dynamic>.from(r as Map);
        _profilesById[m['id']?.toString() ?? ''] = m;
      }
    } catch (_) {
      // Ignore profile load errors; UI will fallback to initials.
    }
  }

  static bool _containsUser(CourtSessionModel s, String userId) {
    return s.teamA.contains(userId) || s.teamB.contains(userId);
  }

  static CourtSessionModel _normalizedWithoutUser(
      CourtSessionModel s, String userId) {
    final a = s.teamA.map((e) => e == userId ? null : e).toList();
    final b = s.teamB.map((e) => e == userId ? null : e).toList();
    final w = List<String>.from(s.waitingList)..remove(userId);
    final u = s.umpireId == userId ? null : s.umpireId;
    return s.copyWith(teamA: a, teamB: b, waitingList: w, umpireId: () => u);
  }

  static List<String?> _setAt(List<String?> list, int index, String userId) {
    final next = List<String?>.from(list);
    next[index] = userId;
    return next;
  }

  void _setLoading(bool v) {
    if (_isLoading == v) return;
    _isLoading = v;
    notifyListeners();
  }

  @override
  void dispose() {
    _resubscribeTimer?.cancel();
    _channel?.unsubscribe();
    super.dispose();
  }
}
