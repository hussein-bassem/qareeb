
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


const Color purple = Color(0xFF9B78F2);
const Color purpleLight = Color(0xFFC5AEFF);
const Color background = Color(0xFF100C18);
const Color surface = Color(0xFF1D1728);
const Color surface2 = Color(0xFF292039);
const Color textColor = Color(0xFFF4EFFB);
const Color muted = Color(0xFFB9ADC9);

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

  final prefs = await SharedPreferences.getInstance();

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
  final String? reaction;

  const QareebChatMessage({
    required this.id,
    required this.text,
    required this.mine,
    required this.timestamp,
    this.replyTo,
    this.edited = false,
    this.reaction,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'mine': mine,
        'timestamp': timestamp,
        'replyTo': replyTo,
        'edited': edited,
        'reaction': reaction,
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
        reaction: json['reaction']?.toString(),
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
  late String currentDisplayName;

  @override
  void initState() {
    super.initState();
    currentUsername = widget.user;
    currentDisplayName = widget.name;
    favoriteUsers = (widget.prefs.getStringList('qareeb_favorites') ?? []).toSet();
    archivedUsers = (widget.prefs.getStringList('qareeb_archived') ?? []).toSet();
    savedContacts = (widget.prefs.getStringList('qareeb_saved_contacts') ?? []).map((e) { try { return Map<String, dynamic>.from(jsonDecode(e)); } catch (_) { return <String, dynamic>{}; } }).where((e) => e.isNotEmpty).toList();
    pinnedUsers = (widget.prefs.getStringList('qareeb_pinned') ?? []).toSet();
    hideLastSeen = widget.prefs.getBool('qareeb_hide_last_seen') ?? false;
  }

  NearbyService? service;
  StreamSubscription? stateSubscription;
  StreamSubscription? dataSubscription;

  final ValueNotifier<List<Device>> devices =
      ValueNotifier<List<Device>>([]);

  final Map<String, ValueNotifier<List<String>>> conversations = {};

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
  Set<String> favoriteUsers = {};
  Set<String> archivedUsers = {};
  List<Map<String, dynamic>> savedContacts = [];
  Set<String> pinnedUsers = {};
  bool hideLastSeen = false;
  bool showFavoritesOnly = false;

  Future<void> rememberContact(String name, String username, String deviceId, {String uid = ''}) async {
    final key = username.trim().toLowerCase();
    if (key.isEmpty && uid.isEmpty) return;
    savedContacts.removeWhere((c) =>
        (key.isNotEmpty && (c['username'] ?? '').toString().toLowerCase() == key) ||
        (uid.isNotEmpty && (c['uid'] ?? '').toString() == uid));
    savedContacts.insert(0, {
      'name': name,
      'username': key,
      'uid': uid,
      'deviceId': deviceId,
      'savedAt': DateTime.now().millisecondsSinceEpoch,
    });
    await widget.prefs.setStringList('qareeb_saved_contacts', savedContacts.map(jsonEncode).toList());
    if (mounted) setState(() {});
  }

  Future<void> toggleFavorite(String username) async {
    final key = username.toLowerCase();
    setState(() => favoriteUsers.contains(key)
        ? favoriteUsers.remove(key)
        : favoriteUsers.add(key));
    await widget.prefs.setStringList('qareeb_favorites', favoriteUsers.toList());
  }

  Future<void> togglePinned(String username) async {
    final key = username.toLowerCase();
    setState(() => pinnedUsers.contains(key) ? pinnedUsers.remove(key) : pinnedUsers.add(key));
    await widget.prefs.setStringList('qareeb_pinned', pinnedUsers.toList());
  }

  Future<void> toggleLastSeen(bool value) async {
    setState(() => hideLastSeen = value);
    await widget.prefs.setBool('qareeb_hide_last_seen', value);
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      await FirebaseFirestore.instance.collection('users').doc(uid).set({
        'privacy': {'hideLastSeen': value},
      }, SetOptions(merge: true));
    }
  }

  Future<void> blockProfile(Map<String, dynamic> profile) async {
    final me = FirebaseAuth.instance.currentUser?.uid;
    final other = (profile['uid'] ?? '').toString();
    if (me == null || other.isEmpty || other == me) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(me).collection('blocked').doc(other).set({
        'uid': other,
        'username': (profile['username'] ?? '').toString(),
        'displayName': (profile['displayName'] ?? '').toString(),
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حظر الحساب')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الحظر: $e')));
    }
  }

  Future<void> toggleArchived(String username) async {
    final key = username.toLowerCase();
    setState(() => archivedUsers.contains(key)
        ? archivedUsers.remove(key)
        : archivedUsers.add(key));
    await widget.prefs.setStringList('qareeb_archived', archivedUsers.toList());
  }

  String get ownDeviceName => currentUsername.isEmpty
      ? currentDisplayName
      : '${currentDisplayName} (@$currentUsername)';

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

  Future<void> handleIncomingPacket(String deviceId, String raw) async {
    String stableKey = widget.prefs.getString('qareeb_device_user_$deviceId') ?? '';
    if (stableKey.isEmpty) {
      for (final device in devices.value) {
        if (device.deviceId == deviceId) { stableKey = displayUser(device.deviceName).toLowerCase(); break; }
      }
    }
    final conversationKey = stableKey.isEmpty ? deviceId : stableKey;
    final list = conversationFor(conversationKey);
    try {
      final packet = jsonDecode(raw);
      if (packet is Map && packet['qareeb'] == 1) {
        final type = packet['type']?.toString();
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
          await saveConversation(conversationKey);
          String sender = 'شخص قريب';
          for (final device in devices.value) {
            if (device.deviceId == deviceId) {
              sender = displayName(device.deviceName);
              break;
            }
          }
          return;
        }
        if (type == 'delete') {
          final target = packet['id']?.toString();
          if (target == null) return;
          list.value = list.value.where((line) => _decodeLocalMessage(line)?.id != target).toList();
          await saveConversation(conversationKey);
          return;
        }
        if (type == 'reaction') {
          final target = packet['id']?.toString();
          final emoji = packet['emoji']?.toString();
          if (target == null || emoji == null) return;
          list.value = list.value.map((line) {
            final old = _decodeLocalMessage(line);
            if (old == null || old.id != target) return line;
            return _encodeLocalMessage(QareebChatMessage(id: old.id, text: old.text, mine: old.mine, timestamp: old.timestamp, replyTo: old.replyTo, edited: old.edited, reaction: emoji));
          }).toList();
          await saveConversation(conversationKey);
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
              )));
            } else {
              updated.add(line);
            }
          }
          list.value = updated;
          await saveConversation(conversationKey);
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
      await saveConversation(conversationKey);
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
          devices.value = List<Device>.from(list);
          deviceFallback.value = List<Device>.from(list);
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

    final myUid = account.uid;
    try {
      final blocked = await FirebaseFirestore.instance.collection('users').doc(myUid).collection('blocked').doc(otherUid).get();
      if (blocked.exists) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('هذا الحساب ضمن قائمة الحظر عندك.')));
        return;
      }
    } catch (_) {}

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

      final otherUsername = (profile['username'] ?? '').toString();
      final otherName = (profile['displayName'] ?? 'مستخدم QAREEB').toString();
      await rememberContact(otherName, otherUsername, otherUid, uid: otherUid);

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OnlineChatPage(
            conversationId: conversationId,
            otherUid: otherUid,
            otherName: otherName,
            otherUsername: otherUsername,
            myName: currentDisplayName,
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
        'senderName': currentDisplayName,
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
    final stableKey = displayUser(device.deviceName).toLowerCase();
    if (stableKey.isNotEmpty) {
      unawaited(widget.prefs.setString('qareeb_device_user_${device.deviceId}', stableKey));
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          name: displayName(device.deviceName),
          username: displayUser(device.deviceName),
          deviceId: device.deviceId,
          service: service,
          messages: conversationFor(stableKey.isEmpty ? device.deviceId : stableKey),
          prefs: widget.prefs,
          onMessagesChanged: () => saveConversation(stableKey.isEmpty ? device.deviceId : stableKey),
          currentDevice: () => devices.value.firstWhere(
            (d) => d.deviceId == device.deviceId,
            orElse: () => device,
          ),
          onConnect: () => connect(device),
          onFirstMessage: () => rememberContact(displayName(device.deviceName), displayUser(device.deviceName), device.deviceId),
        ),
      ),
    );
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

  Future<void> showBlockedUsers() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await showModalBottomSheet(context: context, isScrollControlled: true, backgroundColor: surface, builder: (sheetContext) => SafeArea(
      child: SizedBox(height: MediaQuery.of(sheetContext).size.height * .65, child: Column(children: [
        const Padding(padding: EdgeInsets.all(16), child: Text('الحسابات المحظورة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold))),
        Expanded(child: StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: FirebaseFirestore.instance.collection('users').doc(uid).collection('blocked').snapshots(), builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('تعذر تحميل قائمة الحظر'));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          if (snapshot.data!.docs.isEmpty) return const Center(child: Text('ماكو حسابات محظورة'));
          return ListView(children: snapshot.data!.docs.map((doc) { final data=doc.data(); return ListTile(title: Text((data['displayName'] ?? 'مستخدم').toString()), subtitle: Text('@${data['username'] ?? ''}', textDirection: TextDirection.ltr), trailing: TextButton(onPressed: () async { await doc.reference.delete(); }, child: const Text('إلغاء الحظر'))); }).toList());
        })),
      ])),
    ));
  }

  Future<void> editDisplayName() async {
    final controller = TextEditingController(text: currentDisplayName);
    final result = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تعديل الاسم'),
      content: TextField(controller: controller, maxLength: 32, decoration: const InputDecoration(labelText: 'الاسم الظاهر')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('حفظ'))],
    ));
    controller.dispose();
    final name = result?.trim() ?? '';
    if (name.isEmpty || name == currentDisplayName) return;
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;
      if (currentUsername.isNotEmpty) {
        await FirebaseFirestore.instance.collection('usernames').doc(currentUsername.toLowerCase()).set({'displayName': name}, SetOptions(merge: true));
      }
      await widget.prefs.setString('qareeb_name', name);
      await FirebaseFirestore.instance.collection('users').doc(uid).set({'displayName': name, 'username': currentUsername}, SetOptions(merge: true));
      if (!mounted) return;
      setState(() => currentDisplayName = name);
      if (started) {
        await service?.stopAdvertisingPeer();
        await service?.startAdvertisingPeer(deviceName: ownDeviceName);
      }
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث الاسم')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تحديث الاسم: $e')));
    }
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
          'displayName': currentDisplayName,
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
      nearbyPage(),
      chatsPage(),
      QareebGroupsPage(
        myUid: FirebaseAuth.instance.currentUser?.uid ?? '',
        myName: currentDisplayName,
        myUsername: currentUsername,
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
              icon: Icon(Icons.radar),
              selectedIcon: Icon(Icons.radar_rounded),
              label: 'اكتشف',
            ),
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline),
              selectedIcon: Icon(Icons.chat_bubble),
              label: 'رسائلي',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups),
              label: 'المجموعات',
            ),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'ملفي',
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
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        Row(children: [
          const BrandMark(size: 48),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('QAREEB', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
            Text('أهلاً ${currentDisplayName}', style: const TextStyle(color: muted, fontSize: 13)),
          ])),
          IconButton(onPressed: () => setState(() => selected = 4), icon: const Icon(Icons.account_circle_outlined, color: purpleLight, size: 29)),
        ]),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(colors: [Color(0xFF7651B7), Color(0xFF39265C), Color(0xFF21192F)], begin: Alignment.topRight, end: Alignment.bottomLeft),
            boxShadow: [BoxShadow(color: purple.withOpacity(.16), blurRadius: 25, offset: const Offset(0, 10))],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [const Icon(Icons.alternate_email, color: Colors.white70, size: 17), const SizedBox(width: 6), Text('@$currentUsername', textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white70))]),
            const SizedBox(height: 18),
            const Text('ابقَ قريباً من الناس المهمين', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 7),
            const Text('ابحث عن حساب، أو تواصل مع شخص قريب منك حتى بدون إنترنت.', style: TextStyle(color: Colors.white70, height: 1.5)),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: () { setState(() => selected = 1); if (!started) startNearby(); }, icon: const Icon(Icons.radar), label: const Text('اكتشف الأشخاص'), style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF39265C)))),
          ]),
        ),
        const SizedBox(height: 24),
        const Text('اختصاراتك', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.55,
          children: [
            QuickTile(icon: Icons.forum_outlined, title: 'رسائلي', subtitle: '${savedContacts.length} محادثة محفوظة', onTap: () => setState(() => selected = 2)),
            QuickTile(icon: Icons.people_alt_outlined, title: 'اكتشف', subtitle: 'بحث عالمي وقريب', onTap: () => setState(() => selected = 1)),
            QuickTile(icon: Icons.groups_2_outlined, title: 'المجموعات', subtitle: 'عامة وخاصة', onTap: () => setState(() => selected = 3)),
            QuickTile(icon: Icons.star_outline_rounded, title: 'المفضلة', subtitle: '${favoriteUsers.length} حساب', onTap: () => setState(() { selected = 2; showFavoritesOnly = true; searchController.text = ''; })) ,
          ],
        ),
        const SizedBox(height: 22),
        Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white10)), child: Row(children: [Icon(started ? Icons.radar : Icons.info_outline, color: purpleLight), const SizedBox(width: 10), Expanded(child: Text(status, style: const TextStyle(color: muted, fontSize: 13)))])),
      ],
    );
  }

  Future<void> showArchiveSheet() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: surface,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('المحادثات المؤرشفة')),
            ...archivedUsers.map((username) => ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: Text('@$username', textDirection: TextDirection.ltr),
              trailing: TextButton(
                onPressed: () async {
                  await toggleArchived(username);
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                },
                child: const Text('استعادة'),
              ),
            )),
          ],
        ),
      ),
    );
  }

  Widget chatsPage() {
    final query = searchController.text.trim().toLowerCase();
    final visible = savedContacts.where((c) {
      final user = (c['username'] ?? '').toString().toLowerCase();
      final name = (c['name'] ?? '').toString().toLowerCase();
      return !archivedUsers.contains(user) &&
          (!showFavoritesOnly || favoriteUsers.contains(user)) &&
          (query.isEmpty || user.contains(query) || name.contains(query));
    }).toList();
    visible.sort((a, b) {
      final ap = pinnedUsers.contains((a['username'] ?? '').toString().toLowerCase());
      final bp = pinnedUsers.contains((b['username'] ?? '').toString().toLowerCase());
      return ap == bp ? 0 : (ap ? -1 : 1);
    });

    return Column(children: [
      pageHeader('رسائلي', 'الأشخاص الذين راسلتهم أو راسلوك'),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: globalUsernameController,
              textDirection: TextDirection.ltr,
              textCapitalization: TextCapitalization.none,
              autocorrect: false,
              decoration: const InputDecoration(
                hintText: 'اكتب اليوزر للبحث عن أي حساب...',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (_) => searchGlobalUsername(),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: globalSearchLoading ? null : searchGlobalUsername,
            child: globalSearchLoading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('ابحث'),
          ),
        ]),
      ),
      if (globalSearchError.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          child: Align(alignment: Alignment.centerRight, child: Text(globalSearchError, style: const TextStyle(color: Colors.orangeAccent))),
        ),
      if (globalSearchResult != null)
        Card(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          child: ListTile(
            leading: const CircleAvatar(backgroundColor: surface2, child: Icon(Icons.person, color: purpleLight)),
            title: Text((globalSearchResult!['displayName'] ?? 'مستخدم QAREEB').toString()),
            subtitle: Text('@${globalSearchResult!['username']}', textDirection: TextDirection.ltr),
            trailing: FilledButton(onPressed: () => openOnlineChat(globalSearchResult!), child: const Text('مراسلة')),
          ),
        ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 5),
        child: Row(children: [
          ChoiceChip(label: const Text('الكل'), selected: !showFavoritesOnly, onSelected: (_) => setState(() => showFavoritesOnly = false)),
          const SizedBox(width: 8),
          ChoiceChip(label: const Text('المفضلة'), selected: showFavoritesOnly, onSelected: (_) => setState(() => showFavoritesOnly = true)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 4),
        child: Row(children: [
          Expanded(child: Text('${visible.length} محادثة محفوظة', style: const TextStyle(color: muted))),
          TextButton.icon(onPressed: showArchiveSheet, icon: const Icon(Icons.archive_outlined), label: const Text('الأرشيف')),
        ]),
      ),
      Expanded(
        child: ListView(
          children: [
            if (visible.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: EmptyState(icon: Icons.forum_outlined, title: 'ما عندك محادثات محفوظة', subtitle: 'ابحث عن حساب وراسله، أو انتظر رسالة من أحد.'),
              )
            else
              ...visible.map((contact) {
                final username = (contact['username'] ?? '').toString();
                final uid = (contact['uid'] ?? '').toString();
                Device? device;
                for (final d in devices.value) {
                  if (displayUser(d.deviceName).toLowerCase() == username.toLowerCase()) { device = d; break; }
                }
                final isFavorite = favoriteUsers.contains(username.toLowerCase());
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  child: ListTile(
                    leading: CircleAvatar(backgroundColor: surface2, child: Text(((contact['name'] ?? username).toString().isNotEmpty ? (contact['name'] ?? username).toString()[0] : '?').toUpperCase(), style: const TextStyle(color: purpleLight, fontWeight: FontWeight.bold))),
                    title: Text((contact['name'] ?? username).toString()),
                    subtitle: Text('@$username', textDirection: TextDirection.ltr),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async { if (v == 'favorite') await toggleFavorite(username); if (v == 'pin') await togglePinned(username); if (v == 'archive') await toggleArchived(username); },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'favorite', child: Text(isFavorite ? 'إزالة من المفضلة' : 'إضافة للمفضلة')),
                        PopupMenuItem(value: 'pin', child: Text(pinnedUsers.contains(username.toLowerCase()) ? 'إلغاء التثبيت' : 'تثبيت المحادثة')),
                        const PopupMenuItem(value: 'archive', child: Text('أرشفة المحادثة')),
                      ],
                    ),
                    onTap: () {
                      if (device != null) {
                        openChat(device!);
                      } else if (uid.isNotEmpty) {
                        openOnlineChat({'uid': uid, 'username': username, 'displayName': contact['name'] ?? username});
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('هذا الحساب محفوظ محلياً. ابحث عن اليوزر حتى تفتح محادثة الإنترنت.')));
                      }
                    },
                  ),
                );
              }),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 18, 18, 8),
              child: Text('محادثات الإنترنت', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            ),
            Builder(builder: (context) {
              final uid = FirebaseAuth.instance.currentUser?.uid;
              if (uid == null) return const Padding(padding: EdgeInsets.all(16), child: Text('سجّل الدخول لعرض محادثات الإنترنت.', style: TextStyle(color: muted)));
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance.collection('conversations').where('participants', arrayContains: uid).snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) return const Padding(padding: EdgeInsets.all(12), child: Text('تعذر تحميل محادثات الإنترنت.', style: TextStyle(color: muted)));
                  if (!snapshot.hasData) return const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
                  final docs = snapshot.data!.docs.toList();
                  docs.sort((a, b) {
                    final at = a.data()['updatedAt'];
                    final bt = b.data()['updatedAt'];
                    final am = at is Timestamp ? at.millisecondsSinceEpoch : 0;
                    final bm = bt is Timestamp ? bt.millisecondsSinceEpoch : 0;
                    return bm.compareTo(am);
                  });
                  if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(12), child: Text('ما عندك محادثات إنترنت بعد.', style: TextStyle(color: muted)));
                  return Column(children: docs.map((doc) {
                    final participants = List<String>.from(doc.data()['participants'] ?? const []);
                    final otherUid = participants.firstWhere((id) => id != uid, orElse: () => '');
                    if (otherUid.isEmpty) return const SizedBox.shrink();
                    return FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      future: FirebaseFirestore.instance.collection('usernames').where('uid', isEqualTo: otherUid).limit(1).get(),
                      builder: (context, profileSnapshot) {
                        if (!profileSnapshot.hasData || profileSnapshot.data!.docs.isEmpty) return const SizedBox.shrink();
                        final profile = profileSnapshot.data!.docs.first.data();
                        final username = (profile['username'] ?? '').toString();
                        final displayName = (profile['displayName'] ?? username).toString();
                        final alreadyLocal = savedContacts.any((c) =>
                            (c['uid'] ?? '').toString() == otherUid ||
                            (c['username'] ?? '').toString().toLowerCase() == username.toLowerCase());
                        if (alreadyLocal) return const SizedBox.shrink();
                        return Card(
                          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                          child: ListTile(
                            leading: const CircleAvatar(backgroundColor: surface2, child: Icon(Icons.public, color: purpleLight)),
                            title: Text(displayName),
                            subtitle: Text('@$username', textDirection: TextDirection.ltr),
                            trailing: const Icon(Icons.chevron_left),
                            onTap: () => openOnlineChat({'uid': otherUid, 'username': username, 'displayName': displayName}),
                          ),
                        );
                      },
                    );
                  }).toList());
                },
              );
            }),
            const SizedBox(height: 20),
          ],
        ),
      ),
    ]);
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
                              onPressed: () => sendFollowRequest(globalSearchResult!),
                              child: const Text('متابعة'),
                            ),
                            TextButton(
                              onPressed: () => blockProfile(globalSearchResult!),
                              child: const Text('حظر', style: TextStyle(color: Colors.redAccent)),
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
        pageHeader('ملفي الشخصي', 'حسابك وإعداداتك وخصوصيتك'),
        const SizedBox(height: 5),
        Center(
          child: Column(
            children: [
              const BrandMark(size: 85),
              const SizedBox(height: 14),
              Text(
                currentDisplayName,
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
          icon: Icons.badge_outlined,
          title: 'الاسم الظاهر',
          subtitle: currentDisplayName,
          onTap: editDisplayName,
        ),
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
        SwitchListTile(
          secondary: const Icon(Icons.visibility_off_outlined, color: purpleLight),
          title: const Text('إخفاء آخر ظهور'),
          subtitle: const Text('حفظ تفضيلك على هذا الجهاز وحسابك'),
          value: hideLastSeen,
          activeColor: purple,
          onChanged: toggleLastSeen,
        ),
        SettingsTile(
          icon: Icons.block_outlined,
          title: 'الحسابات المحظورة',
          subtitle: 'إدارة الأشخاص الذين حظرتهم',
          onTap: showBlockedUsers,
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

  Future<void> _markIncomingStatuses(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    String myUid,
  ) async {
    for (final doc in docs) {
      final data = doc.data();
      if ((data['senderUid'] ?? '').toString() == myUid) continue;

      try {
        // وصول الرسالة إلى جهاز المستلم أثناء وجوده متصلاً بالمحادثة.
        if (data['deliveredAt'] == null) {
          await doc.reference.update({'deliveredAt': FieldValue.serverTimestamp()});
        }
        // فتح هذه الصفحة يعني أن الرسائل الواردة أصبحت مقروءة.
        if (data['readAt'] == null) {
          await doc.reference.update({'readAt': FieldValue.serverTimestamp()});
        }
      } on FirebaseException {
        // قد تتغير الرسالة أو صلاحياتها أثناء التحديث؛ لا نوقف عرض المحادثة.
      }
    }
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
                  if (account != null && docs.isNotEmpty) {
                    _markIncomingStatuses(docs, account.uid);
                  }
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
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Flexible(child: Text(messageText)),
                              if (mine) ...[
                                const SizedBox(width: 7),
                                Icon(
                                  data['readAt'] != null
                                      ? Icons.done_all
                                      : data['deliveredAt'] != null
                                          ? Icons.done_all
                                          : Icons.done,
                                  size: 16,
                                  color: data['readAt'] != null
                                      ? const Color(0xFF42A5F5)
                                      : Colors.white70,
                                ),
                              ],
                            ],
                          ),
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
  final Future<void> Function() onFirstMessage;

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
    required this.onFirstMessage,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final controller = TextEditingController();
  bool sending = false;
  String? replyToId;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}';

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
      final savedKey = 'qareeb_contact_saved_${widget.username.toLowerCase()}';
      if (widget.prefs.getBool(savedKey) != true) {
        await widget.onFirstMessage();
        await widget.prefs.setBool(savedKey, true);
      }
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
          reaction: old.reaction,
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

  Future<void> deleteMessage(QareebChatMessage message) async {
    if (!message.mine) return;
    try {
      await _sendPacket({'qareeb': 1, 'type': 'delete', 'id': message.id});
      widget.messages.value = widget.messages.value.where((line) => _decodeLocalMessage(line)?.id != message.id).toList();
      await widget.onMessagesChanged();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف الرسالة للطرفين: $e')));
    }
  }

  Future<void> reactToMessage(QareebChatMessage message, String emoji) async {
    try {
      await _sendPacket({'qareeb': 1, 'type': 'reaction', 'id': message.id, 'emoji': emoji});
      widget.messages.value = widget.messages.value.map((line) {
        final old = _decodeLocalMessage(line);
        if (old == null || old.id != message.id) return line;
        return _encodeLocalMessage(QareebChatMessage(id: old.id, text: old.text, mine: old.mine, timestamp: old.timestamp, replyTo: old.replyTo, edited: old.edited, reaction: emoji));
      }).toList();
      await widget.onMessagesChanged();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إضافة التفاعل: $e')));
    }
  }

  void _showMessageActions(QareebChatMessage message) {
    showModalBottomSheet(
      context: context,
      backgroundColor: surface,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.reply, color: purpleLight),
              title: const Text('الرد على الرسالة'),
              onTap: () {
                Navigator.pop(context);
                setState(() => replyToId = message.id);
              },
            ),
            ListTile(
              leading: const Icon(Icons.emoji_emotions_outlined, color: purpleLight),
              title: const Text('تفاعل على الرسالة'),
              onTap: () {
                Navigator.pop(context);
                showModalBottomSheet(context: this.context, backgroundColor: surface, builder: (ctx) => SafeArea(child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: ['❤️','😂','👍','🔥','😮'].map((emoji) => TextButton(onPressed: () { Navigator.pop(ctx); reactToMessage(message, emoji); }, child: Text(emoji, style: const TextStyle(fontSize: 25)))).toList())));
              },
            ),
            if (message.mine)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
                title: const Text('حذف للطرفين'),
                onTap: () { Navigator.pop(context); deleteMessage(message); },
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
                                if (message.reaction != null)
                                  Padding(padding: const EdgeInsets.only(top: 5), child: Text(message.reaction!, style: const TextStyle(fontSize: 17))),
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
              Container(
                margin: const EdgeInsets.fromLTRB(10, 4, 10, 0),
                padding: const EdgeInsets.all(8),
                color: surface2,
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('جاري الرد على رسالة'),
                    ),
                    IconButton(
                      onPressed: () => setState(() => replyToId = null),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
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

// المجموعات: إدارة الأعضاء والملكية والمغادرة والحذف ومعلومات المجموعة.
class QareebGroupsPage extends StatefulWidget {
  final String myUid;
  final String myName;
  final String myUsername;
  const QareebGroupsPage({super.key, required this.myUid, required this.myName, required this.myUsername});
  @override
  State<QareebGroupsPage> createState() => _QareebGroupsPageState();
}

class _QareebGroupsPageState extends State<QareebGroupsPage> {
  final nameController = TextEditingController();
  bool creating = false;
  @override
  void dispose() { nameController.dispose(); super.dispose(); }

  Future<void> createGroup(bool isPublic) async {
    final name = nameController.text.trim();
    if (name.isEmpty || widget.myUid.isEmpty) return;
    if (name.length > 50) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('اسم المجموعة يجب ألا يتجاوز 50 حرفاً')));
      return;
    }
    setState(() => creating = true);
    try {
      final db = FirebaseFirestore.instance;
      final ref = db.collection('groups').doc();
      final code = ref.id;
      final batch = db.batch();
      batch.set(ref, {
        'name': name, 'isPublic': isPublic, 'creatorUid': widget.myUid,
        'adminUids': [widget.myUid], 'memberUids': [widget.myUid],
        'inviteCode': code, 'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(db.collection('inviteCodes').doc(code), {
        'groupId': ref.id, 'creatorUid': widget.myUid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      nameController.clear();
      if (mounted) Navigator.pop(context);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء المجموعة')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء المجموعة: $e')));
    } finally { if (mounted) setState(() => creating = false); }
  }

  Future<void> joinByCode() async {
    final c = TextEditingController();
    final code = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('الانضمام برمز دعوة'),
      content: TextField(controller: c, textDirection: TextDirection.ltr, decoration: const InputDecoration(hintText: 'رمز الدعوة')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim().replaceFirst('QAREEB-GROUP:', '')), child: const Text('انضمام'))],
    ));
    c.dispose();
    if (code == null || code.isEmpty) return;
    try {
      final db = FirebaseFirestore.instance;
      final invite = await db.collection('inviteCodes').doc(code).get();
      if (!invite.exists) throw Exception('رمز الدعوة غير صحيح أو منتهي');
      final groupId = (invite.data()?['groupId'] ?? '').toString();
      if (groupId.isEmpty) throw Exception('رمز الدعوة غير صالح');
      await db.collection('groups').doc(groupId).update({
        'memberUids': FieldValue.arrayUnion([widget.myUid]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('انضممت للمجموعة')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الانضمام: $e')));
    }
  }

  Future<void> showCreateDialog() async {
    bool isPublic = false;
    await showDialog(context: context, builder: (dialogContext) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
      title: const Text('إنشاء مجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nameController, maxLength: 50, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        const SizedBox(height: 8),
        SwitchListTile(value: isPublic, onChanged: (v) => refresh(() => isPublic = v), title: const Text('مجموعة عامة'), subtitle: Text(isPublic ? 'يمكن اكتشافها' : 'خاصة بالدعوة فقط')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')), FilledButton(onPressed: creating ? null : () => createGroup(isPublic), child: const Text('إنشاء'))],
    )));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.myUid.isEmpty) return const EmptyState(icon: Icons.lock_outline, title: 'سجّل الدخول أولاً', subtitle: 'حتى تنشئ مجموعات وتديرها.');
    final mine = FirebaseFirestore.instance.collection('groups').where('memberUids', arrayContains: widget.myUid);
    return Directionality(textDirection: TextDirection.rtl, child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 12), child: Row(children: [
        const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('المجموعات', style: TextStyle(fontSize: 27, fontWeight: FontWeight.bold)), SizedBox(height: 4), Text('مجتمعاتك وأصدقاؤك في مكان واحد', style: TextStyle(color: muted))])),
        IconButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QareebPublicGroupsPage(myUid: widget.myUid))), icon: const Icon(Icons.explore_outlined, color: purpleLight)),
        IconButton(onPressed: joinByCode, icon: const Icon(Icons.vpn_key_outlined, color: purpleLight)),
        IconButton.filled(onPressed: showCreateDialog, icon: const Icon(Icons.add)),
      ])),
      Expanded(child: StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: mine.snapshots(), builder: (context, snap) {
        if (snap.hasError) return const EmptyState(icon: Icons.cloud_off, title: 'تعذر تحميل المجموعات', subtitle: 'تحقق من قواعد Firestore والإنترنت.');
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs;
        if (docs.isEmpty) return const EmptyState(icon: Icons.groups_outlined, title: 'ما عندك مجموعات بعد', subtitle: 'أنشئ مجموعة وادعُ أصدقاءك للانضمام.');
        return ListView.builder(itemCount: docs.length, itemBuilder: (context, i) {
          final d = docs[i]; final data = d.data();
          return Card(margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: ListTile(
            leading: CircleAvatar(backgroundColor: surface2, child: Icon(data['isPublic'] == true ? Icons.public : Icons.lock_outline, color: purpleLight)),
            title: Text((data['name'] ?? 'مجموعة').toString()),
            subtitle: Text('${(data['memberUids'] as List? ?? []).length} أعضاء • ${data['isPublic'] == true ? 'عامة' : 'خاصة'}'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => QareebGroupRoom(groupId: d.id, groupData: data, myUid: widget.myUid, myName: widget.myName, myUsername: widget.myUsername))),
          ));
        });
      })),
    ]));
  }
}

