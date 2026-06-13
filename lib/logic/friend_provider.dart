import 'package:flutter/material.dart';
import '../core/services/app_sound_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/friend_model.dart';
import '../data/models/user_model.dart';
import 'dart:async';

class FriendProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  List<Friend> _friends = [];
  final List<Friend> _friendshipsList = [];
  List<FriendRequest> _incomingRequests = [];
  List<FriendRequest> _outgoingRequests = [];
  bool _isLoading = false;

  List<Friend> get friends => _friends;
  List<Friend> get friendshipsList => _friendshipsList;
  List<FriendRequest> get incomingRequests => _incomingRequests;
  List<FriendRequest> get outgoingRequests => _outgoingRequests;
  bool get isLoading => _isLoading;
  Stream<List<Friend>> get streamFriends => _streamFriendsController.stream;
  final StreamController<List<Friend>> _streamFriendsController =
      StreamController<List<Friend>>.broadcast();

  @override
  void dispose() {
    _streamFriendsController.close();
    super.dispose();
  }

  void _emitFriends(List<Friend> friends) {
    _streamFriendsController.add(friends);
  }



  Future<void> startStreamFriends(String myId) async {
    await AppSoundService.play(AppSound.friendAccepted); // 🔊
    loadAll(myId);
  }

  Future<void> loadAll(String myId) async {
    _isLoading = true;
    notifyListeners();
    try {
      await Future.wait([
        _loadFriends(myId),
        _loadIncoming(myId),
        _loadOutgoing(myId),
      ]);
      _emitFriends(_friends);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadFriends(String myId) async {
    try {
      debugPrint('[Friend] _loadFriends for $myId');

      // Lấy theo cả 2 schema cũ và mới
      final rows = await _supabase
          .from('friends')
          .select('user_id, friend_id, status')
          .or('user_id.eq.$myId,friend_id.eq.$myId')
          .eq('status', 'accepted');

      debugPrint('[Friend] friends rows: ${rows.length}');

      final Set<String> seen = {};
      final List<String> friendIds = [];

      // Logic hợp nhất (Merge Logic) và Lọc trùng (De-duplication)
      for (final row in rows) {
        final friendId = row['user_id'] == myId ? row['friend_id'] : row['user_id'];
        if (friendId != null && friendId.toString().isNotEmpty && seen.add(friendId.toString())) {
          friendIds.add(friendId.toString());
        }
      }

      if (friendIds.isEmpty) {
        _friends = [];
        _emitFriends([]);
        return;
      }

      // Bước 2: query profiles một lần bằng inFilter
      final profiles = await _supabase
          .from('profiles')
          .select('id, display_name, avatar_url, elo_rating, wins, updated_at')
          .inFilter('id', friendIds);

      debugPrint('[Friend] profiles fetched: ${profiles.length}');
      if (profiles.isNotEmpty) {
        debugPrint('[Friend] sample profile: ${profiles.first}');
      }

      // Build Friend trực tiếp từ profile — không qua fromJson để tránh key conflict
      final List<Friend> result = [];
      for (final p in profiles) {
        final id = p['id']?.toString() ?? '';
        if (id.isEmpty) continue;

        final updatedAtRaw = p['updated_at'];
        final DateTime? lastActiveAt = updatedAtRaw != null
            ? DateTime.tryParse(updatedAtRaw.toString())
            : null;
        final bool isOnline = lastActiveAt != null &&
            DateTime.now().difference(lastActiveAt) <=
                const Duration(minutes: 5);

        result.add(Friend(
          friendId: id,
          friendName: p['display_name'] as String? ?? 'Unknown',
          friendPhotoUrl: p['avatar_url'] as String?,
          eloRating: (p['elo_rating'] as num?)?.toInt() ?? 1000,
          wins: (p['trận thắng'] as num?)?.toInt() ?? 0,
          isOnline: isOnline,
          status: 'accepted',
          lastActiveAt: lastActiveAt,
        ));
      }

      _friends = result;
      _emitFriends(result);
      debugPrint('[Friend] ✅ Loaded ${result.length} friends');
    } catch (e) {
      debugPrint('[Friend] _loadFriends: ❌ ERROR - $e');
      _friends = [];
      _emitFriends([]);
    }
  }

  Future<void> _loadIncoming(String myId) async {
    try {
      final data = await _supabase
          .from('friends')
          .select('id, user_id, friend_id, status, created_at')
          .eq('friend_id', myId)
          .eq('status', 'pending')
          .order('created_at', ascending: false);

      if (data.isEmpty) { _incomingRequests = []; return; }

      final mappedData = data.map((j) {
        return {
           'id': j['id'],
           'sender': j['user_id']?.toString() ?? '',
           'receiver': j['friend_id']?.toString() ?? '',
           'status': j['status'],
           'created_at': j['created_at'],
        };
      }).toList();

      // Lấy tên + avatar của sender
      final senderIds = mappedData
          .map((j) => j['sender']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      Map<String, Map<String, dynamic>> profileMap = {};
      try {
        final profiles = await _supabase
            .from('profiles')
            .select('id, display_name, avatar_url')
            .inFilter('id', senderIds);
        profileMap = { for (final p in profiles) p['id'].toString(): Map<String, dynamic>.from(p) };
      } catch (e) {
        debugPrint('[Friend] _loadIncoming profiles failed: $e');
      }

      _incomingRequests = mappedData.map((j) {
        final sid = j['sender']?.toString() ?? '';
        return FriendRequest.fromJson({...j, 'profiles': profileMap[sid]});
      }).toList();
    } catch (e) {
      debugPrint('[Friend] _loadIncoming failed: $e');
      _incomingRequests = [];
    }
  }

  Future<void> _loadOutgoing(String myId) async {
    try {
      final data = await _supabase
          .from('friends')
          .select('id, user_id, friend_id, status, created_at')
          .eq('user_id', myId)
          .eq('status', 'pending')
          .order('created_at', ascending: false);

      final mappedData = data.map((j) {
        return {
           'id': j['id'],
           'sender': j['user_id']?.toString() ?? '',
           'receiver': j['friend_id']?.toString() ?? '',
           'status': j['status'],
           'created_at': j['created_at'],
        };
      }).toList();
      _outgoingRequests = mappedData.map((j) => FriendRequest.fromJson(j)).toList();
    } catch (e) {
      debugPrint('[Friend] _loadOutgoing failed: $e');
      _outgoingRequests = [];
    }
  }

  Future<bool> sendRequest(String myId, String receiverId) async {
    try {
      if (isFriend(receiverId)) return false;
      await _supabase.from('friends').insert({
        'user_id': myId,
        'friend_id': receiverId,
        'user1': myId, // TODO: Remove in Phase 3
        'user2': receiverId, // TODO: Remove in Phase 3
        'status': 'pending',
      });
      await _loadOutgoing(myId);
      notifyListeners();
      AppSoundService.play(AppSound.friendRequest);
      return true;
    } catch (e) {
      debugPrint('[Friend] sendRequest: $e');
      return false;
    }
  }

  Future<bool> acceptRequest(String requestId) async {
    try {
      await _supabase
          .from('friends')
          .update({'status': 'accepted'})
          .eq('id', requestId);

      final myId = _supabase.auth.currentUser!.id;
      await loadAll(myId);
      notifyListeners();
      AppSoundService.play(AppSound.friendAccepted);
      return true;
    } catch (e) {
      debugPrint('[Friend] acceptRequest: $e');
      return false;
    }
  }

  Future<void> declineRequest(String requestId) async {
    try {
      await _supabase
          .from('friends')
          .update({'status': 'declined'})
          .eq('id', requestId);

      final myId = _supabase.auth.currentUser!.id;
      await loadAll(myId);
      notifyListeners();
    } catch (e) {
      debugPrint('[Friend] declineRequest: $e');
    }
  }

  Future<void> unfriend(String myId, String friendId) async {
    try {
      await _supabase.from('friends')
          .delete()
          .or('and(user_id.eq.$myId,friend_id.eq.$friendId),and(friend_id.eq.$myId,user_id.eq.$friendId),and(user1.eq.$myId,user2.eq.$friendId),and(user2.eq.$myId,user1.eq.$friendId)');
      await loadAll(myId);
      notifyListeners();
    } catch (e) {
      debugPrint('[Friend] unfriend: $e');
    }
  }

  Future<bool> blockUser(String myId, String blockedId) async {
    try {
      await _supabase.from('friends').upsert({
        'user_id': myId,
        'friend_id': blockedId,
        'user1': myId, // TODO: Remove in Phase 3
        'user2': blockedId, // TODO: Remove in Phase 3
        'status': 'blocked',
      });
      await loadAll(myId);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('[Friend] blockUser: $e');
      return false;
    }
  }

  Future<void> getFriendsList(String myId) async {
    await loadAll(myId);
  }

  Friend? getFriendship(String userId) {
    try {
      return _friends.firstWhere((f) => f.friendId == userId);
    } catch (_) {
      return null;
    }
  }

  Future<List<AppUser>> searchProfiles(String query, String myId) async {
    try {
      final results = await _supabase
          .from('profiles')
          .select(
              'id, display_name, avatar_url, elo_rating, wins, phone, skill_level, updated_at')
          .or('phone.ilike.%$query%,display_name.ilike.%$query%')
          .neq('id', myId)
          .limit(20);
      return (results as List).map((json) => AppUser.fromJson(json)).toList();
    } catch (e) {
      debugPrint('[Friend] searchProfiles: $e');
      return [];
    }
  }

  bool isFriend(String userId) => _friends.any((f) => f.friendId == userId);
  bool hasPendingRequest(String userId) => _outgoingRequests
      .any((r) => r.receiverId == userId && r.status == 'pending');
  bool isBlocked(String userId) => _outgoingRequests
      .any((r) => r.receiverId == userId && r.status == 'blocked');
}

extension FirstWhereOrNull<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T) test) {
    for (final element in this) {
      if (test(element)) return element;
    }
    return null;
  }
}
