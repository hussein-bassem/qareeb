import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_nearby_connections_plus/flutter_nearby_connections_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color ink = Color(0xFF100D1C);
const Color panel = Color(0xFF1D1830);
const Color violet = Color(0xFF8B5CF6);
const Color rose = Color(0xFFFF4D79);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const QareebApp());
}

class QareebApp extends StatelessWidget {
  const QareebApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'قريب | QAREEB',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: ink,
        colorScheme: ColorScheme.fromSeed(
          seedColor: violet,
          brightness: Brightness.dark,
          surface: panel,
        ),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: const QareebHome(),
    );
  }
}

class ChatMessage {
  ChatMessage(this.text, this.isMine, this.time);
  final String text;
  final bool isMine;
  final DateTime time;
}

class QareebHome extends StatefulWidget {
  const QareebHome({super.key});

  @override
  State<QareebHome> createState() => _QareebHomeState();
}

class _QareebHomeState extends State<QareebHome> {
  final TextEditingController _nameController = TextEditingController();
  NearbyService? _nearby;
  StreamSubscription? _deviceSub;
  StreamSubscription? _dataSub;
  final List<Device> _devices = [];
  final List<ChatMessage> _messages = [];
  final ValueNotifier<int> _messageVersion = ValueNotifier<int>(0);
  Device? _activeDevice;
  String _displayName = '';
  String _status = 'جاهز للاتصال بالأجهزة القريبة';
  bool _starting = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _loadName();
  }

  Future<void> _loadName() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('display_name') ?? '';
    if (!mounted) return;
    setState(() {
      _displayName = saved;
      _nameController.text = saved;
    });
  }

  Future<void> _saveNameAndStart() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _show('اكتب الاسم أولاً');
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('display_name', name);
    if (!mounted) return;
    setState(() => _displayName = name);
    await _startNearby();
  }

  Future<void> _startNearby() async {
    if (_starting || _running) return;
    setState(() {
      _starting = true;
      _status = 'جارٍ تشغيل الاتصال القريب...';
    });

    try {
      final service = NearbyService();
      _nearby = service;

      await service.init(
        serviceType: 'qareeb',
        deviceName: _displayName,
        strategy: Strategy.P2P_POINT_TO_POINT,
        callback: (isRunning) async {
          if (!mounted) return;
          if (isRunning) {
            await service.stopBrowsingForPeers();
            await service.stopAdvertisingPeer();
            await Future.delayed(const Duration(milliseconds: 250));
            await service.startAdvertisingPeer();
            await service.startBrowsingForPeers();
            if (mounted) {
              setState(() {
                _running = true;
                _starting = false;
                _status = 'تبحث عن أجهزة قريبة';
              });
            }
          } else {
            setState(() {
              _running = false;
              _starting = false;
              _status = 'الاتصال غير متاح حالياً';
            });
          }
        },
      );

      _deviceSub = service.stateChangedSubscription(callback: (list) {
        if (!mounted) return;
        setState(() {
          _devices
            ..clear()
            ..addAll(list);
        });
      });

      _dataSub = service.dataReceivedSubscription(callback: (data) {
        if (!mounted) return;
        final text = data.toString();
        setState(() {
          _messages.add(ChatMessage(text, false, DateTime.now()));
          _messageVersion.value++;
        });
        if (_activeDevice == null && _devices.isNotEmpty) {
          _show('وصلتك رسالة من جهاز متصل');
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _starting = false;
        _running = false;
        _status = 'تعذر بدء الاتصال. تحقق من الأذونات والبلوتوث.';
      });
      _show('تعذر تشغيل الاتصال: $e');
    }
  }

  Future<void> _connect(Device device) async {
    if (device.state == SessionState.notConnected) {
      await _nearby?.invitePeer(
        deviceID: device.deviceId,
        deviceName: device.deviceName,
      );
      setState(() => _status = 'طلب الاتصال بـ ${device.deviceName}');
    } else if (device.state == SessionState.connected) {
      setState(() => _activeDevice = device);
      _openChat(device);
    }
  }

  void _openChat(Device device) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QareebChat(
          device: device,
          messages: _messages,
          messageVersion: _messageVersion,
          onSend: (text) async {
            await _nearby?.sendMessage(device.deviceId, text);
            if (mounted) {
              setState(() {
                _messages.add(ChatMessage(text, true, DateTime.now()));
                _messageVersion.value++;
              });
            }
          },
        ),
      ),
    );
  }

  String _stateLabel(SessionState state) {
    switch (state) {
      case SessionState.connected:
        return 'متصل';
      case SessionState.connecting:
        return 'جارٍ الاتصال';
      case SessionState.notConnected:
        return 'متاح';
    }
  }

  void _show(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text, textDirection: TextDirection.rtl)),
    );
  }

  @override
  void dispose() {
    _deviceSub?.cancel();
    _dataSub?.cancel();
    _nearby?.stopBrowsingForPeers();
    _nearby?.stopAdvertisingPeer();
    _nameController.dispose();
    _messageVersion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: ink,
          title: const Row(
            children: [
              Icon(Icons.forum_rounded, color: violet),
              SizedBox(width: 10),
              Text('قريب', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(width: 7),
              Text('QAREEB', style: TextStyle(fontSize: 12, color: Colors.white54)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'معلومات',
              onPressed: () => showAboutDialog(
                context: context,
                applicationName: 'قريب QAREEB',
                applicationVersion: '0.1.0',
                children: const [
                  Text('نسخة تجريبية للمراسلة المباشرة بين الأجهزة القريبة.'),
                  Text('لا تستخدم خوادم إنترنت لإرسال الرسائل.'),
                ],
              ),
              icon: const Icon(Icons.info_outline),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF38245E), Color(0xFF211832), Color(0xFF32172F)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.wifi_tethering_rounded, size: 34, color: Colors.white),
                    const SizedBox(height: 14),
                    const Text('تواصل بلا إنترنت', style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 7),
                    Text(_status, style: const TextStyle(color: Colors.white70)),
                    const SizedBox(height: 18),
                    if (_displayName.isEmpty || !_running)
                      FilledButton.icon(
                        onPressed: _starting ? null : () {
                          if (_displayName.isEmpty) {
                            _showNameDialog();
                          } else {
                            _startNearby();
                          }
                        },
                        icon: _starting
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.radar_rounded),
                        label: Text(_starting ? 'جارٍ التشغيل...' : (_displayName.isEmpty ? 'اختيار اسمي والبدء' : 'بدء البحث عن أجهزة')),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF291B43),
                        ),
                      )
                    else
                      const Row(
                        children: [
                          Icon(Icons.circle, color: Color(0xFF5CE0A0), size: 11),
                          SizedBox(width: 8),
                          Text('البحث يعمل', style: TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('الأجهزة القريبة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                  Text('${_devices.length} جهاز', style: const TextStyle(color: Colors.white54)),
                ],
              ),
              const SizedBox(height: 12),
              if (!_running && _devices.isEmpty)
                _emptyState()
              else if (_devices.isEmpty)
                _emptyState(message: 'ما لقينا أجهزة حالياً. خلي التطبيق مفتوحاً على الجهازين.'),
              ..._devices.map((device) => _deviceTile(device)),
              const SizedBox(height: 24),
              const Text('ملاحظات النسخة التجريبية', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text(
                '• فعّل Bluetooth وWi-Fi على الجهازين.\n'
                '• افتح تطبيق قريب على الجهازين واسمح بالأذونات.\n'
                '• اختبر الاتصال على هاتفين حقيقيين؛ المحاكي غير مناسب لهذا الاختبار.\n'
                '• هذه نسخة أولية، وقد تختلف النتائج حسب إصدار النظام والجهاز.',
                style: TextStyle(color: Colors.white60, height: 1.7),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState({String message = 'ابدأ البحث حتى تظهر الأجهزة القريبة هنا.'}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          const Icon(Icons.devices_other_rounded, size: 38, color: violet),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
        ],
      ),
    );
  }

  Widget _deviceTile(Device device) {
    final connected = device.state == SessionState.connected;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: violet.withOpacity(.18),
          child: const Icon(Icons.person_rounded, color: violet),
        ),
        title: Text(device.deviceName, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(_stateLabel(device.state), style: TextStyle(color: connected ? Colors.greenAccent : Colors.white54)),
        trailing: FilledButton(
          onPressed: device.state == SessionState.connecting ? null : () => _connect(device),
          style: FilledButton.styleFrom(
            backgroundColor: connected ? const Color(0xFF2B7658) : violet,
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          child: Text(connected ? 'مراسلة' : device.state == SessionState.connecting ? 'انتظر' : 'اتصال'),
        ),
      ),
    );
  }

  Future<void> _showNameDialog() async {
    await showDialog<void>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: panel,
          title: const Text('شنو الاسم اللي يظهر للآخرين؟'),
          content: TextField(
            controller: _nameController,
            autofocus: true,
            maxLength: 24,
            decoration: const InputDecoration(hintText: 'مثلاً: حسين', border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                _saveNameAndStart();
              },
              child: const Text('حفظ وبدء'),
            ),
          ],
        ),
      ),
    );
  }
}

