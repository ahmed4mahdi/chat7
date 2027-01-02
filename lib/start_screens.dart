part of 'main.dart';

// ---------- الشاشة 0: التشغيل (يقرر وين تروح) ----------

class Boot extends StatefulWidget {
  const Boot({super.key});

  @override
  State<Boot> createState() => _BootState();
}

class _BootState extends State<Boot> {
  String? _err;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _go(Widget w) => Navigator.of(context)
      .pushReplacement(MaterialPageRoute(builder: (_) => w));

  Future<void> _start() async {
    if (!_configured) return;
    try {
      final user = _db.auth.currentUser;
      if (_db.auth.currentSession == null || user == null) {
        final seen = await _onboardSeen();
        if (!mounted) return;
        _go(seen ? const WelcomeScreen() : const OnboardingScreen());
        return;
      }
      final uid = user.id;
      final hasEmail = (user.email ?? '').isNotEmpty;
      final p = await _db
          .from('profiles')
          .select('username,gender')
          .eq('id', uid)
          .maybeSingle();
      if (!mounted) return;
      if (p == null) {
        if (!hasEmail) {
          // حساب مجهول قديم بلا بيانات: نبدأ من جديد
          await _db.auth.signOut();
          if (!mounted) return;
          _go(const WelcomeScreen());
          return;
        }
        // حساب بإيميل لكن الملف الشخصي ما انحفظ: نكمله
        final name = user.email!.split('@').first;
        _go(GenderScreen(onPicked: (g) async {
          await _db
              .from('profiles')
              .insert({'id': uid, 'username': name, 'gender': g});
          return const Boot();
        }));
        return;
      }
      final me = p['username'] as String;
      if (!hasEmail) {
        // حساب قديم بدون كلمة سر: نطلب كلمة سر مرة وحدة
        _go(UpgradeScreen(username: me));
        return;
      }
      if (p['gender'] == null) {
        _go(GenderScreen(onPicked: (g) async {
          await _db.from('profiles').update({'gender': g}).eq('id', uid);
          return const Boot();
        }));
        return;
      }
      // الاسم إجباري وتاريخ الميلاد مطلوب (للبحث عن شريك 18+)
      final extra = await _profileExtra(uid);
      if (!mounted) return;
      if (extra != null && (extra.name == null || extra.birth == null)) {
        _go(ProfileSetupScreen(
          name: extra.name,
          birthDate: extra.birth,
          gender: p['gender'] as String?,
        ));
        return;
      }
      final chat = await _loadChat();
      if (!mounted) return;
      // المحادثة تبقى تحت (تستقبل المكالمات) والرئيسية فوقها
      final nav = Navigator.of(context);
      _go(_BackHome(
        chat: chat,
        child: chat == null ? PairScreen(me: me) : ChatScreen(chat: chat),
      ));
      _openShell(nav, chat);
    } catch (e) {
      if (!mounted) return;
      String msg;
      final low = (e is AuthException
              ? e.message
              : e is PostgrestException
                  ? e.message
                  : '')
          .toLowerCase();
      if (low.contains('api key') || low.contains('apikey')) {
        msg = 'مفتاح Supabase غير صحيح أو من مشروع ثاني.\n'
            'افتح lib/config.dart وتأكد إن الرابط والمفتاح من نفس المشروع '
            'ومنسوخين كاملين.\n($low)';
      } else if (e is AuthException) {
        msg = 'فشل تسجيل الدخول: ${e.message}';
      } else if (e is PostgrestException) {
        msg = 'خطأ من السيرفر: ${e.message}\nتأكد إنك شغّلت ملف SQL كامل.';
      } else {
        msg = 'تعذر الاتصال بالسيرفر. تأكد من الإنترنت وحاول مرة ثانية.';
      }
      setState(() => _err = msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final err = _configured ? _err : 'ضع مفاتيح Supabase في ملف lib/config.dart';
    return Scaffold(
      body: Backdrop(
        child: Center(
          child: err == null
              ? const _SplashRings()
              : Padding(
                  padding: const EdgeInsets.all(_Sp.xl),
                  child: Glass(
                    radius: 28,
                    padding: const EdgeInsets.all(_Sp.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(err, textAlign: TextAlign.center),
                        if (_configured) ...[
                          const SizedBox(height: _Sp.lg),
                          _Btn(
                            label: 'إعادة المحاولة',
                            onTap: () {
                              setState(() => _err = null);
                              _start();
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

// ---------- الشريط السفلي: الرئيسية، الريلز، الدردشات، البحث، حسابك ----------

/// الرئيسية المفتوحة حالياً (فوق المحادثة)
_HomeShellState? _shell;

void _openShell(NavigatorState nav, ChatInfo? chat) {
  if (_shell != null) return;
  nav.push(MaterialPageRoute(builder: (_) => HomeShell(chat: chat)));
}

/// زر الرجوع بالمحادثة يرجع للرئيسية بدل ما يطلع من التطبيق
class _BackHome extends StatelessWidget {
  const _BackHome({required this.chat, required this.child});
  final ChatInfo? chat;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _openShell(Navigator.of(context), chat);
        },
        child: child,
      );
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.chat});
  final ChatInfo? chat;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = 0;
  final _q = TextEditingController();
  Timer? _debounce;
  int _seq = 0;
  List<Map<String, dynamic>> _people = const [];
  List<Map<String, dynamic>> _rooms = const [];
  String? _searchNote;
  Map<String, dynamic>? _me;

  @override
  void initState() {
    super.initState();
    _shell = this;
    unawaited(_loadMe());
  }

  @override
  void dispose() {
    if (identical(_shell, this)) _shell = null;
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _loadMe() async {
    try {
      final r = await _db
          .from('profiles')
          .select('username,display_name,avatar_path,gender,bio')
          .eq('id', _db.auth.currentUser?.id ?? '')
          .maybeSingle();
      if (mounted && r != null) setState(() => _me = r);
    } catch (_) {}
  }

  Future<void> _push(Widget w) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  /// نسكّر الرئيسية فتظهر المحادثة (أو شاشة الربط) اللي تحتها
  Future<void> _revealChat() async {
    _shell = null;
    Navigator.of(context).pop();
    final chat = widget.chat;
    if (chat == null) return;
    try {
      await _db.rpc('mark_read', params: {'p_chat': chat.id});
    } catch (_) {}
  }

  Future<void> _editBio() async {
    final c = TextEditingController(text: '${_me?['bio'] ?? ''}');
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('النبذة'),
        content: TextField(controller: c, maxLength: 150, maxLines: 3, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('حفظ')),
        ],
      ),
    );
    if (text == null) return;
    try {
      await _db.from('profiles').update({'bio': text}).eq('id', _db.auth.currentUser?.id ?? '');
      await _loadMe();
    } catch (_) {
      if (mounted) _toast(context, 'تعذر الحفظ، حاول مرة ثانية.');
    }
  }

  void _search(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => unawaited(_runSearch()));
  }

  Future<void> _runSearch() async {
    final seq = ++_seq;
    final q = _q.text.trim();
    var rooms = <Map<String, dynamic>>[];
    var people = <Map<String, dynamic>>[];
    String? note;
    if (q.isNotEmpty) {
      try {
        rooms = List<Map<String, dynamic>>.from(await _db.rpc('rooms_list', params: {'p_q': q}) as List);
        if (q.length >= 3) {
          people = List<Map<String, dynamic>>.from(await _db.rpc('search_users', params: {'p_q': q}) as List);
        }
        if (rooms.isEmpty && people.isEmpty) note = 'ما لقينا شي.';
      } catch (e) {
        note = _roomError(e);
      }
    }
    if (!mounted || seq != _seq) return;
    setState(() {
      _rooms = rooms;
      _people = people;
      _searchNote = note;
    });
  }

  Future<void> _openRoom(Map<String, dynamic> r) async {
    // قبل الموافقة على القواعد نفتح قسم الغرف حتى يقراها
    if (await FlutterSecureStorage().read(key: 'rooms_rules') == null) {
      if (mounted) await _push(const RoomsScreen());
      return;
    }
    try {
      await _db.rpc('room_join', params: {'p_room': r['id']});
    } catch (e) {
      if (mounted) _toast(context, _roomError(e));
      return;
    }
    if (!mounted) return;
    await _push(RoomScreen(id: r['id'] as int, name: '${r['name']}', owner: '${r['owner']}'));
  }

  Widget _card(IconData icon, String title, String sub, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: _Sp.md),
        child: Glass(
          radius: 24,
          padding: const EdgeInsets.symmetric(vertical: _Sp.xs),
          child: ListTile(
            leading: Icon(icon, size: 30),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(sub),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: onTap,
          ),
        ),
      );

  Widget _page(String title, List<Widget> kids) => ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.all(_Sp.lg),
        children: [
          Text(title, style: const TextStyle(fontSize: _Fs.display, fontWeight: FontWeight.w800)),
          const SizedBox(height: _Sp.lg),
          ...kids,
        ],
      );

  Widget _home() => _page(appName, const [
        Padding(
          padding: EdgeInsets.all(_Sp.xl),
          child: Center(child: Text('منشورات الناس جاية بالتحديث القادم.', textAlign: TextAlign.center)),
        ),
      ]);

  Widget _reels() => _page('الريلز', const [
        Padding(padding: EdgeInsets.all(_Sp.xl), child: Center(child: Text('الريلز جاية قريباً.'))),
      ]);

  Widget _chats() {
    final chat = widget.chat;
    return _page('الدردشات', [
      if (chat != null)
        _card(Icons.favorite_rounded, '@${chat.partner}', 'محادثتك الخاصة', () => unawaited(_revealChat()))
      else
        _card(Icons.link_rounded, 'اربط شخصك', 'شارك رمز الدعوة أو أدخل رمزه', () => unawaited(_revealChat())),
      _card(Icons.forum_rounded, 'الغرف العامة', 'دردشة مع الناس (18+)', () => unawaited(_push(const RoomsScreen()))),
      _card(Icons.tune_rounded, 'إعدادات المحادثة', 'المظهر وميزات الدردشة',
          () => unawaited(_push(ProfileScreen(chat: chat)))),
    ]);
  }

  Widget _searchTab() => _page('البحث', [
        TextField(
          controller: _q,
          onChanged: _search,
          decoration: const InputDecoration(
              hintText: 'ابحث عن شخص أو غرفة (@)', prefixIcon: Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: _Sp.md),
        if (_searchNote != null) Center(child: Text(_searchNote!)),
        for (final p in _people)
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
            title: Text('${p['display_name'] ?? p['username']}'),
            subtitle: Text('@${p['username']}'),
          ),
        for (final r in _rooms)
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.forum_rounded)),
            title: Text('${r['name']}'),
            subtitle: Text('${r['handle'] == null ? '' : '@${r['handle']} • '}${r['members']} عضو'),
            onTap: () => unawaited(_openRoom(r)),
          ),
      ]);

  Widget _account() {
    final me = _me;
    if (me == null) {
      return Center(child: TextButton(onPressed: _loadMe, child: const Text('تحميل الملف الشخصي')));
    }
    final bio = '${me['bio'] ?? ''}';
    return _page('@${me['username']}', [
      Center(
          child: _Avatar(path: me['avatar_path'] as String?, radius: 52, gender: me['gender'] as String?)),
      const SizedBox(height: _Sp.md),
      Center(
          child: Text('${me['display_name'] ?? me['username']}',
              style: const TextStyle(fontSize: _Fs.title, fontWeight: FontWeight.w700))),
      if (bio.isNotEmpty)
        Padding(padding: const EdgeInsets.all(_Sp.sm), child: Text(bio, textAlign: TextAlign.center)),
      const SizedBox(height: _Sp.lg),
      _card(Icons.edit_note_rounded, 'تعديل النبذة', 'البايو', () => unawaited(_editBio())),
      _card(Icons.settings_rounded, 'الإعدادات', 'الاسم، اليوزر، الصورة، الخصوصية', () async {
        await _push(ProfileScreen(chat: widget.chat, compact: true));
        if (mounted) await _loadMe();
      }),
    ]);
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_i != 0) {
            setState(() => _i = 0);
          } else {
            unawaited(SystemNavigator.pop());
          }
        },
        child: Scaffold(
          body: Backdrop(
            child: SafeArea(
              child: switch (_i) {
                0 => _home(),
                1 => _reels(),
                2 => _chats(),
                3 => _searchTab(),
                _ => _account(),
              },
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _i,
            onDestinationSelected: (v) => setState(() => _i = v),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
              NavigationDestination(icon: Icon(Icons.smart_display_rounded), label: 'الريلز'),
              NavigationDestination(icon: Icon(Icons.send_rounded), label: 'الدردشات'),
              NavigationDestination(icon: Icon(Icons.search_rounded), label: 'البحث'),
              NavigationDestination(icon: Icon(Icons.person_rounded), label: 'حسابك'),
            ],
          ),
        ),
      );
}
