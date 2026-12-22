
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_nearby_connections_plus/flutter_nearby_connections_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

import 'notification_service.dart';

const Color purple = Color(0xFF9B78F2);
const Color purpleLight = Color(0xFFC5AEFF);
const Color background = Color(0xFF100C18);
const Color surface = Color(0xFF1D1728);
const Color surface2 = Color(0xFF292039);
const Color textColor = Color(0xFFF4EFFB);
const Color muted = Color(0xFFB9ADC9);

// ضع هنا App ID الحقيقي من لوحة OneSignal.
// اترك القيمة كما هي مؤقتاً إذا لم تنشئ تطبيق QAREEB في OneSignal بعد.
const String oneSignalAppId = 'ed5f430f-03c9-4f6f-97fb-cfd0a588c70b';

bool get oneSignalConfigured =>
    oneSignalAppId.isNotEmpty &&
    oneSignalAppId != 'PUT_YOUR_ONESIGNAL_APP_ID_HERE';

Future<void> initializeQareebPush(User? account) async {
  if (!oneSignalConfigured) {
    debugPrint('QAREEB: ضع OneSignal App ID لتفعيل الإشعارات البعيدة.');
    return;
  }

  try {
    await OneSignal.initialize(oneSignalAppId);
    if (account != null) {
      await OneSignal.login(account.uid);
    }
    await OneSignal.Notifications.requestPermission(true);
  } catch (e) {
    // لا نوقف تشغيل التطبيق إذا تعذر تهيئة خدمة الإشعارات.
    debugPrint('QAREEB OneSignal initialization error: $e');
  }
}

Future<void> linkQareebPushUser(String uid) async {
  if (!oneSignalConfigured || uid.isEmpty) return;
  try {
    await OneSignal.login(uid);
  } catch (e) {
    debugPrint('QAREEB OneSignal login error: $e');
  }
}

Future<void> logoutQareebPushUser() async {
  if (!oneSignalConfigured) return;
  try {
    await OneSignal.logout();
  } catch (e) {
    debugPrint('QAREEB OneSignal logout error: $e');
  }
}

final ValueNotifier<List<Device>> deviceFallback =
    ValueNotifier<List<Device>>([]);

bool validUsername(String value) {
  return value.length >= 4 &&
      RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9._]*[A-Za-z0-9])$')
          .hasMatch(value);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await initializeQareebPush(FirebaseAuth.instance.currentUser);

  final prefs = await SharedPreferences.getInstance();
  await QareebNotifications.initialize(prefs);

  final name = prefs.getString('qareeb_name')?.trim() ?? '';
  final user = prefs.getString('qareeb_user')?.trim() ?? '';

  final valid = name.isNotEmpty &&
      FirebaseAuth.instance.currentUser != null;

  runApp(QareebApp(
    prefs: prefs,
    savedName: valid ? name : null,
    savedUser: valid ? user : '',
  ));
}

class QareebApp extends StatelessWidget {
  final SharedPreferences prefs;
  final String? savedName;
  final String? savedUser;

  const QareebApp({
    super.key,
    required this.prefs,
    this.savedName,
    this.savedUser,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'QAREEB',
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: background,
        colorScheme: ColorScheme.fromSeed(
          seedColor: purple,
          brightness: Brightness.dark,
          surface: surface,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: background,
          foregroundColor: textColor,
          elevation: 0,
          centerTitle: false,
        ),
        cardTheme: CardTheme(
          color: surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Colors.white10),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surface2,
          hintStyle: const TextStyle(color: muted),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: purple),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: purple,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 14,
            ),
          ),
        ),
      ),
      home: savedName != null
          ? MainShell(
              name: savedName!,
              user: savedUser!,
              prefs: prefs,
            )
          : LoginPage(prefs: prefs),
    );
  }
}

// تسجيل الدخول وإنشاء الحساب بالبريد الإلكتروني
class LoginPage extends StatefulWidget {
  final SharedPreferences prefs;

  const LoginPage({super.key, required this.prefs});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool loading = false;
  bool isLogin = true;
  bool obscurePassword = true;
  String error = '';