class QareebChat extends StatefulWidget {
  const QareebChat({
    super.key,
    required this.device,
    required this.messages,
    required this.messageVersion,
    required this.onSend,
  });

  final Device device;
  final List<ChatMessage> messages;
  final ValueNotifier<int> messageVersion;
  final Future<void> Function(String) onSend;

  @override
  State<QareebChat> createState() => _QareebChatState();
}

class _QareebChatState extends State<QareebChat> {
  final TextEditingController _controller = TextEditingController();

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    await widget.onSend(text);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
              Text(widget.device.deviceName, style: const TextStyle(fontSize: 17)),
              const Text('اتصال مباشر', style: TextStyle(fontSize: 11, color: Colors.greenAccent)),
            ],
          ),
          backgroundColor: ink,
        ),
        body: Column(
          children: [
            Expanded(
              child: AnimatedBuilder(
                animation: widget.messageVersion,
                builder: (context, _) => ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: widget.messages.length,
                  itemBuilder: (context, index) {
                    final message = widget.messages[index];
                    return Align(
                      alignment: message.isMine ? Alignment.centerLeft : Alignment.centerRight,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 290),
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        decoration: BoxDecoration(
                          color: message.isMine ? violet : panel,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(message.text, style: const TextStyle(fontSize: 15)),
                      ),
                    );
                  },
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textDirection: TextDirection.rtl,
                        minLines: 1,
                        maxLines: 4,
                        decoration: InputDecoration(
                          hintText: 'اكتب رسالة...',
                          filled: true,
                          fillColor: panel,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        ),
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _send,
                      icon: const Icon(Icons.send_rounded),
                      style: IconButton.styleFrom(backgroundColor: violet),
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
