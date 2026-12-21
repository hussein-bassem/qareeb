import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_nearby_connections_plus/flutter_nearby_connections_plus.dart';

const purple = Color(0xFF7652C8);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(QareebTestApp(prefs: prefs));
}

class QareebTestApp extends StatelessWidget {
  final SharedPreferences prefs;
  const QareebTestApp({super.key, required this.prefs});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'QAREEB',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: purple),
      scaffoldBackgroundColor: const Color(0xFFF8F6FC),
      appBarTheme: const AppBarTheme(backgroundColor: purple, foregroundColor: Colors.white, centerTitle: true),
    ),
    home: LoginPage(prefs: prefs),
  );
}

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

  bool validUser(String value) =>
      value.length == 4 &&
      !value.startsWith('.') &&
      !value.endsWith('.') &&
      RegExp(r'^[A-Za-z0-9._،]+$').hasMatch(value);

  Future<void> login() async {
    final name = nameController.text.trim();
    final user = userController.text.trim();
    if (name.isEmpty || !validUser(user)) {
      setState(() => error = 'اكتب الاسم ويوزر من 4 رموز. النقطة لا تكون بالبداية أو النهاية.');
      return;
    }
    await widget.prefs.setString('qareeb_name', name);
    await widget.prefs.setString('qareeb_user', user);
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(
      builder: (_) => NearbyChatPage(name: name, user: user, prefs: widget.prefs),
    ));
  }

  @override
  void dispose() {
    nameController.dispose();
    userController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const CircleAvatar(radius: 43, backgroundColor: purple, child: Icon(Icons.forum, color: Colors.white, size: 42)),
            const SizedBox(height: 18),
            const Text('مرحباً بك في QAREEB', style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('سجّل اسمك ويوزرك حتى تظهر للأجهزة القريبة'),
            const SizedBox(height: 28),
            TextField(controller: nameController, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'الاسم', prefixIcon: Icon(Icons.person_outline), border: OutlineInputBorder())),
            const SizedBox(height: 14),
            TextField(controller: userController, maxLength: 4, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'اليوزر (4 رموز)', prefixIcon: Icon(Icons.alternate_email), border: OutlineInputBorder())),
            if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center)),
            SizedBox(width: double.infinity, child: FilledButton(onPressed: login, child: const Text('دخول وبدء البحث'))),
            const SizedBox(height: 12),
            const Text('هذا تسجيل محلي للاختبار فقط. حجز اليوزر عالمياً ومنع تكراره يحتاج خادماً واتصال إنترنت.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
          ]),
        ),
      ),
    ),
  );
}

class NearbyChatPage extends StatefulWidget {
  final String name, user;
  final SharedPreferences prefs;
  const NearbyChatPage({super.key, required this.name, required this.user, required this.prefs});
  @override
  State<NearbyChatPage> createState() => _NearbyChatPageState();
}

class _NearbyChatPageState extends State<NearbyChatPage> {
  final searchController = TextEditingController();
  final messageController = TextEditingController();
  NearbyService? nearby;
  StreamSubscription? stateSubscription;
  StreamSubscription? dataSubscription;
  List<Device> devices = [];
  final Map<String, List<String>> chatLines = {};
  String status = 'اضغط بدء البحث حتى تظهر الأجهزة القريبة';
  bool starting = false, started = false;

  List<Device> get filteredDevices {
    final q = searchController.text.trim().toLowerCase();
    final others = devices.where((d) => d.deviceName != '${widget.name} (@${widget.user})').toList();
    if (q.isEmpty) return others;
    return others.where((d) => d.deviceName.toLowerCase().contains(q)).toList();
  }

  @override
  void dispose() {
    stateSubscription?.cancel();
    dataSubscription?.cancel();
    nearby?.stopBrowsingForPeers();
    nearby?.stopAdvertisingPeer();
    searchController.dispose();
    messageController.dispose();
    super.dispose();
  }

  Future<void> startNearby() async {
    if (starting || started) return;
    setState(() { starting = true; status = 'جاري تشغيل الاتصال القريب...'; });
    try {
      final service = NearbyService();
      nearby = service;
      stateSubscription = service.stateChangedSubscription(callback: (List<Device> list) {
        if (!mounted) return;
        setState(() {
          devices = List<Device>.from(list);
          status = devices.isEmpty ? 'يبحث عن أجهزة قريبة...' : 'تم العثور على ${devices.length} جهاز';
        });
      });
      dataSubscription = service.dataReceivedSubscription(callback: (dynamic data) {
        if (!mounted) return;
        final items = data is List ? data : [data];
        for (final item in items) {
          try {
            final Message message = item is Message ? item : Message.fromJson(item);
            setState(() {
              chatLines.putIfAbsent(message.deviceId, () => []);
              chatLines[message.deviceId]!.add('وصلت: ${message.message}');
            });
          } catch (_) {
            setState(() {
              chatLines.putIfAbsent('unknown', () => []);
              chatLines['unknown']!.add('وصلتنا بيانات من جهاز قريب');
            });
          }
        }
      });
      await service.init(
        serviceType: 'qareebchat',
        deviceName: '${widget.name} (@${widget.user})',
        strategy: Strategy.P2P_CLUSTER,
        callback: (isRunning) async {
          if (!isRunning) return;
          await service.stopAdvertisingPeer();
          await service.stopBrowsingForPeers();
          await Future.delayed(const Duration(milliseconds: 300));
          await service.startAdvertisingPeer(deviceName: '${widget.name} (@${widget.user})');
          await service.startBrowsingForPeers();
          if (mounted) setState(() { started = true; starting = false; status = 'البحث شغال. افتح QAREEB على الهاتف الثاني.'; });
        },
      );
    } catch (e) {
      if (mounted) setState(() { starting = false; status = 'تعذر تشغيل الاتصال: $e'; });
    }
  }

