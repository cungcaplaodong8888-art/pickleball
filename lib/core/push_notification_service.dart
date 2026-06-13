import 'dart:async';
import 'dart:convert';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'router.dart';
import '../logic/notification_provider.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint("Handling a background message: ${message.messageId}");
}

class PushNotificationService {
  static final _supabase = Supabase.instance.client;
  static final FlutterLocalNotificationsPlugin _localNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    tz.initializeTimeZones();

    // 1. Firebase Messaging setup
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // 2. Local Notifications setup
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse details) {
        final payload = details.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          final data = Map<String, dynamic>.from(
            jsonDecode(payload) as Map<String, dynamic>,
          );
          final navContext = AppRouter.navigatorKey.currentContext;
          if (navContext != null) {
            navigateFromData(navContext, data);
          }
        } catch (e) {
          debugPrint('[Push] Failed to handle local notification tap: $e');
        }
      },
    );

    // 3. Create Android notification channel for foreground messages
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'high_importance_channel',
      'Thong bao quan trong',
      description: 'Kenh nhan thong bao tu Pickleball Pro',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );
    await _localNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    debugPrint('[Push] Firebase and Local Notifications initialized.');
  }

  static Future<void> initForUser(String userId) async {
    bool granted = false;
    try {
      granted = await requestPermission();
    } catch (e) {
      print('[Push] requestPermission failed (non-fatal): $e');
    }
    if (!granted) {
      debugPrint('[Push] Permission denied - skip token save');
      return;
    }

    String? token;
    try {
      token = await getToken();
    } catch (e) {
      print('[Push] getToken failed (Service Worker error?): $e');
      return;
    }

    if (token != null) {
      await saveFcmToken(userId, token);
      print('FCM token da duoc cap nhat cho user: $userId');
    }

    FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
      saveFcmToken(userId, newToken);
    });
  }

  static Future<bool> requestPermission() async {
    final settings = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    return settings.authorizationStatus == AuthorizationStatus.authorized;
  }

  static Future<String?> getToken() async {
    if (kIsWeb) {
      const rawVapid =
          'BDzBSWG5q7_8TUGO9pJ4q81pJFgQfplHStEtcfk1e8MpUybOlFSKE2N4kdksYHZg-ilunKOdNtNNucOKHVbZXEc';
      final sanitizedVapid = _prepareVapidKey(rawVapid);

      debugPrint('[Push] Requesting Web Token with VAPID: $sanitizedVapid');
      try {
        return await FirebaseMessaging.instance
            .getToken(vapidKey: sanitizedVapid)
            .timeout(const Duration(seconds: 2));
      } on TimeoutException {
        debugPrint(
          '[Push] Web service worker not responding (Timeout) - continuing without push.',
        );
        return null;
      } catch (e) {
        debugPrint('[Push] getToken error (Web): $e');
        return null;
      }
    }
    return await FirebaseMessaging.instance.getToken();
  }

  static String _prepareVapidKey(String key) {
    try {
      String normalized = key.trim().replaceAll(RegExp(r'\s+'), '');
      final Uint8List bytes = base64Decode(base64.normalize(normalized));

      debugPrint('[Push] VAPID Key Byte Length: ${bytes.length}');
      if (bytes.length != 65) {
        debugPrint(
          '[Push] WARNING: VAPID Public Key should be 65 bytes. Current: ${bytes.length}',
        );
      }

      return base64UrlEncode(bytes).split('=')[0];
    } catch (e) {
      debugPrint('[Push] VAPID Normalization Error: $e');
      return key;
    }
  }

  static Future<void> saveFcmToken(String userId, String token) async {
    try {
      debugPrint('[FCM] DEVICE TOKEN: $token');
      await _supabase.from('profiles').update({
        'fcm_token': token,
        'fcm_updated_at': DateTime.now().toIso8601String(),
      }).eq('id', userId);
      debugPrint('[Push] FCM token saved for user $userId');
    } catch (e) {
      debugPrint('[Push] Error saving FCM token: $e');
    }
  }

  static Future<void> clearFcmToken(String userId) async {
    try {
      await _supabase.from('profiles').update({'fcm_token': null}).eq(
        'id',
        userId,
      );
    } catch (_) {}
  }

  static Future<void> scheduleCourtReminder(
    DateTime bookingTime,
    String courtName,
  ) async {
    final reminderTime = bookingTime.subtract(const Duration(minutes: 30));
    if (reminderTime.isBefore(DateTime.now())) return;

    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'court_reminders',
      'Court Reminders',
      channelDescription: 'Alerts before your match starts',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );

    const NotificationDetails platformChannelSpecifics = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBadge: true,
      ),
    );

    await _localNotificationsPlugin.zonedSchedule(
      bookingTime.millisecondsSinceEpoch ~/ 1000,
      'Sap den gio choi roi!',
      'Tran dau cua ban tai $courtName se bat dau sau 30 phut.',
      tz.TZDateTime.from(reminderTime, tz.local),
      platformChannelSpecifics,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
    debugPrint('[Push] Scheduled reminder for: $reminderTime at $courtName');
  }

  static void setupHandlers({
    required BuildContext context,
    required NotificationProvider notifProvider,
  }) {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      if (message.notification != null) {
        notifProvider.insertFromFcm(message.data);
        _showLocalNotification(message);
        _showForegroundHUD(context, message);
      }
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      navigateFromData(context, message.data);
    });

    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null) {
        Future.delayed(const Duration(milliseconds: 500), () {
          navigateFromData(context, message.data);
        });
      }
    });
  }

  static Future<void> _showLocalNotification(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;

    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'high_importance_channel',
      'Thong bao quan trong',
      channelDescription: 'Kenh nhan thong bao tu Pickleball Pro',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );
    const NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBadge: true,
      ),
    );

    await _localNotificationsPlugin.show(
      message.hashCode,
      notification.title,
      notification.body,
      details,
      payload: jsonEncode(message.data),
    );
  }

  static void _showForegroundHUD(BuildContext context, RemoteMessage message) {
    final snackBar = SnackBar(
      elevation: 10,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      duration: const Duration(seconds: 4),
      padding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      content: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFD4AF37), Color(0xFFC5A028)],
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.bolt_rounded, color: Colors.white, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message.notification?.title ?? 'Tin hieu moi',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      message.notification?.body ?? '',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => navigateFromData(context, message.data),
                child: const Text(
                  'XEM',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    ScaffoldMessenger.of(context).showSnackBar(snackBar);
  }

  static void navigateFromData(BuildContext context, Map<String, dynamic> data) {
    debugPrint('[Push] navigateFromData payload: $data');
    
    final route = data['route'] as String?;
    final entityType = data['entity_type'] as String?;
    final entityId = data['entity_id'] as String?;
    final type = data['type'] as String?;

    // Detailed logging for Phase 6 debugging
    if (type == 'payment_review' || route == 'owner_match_detail') {
      debugPrint('[Push][Phase6] Payment Review detected. MatchID: $entityId, Route: $route');
    }

    if (route != null && route.isNotEmpty) {
      if (route == 'owner_match_detail' && entityId != null) {
        context.push('/home/match/$entityId/room');
      } else {
        context.push(route);
      }
      return;
    }

    if (entityType != null && entityId != null) {
      switch (entityType) {
        case 'profile':
          context.push('/home/player/$entityId');
          return;
        case 'match':
          // Owners and players both go to the match room/chat
          context.push('/home/match/$entityId/room');
          return;
        default:
          context.go('/home');
          return;
      }
    }
    switch (type) {
      case 'payment_review':
        if (entityId != null) {
          context.push('/home/match/$entityId/room');
        } else {
          context.go('/home/notifications');
        }
        break;
      case 'friend':
        context.push('/home/friends');
        break;
      case 'message':
        context.go('/home');
        break;
      default:
        context.push('/home/notifications');
    }
  }
}
