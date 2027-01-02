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

// ---------- الشريط السفلي: الرئيسية، الاستكشاف، الغرف، الرسائل، الملف ----------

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
  List<Map<String, dynamic>>? _posts;
  String? _feedNote;
  String _feedMode = 'all';
  bool _more = false;
  List<Map<String, dynamic>>? _liveRooms;
  String? _roomsNote;

  @override
  void initState() {
    super.initState();
    _shell = this;
    unawaited(_loadMe());
    unawaited(_loadFeed());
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

  Future<void> _loadFeed({bool older = false}) async {
    final mode = _feedMode;
    try {
      final before = older && (_posts?.isNotEmpty ?? false) ? _posts!.last['id'] : null;
      final r = List<Map<String, dynamic>>.from(
          await _db.rpc('feed_list', params: {'p_before': before, 'p_mode': mode}) as List);
      if (!mounted || mode != _feedMode) return;
      setState(() {
        _posts = older ? [...?_posts, ...r] : r;
        _more = r.length == 30;
        _feedNote = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _posts ??= [];
        _feedNote = _postError(e);
      });
    }
  }

  Future<void> _loadRooms() async {
    try {
      final r = List<Map<String, dynamic>>.from(await _db.rpc('rooms_list', params: {'p_q': ''}) as List);
      if (!mounted) return;
      setState(() {
        _liveRooms = r;
        _roomsNote = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _liveRooms ??= [];
        _roomsNote = _roomError(e);
      });
    }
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

  Future<void> _compose() async {
    final store = FlutterSecureStorage();
    if (await store.read(key: 'posts_rules') == null) {
      if (!mounted) return;
      final ok = await _confirm(
          context,
          'قواعد النشر',
          'للبالغين فقط. ممنوع الإساءة والمحتوى الجنسي والتحرش ونشر معلومات الغير. المنشور عام ويشوفه الكل. المخالف ينحذف محتواه وينحظر.',
          'أوافق');
      if (!ok) return;
      await store.write(key: 'posts_rules', value: '1');
    }
    if (!mounted) return;
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('منشور جديد'),
        content: TextField(
            controller: c,
            maxLength: 1000,
            maxLines: 6,
            minLines: 3,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'شنو ديدور ببالك؟')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('نشر')),
        ],
      ),
    );
    if (text == null || text.isEmpty) return;
    try {
      await _db.rpc('post_create', params: {'p_body': text});
      await _loadFeed();
    } catch (e) {
      if (mounted) _toast(context, _postError(e));
    }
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

  Widget _page(String title, List<Widget> kids, {Future<void> Function()? refresh, List<Widget> actions = const []}) {
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(_Sp.lg, _Sp.lg, _Sp.lg, 110),
      children: [
        Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: _Fs.display, fontWeight: FontWeight.w800))),
          ...actions,
        ]),
        const SizedBox(height: _Sp.lg),
        ...kids,
      ],
    );
    return refresh == null ? list : RefreshIndicator(onRefresh: refresh, child: list);
  }

  Widget _empty(String text) => Padding(
        padding: const EdgeInsets.all(_Sp.xl),
        child: Center(child: Text(text, textAlign: TextAlign.center)),
      );

  Widget _roomRow(Map<String, dynamic> r) => Padding(
        padding: const EdgeInsets.only(bottom: _Sp.md),
        child: Glass(
          radius: 22,
          padding: const EdgeInsets.symmetric(vertical: _Sp.xs),
          child: ListTile(
            leading: _roomBadge(r['icon'], r['color'], size: 46),
            title: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${r['handle'] == null ? '' : '@${r['handle']} • '}${r['members']} عضو'),
            onTap: () => unawaited(_openRoom(r)),
          ),
        ),
      );

  Widget _modeChip(String mode, String label) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _feedMode == mode,
          onSelected: (_) {
            setState(() {
              _feedMode = mode;
              _posts = null;
              _more = false;
            });
            unawaited(_loadFeed());
          },
        ),
      );

  Widget _home() {
    final posts = _posts;
    return _page(
      appName,
      [
        Row(children: [_modeChip('all', 'الكل'), _modeChip('following', 'المتابَعين')]),
        const SizedBox(height: _Sp.md),
        if (_feedNote != null) _empty(_feedNote!),
        if (posts == null)
          const Center(child: CircularProgressIndicator())
        else if (posts.isEmpty && _feedNote == null)
          _empty(_feedMode == 'following'
              ? 'ماكو منشورات من اللي تتابعهم بعد.'
              : 'ماكو منشورات بعد. كن أول من ينشر من زر ➕.')
        else
          for (final p in posts) _PostCard(key: ValueKey(p['id']), post: p, onChanged: _loadFeed),
        if (_more) TextButton(onPressed: () => unawaited(_loadFeed(older: true)), child: const Text('المزيد')),
      ],
      refresh: _loadFeed,
      actions: [
        IconButton(tooltip: 'منشور جديد', onPressed: _compose, icon: const Icon(Icons.add_box_outlined)),
        IconButton(
            tooltip: 'الإشعارات',
            onPressed: () => unawaited(_push(const _ActivityPage())),
            icon: const Icon(Icons.favorite_border_rounded)),
      ],
    );
  }

  Widget _exploreTab() => _page('الاستكشاف', [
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
            onTap: () => unawaited(_push(_PostsPage(author: '${p['id']}', title: '@${p['username']}'))),
          ),
        for (final r in _rooms) _roomRow(r),
      ]);

  Widget _roomsTab() {
    final rooms = _liveRooms;
    return _page(
      'الغرف',
      [
        _card(Icons.add_circle_outline_rounded, 'كل الغرف وإنشاء غرفة', 'التصنيفات وغرفك', () async {
          await _push(const RoomsScreen());
          if (mounted) await _loadRooms();
        }),
        if (_roomsNote != null) _empty(_roomsNote!),
        if (rooms == null)
          const Center(child: CircularProgressIndicator())
        else if (rooms.isEmpty && _roomsNote == null)
          _empty('ماكو غرف بعد.')
        else
          for (final r in rooms) _roomRow(r),
      ],
      refresh: _loadRooms,
    );
  }

  Widget _messages() {
    final chat = widget.chat;
    return _page('الرسائل', [
      if (chat != null)
        _card(Icons.favorite_rounded, '@${chat.partner}', 'محادثتك الخاصة', () => unawaited(_revealChat()))
      else
        _card(Icons.link_rounded, 'اربط شخصك', 'شارك رمز الدعوة أو أدخل رمزه', () => unawaited(_revealChat())),
      _card(Icons.tune_rounded, 'إعدادات المحادثة', 'المظهر وميزات الدردشة',
          () => unawaited(_push(ProfileScreen(chat: chat)))),
    ]);
  }

  Widget _account() {
    final me = _me;
    if (me == null) {
      return Center(child: TextButton(onPressed: _loadMe, child: const Text('تحميل الملف الشخصي')));
    }
    final bio = '${me['bio'] ?? ''}';
    final uid = _db.auth.currentUser?.id ?? '';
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
      _card(Icons.grid_view_rounded, 'صفحتي ومنشوراتي', 'المتابعين والمنشورات',
          () => unawaited(_push(_PostsPage(author: uid, title: 'صفحتي')))),
      _card(Icons.bookmark_rounded, 'المحفوظات', 'منشورات حفظتها، يشوفها أنت بس',
          () => unawaited(_push(const _PostsPage(mode: 'saved', title: 'المحفوظات')))),
      _card(Icons.edit_note_rounded, 'تعديل النبذة', 'البايو', () => unawaited(_editBio())),
      _card(Icons.settings_rounded, 'الإعدادات', 'الاسم، اليوزر، الصورة، الخصوصية', () async {
        await _push(ProfileScreen(chat: widget.chat, compact: true));
        if (mounted) await _loadMe();
      }),
    ]);
  }

  /// شريط سفلي زجاجي: تمويه للخلفية وحد أبيض شفاف
  Widget _bar() => SafeArea(
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0x1FFFFFFF),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: _edge),
              ),
              child: NavigationBar(
                height: 66,
                backgroundColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                indicatorColor: const Color(0x660A84FF),
                selectedIndex: _i,
                onDestinationSelected: (v) {
                  setState(() => _i = v);
                  if (v == 2) unawaited(_loadRooms());
                },
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
                  NavigationDestination(icon: Icon(Icons.explore_rounded), label: 'الاستكشاف'),
                  NavigationDestination(icon: Icon(Icons.graphic_eq_rounded), label: 'الغرف'),
                  NavigationDestination(icon: Icon(Icons.send_rounded), label: 'الرسائل'),
                  NavigationDestination(icon: Icon(Icons.person_rounded), label: 'ملفي'),
                ],
              ),
            ),
          ),
        ),
      );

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
          extendBody: true,
          body: Backdrop(
            child: SafeArea(
              bottom: false,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: KeyedSubtree(
                  key: ValueKey(_i),
                  child: switch (_i) {
                    0 => _home(),
                    1 => _exploreTab(),
                    2 => _roomsTab(),
                    3 => _messages(),
                    _ => _account(),
                  },
                ),
              ),
            ),
          ),
          bottomNavigationBar: _bar(),
        ),
      );
}

