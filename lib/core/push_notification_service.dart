// lib/core/push_notification_service.dart
//
// SETUP (3 bước):
// 1. Thêm vào pubspec.yaml:
//      firebase_core: ^3.0.0
//      firebase_messaging: ^15.0.0
//      flutter_local_notifications: ^17.0.0
//
// 2. Chạy: flutterfire configure
//    → Tự sinh firebase_options.dart
//
// 3. Uncomment tất cả block "// ⚡ UNCOMMENT" bên dưới
//
// Android thêm vào AndroidManifest.xml:
//   <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../logic/notification_provider.dart';

// ⚡ UNCOMMENT sau khi chạy flutterfire configure:
// import 'package:firebase_core/firebase_core.dart';
// import 'package:firebase_messaging/firebase_messaging.dart';
// import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// import '../firebase_options.dart';

/// Background message handler — PHẢI là top-level function
// ⚡ UNCOMMENT:
// @pragma('vm:entry-point')
// Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
//   await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
//   debugPrint('[Push] Background: ${message.messageId}');
//   // Không cần làm gì thêm — foreground handler sẽ sync khi app mở lại
// }

class PushNotificationService {
  static final _supabase = Supabase.instance.client;
  // ⚡ UNCOMMENT:
  // static final _localNotif = FlutterLocalNotificationsPlugin();
  // static const _channelId = 'pickleball_notif';

  // ── Initialize ────────────────────────────────────────────────

  static Future<void> initialize() async {
    // ⚡ UNCOMMENT:
    // await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    // FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    // await _setupLocalNotifications();
    debugPrint('[Push] initialized (FCM inactive — thêm firebase_messaging vào pubspec)');
  }

  // ── Permission ────────────────────────────────────────────────

  static Future<bool> requestPermission() async {
    // ⚡ UNCOMMENT:
    // final settings = await FirebaseMessaging.instance.requestPermission(
    //   alert: true, badge: true, sound: true,
    // );
    // return settings.authorizationStatus == AuthorizationStatus.authorized;
    return false;
  }

  // ── Token management ──────────────────────────────────────────

  /// Gọi sau khi user đăng nhập thành công.
  static Future<void> saveFcmToken(String userId) async {
    // ⚡ UNCOMMENT:
    // final token = await FirebaseMessaging.instance.getToken();
    // if (token == null) return;
    // await _upsertToken(userId, token);
    //
    // // Tự refresh khi OS rotate token
    // FirebaseMessaging.instance.onTokenRefresh.listen((newToken) async {
    //   await _upsertToken(userId, newToken);
    // });
    debugPrint('[Push] saveFcmToken: FCM inactive');
  }

  /// Gọi khi user đăng xuất.
  static Future<void> clearFcmToken(String userId) async {
    // ⚡ UNCOMMENT:
    // await _supabase.from('profiles')
    //     .update({'fcm_token': null, 'fcm_updated_at': DateTime.now().toIso8601String()})
    //     .eq('id', userId);
    debugPrint('[Push] clearFcmToken: FCM inactive');
  }

  // ⚡ UNCOMMENT:
  // static Future<void> _upsertToken(String userId, String token) async {
  //   await _supabase.from('profiles').update({
  //     'fcm_token': token,
  //     'fcm_updated_at': DateTime.now().toIso8601String(),
  //   }).eq('id', userId);
  //   debugPrint('[Push] token saved: ${token.substring(0, 20)}...');
  // }

  // ── Foreground + tap handlers ─────────────────────────────────

  /// Gọi 1 lần trong HomeScreen.didChangeDependencies()
  /// Xử lý 3 luồng: foreground, background tap, terminated tap
  static void setupHandlers({
    required BuildContext context,
    required NotificationProvider notifProvider,
  }) {
    // ── 3. App terminated → user tap notification ──────────────
    // PHẢI kiểm tra đầu tiên vì chỉ available ngay sau launch
    // ⚡ UNCOMMENT:
    // FirebaseMessaging.instance.getInitialMessage().then((message) {
    //   if (message != null) {
    //     debugPrint('[Push] Opened from terminated: ${message.messageId}');
    //     // Delay nhỏ để router sẵn sàng
    //     Future.delayed(const Duration(milliseconds: 300), () {
    //       if (context.mounted) _navigateFromData(context, message.data);
    //     });
    //   }
    // });

    // ── 2. App background → user tap notification ──────────────
    // ⚡ UNCOMMENT:
    // FirebaseMessaging.onMessageOpenedApp.listen((message) {
    //   debugPrint('[Push] Opened from background: ${message.messageId}');
    //   if (context.mounted) _navigateFromData(context, message.data);
    // });

    // ── 1. App foreground → notification đến ──────────────────
    // ⚡ UNCOMMENT:
    // FirebaseMessaging.onMessage.listen((message) {
    //   debugPrint('[Push] Foreground: ${message.messageId}');
    //
    //   // ✅ FCM DEDUP: check nếu realtime đã insert rồi → bỏ qua local notif
    //   final notifId = message.data['notification_id'] as String?;
    //   if (notifId != null) {
    //     final alreadyIn = notifProvider.notifications.any((n) => n.id == notifId);
    //     if (alreadyIn) {
    //       debugPrint('[Push] dedup: $notifId đã có từ realtime, skip local notif');
    //       return;
    //     }
    //   }
    //
    //   // Chưa có → insert vào provider VÀ show local notification
    //   notifProvider.insertFromFcm(message.data);
    //   _showLocalNotification(
    //     title: message.notification?.title ?? 'Thông báo mới',
    //     body: message.notification?.body ?? '',
    //     data: message.data,
    //   );
    // });

    debugPrint('[Push] setupHandlers: FCM inactive');
  }

