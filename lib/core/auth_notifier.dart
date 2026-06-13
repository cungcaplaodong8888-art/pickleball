import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Single source of truth for auth state.
/// GoRouter uses this as refreshListenable.
class AuthNotifier extends ChangeNotifier {
  Session? _session;
  bool _isReady = false;
  StreamSubscription<AuthState>? _sub;

  Session? get session  => _session;
  bool     get isReady  => _isReady;
  bool     get isLoggedIn => _session != null;
  String?  get userId   => _session?.user.id;
  String   get role {
    final meta = _session?.user.userMetadata;
    return ((meta?['role'] as String?) ?? 'player').toLowerCase().trim();
  }

  AuthNotifier() {
    _init();
  }

  Future<void> _init() async {
    final supabase = Supabase.instance.client;

    // 1. Try existing session
    _session = supabase.auth.currentSession;

    // 2. If null, attempt restore
    if (_session == null) {
      try {
        final res = await supabase.auth.refreshSession()
            .timeout(const Duration(seconds: 4));
        _session = res.session;
      } catch (_) {
        _session = null;
      }
    }

    // 3. Small buffer for state propagation
    await Future.delayed(const Duration(milliseconds: 200));

    _isReady = true;
    notifyListeners();
    debugPrint('[AuthNotifier] ready — userId=$userId, role=$role');

    // 4. Listen for future changes
    _sub = supabase.auth.onAuthStateChange.listen((data) {
      _session = data.session;
      debugPrint('[AuthNotifier] auth change — userId=$userId');
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