class QareebPublicGroupsPage extends StatelessWidget {
  final String myUid;
  const QareebPublicGroupsPage({super.key, required this.myUid});
  @override
  Widget build(BuildContext context) {
    final query = FirebaseFirestore.instance.collection('groups').where('isPublic', isEqualTo: true);
    return Directionality(textDirection: TextDirection.rtl, child: Scaffold(
      appBar: AppBar(title: const Text('اكتشف مجموعات عامة')),
      body: StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(stream: query.snapshots(), builder: (context, snap) {
        if (snap.hasError) return const EmptyState(icon: Icons.cloud_off, title: 'تعذر تحميل المجموعات', subtitle: 'تحقق من قواعد Firestore.');
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final docs = snap.data!.docs.where((d) => !((d.data()['memberUids'] as List? ?? []).contains(myUid))).toList();
        if (docs.isEmpty) return const EmptyState(icon: Icons.public_off, title: 'ماكو مجموعات عامة جديدة', subtitle: 'ارجع لاحقاً أو أنشئ مجموعة خاصة بك.');
        return ListView.builder(itemCount: docs.length, itemBuilder: (context, i) {
          final doc = docs[i]; final data = doc.data();
          return Card(margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 5), child: ListTile(
            leading: const CircleAvatar(backgroundColor: surface2, child: Icon(Icons.groups, color: purpleLight)),
            title: Text((data['name'] ?? 'مجموعة').toString()),
            subtitle: Text('${(data['memberUids'] as List? ?? []).length} أعضاء'),
            trailing: FilledButton(onPressed: () async {
              try { await doc.reference.update({'memberUids': FieldValue.arrayUnion([myUid]), 'updatedAt': FieldValue.serverTimestamp()}); if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم الانضمام للمجموعة'))); }
              catch (e) { if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الانضمام: $e'))); }
            }, child: const Text('انضمام')),
          ));
        });
      }),
    ));
  }
}

class QareebGroupRoom extends StatefulWidget {
  final String groupId; final Map<String,dynamic> groupData; final String myUid; final String myName; final String myUsername;
  const QareebGroupRoom({super.key, required this.groupId, required this.groupData, required this.myUid, required this.myName, required this.myUsername});
  @override
  State<QareebGroupRoom> createState() => _QareebGroupRoomState();
}
class _QareebGroupRoomState extends State<QareebGroupRoom> {
  final controller = TextEditingController();
  bool sending = false;
  DocumentReference<Map<String,dynamic>> get groupRef => FirebaseFirestore.instance.collection('groups').doc(widget.groupId);
  CollectionReference<Map<String,dynamic>> get messages => groupRef.collection('messages');
  @override
  void dispose() { controller.dispose(); super.dispose(); }