  Future<void> refreshSearch() async {
    final service = nearby;
    if (service == null) return;
    await service.stopBrowsingForPeers();
    await Future.delayed(const Duration(milliseconds: 300));
    await service.startBrowsingForPeers();
    if (mounted) setState(() => status = 'تم تحديث البحث');
  }

  Future<void> connect(Device device) async {
    final service = nearby;
    if (service == null) return;
    if (device.state == SessionState.notConnected) {
      await service.invitePeer(deviceID: device.deviceId, deviceName: device.deviceName);
      if (mounted) setState(() => status = 'أرسلنا طلب اتصال إلى ${device.deviceName}');
    } else if (device.state == SessionState.connected) {
      await service.disconnectPeer(deviceID: device.deviceId);
    }
  }

  Future<void> send(Device device) async {
    final text = messageController.text.trim();
    if (text.isEmpty || device.state != SessionState.connected) return;
    await nearby?.sendMessage(device.deviceId, text);
    if (!mounted) return;
    setState(() {
      chatLines.putIfAbsent(device.deviceId, () => []);
      chatLines[device.deviceId]!.add('أنت: $text');
      messageController.clear();
    });
  }

  String stateLabel(SessionState state) {
    switch (state) {
      case SessionState.notConnected: return 'غير متصل';
      case SessionState.connecting: return 'جاري الاتصال';
      case SessionState.connected: return 'متصل';
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = filteredDevices;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('QAREEB'), actions: [
          IconButton(tooltip: 'تسجيل الخروج', onPressed: () async {
            await widget.prefs.remove('qareeb_name');
            await widget.prefs.remove('qareeb_user');
            if (!mounted) return;
            Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => LoginPage(prefs: widget.prefs)), (_) => false);
          }, icon: const Icon(Icons.logout)),
        ]),
        body: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 8), child: Card(child: ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFE9DFFF), child: Icon(Icons.person, color: purple)),
            title: Text(widget.name),
            subtitle: Text('@${widget.user}', textDirection: TextDirection.ltr),
            trailing: const Icon(Icons.verified_user_outlined, color: purple),
          ))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: TextField(
            controller: searchController,
            onChanged: (_) => setState(() {}),
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(hintText: 'ابحث باليوزر أو اسم الحساب', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
          )),
          Padding(padding: const EdgeInsets.all(12), child: Row(children: [
            Expanded(child: Text(status)),
            IconButton(onPressed: started ? refreshSearch : null, icon: const Icon(Icons.refresh, color: purple)),
          ])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: starting || started ? null : startNearby,
            icon: const Icon(Icons.radar),
            label: Text(starting ? 'جاري التشغيل...' : 'بدء البحث عن القريبين'),
          ))),
          const SizedBox(height: 8),
          Expanded(child: visible.isEmpty
            ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('ماكو حسابات قريبة ظاهرة حالياً.\nشغّل البحث على الهاتفين وتأكد من الصلاحيات.', textAlign: TextAlign.center)))
            : ListView.builder(itemCount: visible.length, itemBuilder: (_, index) {
                final device = visible[index];
                final connected = device.state == SessionState.connected;
                final lines = chatLines[device.deviceId] ?? [];
                return Card(margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5), child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ListTile(contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(backgroundColor: Color(0xFFE9DFFF), child: Icon(Icons.person, color: purple)),
                      title: Text(device.deviceName),
                      subtitle: Text(stateLabel(device.state)),
                      trailing: FilledButton(onPressed: () => connect(device), child: Text(connected ? 'قطع الاتصال' : 'اتصال')),
                    ),
                    if (connected) ...[
                      const Divider(),
                      ...lines.map((line) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(line))),
                      Row(children: [
                        Expanded(child: TextField(controller: messageController, decoration: const InputDecoration(hintText: 'اكتب رسالة...', border: OutlineInputBorder()))),
                        IconButton(onPressed: () => send(device), icon: const Icon(Icons.send, color: purple)),
                      ]),
                    ],
                  ]),
                ));
              })),
          const Padding(padding: EdgeInsets.all(10), child: Text('نسخة اختبار: اليوزر محفوظ على هذا الهاتف فقط. البحث يتم بين الأجهزة القريبة المكتشفة.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Colors.black54))),
        ]),
      ),
    );
  }
}
