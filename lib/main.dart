import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_nearby_connections_plus/flutter_nearby_connections_plus.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const QareebConnectionTest());
}

const purple = Color(0xFF7652C8);

class QareebConnectionTest extends StatelessWidget {
  const QareebConnectionTest({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'QAREEB Connection Test',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: purple),
        useMaterial3: true,
      ),
      home: const ConnectionPage(),
    );
  }
}

class ConnectionPage extends StatefulWidget {
  const ConnectionPage({super.key});

  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

class _ConnectionPageState extends State<ConnectionPage> {
  final nameController = TextEditingController();
  final messageController = TextEditingController();

  NearbyService? nearby;
  StreamSubscription? stateSubscription;
  StreamSubscription? dataSubscription;

  List<Device> devices = [];
  final Map<String, List<String>> receivedMessages = {};
  String status = 'اكتب اسم هذا الهاتف ثم ابدأ البحث';
  bool starting = false;
  bool started = false;

  @override
  void dispose() {
    stateSubscription?.cancel();
    dataSubscription?.cancel();
    nearby?.stopBrowsingForPeers();
    nearby?.stopAdvertisingPeer();
    nameController.dispose();
    messageController.dispose();
    super.dispose();
  }

  Future<void> startNearby() async {
    final deviceName = nameController.text.trim();
    if (deviceName.isEmpty || starting || started) return;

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
          setState(() {
            devices = List<Device>.from(list);
            status = devices.isEmpty
                ? 'يبحث عن أجهزة قريبة...'
                : 'تم العثور على ${devices.length} جهاز';
          });
        },
      );

      dataSubscription = service.dataReceivedSubscription(
        callback: (dynamic data) {
          if (!mounted) return;
          final items = data is List ? data : [data];
          for (final item in items) {
            try {
              final Message message = item is Message
                  ? item
                  : Message.fromJson(item);
              final sender = message.deviceId;
              final text = message.message;
              setState(() {
                receivedMessages.putIfAbsent(sender, () => []);
                receivedMessages[sender]!.add('وصلت رسالة: $text');
              });
            } catch (_) {
              setState(() {
                receivedMessages.putIfAbsent('unknown', () => []);
                receivedMessages['unknown']!.add('وصلت بيانات من جهاز قريب');
              });
            }
          }
        },
      );

      await service.init(
        serviceType: 'qareebchat',
        deviceName: deviceName,
        strategy: Strategy.P2P_CLUSTER,
        callback: (isRunning) async {
          if (isRunning) {
            await service.stopAdvertisingPeer();
            await service.stopBrowsingForPeers();
            await Future.delayed(const Duration(milliseconds: 300));
            await service.startAdvertisingPeer(deviceName: deviceName);
            await service.startBrowsingForPeers();
            if (mounted) {
              setState(() {
                started = true;
                starting = false;
                status = 'البحث شغال. افتح التطبيق على الهاتف الثاني.';
              });
            }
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
    await service.stopBrowsingForPeers();
    await Future.delayed(const Duration(milliseconds: 300));
    await service.startBrowsingForPeers();
    if (mounted) setState(() => status = 'تم تحديث البحث عن الأجهزة');
  }

  Future<void> connect(Device device) async {
    final service = nearby;
    if (service == null) return;
    if (device.state == SessionState.notConnected) {
      await service.invitePeer(
        deviceID: device.deviceId,
        deviceName: device.deviceName,
      );
      if (mounted) setState(() => status = 'تم إرسال طلب الاتصال إلى ${device.deviceName}');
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
      receivedMessages.putIfAbsent(device.deviceId, () => []);
      receivedMessages[device.deviceId]!.add('أرسلت: $text');
      messageController.clear();
    });
  }

  String stateLabel(SessionState state) {
    switch (state) {
      case SessionState.notConnected:
        return 'غير متصل';
      case SessionState.connecting:
        return 'جاري الاتصال';
      case SessionState.connected:
        return 'متصل';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          title: const Text('QAREEB - اختبار الاتصال'),
          centerTitle: true,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'اختبار اكتشاف وربط هاتفين',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('اكتب اسماً مختلفاً لكل هاتف، مثلاً: هاتف حسين / هاتف صديقي.'),
            const SizedBox(height: 12),
            TextField(
              controller: nameController,
              enabled: !started && !starting,
              decoration: const InputDecoration(
                labelText: 'اسم هذا الهاتف',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: starting || started ? null : startNearby,
              icon: const Icon(Icons.radar),
              label: Text(starting ? 'جاري التشغيل...' : 'ابدأ البحث والظهور'),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(status),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('الأجهزة القريبة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                IconButton(
                  onPressed: started ? refreshSearch : null,
                  icon: const Icon(Icons.refresh, color: purple),
                ),
              ],
            ),
            if (devices.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: Text('ماكو أجهزة ظاهرة حالياً')),
              ),
            ...devices.map((device) {
              final connected = device.state == SessionState.connected;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(device.deviceName, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(stateLabel(device.state)),
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed: () => connect(device),
                        child: Text(connected ? 'قطع الاتصال' : 'اتصال'),
                      ),
                      if (connected) ...[
                        TextField(
                          controller: messageController,
                          decoration: const InputDecoration(
                            labelText: 'اكتب رسالة نصية',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 6),
                        OutlinedButton.icon(
                          onPressed: () => send(device),
                          icon: const Icon(Icons.send),
                          label: const Text('إرسال'),
                        ),
                      ],
                      if (receivedMessages[device.deviceId]?.isNotEmpty ?? false)
                        ...receivedMessages[device.deviceId]!.map(
                          (m) => Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Text(m),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
            const SizedBox(height: 16),
            const Text(
              'ملاحظة: هذا إصدار اختبار للاتصال فقط، وليس واجهة QAREEB النهائية. يحتاج الهاتفان إلى تثبيت هذا الإصدار التجريبي نفسه ومنح أذونات الأجهزة القريبة والبلوتوث والموقع عند طلبها.',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}