  Future<void> send() async {
    final value = controller.text.trim();
    if (value.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await messages.add({'senderUid': widget.myUid, 'senderName': widget.myName, 'senderUsername': widget.myUsername, 'text': value, 'createdAt': FieldValue.serverTimestamp()});
      await groupRef.update({'updatedAt': FieldValue.serverTimestamp()});
      controller.clear();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الإرسال: $e'))); }
    finally { if (mounted) setState(() => sending = false); }
  }

  Future<void> invite(Map<String,dynamic> data) async {
    try {
      var code = (data['inviteCode'] ?? '').toString();
      if (code.isEmpty) throw Exception('لا يوجد رمز دعوة');
      // ترقية الرموز القديمة القصيرة إلى معرّف عشوائي طويل للمجموعة.
      if (code.length < 15) {
        code = widget.groupId;
        await groupRef.update({'inviteCode': code, 'updatedAt': FieldValue.serverTimestamp()});
      }
      final inviteRef = FirebaseFirestore.instance.collection('inviteCodes').doc(code);
      final existingInvite = await inviteRef.get();
      if (!existingInvite.exists) {
        await inviteRef.set({'groupId': widget.groupId, 'creatorUid': widget.myUid, 'createdAt': FieldValue.serverTimestamp()});
      }
      await Clipboard.setData(ClipboardData(text: 'QAREEB-GROUP:$code'));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ رابط/رمز الدعوة')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر إنشاء الدعوة: $e'))); }
  }

  Future<void> renameGroup(String currentName) async {
    final c = TextEditingController(text: currentName);
    final name = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('إعادة تسمية المجموعة'),
      content: TextField(controller: c, maxLength: 50, decoration: const InputDecoration(labelText: 'الاسم الجديد')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('حفظ'))],
    ));
    c.dispose();
    if (name == null || name.isEmpty || name == currentName) return;
    try { await groupRef.update({'name': name, 'updatedAt': FieldValue.serverTimestamp()}); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذرت إعادة التسمية: $e'))); }
  }

  Future<void> addMember() async {
    final input = TextEditingController();
    final username = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('إضافة عضو باليوزر'),
      content: TextField(controller: input, textDirection: TextDirection.ltr, decoration: const InputDecoration(hintText: 'username')),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, input.text.trim().replaceFirst('@', '').toLowerCase()), child: const Text('بحث وإضافة'))],
    ));
    input.dispose();
    if (username == null || username.isEmpty) return;
    try {
      final user = await FirebaseFirestore.instance.collection('usernames').doc(username).get();
      final uid = (user.data()?['uid'] ?? '').toString();
      if (!user.exists || uid.isEmpty) throw Exception('لم نعثر على هذا الحساب');
      await groupRef.update({'memberUids': FieldValue.arrayUnion([uid]), 'updatedAt': FieldValue.serverTimestamp()});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت إضافة العضو')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذرت الإضافة: $e'))); }
  }

  Future<void> manageMembers(Map<String,dynamic> data, bool isAdmin) async {
    final members = (data['memberUids'] as List? ?? []).map((e) => e.toString()).toList();
    final admins = (data['adminUids'] as List? ?? []).map((e) => e.toString()).toSet();
    final creator = (data['creatorUid'] ?? '').toString();
    await showModalBottomSheet(context: context, backgroundColor: surface, isScrollControlled: true, builder: (ctx) => SafeArea(
      child: SizedBox(height: MediaQuery.of(ctx).size.height * .68, child: Column(children: [
        const Padding(padding: EdgeInsets.all(16), child: Text('أعضاء المجموعة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
        Expanded(child: ListView(children: members.map((uid) => ListTile(
          leading: CircleAvatar(child: Icon(admins.contains(uid) ? Icons.admin_panel_settings : Icons.person)),
          title: Text(uid == widget.myUid ? 'أنت' : 'عضو ${uid.substring(0, uid.length > 8 ? 8 : uid.length)}'),
          subtitle: Text(uid == creator ? 'مالك المجموعة' : (admins.contains(uid) ? 'مشرف' : 'عضو')),
          trailing: isAdmin && uid != widget.myUid && uid != creator ? PopupMenuButton<String>(
            onSelected: (action) async {
              try {
                if (action == 'remove') {
                  await groupRef.update({'memberUids': FieldValue.arrayRemove([uid]), 'adminUids': FieldValue.arrayRemove([uid]), 'updatedAt': FieldValue.serverTimestamp()});
                } else if (action == 'admin') {
                  await groupRef.update({'adminUids': FieldValue.arrayUnion([uid])});
                } else if (action == 'unadmin') {
                  await groupRef.update({'adminUids': FieldValue.arrayRemove([uid])});
                }
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تنفيذ العملية: $e'))); }
            }, itemBuilder: (_) => [
              if (admins.contains(uid)) const PopupMenuItem(value: 'unadmin', child: Text('إزالة الإشراف')) else const PopupMenuItem(value: 'admin', child: Text('جعله مشرفاً')),
              const PopupMenuItem(value: 'remove', child: Text('إزالة من المجموعة')),
            ],
          ) : null,
        )).toList())),
      ])),
    ));
  }

  Future<void> transferOwnership(Map<String,dynamic> data) async {
    final members = (data['memberUids'] as List? ?? []).map((e) => e.toString()).where((e) => e != widget.myUid).toList();
    if (members.isEmpty) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أضف عضواً آخر قبل نقل الملكية'))); return; }
    final selected = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(title: const Text('نقل ملكية المجموعة'), children: members.map((uid) => SimpleDialogOption(onPressed: () => Navigator.pop(ctx, uid), child: Text('عضو ${uid.substring(0, uid.length > 10 ? 10 : uid.length)}'))).toList()));
    if (selected == null) return;
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('تأكيد نقل الملكية'), content: const Text('بعد النقل لن تكون مالك المجموعة. هل تريد المتابعة؟'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نقل الملكية'))]));
    if (confirm != true) return;
    try {
      await groupRef.update({'creatorUid': selected, 'adminUids': FieldValue.arrayUnion([selected]), 'updatedAt': FieldValue.serverTimestamp()});
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نقل الملكية')));
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر نقل الملكية: $e'))); }
  }

  Future<void> leaveGroup(Map<String,dynamic> data) async {
    if (data['creatorUid'] == widget.myUid) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أنت المالك. انقل الملكية أولاً أو احذف المجموعة.')));
      return;
    }
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('مغادرة المجموعة'), content: const Text('متأكد تريد مغادرة المجموعة؟'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('مغادرة'))]));
    if (ok != true) return;
    try {
      await groupRef.update({'memberUids': FieldValue.arrayRemove([widget.myUid]), 'adminUids': FieldValue.arrayRemove([widget.myUid]), 'updatedAt': FieldValue.serverTimestamp()});
      if (mounted) Navigator.pop(context);
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذرت المغادرة: $e'))); }
  }

  Future<void> deleteGroup(Map<String,dynamic> data) async {
    if (data['creatorUid'] != widget.myUid) return;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: const Text('حذف المجموعة نهائياً'), content: const Text('سيتم حذف رسائل المجموعة ثم المجموعة نفسها. لا يمكن التراجع.'), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف'))]));
    if (ok != true) return;
    try {
      while (true) {
        final page = await messages.limit(400).get();
        if (page.docs.isEmpty) break;
        final batch = FirebaseFirestore.instance.batch();
        for (final doc in page.docs) { batch.delete(doc.reference); }
        await batch.commit();
        if (page.docs.length < 400) break;
      }
      final code = (data['inviteCode'] ?? '').toString();
      if (code.isNotEmpty) await FirebaseFirestore.instance.collection('inviteCodes').doc(code).delete();
      await groupRef.delete();
      if (mounted) Navigator.pop(context);
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر حذف المجموعة بالكامل: $e'))); }
  }

  Future<void> showGroupInfo(Map<String,dynamic> data) async {
    final members = (data['memberUids'] as List? ?? []).length;
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('معلومات المجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('الاسم: ${(data['name'] ?? 'مجموعة').toString()}'),
        const SizedBox(height: 8),
        Text('النوع: ${data['isPublic'] == true ? 'عامة' : 'خاصة'}'),
        const SizedBox(height: 8),
        Text('عدد الأعضاء: $members'),
        const SizedBox(height: 8),
        Text('معرّف المجموعة: ${widget.groupId}', textDirection: TextDirection.ltr),
        const SizedBox(height: 8),
        Text('المالك: ${(data['creatorUid'] ?? '').toString()}', textDirection: TextDirection.ltr),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ));
  }

  Widget groupMenu(Map<String,dynamic> data, bool isAdmin, bool isCreator) => PopupMenuButton<String>(
    onSelected: (action) {
      if (action == 'info') showGroupInfo(data);
      if (action == 'rename') renameGroup((data['name'] ?? '').toString());
      if (action == 'members') manageMembers(data, isAdmin);
      if (action == 'leave') leaveGroup(data);
      if (action == 'transfer') transferOwnership(data);
      if (action == 'delete') deleteGroup(data);
    },
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'info', child: Text('معلومات المجموعة')),
      const PopupMenuItem(value: 'members', child: Text('الأعضاء وإدارتهم')),
      if (isAdmin) const PopupMenuItem(value: 'rename', child: Text('إعادة تسمية المجموعة')),
      if (isCreator && (data['memberUids'] as List? ?? []).length > 1) const PopupMenuItem(value: 'transfer', child: Text('نقل الملكية')),
      if (!isCreator) const PopupMenuItem(value: 'leave', child: Text('مغادرة المجموعة')),
      if (isCreator) const PopupMenuItem(value: 'delete', child: Text('حذف المجموعة')),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Directionality(textDirection: TextDirection.rtl, child: StreamBuilder<DocumentSnapshot<Map<String,dynamic>>>(
      stream: groupRef.snapshots(),
      builder: (context, groupSnap) {
        if (groupSnap.hasError) return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.cloud_off, title: 'تعذر تحميل المجموعة', subtitle: 'تحقق من الاتصال والصلاحيات.'));
        if (!groupSnap.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        if (!groupSnap.data!.exists) return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.group_off, title: 'المجموعة غير موجودة', subtitle: 'ربما تم حذفها.'));
        final data = groupSnap.data!.data()!;
        final members = (data['memberUids'] as List? ?? []).map((e) => e.toString()).toList();
        if (!members.contains(widget.myUid)) return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.logout, title: 'لم تعد عضواً بالمجموعة', subtitle: 'غادرْت هذه المجموعة أو تمت إزالتك.'));
        final admins = (data['adminUids'] as List? ?? []).map((e) => e.toString()).toSet();
        final isAdmin = admins.contains(widget.myUid);
        final isCreator = data['creatorUid'] == widget.myUid;
        return Scaffold(
          appBar: AppBar(title: Text((data['name'] ?? 'مجموعة').toString()), actions: [
            IconButton(onPressed: () => invite(data), icon: const Icon(Icons.link)),
            if (isAdmin) IconButton(onPressed: addMember, icon: const Icon(Icons.person_add_alt_1)),
            groupMenu(data, isAdmin, isCreator),
          ]),
          body: Column(children: [
            Container(width: double.infinity, color: surface2, padding: const EdgeInsets.all(10), child: Text('${members.length} أعضاء • ${data['isPublic'] == true ? 'عامة' : 'خاصة'}${isCreator ? ' • أنت المالك' : (isAdmin ? ' • أنت مشرف' : '')}', textAlign: TextAlign.center)),
            Expanded(child: StreamBuilder<QuerySnapshot<Map<String,dynamic>>>(
              stream: messages.orderBy('createdAt').snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) return const EmptyState(icon: Icons.cloud_off, title: 'تعذر تحميل الرسائل', subtitle: 'تحقق من اتصالك وقواعد Firestore.');
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snapshot.data!.docs;
                if (docs.isEmpty) return const EmptyState(icon: Icons.forum_outlined, title: 'ابدأ المحادثة', subtitle: 'أرسل أول رسالة للمجموعة.');
                return ListView(children: docs.map((doc) {
                  final message = doc.data(); final mine = message['senderUid'] == widget.myUid;
                  return Align(alignment: mine ? Alignment.centerLeft : Alignment.centerRight, child: Container(
                    margin: const EdgeInsets.all(6), padding: const EdgeInsets.all(12), constraints: const BoxConstraints(maxWidth: 290),
                    decoration: BoxDecoration(color: mine ? const Color(0xFF49356F) : surface2, borderRadius: BorderRadius.circular(16)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text((message['senderName'] ?? 'عضو').toString(), style: const TextStyle(color: purpleLight, fontSize: 11)), Text((message['text'] ?? '').toString())]),
                  ));
                }).toList());
              },
            )),
            SafeArea(child: Padding(padding: const EdgeInsets.all(10), child: Row(children: [Expanded(child: TextField(controller: controller, onSubmitted: (_) => send(), decoration: const InputDecoration(hintText: 'اكتب للمجموعة...'))), IconButton.filled(onPressed: sending ? null : send, icon: const Icon(Icons.send))]))),
          ]),
        );
      },
    ));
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