  String authError(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'email-already-in-use':
          return 'هذا البريد مستخدم مسبقاً. سجّل الدخول بدلاً من إنشاء حساب جديد.';
        case 'invalid-email':
          return 'صيغة البريد الإلكتروني غير صحيحة.';
        case 'weak-password':
          return 'كلمة المرور ضعيفة. استخدم 6 أحرف أو أكثر.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
        case 'too-many-requests':
          return 'محاولات كثيرة. انتظر قليلاً ثم حاول مرة ثانية.';
        case 'credential-already-in-use':
          return 'هذا البريد مرتبط بحساب آخر.';
        case 'provider-already-linked':
          return 'هذا الحساب مرتبط بالبريد الإلكتروني مسبقاً.';
        case 'network-request-failed':
          return 'تعذر الاتصال بالإنترنت. تحقق من الاتصال وحاول ثانية.';
      }
    }
    return 'تعذر إكمال العملية. تحقق من البيانات والإنترنت وحاول مرة ثانية.';
  }

  Future<String> _findUsername(User account) async {
    final result = await FirebaseFirestore.instance
        .collection('usernames')
        .where('uid', isEqualTo: account.uid)
        .limit(1)
        .get();
    if (result.docs.isNotEmpty) {
      return (result.docs.first.data()['username'] ?? '').toString();
    }
    return '';
  }

  Future<void> _saveUsername(String name, String username, User account) async {
    final normalized = username.trim().toLowerCase();
    if (normalized.isEmpty) {
      await widget.prefs.setString('qareeb_user', '');
      return;
    }
    if (!validUsername(normalized)) {
      throw Exception('INVALID_USERNAME');
    }
    final ref = FirebaseFirestore.instance.collection('usernames').doc(normalized);
    await FirebaseFirestore.instance.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (snap.exists && snap.data()?['uid'] != account.uid) {
        throw Exception('USERNAME_TAKEN');
      }
      tx.set(ref, {
        'uid': account.uid,
        'username': normalized,
        'displayName': name,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
    await widget.prefs.setString('qareeb_user', normalized);
  }

  Future<String> _profileName(User account) async {
    final currentName = account.displayName?.trim() ?? '';
    if (currentName.isNotEmpty) return currentName;

    final oldProfile = await FirebaseFirestore.instance
        .collection('usernames')
        .where('uid', isEqualTo: account.uid)
        .limit(1)
        .get();
    if (oldProfile.docs.isNotEmpty) {
      return (oldProfile.docs.first.data()['displayName'] ?? '').toString().trim();
    }
    return '';
  }

  Future<void> signInWithGoogle() async {
    if (loading) return;

    setState(() {
      loading = true;
      error = '';
    });

    try {
      // يفتح نافذة Google الرسمية لاختيار حساب موجود على الجهاز.
      // signOut هنا يزيل الاختيار السابق من Google Sign-In فقط،
      // ولا يسجل خروج المستخدم من Firebase.
      final googleSignIn = GoogleSignIn(
        scopes: const ['email', 'profile'],
      );
      await googleSignIn.signOut();

      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        // المستخدم أغلق نافذة اختيار الحساب.
        return;
      }

      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('GOOGLE_ID_TOKEN_MISSING');
      }

      final googleCredential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: idToken,
      );

      final current = FirebaseAuth.instance.currentUser;
      UserCredential result;

      if (current != null && current.isAnonymous) {
        // نحاول ربط حساب Google بالحساب الحالي حتى يبقى UID نفسه.
        result = await current.linkWithCredential(googleCredential);
      } else {
        result = await FirebaseAuth.instance.signInWithCredential(
          googleCredential,
        );
      }

      final account = result.user;
      if (account == null) {
        throw Exception('FIREBASE_USER_MISSING');
      }
      await linkQareebPushUser(account.uid);

      final savedUsername = await _findUsername(account);
      var display = await _profileName(account);

      if (display.isEmpty) {
        final googleName = googleUser.displayName?.trim() ?? '';
        display = googleName.isNotEmpty
            ? googleName
            : googleUser.email.split('@').first;
      }

      await account.updateDisplayName(display);
      await widget.prefs.setString('qareeb_name', display);
      await widget.prefs.setString('qareeb_user', savedUsername);
      await widget.prefs.setString('qareeb_email', googleUser.email);

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => MainShell(
            name: display,
            user: savedUsername,
            prefs: widget.prefs,
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      setState(() {
        final details = (e.message ?? '').trim();

        switch (e.code) {
          case 'credential-already-in-use':
          case 'account-exists-with-different-credential':
            error =
                'حساب Google هذا مرتبط بحساب QAREEB آخر. '
                'لا يمكن دمج الحسابين تلقائياً. سجّل الدخول بالحساب المرتبط أولاً. '
                '( ${e.code} )';
            break;
          case 'operation-not-allowed':
            error =
                'تسجيل Google غير مفعّل في إعدادات Firebase لهذا التطبيق. '
                '( ${e.code} )';
            break;
          case 'invalid-credential':
            error =
                'Firebase رفض بيانات Google. تحقق من ملف google-services.json '
                'وبصمة SHA-1 وSHA-256. ( ${e.code} )';
            break;
          case 'network-request-failed':
            error = 'تعذر الاتصال بالإنترنت. تحقق من الشبكة وحاول مرة ثانية.';
            break;
          case 'too-many-requests':
            error = 'محاولات كثيرة. انتظر قليلاً ثم حاول مرة ثانية.';
            break;
          default:
            error = 'فشل تسجيل الدخول من Firebase: ${e.code}'
                '${details.isEmpty ? '' : '\nالتفاصيل: $details'}';
        }
      });
    } on PlatformException catch (e) {
      if (!mounted) return;

      setState(() {
        final details = (e.message ?? '').trim();
        error = 'تعذر فتح/إكمال تسجيل Google. رمز الخطأ: ${e.code}'
            '${details.isEmpty ? '' : '\nالتفاصيل: $details'}';
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        final raw = e.toString();
        if (raw.contains('GOOGLE_ID_TOKEN_MISSING')) {
          error =
              'Google لم يرجع رمز تسجيل الدخول. راجع إعداد OAuth وملف google-services.json.';
        } else {
          error = 'حدث خطأ أثناء تسجيل Google:\n$raw';
        }
      });
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> submit() async {
    final email = emailController.text.trim();
    final password = passwordController.text;
    final name = nameController.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      setState(() => error = 'اكتب بريد إلكتروني صحيح.');
      return;
    }
    if (password.length < 6) {
      setState(() => error = 'كلمة المرور لازم تكون 6 أحرف أو أكثر.');
      return;
    }
    if (!isLogin && name.isEmpty) {
      setState(() => error = 'اكتب اسمك حتى يظهر للأشخاص القريبين.');
      return;
    }
    setState(() {
      loading = true;
      error = '';
    });

    try {
      UserCredential credential;
      final current = FirebaseAuth.instance.currentUser;

      if (isLogin) {
        credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      } else {
        final authCredential = EmailAuthProvider.credential(
          email: email,
          password: password,
        );
        if (current != null && current.isAnonymous) {
          credential = await current.linkWithCredential(authCredential);
        } else {
          credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
            email: email,
            password: password,
          );
        }
      }

      final account = credential.user;
      if (account == null) throw Exception('AUTH_USER_NULL');
      await linkQareebPushUser(account.uid);

      String display = isLogin ? '' : name;
      String savedUsername = await _findUsername(account);

      if (isLogin) {
        display = await _profileName(account);
      }

      if (display.isEmpty) {
        display = account.displayName ?? email.split('@').first;
      }
      if (display.isNotEmpty) await account.updateDisplayName(display);
      await widget.prefs.setString('qareeb_name', display);
      await widget.prefs.setString('qareeb_user', savedUsername);
      await widget.prefs.setString('qareeb_email', email);

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => MainShell(
            name: display,
            user: savedUsername,
            prefs: widget.prefs,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          if (e.toString().contains('USERNAME_TAKEN')) {
            error = 'هذا اليوزر محجوز، جرّب يوزراً آخر.';
          } else if (e.toString().contains('INVALID_USERNAME')) {
            error = 'صيغة اليوزر غير صحيحة.';
          } else {
            error = authError(e);
          }
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(25),
              child: Column(
                children: [
                  const BrandMark(size: 86),
                  const SizedBox(height: 24),
                  const Text(
                    'أهلاً بك في QAREEB',
                    style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text('قريب منك... حتى بدون إنترنت',
                      style: TextStyle(color: muted)),
                  const SizedBox(height: 35),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: loading ? null : signInWithGoogle,
                      icon: const Icon(Icons.account_circle_outlined),
                      label: const Text('المتابعة باستخدام Google'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (!isLogin) ...[
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'اسمك',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 15),
                  ],
                  TextField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 15),
                  TextField(
                    controller: passwordController,
                    obscureText: obscurePassword,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        onPressed: () => setState(() => obscurePassword = !obscurePassword),
                        icon: Icon(obscurePassword ? Icons.visibility : Icons.visibility_off),
                      ),
                    ),
                  ),
                  if (error.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(error, textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.redAccent)),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: loading ? null : submit,
                      child: Text(loading
                          ? 'يرجى الانتظار...'
                          : isLogin ? 'تسجيل الدخول' : 'إنشاء الحساب'),
                    ),
                  ),
                  TextButton(
                    onPressed: loading
                        ? null
                        : () => setState(() {
                              isLogin = !isLogin;
                              error = '';
                            }),
                    child: Text(isLogin
                        ? 'ما عندك حساب؟ أنشئ حساباً جديداً'
                        : 'عندك حساب؟ سجّل الدخول'),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'تقدر تختار حساب Google الموجود بجهازك، أو تستخدم البريد وكلمة المرور. اليوزر غير مطلوب ويمكن إضافته لاحقاً من الإعدادات.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}


class QareebChatMessage {
  final String id;
  final String text;
  final bool mine;
  final int timestamp;
  final String? replyTo;
  final bool edited;
  final Map<String, String> reactions;
  final String deliveryStatus; // sent, delivered, read

  const QareebChatMessage({
    required this.id,
    required this.text,
    required this.mine,
    required this.timestamp,
    this.replyTo,
    this.edited = false,
    this.reactions = const {},
    this.deliveryStatus = 'sent',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'mine': mine,
        'timestamp': timestamp,
        'replyTo': replyTo,
        'edited': edited,
        'reactions': reactions,
        'deliveryStatus': deliveryStatus,
      };

  factory QareebChatMessage.fromJson(Map<String, dynamic> json) =>
      QareebChatMessage(
        id: (json['id'] ?? '').toString(),
        text: (json['text'] ?? '').toString(),
        mine: json['mine'] == true,
        timestamp: (json['timestamp'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
        replyTo: json['replyTo']?.toString(),
        edited: json['edited'] == true,
        reactions: (json['reactions'] is Map)
            ? (json['reactions'] as Map).map(
                (key, value) => MapEntry(key.toString(), value.toString()),
              )
            : const {},
        deliveryStatus: (json['deliveryStatus'] ?? 'sent').toString(),
      );
}

String _encodeLocalMessage(QareebChatMessage message) =>
    jsonEncode({'__qareeb_local': true, ...message.toJson()});

QareebChatMessage? _decodeLocalMessage(String raw) {
  try {
    final value = jsonDecode(raw);
    if (value is Map && value['__qareeb_local'] == true) {
      return QareebChatMessage.fromJson(Map<String, dynamic>.from(value));
    }
  } catch (_) {}
  return null;
}

// هيكل التطبيق والتنقل
class MainShell extends StatefulWidget {
  final String name;
  final String user;
  final SharedPreferences prefs;

  const MainShell({
    super.key,
    required this.name,
    required this.user,
    required this.prefs,
  });

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int selected = 0;
  late String currentUsername;

  @override
  void initState() {
    super.initState();
    currentUsername = widget.user;
  }

  NearbyService? service;
  StreamSubscription? stateSubscription;
  StreamSubscription? dataSubscription;

  final ValueNotifier<List<Device>> devices =
      ValueNotifier<List<Device>>([]);

  final Map<String, ValueNotifier<List<String>>> conversations = {};
  String? activeChatId;

  String _unreadKey(String id) => 'qareeb_unread_$id';

  int unreadCount(String id) => widget.prefs.getInt(_unreadKey(id)) ?? 0;

  Future<void> _recordIncomingMessage(String id) async {
    if (activeChatId == id) return;
    final next = unreadCount(id) + 1;
    await widget.prefs.setInt(_unreadKey(id), next);
    if (mounted) setState(() {});
  }

  Future<void> _markConversationRead(String id) async {
    await widget.prefs.setInt(_unreadKey(id), 0);
    if (mounted) setState(() {});
  }

  final searchController = TextEditingController();
  final usernameSearchController = TextEditingController();
  final globalUsernameController = TextEditingController();
  String searchedUsername = '';
  bool hasSearchedUsername = false;

  bool globalSearchLoading = false;
  Map<String, dynamic>? globalSearchResult;
  String globalSearchError = '';

  bool starting = false;
  bool started = false;
  String status = 'ابدأ البحث لاكتشاف الأجهزة القريبة';

  String get ownDeviceName => currentUsername.isEmpty
      ? widget.name
      : '${widget.name} (@$currentUsername)';

  String _conversationKey(String id) => 'qareeb_chat_$id';

  ValueNotifier<List<String>> conversationFor(String id) {
    return conversations.putIfAbsent(id, () {
      final saved = widget.prefs.getStringList(_conversationKey(id)) ?? [];
      return ValueNotifier<List<String>>(List<String>.from(saved));
    });
  }

  Future<void> saveConversation(String id) async {
    final notifier = conversations[id];
    if (notifier == null) return;
    await widget.prefs.setStringList(_conversationKey(id), notifier.value);
  }

  Future<void> _sendReceipt(String deviceId, String type, String messageId) async {
    final nearby = service;
    if (nearby == null || messageId.isEmpty) return;
    try {
      await nearby.sendMessage(deviceId, jsonEncode({
        'qareeb': 1, 'type': type, 'id': messageId,
      }));
    } catch (e) {
      debugPrint('QAREEB receipt send failed: $e');
    }
  }

  Future<void> _markIncomingAsRead(String deviceId) async {
    final list = conversationFor(deviceId);
    for (final raw in list.value) {
      final message = _decodeLocalMessage(raw);
      if (message != null && !message.mine) {
        await _sendReceipt(deviceId, 'read', message.id);
      }
    }
    await _markConversationRead(deviceId);
  }

  Future<void> handleIncomingPacket(String deviceId, String raw) async {
    final list = conversationFor(deviceId);
    try {
      final packet = jsonDecode(raw);
      if (packet is Map && packet['qareeb'] == 1) {
        final type = packet['type']?.toString();
        if (type == 'delivered' || type == 'read') {
          final target = packet['id']?.toString();
          if (target == null || target.isEmpty) return;
          final updated = <String>[];
          for (final line in list.value) {
            final old = _decodeLocalMessage(line);
            if (old == null || old.id != target || !old.mine) {
              updated.add(line);
              continue;
            }
            final status = type == 'read' ? 'read' :
                (old.deliveryStatus == 'read' ? 'read' : 'delivered');
            updated.add(_encodeLocalMessage(QareebChatMessage(
              id: old.id, text: old.text, mine: old.mine,
              timestamp: old.timestamp, replyTo: old.replyTo,
              edited: old.edited, reactions: old.reactions,
              deliveryStatus: status,
            )));
          }
          list.value = updated;
          await saveConversation(deviceId);
          return;
        }
        if (type == 'message') {
          final msg = QareebChatMessage(
            id: packet['id']?.toString() ??
                DateTime.now().microsecondsSinceEpoch.toString(),
            text: packet['text']?.toString() ?? '',
            mine: false,
            timestamp: (packet['timestamp'] as num?)?.toInt() ??
                DateTime.now().millisecondsSinceEpoch,
            replyTo: packet['replyTo']?.toString(),
          );
          if (msg.text.isEmpty || list.value.any(
            (line) => _decodeLocalMessage(line)?.id == msg.id,
          )) return;
          list.value = [...list.value, _encodeLocalMessage(msg)];
          await saveConversation(deviceId);
          await _sendReceipt(deviceId, 'delivered', msg.id);
          if (activeChatId == deviceId) {
            await _sendReceipt(deviceId, 'read', msg.id);
          } else {
            await _recordIncomingMessage(deviceId);
          }
          String sender = 'شخص قريب';
          for (final device in devices.value) {
            if (device.deviceId == deviceId) {
              sender = displayName(device.deviceName);
              break;
            }
          }
          unawaited(QareebNotifications.showMessage(
            senderName: sender,
            message: msg.text,
          ));
          return;
        }
        if (type == 'reaction') {
          final target = packet['id']?.toString();
          final emoji = packet['emoji']?.toString() ?? '';
          if (target == null || target.isEmpty) return;
          final updated = <String>[];
          for (final line in list.value) {
            final old = _decodeLocalMessage(line);
            if (old == null || old.id != target) {
              updated.add(line);
              continue;
            }
            final reactions = Map<String, String>.from(old.reactions);
            if (emoji.isEmpty) {
              reactions.remove(deviceId);
            } else {
              reactions[deviceId] = emoji;
            }
            updated.add(_encodeLocalMessage(QareebChatMessage(
              id: old.id,
              text: old.text,
              mine: old.mine,
              timestamp: old.timestamp,
              replyTo: old.replyTo,
              edited: old.edited,
              reactions: reactions,
              deliveryStatus: old.deliveryStatus,
            )));
          }
          list.value = updated;
          await saveConversation(deviceId);
          return;
        }
        if (type == 'edit') {
          final target = packet['id']?.toString();
          final text = packet['text']?.toString() ?? '';
          if (target == null || target.isEmpty || text.trim().isEmpty) return;
          final updated = <String>[];
          for (final line in list.value) {
            final old = _decodeLocalMessage(line);
            if (old != null && old.id == target) {
              updated.add(_encodeLocalMessage(QareebChatMessage(
                id: old.id,
                text: text,
                mine: false,
                timestamp: old.timestamp,
                replyTo: old.replyTo,
                edited: true,
                reactions: old.reactions,
                deliveryStatus: old.deliveryStatus,
              )));
            } else {
              updated.add(line);
            }
          }
          list.value = updated;
          await saveConversation(deviceId);
          return;
        }
      }
    } catch (_) {
      // Older app versions send plain text. Keep compatibility.
    }

    if (raw.isNotEmpty) {
      final legacy = QareebChatMessage(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        text: raw,
        mine: false,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
      list.value = [...list.value, _encodeLocalMessage(legacy)];
      await saveConversation(deviceId);
      await _recordIncomingMessage(deviceId);
      unawaited(QareebNotifications.showMessage(
        senderName: 'شخص قريب',
        message: raw,
      ));
    }
  }

  String displayName(String value) {
    final index = value.indexOf(' (@');
    return index > 0 ? value.substring(0, index) : value;
  }

  String displayUser(String value) {
    final index = value.lastIndexOf('(@');
    if (index < 0 || !value.endsWith(')')) return 'غير معروف';
    return value.substring(index + 2, value.length - 1);
  }

  @override
  void dispose() {
    stateSubscription?.cancel();
    dataSubscription?.cancel();
    service?.stopBrowsingForPeers();
    service?.stopAdvertisingPeer();
    searchController.dispose();
    usernameSearchController.dispose();
    globalUsernameController.dispose();
    devices.dispose();

    for (final item in conversations.values) {
      item.dispose();
    }

    super.dispose();
  }

  Future<void> startNearby() async {
    if (starting || started) return;

    setState(() {
      starting = true;
      status = 'جاري تشغيل البحث...';
    });

    try {
      final nearby = NearbyService();
      service = nearby;

      stateSubscription = nearby.stateChangedSubscription(
        callback: (List<Device> list) {
          if (!mounted) return;

          final previous = devices.value.map((d) => d.deviceId).toSet();
          final added =
              list.where((d) => !previous.contains(d.deviceId)).toList();

          devices.value = List<Device>.from(list);
          deviceFallback.value = List<Device>.from(list);

          for (final item in added) {
            if (item.deviceName == ownDeviceName) continue;

            unawaited(
              QareebNotifications.showNearby(
                displayName(item.deviceName),
              ),
            );
          }

          setState(() {
            status = list.isEmpty
                ? 'نبحث عن أجهزة قريبة...'
                : 'تم العثور على ${list.length} جهاز';
          });
        },
      );

      dataSubscription = nearby.dataReceivedSubscription(
        callback: (dynamic data) {
          if (!mounted) return;
          final items = data is List ? data : [data];
          for (final item in items) {
            try {
              final message = item is Message
                  ? item
                  : Message.fromJson(jsonDecode(jsonEncode(item)));
              unawaited(handleIncomingPacket(
                message.deviceId,
                message.message.toString(),
              ));
            } catch (e) {
              debugPrint('QAREEB receive error: $e');
            }
          }
        },
      );

      await nearby.init(
        serviceType: 'qareebchat',
        deviceName: ownDeviceName,
        strategy: Strategy.P2P_CLUSTER,
        callback: (running) async {
          if (!running) return;

          await nearby.stopAdvertisingPeer();
          await nearby.stopBrowsingForPeers();
          await Future.delayed(const Duration(milliseconds: 300));

          await nearby.startAdvertisingPeer(
            deviceName: ownDeviceName,
          );
          await nearby.startBrowsingForPeers();

          if (mounted) {
            setState(() {
              started = true;
              starting = false;
              status = 'البحث يعمل الآن';
            });
          }
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          starting = false;
          status = 'تعذر تشغيل البحث: $e';
        });
      }
    }
  }

  Future<void> searchGlobalUsername() async {
    final username = globalUsernameController.text
        .trim()
        .replaceFirst(RegExp(r'^@'), '')
        .toLowerCase();

    if (username.isEmpty) {
      setState(() {
        globalSearchResult = null;
        globalSearchError = 'اكتب اليوزر أولاً.';
      });
      return;
    }

    if (!validUsername(username)) {
      setState(() {
        globalSearchResult = null;
        globalSearchError = 'صيغة اليوزر غير صحيحة.';
      });
      return;
    }

    setState(() {
      globalSearchLoading = true;
      globalSearchResult = null;
      globalSearchError = '';
    });

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('usernames')
          .doc(username)
          .get();

      if (!mounted) return;

      if (!snapshot.exists) {
        setState(() {
          globalSearchError = 'ما لقينا حساب بهذا اليوزر.';
        });
        return;
      }

      final data = snapshot.data() ?? <String, dynamic>{};
      final uid = (data['uid'] ?? '').toString();
      if (uid.isEmpty) {
        setState(() {
          globalSearchError = 'بيانات هذا الحساب غير مكتملة.';
        });
        return;
      }

      if (uid == FirebaseAuth.instance.currentUser?.uid) {
        setState(() {
          globalSearchError = 'هذا يوزرك أنت.';
        });
        return;
      }

      setState(() {
        globalSearchResult = {
          'uid': uid,
          'username': (data['username'] ?? username).toString(),
          'displayName': (data['displayName'] ?? 'مستخدم QAREEB').toString(),
        };
      });
    } on FirebaseException catch (e) {
      if (!mounted) return;
      setState(() {
        globalSearchError = e.code == 'permission-denied'
            ? 'ما عدنا صلاحية للبحث. تحقق من قواعد Firestore.'
            : 'تعذر البحث حالياً. تحقق من الإنترنت وحاول ثانية.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        globalSearchError = 'حدث خطأ أثناء البحث. حاول مرة ثانية.';
      });
    } finally {
      if (mounted) setState(() => globalSearchLoading = false);
    }
  }


  String _onlineConversationId(String otherUid) {
    final myUid = FirebaseAuth.instance.currentUser!.uid;
    final ids = [myUid, otherUid]..sort();
    return base64Url.encode(utf8.encode('${ids[0]}|${ids[1]}'))
        .replaceAll('=', '');
  }

  Future<void> openOnlineChat(Map<String, dynamic> profile) async {
    final account = FirebaseAuth.instance.currentUser;
    if (account == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('سجّل الدخول أولاً حتى تراسل الآخرين.')),
      );
      return;
    }

    final otherUid = (profile['uid'] ?? '').toString();
    if (otherUid.isEmpty || otherUid == account.uid) return;

    final conversationId = _onlineConversationId(otherUid);
    final conversationRef = FirebaseFirestore.instance
        .collection('conversations')
        .doc(conversationId);

    try {
      final existing = await conversationRef.get();
      if (!existing.exists) {
        await conversationRef.set({
          'participants': [account.uid, otherUid],
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OnlineChatPage(
            conversationId: conversationId,
            otherUid: otherUid,
            otherName: (profile['displayName'] ?? 'مستخدم QAREEB').toString(),
            otherUsername: (profile['username'] ?? '').toString(),
            myName: widget.name,
          ),
        ),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      final message = e.code == 'permission-denied'
          ? 'قواعد Firestore لا تسمح بفتح المحادثة. حدّث القواعد بالملف المرفق.'
          : 'تعذر فتح المحادثة. تحقق من الإنترنت وحاول مرة ثانية.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر فتح المحادثة: $e')),
      );
    }
  }

  Future<void> sendFollowRequest(Map<String, dynamic> profile) async {
    final account = FirebaseAuth.instance.currentUser;
    if (account == null) return;

    final recipientUid = (profile['uid'] ?? '').toString();
    if (recipientUid.isEmpty || recipientUid == account.uid) return;

    final requestId = '${recipientUid}_${account.uid}';
    final requestRef = FirebaseFirestore.instance
        .collection('followRequests')
        .doc(requestId);

    try {
      final existing = await requestRef.get();
      if (existing.exists) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('سبق وأرسلت طلب متابعة لهذا الحساب.')),
        );
        return;
      }

      await requestRef.set({
        'senderUid': account.uid,
        'recipientUid': recipientUid,
        'senderUsername': currentUsername,
        'senderName': widget.name,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إرسال طلب المتابعة.')),
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;
      final message = e.code == 'permission-denied'
          ? 'قواعد Firestore ما تسمح بطلبات المتابعة بعد. حدّث القواعد أولاً.'
          : 'تعذر إرسال الطلب. تحقق من الإنترنت وحاول ثانية.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  void searchNearbyUsername() {
    final username = usernameSearchController.text.trim().replaceFirst(
      RegExp(r'^@'),
      '',
    ).toLowerCase();
    if (!started || username.isEmpty) return;
    setState(() {
      searchedUsername = username;
      hasSearchedUsername = true;
    });
  }

  void clearNearbyUsernameSearch() {
    usernameSearchController.clear();
    setState(() {
      searchedUsername = '';
      hasSearchedUsername = false;
    });
  }

  Future<void> refreshNearby() async {
    if (service == null) return;

    try {
      await service!.stopBrowsingForPeers();
      await Future.delayed(const Duration(milliseconds: 300));
      await service!.startBrowsingForPeers();

      if (mounted) {
        setState(() => status = 'تم تحديث البحث');
      }
    } catch (_) {}
  }

  Future<void> connect(Device device) async {
    if (service == null) {
      setState(() => status = 'ابدأ البحث أولاً');
      return;
    }

    if (device.state == SessionState.connected ||
        device.state == SessionState.connecting) {
      return;
    }

    try {
      await service!.invitePeer(
        deviceID: device.deviceId,
        deviceName: device.deviceName,
      );
    } catch (e) {
      if (mounted) {
        setState(() => status = 'تعذر الاتصال: $e');
      }
    }
  }

  Future<void> disconnect(Device device) async {
    if (service == null ||
        device.state != SessionState.connected) {
      return;
    }

    await service!.disconnectPeer(deviceID: device.deviceId);
  }

  void openChat(Device device) {
    activeChatId = device.deviceId;
    unawaited(_markIncomingAsRead(device.deviceId));
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          name: displayName(device.deviceName),
          username: displayUser(device.deviceName),
          deviceId: device.deviceId,
          service: service,
          messages: conversationFor(device.deviceId),
          prefs: widget.prefs,
          onMessagesChanged: () => saveConversation(device.deviceId),
          currentDevice: () => devices.value.firstWhere(
            (d) => d.deviceId == device.deviceId,
            orElse: () => device,
          ),
          onConnect: () => connect(device),
          onOpened: () => _markIncomingAsRead(device.deviceId),
        ),
      ),
    ).then((_) {
      if (activeChatId == device.deviceId) activeChatId = null;
      if (mounted) setState(() {});
    });
  }

  Future<void> logout() async {
    final account = FirebaseAuth.instance.currentUser;
    if (account != null && account.isAnonymous) {
      showInfo(
        context,
        'اربط حسابك أولاً',
        'حسابك الحالي ما زال بدون بريد إلكتروني. إذا سجلت خروجاً قد تفقد إمكانية الرجوع إلى هذا الحساب ومحادثاته. اربط البريد من خيار (ربط البريد الإلكتروني) أولاً.',
      );
      return;
    }
    await logoutQareebPushUser();
    await FirebaseAuth.instance.signOut();
    await widget.prefs.remove('qareeb_name');
    await widget.prefs.remove('qareeb_user');
    await widget.prefs.remove('qareeb_email');

    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => LoginPage(prefs: widget.prefs)),
      (_) => false,
    );
  }

  Future<void> editUsername() async {
    final controller = TextEditingController(text: currentUsername);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تغيير اسم المستخدم'),
        content: TextField(
          controller: controller,
          textDirection: TextDirection.ltr,
          textCapitalization: TextCapitalization.none,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9._]')),
          ],
          decoration: const InputDecoration(
            labelText: 'اسم المستخدم',
            hintText: 'مثال: qareeb123',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null) return;
    final username = result.trim().toLowerCase();
    if (!validUsername(username)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اليوزر لازم يكون 4 رموز أو أكثر، ويبدأ وينتهي بحرف أو رقم.')),
        );
      }
      return;
    }

    final account = FirebaseAuth.instance.currentUser;
    if (account == null) return;
    final db = FirebaseFirestore.instance;
    final newRef = db.collection('usernames').doc(username);
    final oldUsername = currentUsername.toLowerCase();
    final oldRef = oldUsername.isEmpty
        ? null
        : db.collection('usernames').doc(oldUsername);

    try {
      await db.runTransaction((tx) async {
        final newSnap = await tx.get(newRef);
        DocumentSnapshot<Map<String, dynamic>>? oldSnap;
        if (oldRef != null && oldUsername != username) {
          oldSnap = await tx.get(oldRef);
        }
        if (newSnap.exists && newSnap.data()?['uid'] != account.uid) {
          throw Exception('USERNAME_TAKEN');
        }
        if (oldRef != null && oldUsername != username &&
            oldSnap != null && oldSnap.exists &&
            oldSnap.data()?['uid'] == account.uid) {
          tx.delete(oldRef);
        }
        tx.set(newRef, {
          'uid': account.uid,
          'username': username,
          'displayName': widget.name,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });

      await widget.prefs.setString('qareeb_user', username);
      if (!mounted) return;
      setState(() => currentUsername = username);
      if (started) {
        await service?.stopAdvertisingPeer();
        await service?.startAdvertisingPeer(deviceName: ownDeviceName);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث اليوزر بنجاح.')),
        );
      }
    } catch (e) {
      if (mounted) {
        final message = e.toString().contains('USERNAME_TAKEN')
            ? 'هذا اليوزر مستخدم من شخص آخر.'
            : 'تعذر تحديث اليوزر. تحقق من الإنترنت وحاول ثانية.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  Future<void> linkEmail() async {
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('ربط البريد الإلكتروني'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('اربط حسابك الحالي حتى تحتفظ بنفس الحساب واليوزر. المحادثات الحالية مخزنة على هذا الجهاز.'),
            const SizedBox(height: 12),
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: passwordController,
              obscureText: true,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'كلمة المرور (6 أحرف أو أكثر)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, [
              emailController.text.trim(),
              passwordController.text,
            ]),
            child: const Text('ربط الحساب'),
          ),
        ],
      ),
    );
    emailController.dispose();
    passwordController.dispose();
    if (result == null) return;

    final account = FirebaseAuth.instance.currentUser;
    if (account == null) return;
    try {
      await account.linkWithCredential(EmailAuthProvider.credential(
        email: result[0],
        password: result[1],
      ));
      await widget.prefs.setString('qareeb_email', result[0]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم ربط البريد بحسابك. احتفظ ببريدك وكلمة المرور لتسجيل الدخول لاحقاً.')),
        );
        setState(() {});
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        final msg = e.code == 'email-already-in-use'
            ? 'هذا البريد مرتبط بحساب آخر.'
            : e.code == 'weak-password'
                ? 'كلمة المرور لازم تكون 6 أحرف أو أكثر.'
                : e.code == 'invalid-email'
                    ? 'صيغة البريد غير صحيحة.'
                    : 'تعذر ربط البريد: ${e.message ?? e.code}';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      homePage(),
      chatsPage(),
      nearbyPage(),
      const ComingSoonPage(
        title: 'المجموعات',
        subtitle: 'مساحة تجمعك بأصدقائك',
        icon: Icons.groups_rounded,
        description:
            'نجهّز نظام إنشاء المجموعات ودعوة الأعضاء والمحادثات الجماعية.',
      ),
      accountPage(),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: IndexedStack(
            index: selected,
            children: pages,
          ),
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: surface,
          indicatorColor: purple.withOpacity(.20),
          selectedIndex: selected,
          onDestinationSelected: (value) {
            setState(() => selected = value);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'الرئيسية',
            ),
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              selectedIcon: Icon(Icons.chat_bubble),
              label: 'الدردشات',
            ),
            NavigationDestination(
              icon: Icon(Icons.radar),
              selectedIcon: Icon(Icons.radar_rounded),
              label: 'القريبون',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups),
              label: 'المجموعات',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'حسابي',
            ),
          ],
        ),
      ),
    );
  }

  Widget pageHeader(String title, String subtitle, {Widget? action}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
              ],
            ),
          ),
          if (action != null) action,
        ],
      ),
    );
  }

  Widget homePage() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        pageHeader(
          'QAREEB',
          'تواصل أقرب، أينما كنت',
          action: IconButton(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      NotificationSettingsPage(prefs: widget.prefs),
                ),
              );
            },
            icon: const Icon(
              Icons.notifications_none_rounded,
              color: purpleLight,
              size: 27,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(25),
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF60419B),
                  Color(0xFF30204E),
                  Color(0xFF21192F),
                ],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.wifi_tethering, color: purpleLight),
                    SizedBox(width: 8),
                    Text(
                      'مساحة QAREEB الخاصة بك',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'أهلاً ${widget.name}',
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  currentUsername.isEmpty ? 'لم تحدد يوزر بعد' : '@$currentUsername',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          setState(() => selected = 2);
                          if (!started) startNearby();
                        },
                        icon: const Icon(Icons.radar),
                        label: const Text('اكتشف القريبين'),
                        style: FilledButton.styleFrom(
                          backgroundColor: purple,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 25),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              const Text(
                'الوصول السريع',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              Text(
                '${devices.value.length} جهاز',
                style: const TextStyle(color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: QuickTile(
                  icon: Icons.chat_bubble_outline,
                  title: 'محادثاتي',
                  subtitle: 'افتح الدردشات',
                  onTap: () => setState(() => selected = 1),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: QuickTile(
                  icon: Icons.radar,
                  title: 'الأشخاص',
                  subtitle: 'اكتشف القريبين',
                  onTap: () => setState(() => selected = 2),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: QuickTile(
                  icon: Icons.groups_outlined,
                  title: 'المجموعات',
                  subtitle: 'قريباً',
                  onTap: () => setState(() => selected = 3),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: QuickTile(
                  icon: Icons.person_outline,
                  title: 'حسابي',
                  subtitle: 'الملف والإعدادات',
                  onTap: () => setState(() => selected = 4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: purpleLight),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    status,
                    style: const TextStyle(color: muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget chatsPage() {
    return Column(
      children: [
        pageHeader('الدردشات', 'محادثاتك مع الأشخاص القريبين'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'ابحث عن محادثة...',
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ValueListenableBuilder<List<Device>>(
            valueListenable: devices,
            builder: (context, list, _) {
              final filtered = list.where((d) {
                if (d.deviceName == ownDeviceName) return false;
                return d.deviceName
                    .toLowerCase()
                    .contains(searchController.text.toLowerCase());
              }).toList();

              if (filtered.isEmpty) {
                return const EmptyState(
                  icon: Icons.forum_outlined,
                  title: 'ما عندك محادثات ظاهرة',
                  subtitle:
                      'اكتشف الأشخاص القريبين حتى تبدأ محادثة جديدة.',
                );
              }

              return ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final device = filtered[index];
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 7,
                    ),
                    leading: const CircleAvatar(
                      radius: 25,
                      backgroundColor: surface2,
                      child: Icon(Icons.person, color: purpleLight),
                    ),
                    title: Text(displayName(device.deviceName)),
                    subtitle: Text('@${displayUser(device.deviceName)}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (unreadCount(device.deviceId) > 0)
                          Container(
                            constraints: const BoxConstraints(minWidth: 22),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                            decoration: const BoxDecoration(
                              color: purpleLight,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              unreadCount(device.deviceId) > 99
                                  ? '99+'
                                  : '${unreadCount(device.deviceId)}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_left, color: purpleLight),
                      ],
                    ),
                    onTap: () => openChat(device),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget nearbyPage() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        pageHeader(
          'اكتشف الأشخاص',
          'ابحث عن أي حساب أو اكتشف الأجهزة القريبة',
          action: IconButton(
            onPressed: started ? refreshNearby : null,
            icon: const Icon(Icons.refresh, color: purpleLight),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.public, color: purpleLight),
                    SizedBox(width: 8),
                    Text(
                      'بحث عالمي عن حساب',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'اكتب اليوزر للعثور على حساب QAREEB حتى لو صاحبه بعيد عنك.',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
                const SizedBox(height: 13),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: globalUsernameController,
                        textDirection: TextDirection.ltr,
                        textCapitalization: TextCapitalization.none,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          hintText: 'مثال: qareeb123',
                          prefixIcon: Icon(Icons.alternate_email),
                        ),
                        onSubmitted: (_) => searchGlobalUsername(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed:
                          globalSearchLoading ? null : searchGlobalUsername,
                      child: globalSearchLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.search),
                    ),
                  ],
                ),
                if (globalSearchError.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    globalSearchError,
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
                ],
                if (globalSearchResult != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: surface2,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: Color(0xFF49356F),
                          child: Icon(Icons.person, color: purpleLight),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                globalSearchResult!['displayName'].toString(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '@${globalSearchResult!['username']}',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  color: muted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FilledButton(
                              onPressed: () =>
                                  openOnlineChat(globalSearchResult!),
                              child: const Text('مراسلة'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  sendFollowRequest(globalSearchResult!),
                              child: const Text('متابعة'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'الأجهزة القريبة',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                started ? status : 'البحث متوقف',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: starting || started ? null : startNearby,
              icon: const Icon(Icons.radar),
              label: Text(
                starting
                    ? 'جاري التشغيل...'
                    : started
                        ? 'البحث يعمل'
                        : 'بدء البحث عن الأجهزة القريبة',
              ),
            ),
          ),
        ),
        ValueListenableBuilder<List<Device>>(
          valueListenable: devices,
          builder: (context, list, _) {
            final others = list
                .where((device) => device.deviceName != ownDeviceName)
                .toList();

            if (others.isEmpty) {
              return const Padding(
                padding: EdgeInsets.only(top: 18),
                child: EmptyState(
                  icon: Icons.people_outline,
                  title: 'بانتظار أشخاص قريبين',
                  subtitle:
                      'افتح QAREEB على هاتف آخر وابدأ البحث في الهاتفين.',
                ),
              );
            }

            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: others.length,
              itemBuilder: (context, index) {
                final device = others[index];
                final connected =
                    device.state == SessionState.connected;

                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 5,
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    leading: const CircleAvatar(
                      radius: 25,
                      backgroundColor: surface2,
                      child: Icon(Icons.person, color: purpleLight),
                    ),
                    title: Text(displayName(device.deviceName)),
                    subtitle: Text(
                      '@${displayUser(device.deviceName)}\n'
                      '${connected ? "متصل بالقرب منك" : "جهاز قريب"}',
                    ),
                    isThreeLine: true,
                    trailing: IconButton(
                      onPressed: () => openChat(device),
                      icon: const Icon(
                        Icons.chat_bubble_outline,
                        color: purpleLight,
                      ),
                    ),
                    onTap: () => openChat(device),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget accountPage() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 25),
      children: [
        pageHeader('حسابي', 'إدارة حساب QAREEB والإعدادات'),
        const SizedBox(height: 5),
        Center(
          child: Column(
            children: [
              const BrandMark(size: 85),
              const SizedBox(height: 14),
              Text(
                widget.name,
                style: const TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                currentUsername.isEmpty ? 'لم تحدد يوزر بعد' : '@$currentUsername',
                textDirection: TextDirection.ltr,
                style: const TextStyle(color: muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 25),
        SettingsTile(
          icon: Icons.alternate_email,
          title: 'اسم المستخدم',
          subtitle: currentUsername.isEmpty
              ? 'لم تحدد يوزر بعد — اضغط لإضافته'
              : '@$currentUsername — اضغط للتغيير',
          onTap: editUsername,
        ),
        SettingsTile(
          icon: Icons.email_outlined,
          title: FirebaseAuth.instance.currentUser?.isAnonymous == true
              ? 'ربط البريد الإلكتروني'
              : 'البريد الإلكتروني',
          subtitle: FirebaseAuth.instance.currentUser?.isAnonymous == true
              ? 'اربط حسابك الحالي حتى لا تفقد الوصول إليه'
              : (FirebaseAuth.instance.currentUser?.email ?? 'حسابك مرتبط بالبريد'),
          onTap: FirebaseAuth.instance.currentUser?.isAnonymous == true
              ? linkEmail
              : () => showInfo(
                    context,
                    'البريد الإلكتروني',
                    FirebaseAuth.instance.currentUser?.email ?? 'لا يوجد بريد مسجل.',
                  ),
        ),
        SettingsTile(
          icon: Icons.notifications_outlined,
          title: 'الإشعارات',
          subtitle: 'الصوت والاهتزاز والمعاينة',
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    NotificationSettingsPage(prefs: widget.prefs),
              ),
            );
          },
        ),
        SettingsTile(
          icon: Icons.privacy_tip_outlined,
          title: 'الخصوصية',
          subtitle: 'إعدادات الخصوصية',
          onTap: () => showInfo(context, 'الخصوصية',
              'خيارات الخصوصية الإضافية قيد التطوير.'),
        ),
        SettingsTile(
          icon: Icons.palette_outlined,
          title: 'المظهر',
          subtitle: 'واجهة QAREEB الداكنة',
          onTap: () => showInfo(
            context,
            'المظهر',
            'خيارات تخصيص الألوان قيد التطوير.',
          ),
        ),
        SettingsTile(
          icon: Icons.info_outline,
          title: 'حول QAREEB',
          subtitle: 'نسخة تجريبية',
          onTap: () => showInfo(
            context,
            'حول QAREEB',
            'تطبيق للتواصل القريب بين الأجهزة.',
          ),
        ),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: OutlinedButton.icon(
            onPressed: logout,
            icon: const Icon(Icons.logout),
            label: const Text('تسجيل الخروج'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent,
              padding: const EdgeInsets.all(15),
            ),
          ),
        ),
      ],
    );
  }
}


// محادثة الإنترنت عبر Firestore
class OnlineChatPage extends StatefulWidget {
  final String conversationId;
  final String otherUid;
  final String otherName;
  final String otherUsername;
  final String myName;

  const OnlineChatPage({
    super.key,
    required this.conversationId,
    required this.otherUid,
    required this.otherName,
    required this.otherUsername,
    required this.myName,
  });

  @override
  State<OnlineChatPage> createState() => _OnlineChatPageState();
}

class _OnlineChatPageState extends State<OnlineChatPage> {
  final controller = TextEditingController();
  bool sending = false;

  CollectionReference<Map<String, dynamic>> get _messages =>
      FirebaseFirestore.instance
          .collection('conversations')
          .doc(widget.conversationId)
          .collection('messages');

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = controller.text.trim();
    final account = FirebaseAuth.instance.currentUser;
    if (text.isEmpty || sending || account == null) return;

    setState(() => sending = true);
    try {
      final conversationRef = FirebaseFirestore.instance
          .collection('conversations')
          .doc(widget.conversationId);

      await _messages.add({
        'senderUid': account.uid,
        'senderName': widget.myName,
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });

      await conversationRef.update({
        'updatedAt': FieldValue.serverTimestamp(),
        'lastMessage': text,
      });

      controller.clear();
    } on FirebaseException catch (e) {
      if (mounted) {
        final message = e.code == 'permission-denied'
            ? 'تعذر الإرسال بسبب صلاحيات Firestore. تأكد من نشر القواعد الجديدة.'
            : 'تعذر إرسال الرسالة. تحقق من الإنترنت وحاول ثانية.';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إرسال الرسالة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = FirebaseAuth.instance.currentUser;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.otherName),
              Text(
                '@${widget.otherUsername}',
                style: const TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
          actions: const [
            Padding(
              padding: EdgeInsetsDirectional.only(end: 14),
              child: Icon(Icons.cloud_done_outlined, color: purpleLight),
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              width: double.infinity,
              color: surface2,
              padding: const EdgeInsets.all(9),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.public, color: purpleLight, size: 18),
                  SizedBox(width: 7),
                  Text('محادثة عبر الإنترنت'),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _messages.orderBy('createdAt').snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const EmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'تعذر تحميل الرسائل',
                      subtitle: 'تحقق من اتصال الإنترنت وصلاحيات Firestore.',
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snapshot.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return const EmptyState(
                      icon: Icons.chat_bubble_outline,
                      title: 'ابدأ المحادثة',
                      subtitle: 'أرسل أول رسالة عبر الإنترنت.',
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final data = docs[index].data();
                      final mine = data['senderUid'] == account?.uid;
                      final messageText = (data['text'] ?? '').toString();
                      return Align(
                        alignment: mine
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 290),
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: mine
                                ? const Color(0xFF49356F)
                                : surface2,
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: Text(messageText),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        minLines: 1,
                        maxLines: 4,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => send(),
                        decoration: const InputDecoration(
                          hintText: 'اكتب رسالة...',
                          prefixIcon: Icon(Icons.message_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: sending ? null : send,
                      icon: sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// صفحة المحادثة
class ChatPage extends StatefulWidget {
  final String name;
  final String username;
  final String deviceId;
  final NearbyService? service;
  final ValueNotifier<List<String>> messages;
  final SharedPreferences prefs;
  final Future<void> Function() onMessagesChanged;
  final Device Function() currentDevice;
  final Future<void> Function() onConnect;
  final Future<void> Function() onOpened;

  const ChatPage({
    super.key,
    required this.name,
    required this.username,
    required this.deviceId,
    required this.service,
    required this.messages,
    required this.prefs,
    required this.onMessagesChanged,
    required this.currentDevice,
    required this.onConnect,
    required this.onOpened,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final controller = TextEditingController();
  bool sending = false;
  String? replyToId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onOpened();
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}';

  QareebChatMessage? _messageById(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final raw in widget.messages.value) {
      final message = _decodeLocalMessage(raw);
      if (message != null && message.id == id) return message;
    }
    return null;
  }

  Future<void> _sendPacket(Map<String, dynamic> packet) async {
    if (widget.currentDevice().state != SessionState.connected) {
      throw StateError('اتصل بالجهاز أولاً حتى ترسل رسالة');
    }
    final nearby = widget.service;
    if (nearby == null) {
      throw StateError('خدمة الاتصال غير جاهزة، أعد البحث عن الأجهزة');
    }
    final result = await nearby.sendMessage(
      widget.deviceId,
      jsonEncode(packet),
    );
    if (result == false) {
      throw StateError('لم يتمكن التطبيق من إرسال البيانات للجهاز الآخر');
    }
  }

  Future<void> send() async {
    final text = controller.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      final id = _newId();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      await _sendPacket({
        'qareeb': 1,
        'type': 'message',
        'id': id,
        'text': text,
        'timestamp': timestamp,
        'replyTo': replyToId,
      });
      final local = QareebChatMessage(
        id: id,
        text: text,
        mine: true,
        timestamp: timestamp,
        replyTo: replyToId,
      );
      widget.messages.value = [
        ...widget.messages.value,
        _encodeLocalMessage(local),
      ];
      await widget.onMessagesChanged();
      controller.clear();
      setState(() => replyToId = null);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إرسال الرسالة: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> editMessage(QareebChatMessage message) async {
    final age = DateTime.now().millisecondsSinceEpoch - message.timestamp;
    if (!message.mine || age > const Duration(minutes: 10).inMilliseconds) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('انتهت مهلة تعديل هذه الرسالة')),
      );
      return;
    }
    final editController = TextEditingController(text: message.text);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تعديل الرسالة'),
        content: TextField(
          controller: editController,
          autofocus: true,
          maxLines: 4,
          decoration: const InputDecoration(hintText: 'اكتب النص الجديد'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, editController.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    final newText = result?.trim() ?? '';
    editController.dispose();
    if (newText.isEmpty || newText == message.text) return;
    try {
      await _sendPacket({
        'qareeb': 1,
        'type': 'edit',
        'id': message.id,
        'text': newText,
      });
      widget.messages.value = widget.messages.value.map((line) {
        final old = _decodeLocalMessage(line);
        if (old == null || old.id != message.id) return line;
        return _encodeLocalMessage(QareebChatMessage(
          id: old.id,
          text: newText,
          mine: true,
          timestamp: old.timestamp,
          replyTo: old.replyTo,
          edited: true,
          reactions: old.reactions,
          deliveryStatus: old.deliveryStatus,
        ));
      }).toList();
      await widget.onMessagesChanged();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تعديل الرسالة: $e')),
        );
      }
    }
  }

  Future<void> _setReaction(QareebChatMessage message, String emoji) async {
    final current = message.reactions['me'];
    final next = current == emoji ? '' : emoji;
    try {
      await _sendPacket({
        'qareeb': 1,
        'type': 'reaction',
        'id': message.id,
        'emoji': next,
      });
      final reactions = Map<String, String>.from(message.reactions);
      if (next.isEmpty) {
        reactions.remove('me');
      } else {
        reactions['me'] = next;
      }
      widget.messages.value = widget.messages.value.map((line) {
        final old = _decodeLocalMessage(line);
        if (old == null || old.id != message.id) return line;
        return _encodeLocalMessage(QareebChatMessage(
          id: old.id,
          text: old.text,
          mine: old.mine,
          timestamp: old.timestamp,
          replyTo: old.replyTo,
          edited: old.edited,
          reactions: reactions,
          deliveryStatus: old.deliveryStatus,
        ));
      }).toList();
      await widget.onMessagesChanged();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إضافة التفاعل: $e')),
        );
      }
    }
  }

  void _showReactionPicker(QareebChatMessage message) {
    const emojis = ['❤️', '😂', '🔥', '👍', '😮', '😢'];
    showModalBottomSheet(
      context: context,
      backgroundColor: surface,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: emojis.map((emoji) => InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () {
                Navigator.pop(sheetContext);
                _setReaction(message, emoji);
              },
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(emoji, style: const TextStyle(fontSize: 28)),
              ),
            )).toList(),
          ),
        ),
      ),
    );
  }

  void _showMessageActions(QareebChatMessage message) {
    showModalBottomSheet(
      context: context,
      backgroundColor: surface,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.add_reaction_outlined, color: purpleLight),
              title: const Text('إضافة تفاعل'),
              onTap: () {
                Navigator.pop(context);
                _showReactionPicker(message);
              },
            ),
            ListTile(
              leading: const Icon(Icons.reply, color: purpleLight),
              title: const Text('الرد على الرسالة'),
              onTap: () {
                Navigator.pop(context);
                setState(() => replyToId = message.id);
              },
            ),
            if (message.mine)
              ListTile(
                leading: const Icon(Icons.edit, color: purpleLight),
                title: const Text('تعديل الرسالة'),
                onTap: () {
                  Navigator.pop(context);
                  editMessage(message);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.name),
              Text(
                '@${widget.username}',
                style: const TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            ValueListenableBuilder<List<Device>>(
              valueListenable: deviceFallback,
              builder: (context, devices, child) {
                final connected =
                    widget.currentDevice().state == SessionState.connected;
                return Container(
                  width: double.infinity,
                  color: surface2,
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        connected ? Icons.wifi : Icons.wifi_off,
                        color: purpleLight,
                      ),
                      const SizedBox(width: 8),
                      Text(connected ? 'متصل بالقرب منك' : 'غير متصل'),
                      if (!connected)
                        TextButton(
                          onPressed: widget.onConnect,
                          child: const Text('اتصال'),
                        ),
                    ],
                  ),
                );
              },
            ),
            Expanded(
              child: ValueListenableBuilder<List<String>>(
                valueListenable: widget.messages,
                builder: (context, rawMessages, child) {
                  final chatMessages = rawMessages.map((raw) {
                    final parsed = _decodeLocalMessage(raw);
                    if (parsed != null) return parsed;
                    final mine = raw.startsWith('أنت:');
                    return QareebChatMessage(
                      id: 'legacy-${raw.hashCode}',
                      text: raw
                          .replaceFirst('أنت: ', '')
                          .replaceFirst('الطرف الآخر: ', ''),
                      mine: mine,
                      timestamp: 0,
                    );
                  }).toList();

                  if (chatMessages.isEmpty) {
                    return const EmptyState(
                      icon: Icons.waving_hand_outlined,
                      title: 'ابدأ المحادثة',
                      subtitle: 'أرسل أول رسالة إلى الشخص القريب.',
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: chatMessages.length,
                    itemBuilder: (context, index) {
                      final message = chatMessages[index];
                      QareebChatMessage? reply;

                      if (message.replyTo != null) {
                        for (final candidate in chatMessages) {
                          if (candidate.id == message.replyTo) {
                            reply = candidate;
                            break;
                          }
                        }
                      }

                      return Align(
                        alignment: message.mine
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: GestureDetector(
                          onLongPress: () => _showMessageActions(message),
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 290),
                            margin: const EdgeInsets.symmetric(vertical: 5),
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: message.mine
                                  ? const Color(0xFF49356F)
                                  : surface2,
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (reply != null)
                                  Container(
                                    padding: const EdgeInsets.all(7),
                                    margin: const EdgeInsets.only(bottom: 7),
                                    decoration: BoxDecoration(
                                      color: Colors.black12,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'رد على: ${reply.text}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: purpleLight,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                Text(message.text),
                                if (message.edited)
                                  const Padding(
                                    padding: EdgeInsets.only(top: 4),
                                    child: Text(
                                      'تم التعديل',
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                if (message.reactions.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 7),
                                    child: Wrap(
                                      spacing: 5,
                                      runSpacing: 4,
                                      children: message.reactions.entries
                                          .map((entry) => Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: Colors.black26,
                                                  borderRadius: BorderRadius.circular(14),
                                                ),
                                                child: Text(entry.value, style: const TextStyle(fontSize: 14)),
                                              ))
                                          .toList(),
                                    ),
                                  ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(message.timestamp)).format(context),
                                      style: const TextStyle(color: muted, fontSize: 10),
                                    ),
                                    if (message.mine) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.done_all,
                                        size: 15,
                                        color: message.deliveryStatus == 'read'
                                            ? Colors.lightBlueAccent
                                            : message.deliveryStatus == 'delivered'
                                                ? Colors.white70
                                                : muted,
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            if (replyToId != null)
              Builder(
                builder: (context) {
                  final original = _messageById(replyToId);
                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(10, 4, 10, 0),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: surface2,
                      borderRadius: BorderRadius.circular(12),
                      border: const Border(
                        right: BorderSide(color: purpleLight, width: 3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.reply, color: purpleLight, size: 19),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'الرد على رسالة',
                                style: TextStyle(
                                  color: purpleLight,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                original?.text ?? 'الرسالة الأصلية غير متوفرة',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'إلغاء الرد',
                          onPressed: () => setState(() => replyToId = null),
                          icon: const Icon(Icons.close, size: 19),
                        ),
                      ],
                    ),
                  );
                },
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => send(),
                        decoration: const InputDecoration(
                          hintText: 'اكتب رسالة...',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: sending ? null : send,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// عناصر التصميم
class BrandMark extends StatelessWidget {
  final double size;

  const BrandMark({super.key, this.size = 55});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [purpleLight, purple, Color(0xFF6844A8)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(size * .32),
        boxShadow: [
          BoxShadow(
            color: purple.withOpacity(.25),
            blurRadius: 22,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Icon(
        Icons.forum_rounded,
        color: Colors.white,
        size: size * .52,
      ),
    );
  }
}

class QuickTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const QuickTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(19),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: purpleLight, size: 26),
            const SizedBox(height: 15),
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 5),
            Text(
              subtitle,
              style: const TextStyle(color: muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 20,
        vertical: 5,
      ),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: surface2,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: purpleLight),
      ),
      title: Text(title),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: muted, fontSize: 12),
      ),
      trailing: const Icon(
        Icons.chevron_left,
        color: muted,
      ),
      onTap: onTap,
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: purpleLight, size: 55),
            const SizedBox(height: 17),
            Text(
              title,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: const TextStyle(color: muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class ComingSoonPage extends StatelessWidget {
  final String title;
  final String subtitle;
  final String description;
  final IconData icon;

  const ComingSoonPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    color: surface2,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: Icon(
                    icon,
                    size: 55,
                    color: purpleLight,
                  ),
                ),
                const SizedBox(height: 25),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 20),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 24),
                const Chip(
                  avatar: Icon(Icons.construction, color: purpleLight),
                  label: Text('قيد التطوير'),
                  backgroundColor: surface2,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void showInfo(BuildContext context, String title, String message) {
  showDialog(
    context: context,
    builder: (_) => AlertDialog(
      backgroundColor: surface,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('حسناً'),
        ),
      ],
    ),
  );
}