// ---------- المنشورات ----------

String _postError(Object e) {
  final m = e is PostgrestException ? e.message : '';
  if (m.contains('adults_only')) return 'المنشورات للبالغين فقط. تأكد من تاريخ ميلادك.';
  if (m.contains('post_limit')) return 'وصلت حد 10 منشورات باليوم.';
  return _roomError(e);
}

String _ago(Object? iso) {
  final d = DateTime.tryParse('$iso');
  if (d == null) return '';
  final x = DateTime.now().difference(d.toLocal());
  if (x.inMinutes < 1) return 'الآن';
  if (x.inHours < 1) return 'قبل ${x.inMinutes} د';
  if (x.inDays < 1) return 'قبل ${x.inHours} س';
  return 'قبل ${x.inDays} يوم';
}

class _PostCard extends StatefulWidget {
  const _PostCard({super.key, required this.post, required this.onChanged});
  final Map<String, dynamic> post;
  final Future<void> Function() onChanged;

  @override
  State<_PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<_PostCard> {
  bool _busy = false;
  Map<String, dynamic> get p => widget.post;
  bool get _mine => p['author'] == _db.auth.currentUser?.id;

  Future<void> _like() async {
    if (_busy) return;
    _busy = true;
    try {
      final liked = await _db.rpc('post_toggle_like', params: {'p_post': p['id']}) == true;
      if (mounted) {
        setState(() {
          if (liked != (p['liked'] == true)) p['likes'] = (p['likes'] as num).toInt() + (liked ? 1 : -1);
          p['liked'] = liked;
        });
      }
    } catch (e) {
      if (mounted) _toast(context, _postError(e));
    } finally {
      _busy = false;
    }
  }

  Future<void> _save() async {
    try {
      final saved = await _db.rpc('post_toggle_save', params: {'p_post': p['id']}) == true;
      if (!mounted) return;
      setState(() => p['saved'] = saved);
      _toast(context, saved ? 'انحفظ.' : 'انشال من المحفوظات.');
    } catch (e) {
      if (mounted) _toast(context, _postError(e));
    }
  }

  Future<void> _act(String v) async {
    final fn = v == 'delete' ? 'post_delete' : (v == 'report' ? 'post_report' : 'post_block_author');
    final title = v == 'delete' ? 'حذف المنشور؟' : (v == 'report' ? 'إبلاغ عن المنشور؟' : 'حظر @${p['username']}؟');
    if (!await _confirm(context, title, v == 'block' ? 'الحظر يشمل كل التطبيق.' : '', 'تأكيد')) return;
    try {
      await _db.rpc(fn, params: {'p_post': p['id']});
      if (mounted) _toast(context, 'تم.');
      await widget.onChanged();
    } catch (e) {
      if (mounted) _toast(context, _postError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: _Sp.md),
        child: Glass(
          radius: 24,
          padding: const EdgeInsets.all(_Sp.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: InkWell(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => _PostsPage(author: '${p['author']}', title: '@${p['username']}'))),
                  child: Row(children: [
                    _Avatar(path: p['avatar_path'] as String?, radius: 20),
                    const SizedBox(width: _Sp.sm),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${p['display_name'] ?? p['username']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('@${p['username']} • ${_ago(p['created_at'])}',
                            style: const TextStyle(fontSize: _Fs.small, color: Color(0x99FFFFFF))),
                      ]),
                    ),
                  ]),
                ),
              ),
              PopupMenuButton<String>(
                onSelected: _act,
                itemBuilder: (_) => [
                  if (_mine) const PopupMenuItem(value: 'delete', child: Text('حذف')),
                  if (!_mine) const PopupMenuItem(value: 'report', child: Text('إبلاغ')),
                  if (!_mine) const PopupMenuItem(value: 'block', child: Text('حظر صاحب المنشور')),
                ],
              ),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: _Sp.sm),
              child: Text('${p['body']}', style: const TextStyle(fontSize: 16, height: 1.5)),
            ),
            Row(children: [
              TextButton.icon(
                onPressed: _like,
                icon: Icon(p['liked'] == true ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: p['liked'] == true ? const Color(0xFFFF5FA2) : null),
                label: Text('${p['likes']}'),
              ),
              TextButton.icon(
                onPressed: () async {
                  await Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => _CommentsPage(post: p['id'] as int)));
                  await widget.onChanged();
                },
                icon: const Icon(Icons.mode_comment_outlined),
                label: Text('${p['comments']}'),
              ),
              IconButton(
                tooltip: 'مشاركة',
                onPressed: () => SharePlus.instance
                    .share(ShareParams(text: '${p['body']}\n\n@${p['username']} • بيناتنا\n$_playLink')),
                icon: const Icon(Icons.share_outlined),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'حفظ',
                onPressed: _save,
                icon: Icon(p['saved'] == true ? Icons.bookmark_rounded : Icons.bookmark_border_rounded),
              ),
            ]),
          ]),
        ),
      );
}

