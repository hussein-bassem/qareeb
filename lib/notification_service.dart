
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

const Color purple = Color(0xFF9B78F2);
const Color darkSurface = Color(0xFF1D1728);
const Color mutedText = Color(0xFFB9ADC9);

@pragma('vm:entry-point')
Future<void> qareebFirebaseMessagingBackgroundHandler(
  RemoteMessage message,
) async {
  await Firebase.initializeApp();
}

class QareebNotifications {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static SharedPreferences? _prefs;
  static bool _ready = false;

  static StreamSubscription<RemoteMessage>? _messageSubscription;
  static StreamSubscription<String>? _tokenSubscription;
  static StreamSubscription<User?>? _authSubscription;

  static String? _currentToken;
  static String? _lastUid;

  static bool get soundEnabled => _prefs?.getBool('notif_sound') ?? true;
  static bool get vibrationEnabled =>
      _prefs?.getBool('notif_vibration') ?? true;
  static bool get showPreview => _prefs?.getBool('notif_preview') ?? true;

  static Future<void> initialize(SharedPreferences prefs) async {
    if (_ready) return;

    _prefs = prefs;

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );

    await _plugin.initialize(settings);

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.requestNotificationsPermission();

    FirebaseMessaging.onBackgroundMessage(
      qareebFirebaseMessagingBackgroundHandler,
    );

    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    _messageSubscription =
        FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    _tokenSubscription =
        FirebaseMessaging.instance.onTokenRefresh.listen((token) {
      _currentToken = token;
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        _saveToken(user, token);
      }
    });

    _authSubscription =
        FirebaseAuth.instance.authStateChanges().listen(_handleAuthChange);

    _ready = true;
  }

  static Future<void> _handleAuthChange(User? user) async {
    final newUid = user?.uid;

    if (_lastUid != null && _lastUid != newUid && _currentToken != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(_lastUid)
            .collection('fcmTokens')
            .doc(_currentToken)
            .delete();
      } catch (_) {}
    }

    _lastUid = newUid;

    if (user != null) {
      await _registerDevice(user);
    }
  }

  static Future<void> _registerDevice(User user) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;

      _currentToken = token;
      await _saveToken(user, token);
    } catch (_) {
      // يعاد التسجيل عند تحديث الرمز أو تسجيل الدخول مرة أخرى.
    }
  }

  static Future<void> _saveToken(User user, String token) async {
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('fcmTokens')
          .doc(token)
          .set({
        'token': token,
        'platform': 'android',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      // قد تفشل العملية إلى أن تُحدّث قواعد Firestore.
    }
  }

  static Future<void> _handleForegroundMessage(
    RemoteMessage message,
  ) async {
    final notification = message.notification;
    final data = message.data;

    final senderName =
        notification?.title ?? data['senderName'] ?? 'رسالة جديدة';
    final messageText =
        notification?.body ?? data['message'] ?? 'لديك رسالة جديدة';

    await showMessage(
      senderName: senderName.toString(),
      message: messageText.toString(),
    );
  }

  static Future<void> saveOption(String key, bool value) async {
    await _prefs?.setBool(key, value);
  }

  static Future<void> _show({
    required String key,
    required String channel,
    required String channelName,
    required String title,
    required String body,
    required String hiddenBody,
  }) async {
    if (!_ready || !(_prefs?.getBool(key) ?? true)) return;

    final sound = soundEnabled;
    final vibration = vibrationEnabled;
    final channelId =
        '${channel}_${sound ? 'sound' : 'silent'}_${vibration ? 'vibrate' : 'still'}';

    final details = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'إشعارات تطبيق QAREEB',
      importance: Importance.max,
      priority: Priority.high,
      playSound: sound,
      enableVibration: vibration,
      visibility: showPreview
          ? NotificationVisibility.public
          : NotificationVisibility.private,
    );

    final id =
        DateTime.now().millisecondsSinceEpoch.remainder(2147483647);

    await _plugin.show(
      id,
      showPreview ? title : 'QAREEB',
      showPreview ? body : hiddenBody,
      NotificationDetails(android: details),
    );
  }

  static Future<void> showMessage({
    required String senderName,
    required String message,
  }) {
    return _show(
      key: 'notif_messages',
      channel: 'qareeb_messages',
      channelName: 'الرسائل',
      title: senderName,
      body: message,
      hiddenBody: 'لديك رسالة جديدة',
    );
  }

  static Future<void> showNearby(String name) {
    return _show(
      key: 'notif_nearby',
      channel: 'qareeb_nearby',
      channelName: 'الأجهزة القريبة',
      title: 'شخص قريب منك',
      body: '$name أصبح قريباً',
      hiddenBody: 'تم العثور على جهاز قريب',
    );
  }

  static Future<void> showGroup({
    required String groupName,
    required String senderName,
    required String message,
  }) {
    return _show(
      key: 'notif_groups',
      channel: 'qareeb_groups',
      channelName: 'المجموعات',
      title: '$senderName • $groupName',
      body: message,
      hiddenBody: 'لديك إشعار جديد من مجموعة',
    );
  }

  static Future<void> showCall(String callerName) {
    return _show(
      key: 'notif_calls',
      channel: 'qareeb_calls',
      channelName: 'المكالمات',
      title: 'مكالمة واردة',
      body: 'اتصال من $callerName',
      hiddenBody: 'لديك مكالمة واردة',
    );
  }

  static Future<void> showTest() async {
    if (!_ready) return;

    final details = AndroidNotificationDetails(
      'qareeb_test_${soundEnabled}_${vibrationEnabled}',
      'اختبار الإشعارات',
      channelDescription: 'اختبار إشعارات QAREEB',
      importance: Importance.max,
      priority: Priority.high,
      playSound: soundEnabled,
      enableVibration: vibrationEnabled,
    );

    await _plugin.show(
      999001,
      'QAREEB',
      'الإشعارات تعمل بصورة صحيحة 💜',
      NotificationDetails(android: details),
    );
  }
}

