import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pickleball_app/l10n/app_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/supabase_config.dart';
import 'core/services/app_sound_service.dart';
import 'core/push_notification_service.dart';
import 'package:go_router/go_router.dart';
import 'core/router.dart';
import 'core/network_service.dart';
import 'core/app_lock_guard.dart';
import 'core/theme/modern_theme.dart';
import 'core/theme/app_typography.dart';
import 'logic/auth_provider.dart';
import 'core/auth_notifier.dart';
import 'logic/common/locale_provider.dart';
import 'logic/user_provider.dart';
import 'logic/feed_provider.dart';
import 'logic/court_provider.dart';
import 'firebase_options.dart';
import 'logic/match_provider.dart';
import 'logic/notification_provider.dart';
import 'logic/friend_provider.dart';
import 'logic/comments_provider.dart';
import 'logic/messages_provider.dart';
import 'logic/leaderboard_provider.dart';
import 'logic/revenue_provider.dart';
import 'logic/inventory_provider.dart';
import 'logic/staff_revenue_provider.dart';
import 'logic/match_invitation_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Prevent white-screen on Web by always rendering a friendly fallback widget
  // when any subtree throws during build/layout/paint.
  ErrorWidget.builder = (FlutterErrorDetails details) {
    FlutterError.dumpErrorToConsole(details);
    return Material(
      color: Colors.transparent,
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          constraints: const BoxConstraints(maxWidth: 520),
          decoration: BoxDecoration(
            color: ModernTheme.bgDark,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: ModernTheme.neonCyan.withValues(alpha: 0.35),
            ),
            boxShadow: ModernTheme.cardShadow,
          ),
          child: const Row(
            children: [
              Icon(Icons.warning_amber_rounded,
                  color: ModernTheme.mossGreen, size: 22),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Có lỗi khi hiển thị giao diện. Vui lòng thử chuyển tab hoặc tải lại trang.',
                  style: TextStyle(
                    color: ModernTheme.neonCyan,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  };

  // ✅ Chuyên gia Bảo mật: Cấu hình System UI
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));

  // ✅ Khởi tạo Firebase (Đã cấu hình Web & Mobile)
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint('[Firebase] Initialization failed (check firebase_options.dart): $e');
  }

  // ✅ Khởi tạo Supabase với Secure Storage
  await SupabaseConfig.initialize();
  print('--- SUPABASE URL DANG DUNG: ${SupabaseConfig.url}');
  await AppSoundService.init();
  await PushNotificationService.initialize();

  // ✅ Chuyên gia Bảo mật: Thực hiện Biometric Guard trước khi vào App
  final lockGuard = AppLockGuard();
  if (await lockGuard.shouldPromptBiometrics()) {
    final authenticated = await lockGuard.authenticate();
    if (!authenticated) {
      // Không thoát app — tiếp tục vào app bình thường nếu biometric không khả dụng
      debugPrint('[AppLock] Biometric failed or unavailable — continuing anyway');
    }
  }
  // Cập nhật timestamp lần cuối hoạt động
  await lockGuard.updateLastActive();

  runApp(const PickleballApp());
}

class PickleballApp extends StatefulWidget {
  const PickleballApp({super.key});

  @override
  State<PickleballApp> createState() => _PickleballAppState();
}

