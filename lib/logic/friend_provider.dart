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
      final response = await _supabase
          .from('friends')
          .select()
          .or('user1.eq.$myId,user2.eq.$myId');
      debugPrint('DEBUG: Raw friends data: $response');

      final Set<String> uniqueFriendIds = {};
      final List<dynamic> uniqueRows = [];
      for (final row in response) {
        final friendId = row['user1'] == myId ? row['user2'] : row['user1'];
        if (uniqueFriendIds.add(friendId)) {
          uniqueRows.add(row);
        }
      }
      final rows = uniqueRows
          .where((row) => (row['status'] as String?) == 'accepted')
          .toList();

      debugPrint('[Friend] Raw friends query returned ${rows.length} records');

      final List<Friend> result = [];
      for (final row in rows) {
        final friendId = row['user1'] == myId ? row['user2'] : row['user1'];
        try {
          final profile = await _supabase
              .from('profiles')
              .select('id, display_name, avatar_url, elo_rating, wins')
              .eq('id', friendId)
              .single();
          final friend = Friend.fromJson({...row, 'profiles': profile}, myId);
          result.add(friend);
        } catch (e) {
          debugPrint('[Friend] Profile load failed for $friendId: $e');
        }
      }
      _friends = result;
      _emitFriends(result);
      debugPrint('[Friend] ✅ Loaded ${result.length} friends (streamed)');
    } catch (e) {
      debugPrint('[Friend] _loadFriends: ❌ ERROR - $e');
      _friends = [];
      _emitFriends([]);
    }
  }

  Future<void> _loadIncoming(String myId) async {
    try {
      final data = await _supabase
          .from('friend_requests')
          .select()
          .eq('receiver', myId)
          .eq('status', 'pending')
          .order('created_at', ascending: false);
      _incomingRequests = data.map((j) => FriendRequest.fromJson(j)).toList();
    } catch (e) {
      debugPrint('[Friend] _loadIncoming failed: $e');
      _incomingRequests = [];
    }
  }

  Future<void> _loadOutgoing(String myId) async {
    try {
      final data = await _supabase
          .from('friend_requests')
          .select()
          .eq('sender', myId)
          .order('created_at', ascending: false);
      _outgoingRequests = data.map((j) => FriendRequest.fromJson(j)).toList();
    } catch (e) {
      debugPrint('[Friend] _loadOutgoing failed: $e');
      _outgoingRequests = [];
    }
  }

  Future<bool> sendRequest(String myId, String receiverId) async {
    try {
      if (isFriend(receiverId)) return false;
      await _supabase.from('friend_requests').insert({
        'sender': myId,
        'receiver': receiverId,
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

  Future<bool> acceptRequest(String myId, String friendId) async {
    try {
      await _supabase
          .from('friend_requests')
          .update({'status': 'accepted'})
          .eq('receiver', myId)
          .eq('sender', friendId);

      final u1 = myId.compareTo(friendId) < 0 ? myId : friendId;
      final u2 = myId.compareTo(friendId) < 0 ? friendId : myId;
      await _supabase.from('friends').upsert({
        'user1': u1,
        'user2': u2,
        'status': 'accepted',
      });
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
          .from('friend_requests')
          .update({'status': 'declined'}).eq('id', requestId);
      final myId = _supabase.auth.currentUser!.id;
      await loadAll(myId);
      notifyListeners();
    } catch (e) {
      debugPrint('[Friend] declineRequest: $e');
    }
  }

  Future<void> unfriend(String myId, String friendId) async {
    try {
      final u1 = myId.compareTo(friendId) < 0 ? myId : friendId;
      final u2 = myId.compareTo(friendId) < 0 ? friendId : myId;
      await _supabase.from('friends').delete().eq('user1', u1).eq('user2', u2);
      await loadAll(myId);
      notifyListeners();
    } catch (e) {
      debugPrint('[Friend] unfriend: $e');
    }
  }

  Future<bool> blockUser(String myId, String blockedId) async {
    try {
      await _supabase.from('friend_requests').upsert({
        'sender': myId,
        'receiver': blockedId,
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
          .select()
          .or('email.ilike.%$query%,display_name.ilike.%$query%')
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
