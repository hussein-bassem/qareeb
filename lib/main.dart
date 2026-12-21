
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_nearby_connections_plus/flutter_nearby_connections_plus.dart';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'notification_service.dart';

const Color purple = Color(0xFF9B78F2);
const Color palePurple = Color(0xFF342653);
const Color darkBackground = Color(0xFF100C18);
const Color darkSurface = Color(0xFF1D1728);
const Color darkSurface2 = Color(0xFF292039);
const Color mainText = Color(0xFFF4EFFB);
const Color mutedText = Color(0xFFB9ADC9);

final ValueNotifier<List<Device>> _deviceListNotifierFallback =
    ValueNotifier<List<Device>>([]);

class UsernameTakenException implements Exception {}

bool validUsername(String value) {
  return value.length >= 4 &&
      RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9._]*[A-Za-z0-9])$')
          .hasMatch(value);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();

  final prefs = await SharedPreferences.getInstance();
  await QareebNotifications.initialize(prefs);

  final savedName = prefs.getString('qareeb_name')?.trim() ?? '';
  final savedUser = prefs.getString('qareeb_user')?.trim() ?? '';

  final hasSavedLogin = savedName.isNotEmpty &&
      validUsername(savedUser) &&
      FirebaseAuth.instance.currentUser != null;

  runApp(QareebApp(
    prefs: prefs,
    savedName: hasSavedLogin ? savedName : null,
    savedUser: hasSavedLogin ? savedUser : null,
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
        colorScheme: ColorScheme.fromSeed(
          seedColor: purple,
          brightness: Brightness.dark,
          surface: darkSurface,
        ),
        scaffoldBackgroundColor: darkBackground,
        cardColor: darkSurface,
        dividerColor: Colors.white12,
        appBarTheme: const AppBarTheme(
          backgroundColor: darkSurface,
          foregroundColor: mainText,
          centerTitle: true,
          elevation: 0,
        ),
        cardTheme: CardTheme(
          color: darkSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: Colors.white10),
          ),
        ),
        textTheme: ThemeData.dark().textTheme.apply(
              bodyColor: mainText,
              displayColor: mainText,
            ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: darkSurface2,
          hintStyle: const TextStyle(color: mutedText),
          labelStyle: const TextStyle(color: mutedText),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Colors.white12),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Colors.white12),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: purple, width: 1.5),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: purple,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: darkSurface2,
          contentTextStyle: TextStyle(color: mainText),
        ),
      ),
      home: savedName != null && savedUser != null
          ? NearbyHomePage(
              name: savedName!,
              user: savedUser!,
              prefs: prefs,
            )
          : LoginPage(prefs: prefs),
    );
  }
}

// تسجيل الدخول وحجز اليوزر
class LoginPage extends StatefulWidget {
  final SharedPreferences prefs;

  const LoginPage({super.key, required this.prefs});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final nameController = TextEditingController();
  final userController = TextEditingController();

  String error = '';
  bool isLoading = false;

  Future<void> login() async {
    final name = nameController.text.trim();
    final user = userController.text.trim();
    final normalizedUser = user.toLowerCase();

    if (name.isEmpty || !validUsername(user)) {
      setState(() {
        error =
            'اكتب الاسم ويوزر من 4 رموز على الأقل. المسموح حروف إنجليزية وأرقام ونقطة وشرطة سفلية، ولا تبدأ أو تنتهي برمز.';
      });
      return;
    }

    setState(() {
      isLoading = true;
      error = '';
    });

    try {
      // إنشاء هوية Firebase مجهولة إذا لم تكن موجودة
      User? currentUser = FirebaseAuth.instance.currentUser;

      if (currentUser == null) {
        final credential =
            await FirebaseAuth.instance.signInAnonymously();
        currentUser = credential.user;
      }

      if (currentUser == null) {
        throw Exception('تعذر إنشاء هوية الحساب');
      }

      final uid = currentUser.uid;

      // حجز اليوزر بصورة ذرّية لمنع التكرار
      final usernameRef = FirebaseFirestore.instance
          .collection('usernames')
          .doc(normalizedUser);

      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(usernameRef);

        if (snapshot.exists) {
          final existingUid = snapshot.data()?['uid'];

          if (existingUid != uid) {
            throw UsernameTakenException();
          }

          // هذا اليوزر محجوز مسبقاً لنفس الحساب
          return;
        }

        transaction.set(usernameRef, {
          'uid': uid,
          'username': normalizedUser,
          'displayName': name,
          'createdAt': FieldValue.serverTimestamp(),
        });
      });

