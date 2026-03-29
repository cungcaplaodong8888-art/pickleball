import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/user_model.dart';
import '../core/services/app_sound_service.dart';

class AuthProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  AppUser? _user;
  bool _isLoading = false;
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

  void incrementAvatarVersion() {
    _avatarVersion++;
    notifyListeners();
  }

  AuthProvider() {
    _init();
    _supabase.auth.onAuthStateChange.listen((data) async {
      final supaUser = data.session?.user;
      if (supaUser != null) {
        await _loadProfile(supaUser, forceRefresh: true);
        _subscribeToProfile(supaUser.id);
      } else {
        _user = null;
        _unsubscribeFromProfile();
        notifyListeners();
      }
    });
  }

  Future<void> _init() async {
    final supaUser = _supabase.auth.currentUser;
    if (supaUser != null) {
      await _loadProfile(supaUser, forceRefresh: true);
      _subscribeToProfile(supaUser.id);
    }
  }

  Future<void> _loadProfile(User supaUser, {bool forceRefresh = false}) async {
    try {
      if (forceRefresh) {
        _user = null;
      }

      final data = await _supabase
          .from('profiles')
          .select()
          .eq('id', supaUser.id)
          .maybeSingle();

      // Ưu tiên role từ DB, fallback sang metadata rồi mặc định là player.
      final metaRole = (supaUser.userMetadata?['role'] as String?)
              ?.trim()
              .toLowerCase() ??
          'player';

      if (data != null) {
        final dbRole = (data['role'] as String?)?.trim().toLowerCase() ?? '';
        final roleStr = dbRole.isNotEmpty ? dbRole : metaRole;

        // Backfill role nếu DB còn trống.
        if (dbRole.isEmpty) {
          try {
            await _supabase
                .from('profiles')
                .update({'role': roleStr})
                .eq('id', supaUser.id);
          } catch (_) {}
        }

        _user = AppUser.fromJson({
          ...data,
          'email': supaUser.email ?? '',
          'role': roleStr,
        });
      } else {
        // Tạo profile mặc định.
        final displayName =
            (supaUser.userMetadata?['display_name'] as String?)?.trim() ??
                supaUser.email?.split('@').first ??
                'User';
        final isOwner = metaRole == 'owner';
        final newProfile = {
          'id':             supaUser.id,
          'display_name':   displayName,
          'role':           metaRole,
          'is_verified':    !isOwner,
          'elo_rating':     1000,
          'wins':           0,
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
        debugPrint('[Auth] Login Success -> role: ${_user?.role.name}, id: ${_user?.id}');
      }
      AppSoundService.play(AppSound.loginSuccess);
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
        final isVerified = !isOwner;
        await _supabase.from('profiles').upsert({
          'id': res.user!.id,
          'display_name': displayName,
          'role': roleStr,
          'is_verified': isVerified,
          'elo_rating': 1000,
          'wins': 0,
          'matches_played': 0,
          if (phoneNumber != null && phoneNumber.isNotEmpty) 'phone': phoneNumber,
        });
        _justRegisteredAsOwner = isOwner;
        if (res.session != null) {
          await _loadProfile(res.user!, forceRefresh: true);
        } else {
          _user = AppUser(
            id: res.user!.id,
            email: email,
            displayName: displayName,
            role: isOwner ? UserRole.owner : UserRole.player,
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
    await _supabase.auth.signOut();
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
    if (str.contains('weak password'))
      return 'Password must be at least 6 characters.';
    return e.toString();
  }

  @override
  void dispose() {
    _unsubscribeFromProfile();
    super.dispose();
  }
}
