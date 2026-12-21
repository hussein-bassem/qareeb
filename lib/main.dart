import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(QareebApp(prefs: prefs));
}

const purple = Color(0xFF7652C8);

class QareebApp extends StatelessWidget {
  final SharedPreferences prefs;
  const QareebApp({super.key, required this.prefs});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'QAREEB',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: purple),
        scaffoldBackgroundColor: const Color(0xFFF8F6FC),
        appBarTheme: const AppBarTheme(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          centerTitle: true,
        ),
        floatingActionButtonTheme:
            const FloatingActionButtonThemeData(backgroundColor: purple),
      ),
      home: HomePage(prefs: prefs),
    );
  }
}

class ChatMessage {
  String text;
  final bool mine;
  bool edited;
  bool pinned;
  ChatMessage(this.text, {this.mine = true, this.edited = false, this.pinned = false});
}

class HomePage extends StatefulWidget {
  final SharedPreferences prefs;
  const HomePage({super.key, required this.prefs});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  String myName = '';
  String myUser = '';
  final List<Map<String, String>> people = [
    {'name': 'مستخدم تجريبي', 'user': 'ab_1', 'status': 'متصل بالقرب منك'},
    {'name': 'صديق قريب', 'user': 'q.22', 'status': 'آخر ظهور قبل قليل'},
  ];
  final Set<String> favorites = {};
  final Set<String> archived = {};
  final Set<String> muted = {};
  final Map<String, List<ChatMessage>> chats = {};
  final Set<String> blocked = {};

  @override
  void initState() {
    super.initState();
    myName = widget.prefs.getString('name') ?? '';
    myUser = widget.prefs.getString('user') ?? '';
  }

  Future<void> saveProfile(String name, String user) async {
    await widget.prefs.setString('name', name);
    await widget.prefs.setString('user', user);
    setState(() {
      myName = name;
      myUser = user;
    });
  }

  void info(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    if (myName.isEmpty || myUser.isEmpty) {
      return RegisterPage(onSave: saveProfile);
    }
    final pages = [
      NearbyPage(
        people: people,
        favorites: favorites,
        onOpen: openChat,
        onFavorite: (u) => setState(() {
          favorites.contains(u) ? favorites.remove(u) : favorites.add(u);
        }),
        onRefresh: () => info('هذه قائمة تجريبية حالياً؛ اكتشاف الأجهزة سيُربط بالمرحلة التالية.'),
      ),
      ConversationsPage(
        people: people,
        chats: chats,
        archived: archived,
        onOpen: openChat,
        onArchive: (u) => setState(() => archived.add(u)),
      ),
      FavoritesPage(
        people: people.where((p) => favorites.contains(p['user'])).toList(),
        onOpen: openChat,
      ),
      SettingsPage(
        name: myName,
        user: myUser,
        onProfile: editProfile,
        onInfo: info,
      ),
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('QAREEB', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          actions: [
            IconButton(
              tooltip: 'تحديث القريبين',
              onPressed: () => info('البحث القريب الحقيقي قيد الربط.'),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: pages[tab],
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (v) => setState(() => tab = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.radar), label: 'القريبون'),
            NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'المحادثات'),
            NavigationDestination(icon: Icon(Icons.star_border), label: 'المفضلة'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'الإعدادات'),
          ],
        ),
      ),
    );
  }

  void openChat(Map<String, String> person) {
    final user = person['user']!;
    chats.putIfAbsent(user, () => [
      ChatMessage('أهلاً بك في QAREEB 👋', mine: false),
    ]);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          name: person['name']!,
          user: user,
          messages: chats[user]!,
          muted: muted.contains(user),
          onMute: (v) => setState(() => v ? muted.add(user) : muted.remove(user)),
          onBlock: () {
            setState(() => blocked.add(user));
            Navigator.pop(context);
            info('تم حظر هذا الحساب على هذا الجهاز.');
          },
          onChanged: () => setState(() {}),
        ),
      ),
    ).then((_) => setState(() {}));
  }

  Future<void> editProfile() async {
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => ProfileDialog(name: myName, user: myUser),
    );
    if (result != null) await saveProfile(result['name']!, result['user']!);
  }
}