/// صفحة شخص (بطاقته وزر المتابعة ومنشوراته) أو قائمة المحفوظات
class _PostsPage extends StatefulWidget {
  const _PostsPage({this.author, this.mode = 'all', required this.title});
  final String? author;
  final String mode;
  final String title;

  @override
  State<_PostsPage> createState() => _PostsPageState();
}

class _PostsPageState extends State<_PostsPage> {
  List<Map<String, dynamic>>? _posts;
  Map<String, dynamic>? _user;
  bool _busy = false;
  bool _more = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load({bool older = false}) async {
    try {
      final before = older && (_posts?.isNotEmpty ?? false) ? _posts!.last['id'] : null;
      final r = List<Map<String, dynamic>>.from(await _db.rpc('feed_list',
          params: {'p_before': before, 'p_author': widget.author, 'p_mode': widget.mode}) as List);
      Map<String, dynamic>? user;
      if (widget.author != null) {
        final u = await _db.rpc('user_card', params: {'p_user': widget.author}) as List;
        if (u.isNotEmpty) user = Map<String, dynamic>.from(u.first as Map);
      }
      if (!mounted) return;
      setState(() {
        _posts = older ? [...?_posts, ...r] : r;
        _more = r.length == 30;
        _user = user;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _posts ??= []);
      _toast(context, _postError(e));
    }
  }

  Future<void> _follow() async {
    if (_busy) return;
    _busy = true;
    try {
      await _db.rpc('follow_toggle', params: {'p_user': widget.author});
      await _load();
    } catch (e) {
      if (mounted) _toast(context, _postError(e));
    } finally {
      _busy = false;
    }
  }

  Widget _header(Map<String, dynamic> u) {
    final bio = '${u['bio'] ?? ''}';
    final mine = widget.author == _db.auth.currentUser?.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: _Sp.md),
      child: Glass(
        radius: 28,
        padding: const EdgeInsets.all(_Sp.lg),
        child: Column(children: [
          _Avatar(path: u['avatar_path'] as String?, radius: 44),
          const SizedBox(height: _Sp.sm),
          Text('${u['display_name'] ?? u['username']}',
              style: const TextStyle(fontSize: _Fs.title, fontWeight: FontWeight.w700)),
          Text('@${u['username']}', textDirection: TextDirection.ltr),
          if (bio.isNotEmpty) Padding(padding: const EdgeInsets.only(top: _Sp.sm), child: Text(bio, textAlign: TextAlign.center)),
          const SizedBox(height: _Sp.sm),
          Text('${u['followers']} متابِع  •  ${u['following']} يتابع', style: const TextStyle(fontWeight: FontWeight.w600)),
          if (!mine) ...[
            const SizedBox(height: _Sp.sm),
            u['i_follow'] == true
                ? OutlinedButton(onPressed: _follow, child: const Text('إلغاء المتابعة'))
                : FilledButton(onPressed: _follow, child: const Text('متابعة')),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final posts = _posts;
    final user = _user;
    return _R2Page(
      title: widget.title,
      child: posts == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(_Sp.lg), children: [
              if (user != null) _header(user),
              if (posts.isEmpty) const Center(child: Text('ماكو منشورات.')),
              for (final p in posts) _PostCard(key: ValueKey(p['id']), post: p, onChanged: _load),
              if (_more) TextButton(onPressed: () => unawaited(_load(older: true)), child: const Text('المزيد')),
            ]),
    );
  }
}

class _CommentsPage extends StatefulWidget {
  const _CommentsPage({required this.post});
  final int post;

  @override
  State<_CommentsPage> createState() => _CommentsPageState();
}

class _CommentsPageState extends State<_CommentsPage> {
  final _c = TextEditingController();
  List<Map<String, dynamic>>? _items;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await _db.rpc('post_comments_list', params: {'p_post': widget.post}) as List;
      if (mounted) setState(() => _items = List<Map<String, dynamic>>.from(r));
    } catch (e) {
      if (!mounted) return;
      setState(() => _items ??= []);
      _toast(context, _postError(e));
    }
  }

  Future<void> _send() async {
    final text = _c.text.trim();
    if (text.isEmpty || _sending) return;
    _sending = true;
    try {
      await _db.rpc('post_comment', params: {'p_post': widget.post, 'p_body': text});
      if (mounted) _c.clear();
      await _load();
    } catch (e) {
      if (mounted) _toast(context, _postError(e));
    } finally {
      _sending = false;
    }
  }

  Future<void> _delete(Object id) async {
    if (!await _confirm(context, 'حذف التعليق؟', '', 'حذف')) return;
    try {
      await _db.rpc('post_comment_delete', params: {'p_comment': id});
      await _load();
    } catch (e) {
      if (mounted) _toast(context, _postError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return _R2Page(
      title: 'التعليقات',
      child: Column(children: [
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(children: [
                  if (items.isEmpty) const Padding(padding: EdgeInsets.all(_Sp.xl), child: Center(child: Text('ماكو تعليقات بعد.'))),
                  for (final c in items)
                    ListTile(
                      title: Text('@${c['username']} • ${_ago(c['created_at'])}',
                          style: const TextStyle(fontSize: _Fs.small)),
                      subtitle: Text('${c['body']}', style: const TextStyle(fontSize: 15)),
                      onLongPress: () => unawaited(_delete(c['id'] as Object)),
                    ),
                ]),
        ),
        Padding(
          padding: const EdgeInsets.all(_Sp.sm),
          child: Row(children: [
            Expanded(
                child: TextField(
                    controller: _c,
                    maxLength: 500,
                    decoration: const InputDecoration(hintText: 'اكتب تعليق', counterText: ''))),
            IconButton.filled(tooltip: 'إرسال', onPressed: _send, icon: const Icon(Icons.send_rounded)),
          ]),
        ),
      ]),
    );
  }
}

/// الإعجابات والتعليقات والمتابعات الجديدة
class _ActivityPage extends StatelessWidget {
  const _ActivityPage();

  Future<List<Map<String, dynamic>>> _load() async =>
      List<Map<String, dynamic>>.from(await _db.rpc('my_activity') as List);

  @override
  Widget build(BuildContext context) => _R2Page(
        title: 'الإشعارات',
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _load(),
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('تعذر التحميل.'));
            final items = snap.data;
            if (items == null) return const Center(child: CircularProgressIndicator());
            if (items.isEmpty) return const Center(child: Text('ماكو تفاعلات بعد.'));
            return ListView(children: [
              for (final a in items)
                ListTile(
                  leading: Icon(a['kind'] == 'like'
                      ? Icons.favorite_rounded
                      : a['kind'] == 'follow'
                          ? Icons.person_add_rounded
                          : Icons.mode_comment_rounded),
                  title: Text(
                      '@${a['username']} ${a['kind'] == 'like' ? 'عجبه منشورك' : a['kind'] == 'follow' ? 'بدأ يتابعك' : 'علّق على منشورك'}'),
                  subtitle: Text('${a['body']}'.isEmpty ? _ago(a['created_at']) : '${a['body']}\n${_ago(a['created_at'])}'),
                ),
            ]);
          },
        ),
      );
}