  // ── Deep link navigation ──────────────────────────────────────

  static void _navigateFromData(
      BuildContext context, Map<String, dynamic> data) {
    final entityType = data['entity_type'] as String?;
    final entityId = data['entity_id'] as String?;
    final type = data['type'] as String?;

    // Ưu tiên entity deep link
    if (entityType != null && entityId != null) {
      switch (entityType) {
        case 'profile':
          context.push('/home/player/$entityId');
          return;
        case 'match':
          context.push('/home/match/$entityId/chat');
          return;
        case 'post':
          // Khi có route /home/post/:id thì đổi ở đây
          context.go('/home');
          return;
        case 'court':
          context.go('/home');
          return;
      }
    }

    // Fallback theo type
    switch (type) {
      case 'friend':
        context.push('/home/friends');
        break;
      case 'match':
        context.go('/home'); // Tab matches
        break;
      default:
        context.push('/home/notifications');
    }
  }

  // ── Local notification display ────────────────────────────────

  // ⚡ UNCOMMENT:
  // static Future<void> _setupLocalNotifications() async {
  //   const android = AndroidInitializationSettings('@mipmap/ic_launcher');
  //   const ios = DarwinInitializationSettings(
  //     requestAlertPermission: false,
  //     requestBadgePermission: false,
  //     requestSoundPermission: false,
  //   );
  //   await _localNotif.initialize(
  //     const InitializationSettings(android: android, iOS: ios),
  //     onDidReceiveNotificationResponse: (details) {
  //       // Handle tap on local notification (khi foreground)
  //     },
  //   );
  //
  //   await _localNotif
  //       .resolvePlatformSpecificImplementation<
  //           AndroidFlutterLocalNotificationsPlugin>()
  //       ?.createNotificationChannel(const AndroidNotificationChannel(
  //         _channelId,
  //         'Pickleball Notifications',
  //         importance: Importance.high,
  //         enableVibration: true,
  //       ));
  // }
  //
  // static Future<void> _showLocalNotification({
  //   required String title,
  //   required String body,
  //   Map<String, dynamic>? data,
  // }) async {
  //   await _localNotif.show(
  //     DateTime.now().millisecondsSinceEpoch ~/ 1000 % 2147483647,
  //     title,
  //     body,
  //     const NotificationDetails(
  //       android: AndroidNotificationDetails(
  //         _channelId, 'Pickleball Notifications',
  //         importance: Importance.high,
  //         priority: Priority.high,
  //         icon: '@mipmap/ic_launcher',
  //       ),
  //       iOS: DarwinNotificationDetails(
  //         presentAlert: true,
  //         presentBadge: true,
  //         presentSound: true,
  //       ),
  //     ),
  //   );
  // }
}

// ================================================================
// SUPABASE EDGE FUNCTION: send-push-notification
// Tạo file: supabase/functions/send-push-notification/index.ts
// ================================================================
//
// import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
// import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
//
// const supabase = createClient(
//   Deno.env.get("SUPABASE_URL")!,
//   Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
// );
//
// serve(async (req) => {
//   const payload = await req.json();
//   const record = payload.record; // INSERT payload từ webhook
//
//   // Lấy FCM token
//   const { data: profile } = await supabase
//     .from("profiles")
//     .select("fcm_token")
//     .eq("id", record.user_id)
//     .single();
//
//   if (!profile?.fcm_token) return new Response("no token");
//
//   // Gửi FCM (FCM HTTP v1 API)
//   const fcmRes = await fetch(
//     `https://fcm.googleapis.com/fcm/send`,
//     {
//       method: "POST",
//       headers: {
//         Authorization: `key=${Deno.env.get("FCM_SERVER_KEY")}`,
//         "Content-Type": "application/json",
//       },
//       body: JSON.stringify({
//         to: profile.fcm_token,
//         notification: {
//           title: record.title || "Thông báo mới",
//           body: record.body || record.message || "",
//         },
//         data: {
//           // ✅ truyền notification_id để Flutter dedup với realtime
//           notification_id: record.id,
//           entity_type: record.entity_type ?? "",
//           entity_id: record.entity_id ?? "",
//           type: record.type,
//         },
//       }),
//     }
//   );
//
//   const result = await fcmRes.json();
//   return new Response(JSON.stringify(result));
// });
//
// Deploy: supabase functions deploy send-push-notification
//
// Webhook: Supabase Dashboard → Database → Webhooks
//   → Table: notifications, Event: INSERT
//   → URL: https://<project>.supabase.co/functions/v1/send-push-notification
// ================================================================