class RegisterPage extends StatefulWidget {
  final Future<void> Function(String, String) onSave;
  const RegisterPage({super.key, required this.onSave});
  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final name = TextEditingController();
  final user = TextEditingController();
  String error = '';
  bool loading = false;

  bool validUser(String value) {
    if (value.length != 4 || value.startsWith('.') || value.endsWith('.')) return false;
    return RegExp(r'^[A-Za-z0-9._،]+$').hasMatch(value);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(26),
            child: Column(
              children: [
                const CircleAvatar(radius: 42, backgroundColor: purple, child: Icon(Icons.forum, color: Colors.white, size: 42)),
                const SizedBox(height: 18),
                const Text('مرحباً بك في QAREEB', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text('تواصل مع الأشخاص القريبين منك'),
                const SizedBox(height: 28),
                TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم', prefixIcon: Icon(Icons.person), border: OutlineInputBorder())),
                const SizedBox(height: 14),
                TextField(controller: user, maxLength: 4, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'اليوزر (4 رموز)', prefixIcon: Icon(Icons.alternate_email), border: OutlineInputBorder())),
                if (error.isNotEmpty) Text(error, style: const TextStyle(color: Colors.red)),
                const SizedBox(height: 12),
                SizedBox(width: double.infinity, child: FilledButton(
                  onPressed: loading ? null : () async {
                    final n = name.text.trim();
                    final u = user.text.trim();
                    if (n.isEmpty || !validUser(u)) {
                      setState(() => error = 'اكتب الاسم ويوزر من 4 رموز. النقطة لا تكون بالبداية أو النهاية.');
                      return;
                    }
                    setState(() => loading = true);
                    await widget.onSave(n, u);
                  },
                  child: const Text('إنشاء الحساب'),
                )),
                const SizedBox(height: 12),
                const Text('ملاحظة: حجز اليوزر عالمياً ومنع التكرار يحتاج اتصالاً بخادم عند التسجيل.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class NearbyPage extends StatelessWidget {
  final List<Map<String, String>> people;
  final Set<String> favorites;
  final void Function(Map<String, String>) onOpen;
  final void Function(String) onFavorite;
  final VoidCallback onRefresh;
  const NearbyPage({super.key, required this.people, required this.favorites, required this.onOpen, required this.onFavorite, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const Expanded(child: Text('الحسابات القريبة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
          OutlinedButton.icon(onPressed: onRefresh, icon: const Icon(Icons.refresh), label: const Text('بحث')),
        ]),
      ),
      Expanded(child: ListView.builder(
        itemCount: people.length,
        itemBuilder: (_, i) {
          final p = people[i];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: ListTile(
              leading: const CircleAvatar(backgroundColor: Color(0xFFE9DFFF), child: Icon(Icons.person, color: purple)),
              title: Text('${p['name']}  •  @${p['user']}'),
              subtitle: Text(p['status']!),
              onTap: () => onOpen(p),
              trailing: IconButton(
                onPressed: () => onFavorite(p['user']!),
                icon: Icon(favorites.contains(p['user']) ? Icons.star : Icons.star_border, color: purple),
              ),
            ),
          );
        },
      )),
    ]);
  }
}

class ConversationsPage extends StatelessWidget {
  final List<Map<String, String>> people;
  final Map<String, List<ChatMessage>> chats;
  final Set<String> archived;
  final void Function(Map<String, String>) onOpen;
  final void Function(String) onArchive;
  const ConversationsPage({super.key, required this.people, required this.chats, required this.archived, required this.onOpen, required this.onArchive});

