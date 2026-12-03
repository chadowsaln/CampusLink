import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as tzdata;

class NotificationService {
  NotificationService._();

  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  static Future<void> initialize() async {
    try {
      tzdata.initializeTimeZones();
    } catch (_) {
      // Best-effort.
    }

    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwin = DarwinInitializationSettings();
    const settings = InitializationSettings(android: android, iOS: darwin);
    try {
      await _local.initialize(settings: settings);
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Local notifications init failed: $error');
      }
    }

    try {
      await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final token = await messaging.getToken();
      if (kDebugMode) {
        debugPrint('FCM token: $token');
      }
    } catch (error) {
      if (kDebugMode) {
        debugPrint('Firebase messaging init failed: $error');
      }
    }
  }

  static Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'campuslink_default',
        'CampusLink',
        channelDescription: 'CampusLink reminders',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(),
    );
    try {
      await _local.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
      );
    } catch (_) {
      // Best-effort.
    }
  }
}

final Provider<NotificationService> notificationServiceProvider =
    Provider<NotificationService>((ref) => NotificationService._());