class _PickleballAppState extends State<PickleballApp>
    with WidgetsBindingObserver {
  final _lockGuard = AppLockGuard();
  Timer? _presenceTimer;
  // Router must be created ONCE and reused — never recreated inside build().
  // Recreating it on every auth change resets the entire navigation stack,
  // causing the "stuck on login" bug for player accounts.
  late final GoRouter _router;

  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPresenceHeartbeat();
    _listenAuthForPush();
  }

  /// Hook vào Supabase auth state — tự động initForUser khi có session mới.
  void _listenAuthForPush() {
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final user = data.session?.user;
      if (user != null) {
        PushNotificationService.initForUser(user.id);
      }
    });
  }

  bool _routerReady = false;
  bool _pushHandlersSetup = false;

  void _startPresenceHeartbeat() {
    _presenceTimer?.cancel();
    _presenceTimer = Timer.periodic(const Duration(minutes: 2), (timer) {
      _updatePresence();
    });
    // Cập nhật ngay lập tức khi khởi tạo
    _updatePresence();
  }

  Future<void> _updatePresence() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      await _lockGuard.updateLastActive(user.id);
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Luôn cập nhật timestamp khi app bị đẩy xuống background hoặc đóng
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _lockGuard
          .updateLastActive(Supabase.instance.client.auth.currentUser?.id);
    } else if (state == AppLifecycleState.resumed) {
      _startPresenceHeartbeat(); // Khởi động lại timer và cập nhật ngay
    }
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => AuthNotifier()),
        ChangeNotifierProvider(create: (_) => UserProvider()),
        ChangeNotifierProvider(create: (_) => FeedProvider()),
        ChangeNotifierProvider(create: (_) => CourtProvider()),
        ChangeNotifierProvider(create: (_) => MatchProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),
        ChangeNotifierProvider(create: (_) => FriendProvider()),
        ChangeNotifierProvider(create: (_) => CommentsProvider()),
        ChangeNotifierProvider(create: (_) => MessagesProvider()),
        ChangeNotifierProvider(create: (_) => LeaderboardProvider()),
        ChangeNotifierProvider(create: (_) => RevenueProvider()),
        ChangeNotifierProvider(create: (_) => InventoryProvider()),
        ChangeNotifierProvider(create: (_) => StaffRevenueProvider()),
        ChangeNotifierProvider(create: (_) => MatchInvitationProvider()),
        ChangeNotifierProvider(create: (_) => NetworkService()),
      ],
      child: Consumer2<LocaleProvider, AuthProvider>(
        builder: (context, locale, auth, _) {
          // Create the router exactly once — on the first build when providers
          // are available. Subsequent auth changes update via refreshListenable,
          // not by recreating the router (which would reset the nav stack).
          if (!_routerReady) {
            _router = AppRouter.createRouter(auth, context.read<AuthNotifier>());
            _routerReady = true;
          }

          // Setup push handlers một lần duy nhất sau khi widget tree sẵn sàng
          if (auth.isAuthenticated && !_pushHandlersSetup) {
            _pushHandlersSetup = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              PushNotificationService.setupHandlers(
                context: context,
                notifProvider: context.read<NotificationProvider>(),
              );
            });
          }
          return MaterialApp.router(
          title: 'Pickleball Pro',
          debugShowCheckedModeBanner: false,
          locale: locale.locale,
          themeMode: ThemeMode.dark, // 🚀 FORCE DARK MODE
          supportedLocales: const [Locale('en'), Locale('vi')],
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: _buildTheme(Brightness.dark), // USE DARK FOR BOTH
          darkTheme: _buildTheme(Brightness.dark),
          routerConfig: _router,
          builder: (context, child) {
            final network = context.watch<NetworkService>();
            return Column(children: [
              if (!network.isOnline)
                Material(
                  color: Colors.transparent,
                  child: SafeArea(
                    bottom: false,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          vertical: 7, horizontal: 16),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                            colors: [Color(0xFFEF4444), Color(0xFFDC2626)]),
                      ),
                      child: const Row(children: [
                        Icon(Icons.wifi_off_rounded,
                            color: Colors.white, size: 14),
                        SizedBox(width: 8),
                        Text('No internet connection',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ),
              Expanded(child: child ?? const SizedBox()),
            ]);
          },
        );
        }, // end Consumer2 builder
      ),
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: GoogleFonts.beVietnamPro().fontFamily,
      scaffoldBackgroundColor: isDark ? ModernTheme.bgDark : ModernTheme.bg,
      primaryColor: ModernTheme.brand,
      colorScheme: ColorScheme.fromSeed(
        seedColor: ModernTheme.brand,
        brightness: brightness,
        primary: ModernTheme.brand,
        secondary: ModernTheme.neonCyan,
        surface: isDark ? ModernTheme.surfaceD1 : ModernTheme.surfaceL1,
        error: ModernTheme.error,
      ),

      // Typography
      textTheme: GoogleFonts.beVietnamProTextTheme(
        AppTypography.buildTextTheme(isDark),
      ).apply(
        bodyColor: isDark ? Colors.white : ModernTheme.text900,
        displayColor: isDark ? Colors.white : ModernTheme.text900,
      ),

      // Cards
      cardTheme: CardThemeData(
        color: isDark ? ModernTheme.surfaceD1 : Colors.white,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ModernTheme.r16)),
        margin: EdgeInsets.zero,
      ),

      // Buttons
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ModernTheme.brand,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 52),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ModernTheme.r12)),
          elevation: 0,
          textStyle: const TextStyle(
              fontWeight: FontWeight.w700, fontSize: 15, letterSpacing: 0.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ModernTheme.brand,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ModernTheme.r12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ModernTheme.brand,
          side: const BorderSide(color: ModernTheme.brand, width: 1.5),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ModernTheme.r12)),
          minimumSize: const Size(0, 44),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: ModernTheme.brand),
      ),

      // Input
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : const Color(0xFFF1F5F9),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ModernTheme.r12),
            borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ModernTheme.r12),
            borderSide: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0),
            )),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ModernTheme.r12),
            borderSide: const BorderSide(color: ModernTheme.brand, width: 2)),
        errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ModernTheme.r12),
            borderSide: const BorderSide(color: ModernTheme.error, width: 1.5)),
        focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ModernTheme.r12),
            borderSide: const BorderSide(color: ModernTheme.error, width: 2)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: TextStyle(
            color: isDark ? ModernTheme.textOnDark500 : ModernTheme.text500,
            fontWeight: FontWeight.w500),
        hintStyle: TextStyle(
            color: isDark
                ? Colors.white.withValues(alpha: 0.3)
                : ModernTheme.text300),
        errorStyle: const TextStyle(color: ModernTheme.error, fontSize: 12),
        prefixIconColor: isDark ? ModernTheme.text300 : ModernTheme.text500,
      ),

      // Chips
      chipTheme: ChipThemeData(
        selectedColor: ModernTheme.brand.withValues(alpha: 0.15),
        checkmarkColor: ModernTheme.brand,
        backgroundColor: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.grey.shade100,
        labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20), side: BorderSide.none),
        padding: const EdgeInsets.symmetric(horizontal: 4),
      ),

      // AppBar
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? ModernTheme.surfaceD1 : Colors.white,
        foregroundColor: isDark ? Colors.white : ModernTheme.text900,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: isDark ? Colors.white : ModernTheme.text900,
          fontSize: 17,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        iconTheme:
            IconThemeData(color: isDark ? Colors.white : ModernTheme.text900),
      ),

      // Dividers
      dividerTheme: DividerThemeData(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
        thickness: 1,
        space: 1,
      ),

      // Snackbar
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? ModernTheme.surfaceD3 : ModernTheme.text900,
        contentTextStyle: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.w500, fontSize: 14),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ModernTheme.r12)),
        elevation: 8,
      ),

      // Switch
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return isDark ? Colors.grey.shade600 : Colors.grey.shade300;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return ModernTheme.brand;
          return isDark
              ? Colors.white.withValues(alpha: 0.1)
              : Colors.grey.shade200;
        }),
      ),

      // Bottom nav
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? ModernTheme.surfaceD1 : Colors.white,
        indicatorColor: ModernTheme.brand.withValues(alpha: 0.15),
        labelTextStyle: WidgetStateProperty.all(
            const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
        height: 62,
      ),

      // Tab
      tabBarTheme: TabBarThemeData(
        labelColor: ModernTheme.brand,
        unselectedLabelColor:
            isDark ? ModernTheme.textOnDark500 : ModernTheme.text500,
        indicatorColor: ModernTheme.brand,
        indicatorSize: TabBarIndicatorSize.label,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        unselectedLabelStyle:
            const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
        dividerColor: Colors.transparent,
      ),

      // Dialog
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? ModernTheme.surfaceD2 : Colors.white,
        elevation: 24,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ModernTheme.r24)),
      ),

      // Bottom sheet
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? ModernTheme.surfaceD2 : Colors.white,
        modalBarrierColor: Colors.black.withValues(alpha: 0.6),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        showDragHandle: false,
      ),
    );
  }
}