  @override
  Widget build(BuildContext context) {
    final active = people.where((p) => chats.containsKey(p['user']) && !archived.contains(p['user'])).toList();
    return ListView(children: [
      const Padding(padding: EdgeInsets.all(16), child: Text('المحادثات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
      if (active.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(35), child: Text('ما عندك محادثات حالياً'))),
      ...active.map((p) => ListTile(
        leading: const CircleAvatar(child: Icon(Icons.person)),
        title: Text(p['name']!),
        subtitle: Text(chats[p['user']]!.last.text),
        onTap: () => onOpen(p),
        trailing: IconButton(icon: const Icon(Icons.archive_outlined), onPressed: () => onArchive(p['user']!)),
      )),
      if (archived.isNotEmpty) const Divider(),
      if (archived.isNotEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('المحادثات المؤرشفة')),
      ...people.where((p) => archived.contains(p['user'])).map((p) => ListTile(
        title: Text(p['name']!),
        subtitle: Text('@${p['user']}'),
        onTap: () => onOpen(p),
      )),
    ]);
  }
}

class FavoritesPage extends StatelessWidget {
  final List<Map<String, String>> people;
  final void Function(Map<String, String>) onOpen;
  const FavoritesPage({super.key, required this.people, required this.onOpen});
  @override
  Widget build(BuildContext context) => people.isEmpty
      ? const Center(child: Text('ما أضفت أشخاص للمفضلة بعد'))
      : ListView(children: people.map((p) => ListTile(
          leading: const Icon(Icons.star, color: purple),
          title: Text(p['name']!),
          subtitle: Text('@${p['user']}'),
          onTap: () => onOpen(p),
        )).toList());
}

class SettingsPage extends StatelessWidget {
  final String name;
  final String user;
  final VoidCallback onProfile;
  final void Function(String) onInfo;
  const SettingsPage({super.key, required this.name, required this.user, required this.onProfile, required this.onInfo});
  @override
  Widget build(BuildContext context) => ListView(children: [
    const SizedBox(height: 24),
    const CircleAvatar(radius: 38, backgroundColor: Color(0xFFE9DFFF), child: Icon(Icons.person, size: 42, color: purple)),
    const SizedBox(height: 10),
    Center(child: Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
    Center(child: Text('@$user', textDirection: TextDirection.ltr)),
    const SizedBox(height: 20),
    ListTile(leading: const Icon(Icons.edit), title: const Text('تعديل الاسم واليوزر'), onTap: onProfile),
    const Divider(),
    ListTile(leading: const Icon(Icons.notifications), title: const Text('الإشعارات والاهتزاز'), onTap: () => onInfo('إعدادات الإشعارات ستُضاف عند ربط خدمة الإشعارات.')),
    ListTile(leading: const Icon(Icons.visibility), title: const Text('آخر ظهور والخصوصية'), onTap: () => onInfo('خيارات الخصوصية قيد التطوير.')),
    ListTile(leading: const Icon(Icons.text_fields), title: const Text('حجم الخط'), onTap: () => onInfo('تغيير حجم الخط سيُضاف لاحقاً.')),
    ListTile(leading: const Icon(Icons.backup), title: const Text('النسخ الاحتياطي'), onTap: () => onInfo('النسخ الاحتياطي يحتاج إعداد تخزين آمن.')),
    ListTile(leading: const Icon(Icons.info_outline), title: const Text('حول QAREEB'), subtitle: const Text('نسخة تجريبية 0.1.0')),
  ]);
}

class ProfileDialog extends StatefulWidget {
  final String name, user;
  const ProfileDialog({super.key, required this.name, required this.user});
  @override
  State<ProfileDialog> createState() => _ProfileDialogState();
}
class _ProfileDialogState extends State<ProfileDialog> {
  late final n = TextEditingController(text: widget.name);
  late final u = TextEditingController(text: widget.user);
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: AlertDialog(
      title: const Text('تعديل الحساب'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: n, decoration: const InputDecoration(labelText: 'الاسم')),
        TextField(controller: u, maxLength: 4, textDirection: TextDirection.ltr, decoration: const InputDecoration(labelText: 'اليوزر')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: () {
          final value = u.text.trim();
          if (n.text.trim().isEmpty || value.length != 4 || value.startsWith('.') || value.endsWith('.') || !RegExp(r'^[A-Za-z0-9._،]+$').hasMatch(value)) return;
          Navigator.pop(context, {'name': n.text.trim(), 'user': value});
        }, child: const Text('حفظ')),
      ],
    ),
  );
}

class ChatPage extends StatefulWidget {
  final String name, user;
  final List<ChatMessage> messages;
  final bool muted;
  final void Function(bool) onMute;
  final VoidCallback onBlock, onChanged;
  const ChatPage({super.key, required this.name, required this.user, required this.messages, required this.muted, required this.onMute, required this.onBlock, required this.onChanged});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  ChatMessage? replyTo;
  int? editing;
  bool muted = false;