      await widget.prefs.setString('qareeb_name', name);
      await widget.prefs.setString('qareeb_user', user);

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => NearbyHomePage(
            name: name,
            user: user,
            prefs: widget.prefs,
          ),
        ),
      );
    } on UsernameTakenException {
      if (mounted) {
        setState(() {
          error = 'هذا اليوزر محجوز لشخص آخر. جرّب يوزراً مختلفاً.';
        });
      }
    } on FirebaseException catch (e) {
      if (mounted) {
        setState(() {
          if (e.code == 'permission-denied') {
            error = 'تعذر الحجز بسبب صلاحيات قاعدة البيانات. تأكد من Rules.';
          } else if (e.code == 'network-request-failed' ||
              e.code == 'unavailable') {
            error = 'تأكد من اتصال الإنترنت وحاول مرة ثانية.';
          } else {
            error = 'تعذر التسجيل: ${e.message ?? e.code}';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = 'حدث خطأ أثناء التسجيل. حاول مرة ثانية.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    userController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 43,
                  backgroundColor: purple,
                  child: Icon(
                    Icons.forum,
                    color: Colors.white,
                    size: 42,
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'مرحباً بك في QAREEB',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text('سجّل اسمك ويوزرك حتى تظهر للأجهزة القريبة'),
                const SizedBox(height: 28),
                TextField(
                  controller: nameController,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'الاسم',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: userController,
                  textDirection: TextDirection.ltr,
                  textCapitalization: TextCapitalization.none,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                      RegExp(r'[A-Za-z0-9._]'),
                    ),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'اليوزر (4 رموز على الأقل)',
                    prefixIcon: Icon(Icons.alternate_email),
                  ),
                ),
                if (error.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8, top: 8),
                    child: Text(
                      error,
                      style: const TextStyle(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: isLoading ? null : login,
                    child: Text(
                      isLoading ? 'جاري التسجيل...' : 'تسجيل وحجز اليوزر',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'حجز اليوزر يحتاج اتصال إنترنت. المحادثات القريبة تعمل عبر الاتصال المباشر بين الأجهزة.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: mutedText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// الصفحة الرئيسية
class NearbyHomePage extends StatefulWidget {
  final String name;
  final String user;
  final SharedPreferences prefs;

  const NearbyHomePage({
    super.key,
    required this.name,
    required this.user,
    required this.prefs,
  });

  @override
  State<NearbyHomePage> createState() => _NearbyHomePageState();
}

class _NearbyHomePageState extends State<NearbyHomePage> {
  final searchController = TextEditingController();

  NearbyService? nearby;
  StreamSubscription? stateSubscription;
  StreamSubscription? dataSubscription;

  final ValueNotifier<List<Device>> devicesNotifier =
      ValueNotifier<List<Device>>([]);

  final Map<String, ValueNotifier<List<String>>> conversations = {};

  String status = 'اضغط بدء البحث حتى تظهر الأجهزة القريبة';
  bool starting = false;
  bool started = false;

  String get myDeviceName => '${widget.name} (@${widget.user})';

  List<Device> get filteredDevices {
    final query = searchController.text.trim().toLowerCase();

    final others = devicesNotifier.value
        .where((device) => device.deviceName != myDeviceName)
        .toList();

    if (query.isEmpty) return others;

    return others.where((device) {
      return device.deviceName.toLowerCase().contains(query);
    }).toList();
  }

  ValueNotifier<List<String>> conversationFor(String deviceId) {
    return conversations.putIfAbsent(
      deviceId,
      () => ValueNotifier<List<String>>([]),
    );
  }

  String displayName(String deviceName) {
    final marker = deviceName.indexOf(' (@');
    if (marker > 0) return deviceName.substring(0, marker);
    return deviceName;
  }

  String displayUser(String deviceName) {
    final start = deviceName.lastIndexOf('(@');

    if (start == -1 || !deviceName.endsWith(')')) {
      return 'غير معروف';
    }

    return deviceName.substring(start + 2, deviceName.length - 1);
  }

  @override
  void dispose() {
    stateSubscription?.cancel();
    dataSubscription?.cancel();

    nearby?.stopBrowsingForPeers();
    nearby?.stopAdvertisingPeer();

    searchController.dispose();
    devicesNotifier.dispose();

    for (final notifier in conversations.values) {
      notifier.dispose();
    }

    super.dispose();
  }

  Future<void> startNearby() async {
    if (starting || started) return;

    setState(() {
      starting = true;
      status = 'جاري تشغيل الاتصال القريب...';
    });

    try {
      final service = NearbyService();
      nearby = service;

      stateSubscription = service.stateChangedSubscription(
        callback: (List<Device> list) {
          if (!mounted) return;

          final oldIds =
              devicesNotifier.value.map((d) => d.deviceId).toSet();

          final newlyFound =
              list.where((d) => !oldIds.contains(d.deviceId)).toList();

          devicesNotifier.value = List<Device>.from(list);
          _deviceListNotifierFallback.value = List<Device>.from(list);

          for (final device in newlyFound) {
            if (device.deviceName == myDeviceName) continue;

            unawaited(
              QareebNotifications.showNearby(
                displayName(device.deviceName),
              ),
            );
          }

          setState(() {
            status = list.isEmpty
                ? 'يبحث عن أجهزة قريبة...'
                : 'تم العثور على ${list.length} جهاز';
          });
        },
      );

      dataSubscription = service.dataReceivedSubscription(
        callback: (dynamic data) {
          if (!mounted) return;

          final items = data is List ? data : [data];

          for (final item in items) {
            try {
              final decoded = item is Message
                  ? item
                  : Message.fromJson(jsonDecode(jsonEncode(item)));

              final notifier = conversationFor(decoded.deviceId);

              notifier.value = [
                ...notifier.value,
                'الطرف الآخر: ${decoded.message}',
              ];

              String senderName = 'شخص قريب';

              for (final device in devicesNotifier.value) {
                if (device.deviceId == decoded.deviceId) {
                  senderName = displayName(device.deviceName);
                  break;
                }
              }

              unawaited(
                QareebNotifications.showMessage(
                  senderName: senderName,
                  message: decoded.message.toString(),
                ),
              );
            } catch (_) {
              // تجاهل البيانات غير المطابقة لصيغة الرسائل.
            }
          }
        },
      );

      await service.init(
        serviceType: 'qareebchat',
        deviceName: myDeviceName,
        strategy: Strategy.P2P_CLUSTER,
        callback: (isRunning) async {
          if (!isRunning) return;

          await service.stopAdvertisingPeer();
          await service.stopBrowsingForPeers();

          await Future.delayed(const Duration(milliseconds: 300));

          await service.startAdvertisingPeer(
            deviceName: myDeviceName,
          );

          await service.startBrowsingForPeers();

          if (mounted) {
            setState(() {
              started = true;
              starting = false;
              status = 'البحث شغال. افتح QAREEB على الهاتف الثاني.';
            });
          }
        },
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        starting = false;
        status = 'تعذر تشغيل الاتصال: $e';
      });
    }
  }

  Future<void> refreshSearch() async {
    final service = nearby;
    if (service == null) return;

    try {
      await service.stopBrowsingForPeers();

      await Future.delayed(const Duration(milliseconds: 300));

      await service.startBrowsingForPeers();

      if (mounted) {
        setState(() => status = 'تم تحديث البحث');
      }
    } catch (e) {
      if (mounted) {
        setState(() => status = 'تعذر تحديث البحث: $e');
      }
    }
  }

  Future<void> connect(Device device) async {
    final service = nearby;

    if (service == null) {
      if (mounted) {
        setState(() => status = 'ابدأ البحث عن القريبين أولاً');
      }
      return;
    }

    if (device.state == SessionState.connected ||
        device.state == SessionState.connecting) {
      return;
    }

    try {
      await service.invitePeer(
        deviceID: device.deviceId,
        deviceName: device.deviceName,
      );

      if (mounted) {
        setState(() {
          status =
              'أرسلنا طلب اتصال إلى ${displayName(device.deviceName)}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => status = 'تعذر تنفيذ الاتصال: $e');
      }
    }
  }

  Future<void> disconnect(Device device) async {
    final service = nearby;

    if (service == null ||
        device.state != SessionState.connected) {
      return;
    }

    try {
      await service.disconnectPeer(deviceID: device.deviceId);
    } catch (e) {
      if (mounted) {
        setState(() => status = 'تعذر قطع الاتصال: $e');
      }
    }
  }

  String stateLabel(SessionState state) {
    switch (state) {
      case SessionState.notConnected:
        return 'غير متصل';
      case SessionState.connecting:
        return 'جاري الاتصال';
      case SessionState.connected:
        return 'متصل بالقرب منك';
    }
  }

  Future<void> logout() async {
    await widget.prefs.remove('qareeb_name');
    await widget.prefs.remove('qareeb_user');

    // لا نسجل الخروج من Firebase حتى تبقى الهوية المجهولة محفوظة.
    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (_) => LoginPage(prefs: widget.prefs),
      ),
      (_) => false,
    );
  }

  void openProfile(Device device) {
    unawaited(connect(device));

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfilePage(
          device: device,
          displayName: displayName(device.deviceName),
          username: displayUser(device.deviceName),
          currentDevice: () {
            return devicesNotifier.value.firstWhere(
              (item) => item.deviceId == device.deviceId,
              orElse: () => device,
            );
          },
          onDisconnect: () => disconnect(device),
          onMessage: () => openChat(device),
        ),
      ),
    );
  }

  void openChat(Device device) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          name: displayName(device.deviceName),
          username: displayUser(device.deviceName),
          deviceId: device.deviceId,
          service: nearby,
          currentDevice: () {
            return devicesNotifier.value.firstWhere(
              (item) => item.deviceId == device.deviceId,
              orElse: () => device,
            );
          },
          messages: conversationFor(device.deviceId),
          onConnect: () => connect(device),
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
          title: const Text('QAREEB'),
          actions: [
            IconButton(
              tooltip: 'الإشعارات',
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
                Icons.notifications_active_outlined,
                color: purple,
              ),
            ),
            IconButton(
              tooltip: 'تسجيل الخروج',
              onPressed: logout,
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: palePurple,
                    child: Icon(Icons.person, color: purple),
                  ),
                  title: Text(widget.name),
                  subtitle: Text(
                    '@${widget.user}',
                    textDirection: TextDirection.ltr,
                  ),
                  trailing: const Icon(
                    Icons.account_circle_outlined,
                    color: purple,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: searchController,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'ابحث بالاسم أو اليوزر',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  Expanded(child: Text(status)),
                  IconButton(
                    onPressed: started ? refreshSearch : null,
                    icon: const Icon(Icons.refresh, color: purple),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed:
                      starting || started ? null : startNearby,
                  icon: const Icon(Icons.radar),
                  label: Text(
                    starting
                        ? 'جاري التشغيل...'
                        : 'بدء البحث عن القريبين',
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ValueListenableBuilder<List<Device>>(
                valueListenable: devicesNotifier,
                builder: (context, _, __) {
                  final visible = filteredDevices;

                  if (visible.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'ماكو حسابات قريبة مطابقة حالياً.\n'
                          'شغّل البحث على الهاتفين وتأكد من الصلاحيات.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }

                  return ListView.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final device = visible[index];

                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        child: ListTile(
                          onTap: () => openProfile(device),
                          leading: const CircleAvatar(
                            backgroundColor: palePurple,
                            child: Icon(Icons.person, color: purple),
                          ),
                          title: Text(displayName(device.deviceName)),
                          subtitle: Text(
                            '@${displayUser(device.deviceName)}  •  '
                            '${stateLabel(device.state)}',
                          ),
                          trailing: IconButton(
                            tooltip: 'فتح الملف الشخصي',
                            onPressed: () => openProfile(device),
                            icon: const Icon(
                              Icons.arrow_forward_ios,
                              color: purple,
                              size: 18,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(10),
              child: Text(
                'البحث يعرض الأجهزة القريبة المكتشفة فقط. '
                'حجز اليوزر يتم عبر Firebase.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: mutedText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// الملف الشخصي للجهاز القريب
class ProfilePage extends StatelessWidget {
  final Device device;
  final String displayName;
  final String username;
  final Device Function() currentDevice;
  final Future<void> Function() onDisconnect;
  final VoidCallback onMessage;

  const ProfilePage({
    super.key,
    required this.device,
    required this.displayName,
    required this.username,
    required this.currentDevice,
    required this.onDisconnect,
    required this.onMessage,
  });

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('الملف الشخصي')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CircleAvatar(
                  radius: 48,
                  backgroundColor: palePurple,
                  child: Icon(
                    Icons.person,
                    color: purple,
                    size: 52,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  displayName,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '@$username',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: mutedText,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<List<Device>>(
                  valueListenable: _deviceListNotifierFallback,
                  builder: (context, _, __) {
                    final state = currentDevice().state;

                    final label =
                        state == SessionState.connected
                            ? 'متصل بالقرب منك'
                            : state == SessionState.connecting
                                ? 'جاري الاتصال'
                                : 'غير متصل';

                    return Text(
                      label,
                      style: const TextStyle(color: purple),
                    );
                  },
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onMessage,
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('مراسلة'),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed:
                      currentDevice().state == SessionState.connected
                          ? () => onDisconnect()
                          : null,
                  icon: const Icon(Icons.link),
                  label: const Text('قطع الاتصال'),
                ),
                const SizedBox(height: 10),
                const Text(
                  'لا يمكن إرسال الرسائل قبل اكتمال الاتصال بين الهاتفين.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: mutedText,
                  ),
                ),
              ],
            ),
          ),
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
  final Device Function() currentDevice;
  final ValueNotifier<List<String>> messages;
  final Future<void> Function() onConnect;

  const ChatPage({
    super.key,
    required this.name,
    required this.username,
    required this.deviceId,
    required this.service,
    required this.currentDevice,
    required this.messages,
    required this.onConnect,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final messageController = TextEditingController();
  bool sending = false;

  @override
  void dispose() {
    messageController.dispose();
    super.dispose();
  }

  Future<void> sendMessage() async {
    final text = messageController.text.trim();

    if (text.isEmpty || sending) return;

    final device = widget.currentDevice();

    if (device.state != SessionState.connected) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('اتصل بالجهاز أولاً حتى ترسل رسالة'),
          ),
        );
      }
      return;
    }

    setState(() => sending = true);

    try {
      await widget.service?.sendMessage(widget.deviceId, text);

      widget.messages.value = [
        ...widget.messages.value,
        'أنت: $text',
      ];

      messageController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر إرسال الرسالة: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => sending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            children: [
              Text(
                widget.name,
                style: const TextStyle(fontSize: 18),
              ),
              Text(
                '@${widget.username}',
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            ValueListenableBuilder<List<Device>>(
              valueListenable: _deviceListNotifierFallback,
              builder: (context, _, __) {
                final state = widget.currentDevice().state;
                final connected = state == SessionState.connected;

                return Container(
                  width: double.infinity,
                  color: palePurple,
                  padding: const EdgeInsets.all(9),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        connected ? Icons.wifi : Icons.wifi_off,
                        size: 17,
                        color: purple,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          connected
                              ? 'متصل بالقرب منك'
                              : state == SessionState.connecting
                                  ? 'جاري الاتصال...'
                                  : 'غير متصل - اتصل بالجهاز لإرسال الرسائل',
                          style: const TextStyle(color: purple),
                        ),
                      ),
                      if (!connected &&
                          state != SessionState.connecting)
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
                builder: (context, messages, _) {
                  if (messages.isEmpty) {
                    return const Center(
                      child: Text('ابدأ المحادثة برسالة 👋'),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final line = messages[index];
                      final mine = line.startsWith('أنت:');

                      return Align(
                        alignment: mine
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        child: Container(
                          constraints:
                              const BoxConstraints(maxWidth: 290),
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: mine
                                ? const Color(0xFF49356F)
                                : darkSurface2,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            line
                                .replaceFirst('أنت: ', '')
                                .replaceFirst('الطرف الآخر: ', ''),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: messageController,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => sendMessage(),
                        decoration: const InputDecoration(
                          hintText: 'اكتب رسالة...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: sending ? null : sendMessage,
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
