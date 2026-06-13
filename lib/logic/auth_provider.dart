import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/user_model.dart';
import '../core/services/app_sound_service.dart';
import '../core/push_notification_service.dart';
import 'notification_provider.dart';

class AuthProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  AppUser? _user;
  bool _isLoading = false;
  // Prevents concurrent _loadProfile calls (signIn + onAuthStateChange fire
  // simultaneously after a successful login, causing a double DB fetch and
  // two rapid notifyListeners() calls that can confuse the router).
  bool _isProfileLoading = false;
  String? _errorMessage;
  RealtimeChannel? _profileSubscription;
  bool _justRegisteredAsOwner = false; // Tránh redirect về login ngay sau khi chủ sân vừa đăng ký.

  AppUser? get user        => _user;
  bool     get isLoading   => _isLoading;
  String?  get errorMessage => _errorMessage;
  bool     get isAuthenticated => _user != null;
  bool     get isVerified  => _user?.isVerified ?? false;
  bool     get justRegisteredAsOwner => _justRegisteredAsOwner;
  int _avatarVersion = 0;
  int get avatarVersion => _avatarVersion;

  // ─── Login success callback ───────────────────────────────────────────────
  // Registered by PlayerHomeScreen (or any caller) to trigger feed preload
  // immediately after a successful login, without coupling AuthProvider to
  // FeedProvider or requiring a BuildContext inside this class.
  //
  // Usage (in PlayerHomeScreen.initState or didChangeDependencies):
  //   context.read<AuthProvider>().onLoginSuccess = (userId) {
  //     context.read<FeedProvider>().preloadForUser(userId);
  //   };
  void Function(String userId)? onLoginSuccess;
  // ─────────────────────────────────────────────────────────────────────────

  void incrementAvatarVersion() {
    _avatarVersion++;
    notifyListeners();
  }

  AuthProvider() {
    _init();
    _supabase.auth.onAuthStateChange.listen((data) async {
      final supaUser = data.session?.user;
      debugPrint('[AuthProvider] onAuthStateChange userId=${supaUser?.id ?? 'null'}');
      if (supaUser != null) {
        await _loadProfile(supaUser, forceRefresh: true);
        _subscribeToProfile(supaUser.id);
        PushNotificationService.initForUser(supaUser.id);
      } else {
        _user = null;
        _unsubscribeFromProfile();
        notifyListeners();
      }
    });
  }

  Future<void> _init() async {
    final supaUser = _supabase.auth.currentUser;
    debugPrint('[AuthProvider] restoreSession userId=${supaUser?.id ?? 'null'}');
    if (supaUser != null) {
      await _loadProfile(supaUser, forceRefresh: true);
      _subscribeToProfile(supaUser.id);
      PushNotificationService.initForUser(supaUser.id);
    }
  }

  Future<void> _loadProfile(User supaUser, {bool forceRefresh = false}) async {
    // Concurrency guard: if a profile load is already in-flight, skip this
    // redundant call.  This prevents the race where signIn() and
    // onAuthStateChange both call _loadProfile at the same time, resulting in
    // two DB round-trips and two rapid notifyListeners() calls.
    if (_isProfileLoading) {
      debugPrint('[AuthProvider] _loadProfile skipped — already in flight');
      return;
    }
    _isProfileLoading = true;
    try {
      if (forceRefresh) {
        _user = null;
      }

      final data = await _supabase
          .from('profiles')
          .select()
          .eq('id', supaUser.id)
          .maybeSingle();

      if (data != null) {
        final dbRole = (data['role'] as String?)?.trim().toLowerCase() ?? '';
        final roleStr = dbRole.isNotEmpty ? dbRole : 'player';

        _user = AppUser.fromJson({
          ...data,
          'email': supaUser.email ?? '',
          'role': roleStr,
        });
      } else {
        // Tạo profile mặc định nếu chưa có trên DB.
        final displayName =
            (supaUser.userMetadata?['display_name'] as String?)?.trim() ??
                supaUser.email?.split('@').first ??
                'User';
        
        final newProfile = {
          'id':             supaUser.id,
          'display_name':   displayName,
          'elo_rating':     1000,
          'wins':           0,
          'trận thắng':     0, // TODO: Remove in Phase 3
          'matches_played': 0,
          'created_at':     DateTime.now().toIso8601String(),
        };
        try {
          await _supabase.from('profiles').upsert(newProfile);
        } catch (upsertErr) {
          debugPrint('[AuthProvider] upsert profile error: $upsertErr');
        }
        _user = AppUser.fromJson({
          ...newProfile,
          'email': supaUser.email ?? '',
          'role': 'player', // Default local role, DB will define actual role
        });
      }
    } catch (e) {
      debugPrint('[AuthProvider] _loadProfile error: $e');
      // Fallback tối thiểu để app không crash.
      _user ??= AppUser(
        id:          supaUser.id,
        email:       supaUser.email ?? '',
        displayName: supaUser.userMetadata?['display_name'] as String? ??
            supaUser.email?.split('@').first ??
            'User',
      );
    } finally {
      _isProfileLoading = false;
    }
    notifyListeners();
  }

  void _subscribeToProfile(String userId) {
    _unsubscribeFromProfile();
    _profileSubscription = _supabase
        .channel('public:profiles:id=eq.$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'profiles',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: userId,
          ),
          callback: (payload) {
            debugPrint('[AuthProvider] Profile changed: ${payload.newRecord}');
            final supaUser = _supabase.auth.currentUser;
            if (supaUser != null) {
              _loadProfile(supaUser, forceRefresh: true);
            }
          },
        )
        .subscribe();
  }

  void _unsubscribeFromProfile() {
    _profileSubscription?.unsubscribe();
    _profileSubscription = null;
  }
  Future<AuthResponse> signIn(String email, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final res = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );
      if (res.user != null) {
        _justRegisteredAsOwner = false;
        await _loadProfile(res.user!, forceRefresh: true);
        debugPrint('[Auth] Login Success -> role: ${_user?.role}, id: ${_user?.id}');
        // Trigger feed preload via registered callback (if any).
        // This warms the cache immediately after login so the feed screen
        // appears instantly without a loading spinner.
        final String uid = res.user!.id;  // id is always a non-null String
        if (uid.isNotEmpty) {
          onLoginSuccess?.call(uid);
        }
        // Play success sound only when we truly have a logged-in user.
        // Moved inside the null-check so it never fires on a null user.
        AppSoundService.play(AppSound.loginSuccess);
        PushNotificationService.initForUser(uid);
      }
      return res;
    } catch (e) {
      _errorMessage = _parseError(e);
      AppSoundService.play(AppSound.loginError);
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signUp(String email, String password, String displayName,
      {bool isOwner = false, String? phoneNumber}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    final roleStr = isOwner ? 'owner' : 'player';
    try {
      final res = await _supabase.auth.signUp(
        email: email,
        password: password,
        data: {
          'display_name': displayName,
          'role': roleStr,
        },
      );
      if (res.user != null) {
        await _supabase.from('profiles').upsert({
          'id': res.user!.id,
          'display_name': displayName,
          'role': roleStr, // Passing intent to DB; DB trigger will enforce is_verified = false for owners
          'elo_rating': 1000,
          'wins': 0,
          'trận thắng': 0, // TODO: Remove in Phase 3
          'matches_played': 0,
          if (phoneNumber != null && phoneNumber.isNotEmpty) 'phone': phoneNumber,
        });
        _justRegisteredAsOwner = isOwner;
        PushNotificationService.initForUser(res.user!.id);
        if (res.session != null) {
          await _loadProfile(res.user!, forceRefresh: true);
        } else {
          _user = AppUser(
            id: res.user!.id,
            email: email,
            displayName: displayName,
            role: isOwner ? 'owner' : 'player',
            isVerified: isVerified,
            phoneNumber: phoneNumber,
          );
        }
        debugPrint('[Auth] signUp -> role: $roleStr, isVerified: $isVerified, id: ${res.user!.id}');
      }
    } catch (e) {
      debugPrint('Error during registration: $e');
      _errorMessage = _parseError(e);
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
  Future<void> signInWithGoogle() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _supabase.auth.signInWithOAuth(OAuthProvider.google);
    } catch (e) {
      _errorMessage = _parseError(e);
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signInWithApple() async {
    _isLoading = true;
    notifyListeners();
    try {
      await _supabase.auth.signInWithOAuth(OAuthProvider.apple);
    } catch (e) {
      _errorMessage = _parseError(e);
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    final String? uid = _supabase.auth.currentUser?.id;
    if (uid != null) {
      await PushNotificationService.clearFcmToken(uid);
    }
    await _supabase.auth.signOut();
    // Clear the login callback so it doesn't fire for a stale closure.
    onLoginSuccess = null;
    debugPrint('[Auth] signed out — userId=${uid ?? 'none'}');
  }

  Future<void> refreshProfile({bool forceRefresh = false}) async {
    final supaUser = _supabase.auth.currentUser;
    if (supaUser != null) {
      await _loadProfile(supaUser, forceRefresh: forceRefresh);
    }
  }

  Future<void> resetPassword(String email) async {
    await _supabase.auth.resetPasswordForEmail(email);
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void clearJustRegisteredFlag() {
    _justRegisteredAsOwner = false;
  }

  /// Admin: duyệt hoặc thu hồi xác minh chủ sân.
  Future<void> updateUserVerification(String userId, bool status) async {
    if (userId.trim().isEmpty) return;
    try {
      await _supabase
          .from('profiles')
          .update({'is_verified': status})
          .eq('id', userId);
      debugPrint('[Auth] updateUserVerification â†’ $userId: $status');
    } catch (e) {
      debugPrint('[Auth] updateUserVerification ERROR: $e');
      rethrow;
    }
  }

  /// Admin: lấy danh sách owner chưa được duyệt.
  Future<List<Map<String, dynamic>>> getPendingOwners() async {
    try {
      final data = await _supabase
          .from('profiles')
          .select('id, display_name, created_at, is_verified')
          .eq('role', 'owner')
          .eq('is_verified', false)
          .order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(data);
    } catch (e) {
      debugPrint('[Auth] getPendingOwners ERROR: $e');
      return [];
    }
  }

  String _parseError(dynamic e) {
    final str = e.toString().toLowerCase();
    if (str.contains('invalid login')) return 'Invalid email or password.';
    if (str.contains('email already')) return 'Account already exists.';
    if (str.contains('weak password')) {
      return 'Password must be at least 6 characters.';
    }
    return e.toString();
  }

  @override
  void dispose() {
    _unsubscribeFromProfile();
    super.dispose();
  }
}