  @override
  void initState() { super.initState(); muted = widget.muted; }

  void send() {
    final value = input.text.trim();
    if (value.isEmpty) return;
    setState(() {
      if (editing != null) {
        widget.messages[editing!].text = value;
        widget.messages[editing!].edited = true;
        editing = null;
      } else {
        widget.messages.add(ChatMessage(value));
      }
      input.clear();
      replyTo = null;
    });
    widget.onChanged();
  }

  void actions(int index) {
    final msg = widget.messages[index];
    showModalBottomSheet(context: context, builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(child: Wrap(children: [
        ListTile(leading: const Icon(Icons.reply), title: const Text('رد على الرسالة'), onTap: () { Navigator.pop(context); setState(() => replyTo = msg); }),
        if (msg.mine) ListTile(leading: const Icon(Icons.edit), title: const Text('تعديل الرسالة'), onTap: () {
          Navigator.pop(context);
          if (DateTime.now().difference(DateTime.now()).inMinutes <= 10) {
            setState(() { editing = index; input.text = msg.text; });
          }
        }),
        ListTile(leading: const Icon(Icons.push_pin_outlined), title: Text(msg.pinned ? 'إلغاء التثبيت' : 'تثبيت الرسالة'), onTap: () { Navigator.pop(context); setState(() => msg.pinned = !msg.pinned); }),
        ListTile(leading: const Icon(Icons.delete_outline), title: const Text('حذف لديّ'), onTap: () { Navigator.pop(context); setState(() => widget.messages.removeAt(index)); }),
        ListTile(leading: const Icon(Icons.close), title: const Text('إلغاء'), onTap: () => Navigator.pop(context)),
      ])),
    ));
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      appBar: AppBar(
        title: Column(children: [Text(widget.name), Text('@${widget.user}', style: const TextStyle(fontSize: 12))]),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'mute') { setState(() => muted = !muted); widget.onMute(muted); }
              if (v == 'block') widget.onBlock();
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'mute', child: Text(muted ? 'إلغاء كتم الإشعارات' : 'كتم الإشعارات')),
              const PopupMenuItem(value: 'block', child: Text('حظر الحساب')),
            ],
          ),
        ],
      ),
      body: Column(children: [
        Expanded(child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: widget.messages.length,
          itemBuilder: (_, i) {
            final m = widget.messages[i];
            return GestureDetector(
              onLongPress: () => actions(i),
              child: Align(
                alignment: m.mine ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  padding: const EdgeInsets.all(12),
                  constraints: const BoxConstraints(maxWidth: 290),
                  decoration: BoxDecoration(color: m.mine ? const Color(0xFFE7DDF8) : Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (m.pinned) const Text('📌 مثبتة', style: TextStyle(fontSize: 11, color: purple)),
                    Text(m.text),
                    if (m.edited) const Text('تم التعديل', style: TextStyle(fontSize: 10, color: Colors.black54)),
                    if (m.mine) const Align(alignment: Alignment.bottomLeft, child: Text('✓', style: TextStyle(fontSize: 11, color: purple))),
                  ]),
                ),
              ),
            );
          },
        )),
        if (replyTo != null || editing != null)
          Container(
            color: const Color(0xFFEDE6F8),
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(child: Text(editing != null ? 'تعديل الرسالة' : 'رد على: ${replyTo!.text}', maxLines: 1, overflow: TextOverflow.ellipsis)),
              IconButton(onPressed: () => setState(() { replyTo = null; editing = null; input.clear(); }), icon: const Icon(Icons.close)),
            ]),
          ),
        SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 8, 8),
          child: Row(children: [
            IconButton(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('إرفاق الصور والصوت والموقع سيُفعّل بعد إضافة خدمات الوسائط.'))), icon: const Icon(Icons.add_circle_outline, color: purple)),
            Expanded(child: TextField(controller: input, minLines: 1, maxLines: 4, decoration: const InputDecoration(hintText: 'اكتب رسالة...', filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(24)), borderSide: BorderSide.none)))),
            IconButton(onPressed: send, icon: const Icon(Icons.send, color: purple)),
          ]),
        )),
      ]),
    ),
  );
}