class NotificationSettingsPage extends StatefulWidget {
  final SharedPreferences prefs;

  const NotificationSettingsPage({super.key, required this.prefs});

  @override
  State<NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState
    extends State<NotificationSettingsPage> {
  late bool messages;
  late bool nearby;
  late bool groups;
  late bool calls;
  late bool sound;
  late bool vibration;
  late bool preview;

  @override
  void initState() {
    super.initState();
    messages = widget.prefs.getBool('notif_messages') ?? true;
    nearby = widget.prefs.getBool('notif_nearby') ?? true;
    groups = widget.prefs.getBool('notif_groups') ?? true;
    calls = widget.prefs.getBool('notif_calls') ?? true;
    sound = widget.prefs.getBool('notif_sound') ?? true;
    vibration = widget.prefs.getBool('notif_vibration') ?? true;
    preview = widget.prefs.getBool('notif_preview') ?? true;
  }

  Future<void> change(
    String key,
    bool value,
    void Function(bool) update,
  ) async {
    setState(() => update(value));
    await QareebNotifications.saveOption(key, value);
  }

  Widget option({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required IconData icon,
  }) {
    return Card(
      child: SwitchListTile(
        secondary: Icon(icon, color: purple),
        title: Text(title),
        subtitle: Text(
          subtitle,
          style: const TextStyle(color: mutedText, fontSize: 12),
        ),
        value: value,
        activeColor: purple,
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('إعدادات الإشعارات')),
        body: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            const Text(
              'أنواع الإشعارات',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: purple,
              ),
            ),
            const SizedBox(height: 8),
            option(
              title: 'الرسائل',
              subtitle: 'إشعار عند وصول رسالة جديدة',
              value: messages,
              icon: Icons.message_outlined,
              onChanged: (v) =>
                  change('notif_messages', v, (x) => messages = x),
            ),
            option(
              title: 'الأجهزة القريبة',
              subtitle: 'إشعار عند العثور على شخص قريب',
              value: nearby,
              icon: Icons.radar,
              onChanged: (v) =>
                  change('notif_nearby', v, (x) => nearby = x),
            ),
            option(
              title: 'المجموعات',
              subtitle: 'إشعارات رسائل ودعوات المجموعات عند ربطها',
              value: groups,
              icon: Icons.groups_outlined,
              onChanged: (v) =>
                  change('notif_groups', v, (x) => groups = x),
            ),
            option(
              title: 'المكالمات',
              subtitle: 'تنبيهات المكالمات عند إضافة نظام المكالمات',
              value: calls,
              icon: Icons.call_outlined,
              onChanged: (v) =>
                  change('notif_calls', v, (x) => calls = x),
            ),
            const SizedBox(height: 16),
            const Text(
              'طريقة التنبيه والخصوصية',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: purple,
              ),
            ),
            const SizedBox(height: 8),
            option(
              title: 'الصوت',
              subtitle: 'تشغيل صوت الإشعار',
              value: sound,
              icon: Icons.volume_up_outlined,
              onChanged: (v) =>
                  change('notif_sound', v, (x) => sound = x),
            ),
            option(
              title: 'الاهتزاز',
              subtitle: 'اهتزاز الهاتف عند وصول الإشعار',
              value: vibration,
              icon: Icons.vibration,
              onChanged: (v) =>
                  change('notif_vibration', v, (x) => vibration = x),
            ),
            option(
              title: 'إظهار محتوى الرسالة',
              subtitle: 'عند إيقافه يظهر إشعار دون نص الرسالة',
              value: preview,
              icon: Icons.visibility_outlined,
              onChanged: (v) =>
                  change('notif_preview', v, (x) => preview = x),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () async {
                await QareebNotifications.showTest();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم إرسال إشعار الاختبار'),
                  ),
                );
              },
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('اختبار الإشعارات'),
            ),
          ],
        ),
      ),
    );
  }
}
