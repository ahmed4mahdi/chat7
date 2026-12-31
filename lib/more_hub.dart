part of 'main.dart';

// ---------- صفحة «المزيد»: كل الميزات بمكان واحد بدل القوائم الطويلة ----------
// الإجراءات السريعة وأدوات المحادثة (تنفّذ داخل المحادثة فتسكّر الصفحة أول)،
// وبعدها الميزات الأكثر استعمالاً، وبعدها كل الأقسام. وفي الأعلى بحث بكل شي.

class MoreHubScreen extends StatefulWidget {
  const MoreHubScreen({
    super.key,
    required this.chatId,
    required this.chatContext,
    required this.quick,
    required this.tools,
  });

  final String chatId;

  /// سياق المحادثة: القوائم الجاهزة (الألعاب، الخطط...) تفتح شاشاتها منه
  final BuildContext chatContext;

  /// إجراءات سريعة تنفّذ داخل المحادثة (موقعي، أنا بطريقي...)
  final List<_MenuItem> quick;

  /// أدوات المحادثة (انتقل لتاريخ، صدّر المحادثة، رسائل تختفي...)
  final List<_MenuItem> tools;

  @override
  State<MoreHubScreen> createState() => _MoreHubState();
}

class _MoreHubState extends State<MoreHubScreen> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _push(Widget w) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  /// ينفّذ عنصر يعمل داخل المحادثة: نسكّر الصفحة أول ثم ننفّذ
  void _runInChat(_MenuItem it) {
    Navigator.of(context).pop();
    it.$4();
  }

  Widget _tile(IconData icon, String label, VoidCallback onTap, {String? emoji}) =>
      Semantics(
        button: true,
        label: label,
        child: _Press(
          onTap: onTap,
          child: Glass(
            radius: 22,
            shadow: false,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              emoji != null
                  ? Text(emoji, style: const TextStyle(fontSize: 26))
                  : Icon(icon, size: 28),
              const SizedBox(height: 8),
              Text(label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: _Fs.meta, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );

  Widget _title(String t) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 18, 6, 8),
        child: Text(t,
            style: const TextStyle(
                fontSize: _Fs.meta, fontWeight: FontWeight.w700, color: Color(0xB3FFFFFF))),
      );

  Widget _grid(List<Widget> kids) => GridView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 104,
        ),
        children: kids,
      );

  @override
  Widget build(BuildContext context) {
    final id = widget.chatId;
    final tabs = _gamesTabs(widget.chatContext, id);
    final q = _q.text.trim();

    final search = Padding(
      padding: const EdgeInsets.only(bottom: _Sp.sm),
      child: TextField(
        controller: _q,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'ابحث عن ميزة (لعبة، ميزانية، يوميات...)',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: q.isEmpty
              ? null
              : IconButton(
                  tooltip: 'مسح',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(_q.clear)),
          filled: true,
          fillColor: const Color(0x1FFFFFFF),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: _edge),
          ),
        ),
      ),
    );

    final children = <Widget>[search];

    if (q.isNotEmpty) {
      // نتائج البحث: الأدوات أول (تسكّر الصفحة)، وبعدها الباقي
      final hits = <Widget>[];
      for (final it in [...widget.quick, ...widget.tools]) {
        if (it.$2.contains(q) || it.$3.contains(q)) {
          hits.add(ListTile(
            leading: Icon(it.$1),
            title: Text(it.$2),
            subtitle: it.$3.isEmpty ? null : Text(it.$3, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => _runInChat(it),
          ));
        }
      }
      for (final t in tabs) {
        for (final it in t.$2) {
          if (it.$2.contains(q) || it.$3.contains(q)) {
            hits.add(ListTile(
              leading: Icon(it.$1),
              title: Text(it.$2),
              subtitle: Text(it.$3, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: it.$4,
            ));
          }
        }
      }
      children.add(hits.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(_Sp.xl),
              child: Center(child: Text('ما لقينا ميزة بهالاسم.')))
          : Glass(
              radius: 24,
              padding: const EdgeInsets.symmetric(vertical: _Sp.xs),
              child: Column(children: hits)));
    } else {
      // الغرف العامة
      children.add(Glass(
        radius: 24,
        padding: const EdgeInsets.symmetric(vertical: _Sp.xs),
        child: ListTile(
          leading: const Text('💬', style: TextStyle(fontSize: 26)),
          title: const Text('الغرف العامة', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('دردشة مع الناس (18+)'),
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: () => _push(const RoomsScreen()),
        ),
      ));

      // إجراءات سريعة
      children.add(_title('سريع'));
      children.add(Row(children: [
        for (var i = 0; i < widget.quick.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 92,
              child: _tile(widget.quick[i].$1, widget.quick[i].$2, () => _runInChat(widget.quick[i])),
            ),
          ),
        ],
      ]));

      // الأكثر استعمالاً
      void category(int i) => _push(_MoreCategoryScreen(title: tabs[i].$1, items: tabs[i].$2));
      children.add(_title('الأكثر استعمالاً'));
      children.add(_grid([
        _tile(Icons.push_pin_rounded, 'لمسات حب', () => _push(LoveNotesScreen(chatId: id)), emoji: '💗'),
        _tile(Icons.sports_esports_rounded, 'ألعاب', () => category(0), emoji: '🎮'),
        _tile(Icons.photo_library_rounded, 'معرض المحادثة', () => _push(GalleryScreen(chatId: id)), emoji: '🖼️'),
        _tile(Icons.calendar_month_rounded, 'خطط ومواعيد', () => _push(CalendarScreen(chatId: id)), emoji: '🗓️'),
        _tile(Icons.account_balance_wallet_rounded, 'ميزانيتنا', () => _push(BudgetScreen(chatId: id)), emoji: '💰'),
        _tile(Icons.photo_album_rounded, 'ألبومات وذكريات', () => _push(MemoriesScreen(chatId: id)), emoji: '📸'),
        _tile(Icons.menu_book_rounded, 'يومياتنا', () => _push(DiaryScreen(chatId: id)), emoji: '📖'),
        _tile(Icons.lock_clock_rounded, 'كبسولة زمنية', () => _push(CapsulesScreen(chatId: id)), emoji: '⏳'),
        _tile(Icons.checklist_rounded, 'قوائم مشتركة', () => _push(SharedListsScreen(chatId: id)), emoji: '✅'),
      ]));

      // كل الأقسام
      children.add(_title('كل الميزات'));
      children.add(Glass(
        radius: 24,
        padding: const EdgeInsets.symmetric(vertical: _Sp.xs),
        child: Column(children: [
          for (var i = 0; i < tabs.length; i++)
            ListTile(
              title: Text(tabs[i].$1, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${tabs[i].$2.length} ميزة'),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () => category(i),
            ),
          ListTile(
            leading: const Icon(Icons.build_rounded),
            title: const Text('أدوات المحادثة', style: TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${widget.tools.length} أداة'),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => _push(_MoreCategoryScreen(
                title: 'أدوات المحادثة', items: widget.tools, closeFirst: true)),
          ),
        ]),
      ));
    }

    return _R2Page(
      title: 'المزيد',
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(_Sp.lg, _Sp.sm, _Sp.lg, _Sp.xl),
        children: children,
      ),
    );
  }
}

/// قائمة ميزات قسم واحد. [closeFirst]: العنصر ينفّذ داخل المحادثة، فنسكّر الصفحتين أول
class _MoreCategoryScreen extends StatelessWidget {
  const _MoreCategoryScreen({required this.title, required this.items, this.closeFirst = false});
  final String title;
  final List<_MenuItem> items;
  final bool closeFirst;

  @override
  Widget build(BuildContext context) => _R2Page(
        title: title,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: _Sp.lg, vertical: _Sp.sm),
          children: [
            Glass(
              radius: 24,
              padding: const EdgeInsets.symmetric(vertical: _Sp.xs),
              child: Column(children: [
                for (final it in items)
                  ListTile(
                    leading: Icon(it.$1),
                    title: Text(it.$2),
                    subtitle: it.$3.isEmpty
                        ? null
                        : Text(it.$3, maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      if (closeFirst) {
                        // نرجع للمحادثة (نسكّر هالصفحة وصفحة المزيد) وبعدها ننفّذ
                        final nav = Navigator.of(context);
                        nav.pop();
                        nav.pop();
                      }
                      it.$4();
                    },
                  ),
              ]),
            ),
          ],
        ),
      );
}

// ---------- الغرف العامة (بدون تشفير طرفي) ----------

String _roomError(Object e) {
  final m = e is PostgrestException ? '${e.code} ${e.message}' : '';
  if (m.contains('adults_only')) return 'الغرف للبالغين فقط. تأكد من تاريخ ميلادك بالملف الشخصي.';
  if (m.contains('room_limit')) return 'تگدر تنشئ غرفتين باليوم بس.';
  if (m.contains('23505')) return 'اسم الغرفة أو المعرّف مأخوذ.';
  if (m.contains('bad_name')) return 'اسم الغرفة من 3 إلى 40 حرف.';
  if (m.contains('bad_handle')) return 'المعرّف: 3 إلى 24، حروف إنكليزية وأرقام و _ فقط.';
  if (m.contains('too_fast')) return 'على كيفك، انتظر شوية.';
  if (m.contains('not_allowed')) return 'ما مسموح لك.';
  return 'تعذر الاتصال، حاول مرة ثانية.';
}

Future<bool> _confirm(BuildContext context, String title, String body, String yes) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

const _roomCategories = ['عام', 'تعارف', 'ألعاب', 'دراسة', 'موسيقى', 'رياضة', 'تقنية'];

/// الصفحة الرئيسية للتواصل: استكشف (بحث موحد وبطاقات)، غرفك، الإعدادات
class RoomsScreen extends StatefulWidget {
  const RoomsScreen({super.key});

  @override
  State<RoomsScreen> createState() => _RoomsState();
}

class _RoomsState extends State<RoomsScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>>? _rooms;
  List<Map<String, dynamic>> _people = const [];
  String? _category;
  String? _error;
  bool _discoverable = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_start()));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final store = FlutterSecureStorage();
    if (await store.read(key: 'rooms_rules') == null) {
      if (!mounted) return;
      final ok = await _confirm(
          context,
          'قواعد الغرف',
          'للبالغين فقط (18+).\nممنوع الإساءة والمحتوى الجنسي والتحرش ونشر المعلومات الشخصية.\n'
              'رسائل الغرف مو مشفرة طرف لطرف، ولا تشارك رقمك أو عنوانك.\nالمخالف ينطرد.',
          'أوافق');
      if (!mounted) return;
      if (!ok) {
        Navigator.of(context).pop();
        return;
      }
      await store.write(key: 'rooms_rules', value: '1');
    }
    try {
      final me = await _db
          .from('profiles')
          .select('discoverable')
          .eq('id', _db.auth.currentUser?.id ?? '')
          .maybeSingle();
      if (mounted) setState(() => _discoverable = me?['discoverable'] == true);
    } catch (_) {}
    await _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    final q = _q.text.trim();
    try {
      final rooms = List<Map<String, dynamic>>.from(await _db.rpc('rooms_list', params: {'p_q': q}) as List);
      final people = q.length < 3
          ? <Map<String, dynamic>>[]
          : List<Map<String, dynamic>>.from(await _db.rpc('search_users', params: {'p_q': q}) as List);
      if (!mounted || seq != _seq) return;
      setState(() {
        _rooms = rooms;
        _people = people;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _rooms ??= [];
        _error = _roomError(e);
      });
    }
  }

  void _search(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => unawaited(_load()));
  }

  Future<void> _enter(Map<String, dynamic> r) async {
    try {
      await _db.rpc('room_join', params: {'p_room': r['id']});
    } catch (e) {
      if (mounted) _toast(context, _roomError(e));
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => RoomScreen(id: r['id'] as int, name: '${r['name']}', owner: '${r['owner']}')));
    if (mounted) await _load();
  }

  Future<void> _leave(Map<String, dynamic> r) async {
    if (!await _confirm(context, 'مغادرة «${r['name']}»؟', 'تگدر ترجع لها من استكشف.', 'مغادرة')) return;
    try {
      await _db.rpc('room_leave', params: {'p_room': r['id']});
      await _load();
    } catch (e) {
      if (mounted) _toast(context, _roomError(e));
    }
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final handle = TextEditingController();
    final about = TextEditingController();
    var category = _roomCategories.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('غرفة جديدة'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم الغرفة')),
              TextField(
                  controller: handle,
                  maxLength: 24,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'معرّف الغرفة', prefixText: '@')),
              TextField(controller: about, maxLength: 200, maxLines: 2, decoration: const InputDecoration(labelText: 'وصف مختصر')),
              Wrap(spacing: 6, children: [
                for (final c in _roomCategories)
                  ChoiceChip(label: Text(c), selected: c == category, onSelected: (_) => set(() => category = c)),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إنشاء')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await _db.rpc('room_create_v2', params: {
        'p_name': name.text,
        'p_handle': handle.text,
        'p_description': about.text,
        'p_category': category,
      });
      await _load();
    } catch (e) {
      if (mounted) _toast(context, _roomError(e));
    }
  }

  Widget _card(Map<String, dynamic> r, {bool mine = false}) => Padding(
        padding: const EdgeInsets.only(bottom: _Sp.md),
        child: Glass(
          radius: 24,
          padding: const EdgeInsets.all(_Sp.md),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: _blue,
              child: Text('${r['name']}'.characters.first,
                  style: const TextStyle(fontSize: 22, color: Colors.white, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: _Sp.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r['name']}', style: const TextStyle(fontSize: _Fs.title, fontWeight: FontWeight.w700)),
                if (r['handle'] != null)
                  Text('@${r['handle']}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: _Fs.small, color: Color(0xFF9CD0FF))),
                if ('${r['description'] ?? ''}'.isNotEmpty)
                  Text('${r['description']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                Text('${r['category']} • ${r['members']} عضو',
                    style: const TextStyle(fontSize: _Fs.small, color: Color(0x99FFFFFF))),
              ]),
            ),
            Column(children: [
              FilledButton(onPressed: () => _enter(r), child: const Text('دخول')),
              if (mine) TextButton(onPressed: () => _leave(r), child: const Text('مغادرة')),
            ]),
          ]),
        ),
      );

  Widget _list(List<Widget> kids) => RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(_Sp.lg),
          children: kids,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final rooms = _rooms;
    final shown = (rooms ?? const <Map<String, dynamic>>[])
        .where((r) => _category == null || r['category'] == _category)
        .toList();
    final mine = (rooms ?? const <Map<String, dynamic>>[]).where((r) => r['joined'] == true).toList();
    final searching = _q.text.trim().isNotEmpty;
    return _R2Page(
      title: 'الغرف العامة',
      child: rooms == null
          ? const Center(child: CircularProgressIndicator())
          : DefaultTabController(
              length: 3,
              child: Column(children: [
                const TabBar(tabs: [Tab(text: 'استكشف'), Tab(text: 'غرفك'), Tab(text: 'الإعدادات')]),
                if (_error != null) Padding(padding: const EdgeInsets.all(_Sp.sm), child: Text(_error!)),
                Expanded(
                  child: TabBarView(children: [
                    _list([
                      TextField(
                        controller: _q,
                        onChanged: _search,
                        decoration: const InputDecoration(
                            hintText: 'ابحث عن غرفة أو شخص (@)', prefixIcon: Icon(Icons.search_rounded)),
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          for (final c in <String?>[null, ..._roomCategories])
                            Padding(
                              padding: const EdgeInsets.all(3),
                              child: ChoiceChip(
                                  label: Text(c ?? 'الكل'),
                                  selected: _category == c,
                                  onSelected: (_) => setState(() => _category = c)),
                            ),
                        ]),
                      ),
                      FilledButton.icon(onPressed: _create, icon: const Icon(Icons.add_rounded), label: const Text('أنشئ غرفة')),
                      const SizedBox(height: _Sp.md),
                      if (_people.isNotEmpty) const Text('أشخاص'),
                      for (final p in _people)
                        ListTile(
                          leading: const CircleAvatar(child: Icon(Icons.person_rounded)),
                          title: Text('${p['display_name'] ?? p['username']}'),
                          subtitle: Text(
                              '@${p['username']}${p['status_text'] == null ? '' : ' • ${p['status_text']}'}'),
                        ),
                      if (searching && _people.isNotEmpty) const Text('غرف'),
                      if (shown.isEmpty) const Center(child: Text('ماكو غرف مطابقة.')),
                      for (final r in shown) _card(r),
                    ]),
                    _list([
                      if (mine.isEmpty) const Center(child: Text('ما انضميت لأي غرفة بعد.')),
                      for (final r in mine) _card(r, mine: true),
                    ]),
                    _list([
                      SwitchListTile(
                        title: const Text('خلّ حسابي يظهر بالبحث'),
                        subtitle: const Text('البالغون يگدرون يلگون اسمك وحالتك'),
                        value: _discoverable,
                        onChanged: (v) async {
                          try {
                            await _db.rpc('set_discoverable', params: {'p_on': v});
                            if (mounted) setState(() => _discoverable = v);
                          } catch (e) {
                            if (context.mounted) _toast(context, _roomError(e));
                          }
                        },
                      ),
                    ]),
                  ]),
                ),
              ]),
            ),
    );
  }
}

class RoomScreen extends StatefulWidget {
  const RoomScreen({super.key, required this.id, required this.name, required this.owner});
  final int id;
  final String name;
  final String owner;

  @override
  State<RoomScreen> createState() => _RoomState();
}

class _RoomState extends State<RoomScreen> {
  final _c = TextEditingController();
  Timer? _timer;
  List<Map<String, dynamic>>? _msgs;
  bool _loading = false;
  bool _sending = false;

  String get _me => _db.auth.currentUser?.id ?? '';
  bool get _mineRoom => widget.owner == _me;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    // تحديث دوري: يحترم الحذف والحظر لأن قاعدة البيانات تخفيها
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => unawaited(_load()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final r = await _db
          .from('room_messages')
          .select('id,sender,sender_name,body')
          .eq('room_id', widget.id)
          .order('id', ascending: false)
          .limit(100);
      if (mounted) setState(() => _msgs = List<Map<String, dynamic>>.from(r));
    } catch (_) {
      if (mounted) setState(() => _msgs ??= []);
    } finally {
      _loading = false;
    }
  }

  Future<void> _send() async {
    final text = _c.text.trim();
    if (text.isEmpty || _sending) return;
    _sending = true;
    try {
      await _db.rpc('room_send', params: {'p_room': widget.id, 'p_body': text});
      if (mounted) _c.clear();
      await _load();
    } catch (e) {
      if (mounted) _toast(context, _roomError(e));
    } finally {
      _sending = false;
    }
  }

  Future<void> _rpc(String fn, Map<String, dynamic> params, String done) async {
    try {
      await _db.rpc(fn, params: params);
      if (mounted) _toast(context, done);
      await _load();
    } catch (e) {
      if (mounted) _toast(context, _roomError(e));
    }
  }

  void _actions(Map<String, dynamic> m) {
    final mine = m['sender'] == _me;
    final id = m['id'];
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        Widget item(IconData i, String t, VoidCallback run) => ListTile(
              leading: Icon(i),
              title: Text(t),
              onTap: () {
                Navigator.pop(ctx);
                run();
              },
            );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (mine || _mineRoom)
              item(Icons.delete_rounded, 'حذف الرسالة',
                  () => unawaited(_rpc('room_delete_message', {'p_message': id}, 'انحذفت.'))),
            if (!mine) ...[
              item(Icons.flag_rounded, 'إبلاغ',
                  () => unawaited(_rpc('room_report', {'p_message': id, 'p_reason': 'غرفة عامة'}, 'وصلنا البلاغ.'))),
              item(Icons.block_rounded, 'حظر هذا الشخص', () async {
                if (await _confirm(context, 'حظر @${m['sender_name']}؟', 'ما راح تشوف رسائله، والحظر يشمل كل التطبيق.', 'حظر')) {
                  await _rpc('room_block', {'p_message': id}, 'انحظر.');
                }
              }),
              if (_mineRoom)
                item(Icons.person_off_rounded, 'طرد من الغرفة',
                    () => unawaited(_rpc('room_ban', {'p_room': widget.id, 'p_user': m['sender']}, 'انطرد.'))),
            ],
          ]),
        );
      },
    );
  }

  Future<void> _deleteRoom() async {
    if (!await _confirm(context, 'حذف الغرفة؟', 'تختفي عن الكل.', 'حذف')) return;
    try {
      await _db.rpc('room_delete', params: {'p_room': widget.id});
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) _toast(context, _roomError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final msgs = _msgs;
    return Scaffold(
      body: Backdrop(
        child: SafeArea(
          child: Column(children: [
            Row(children: [
              IconButton(
                  tooltip: 'رجوع',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back_rounded)),
              Expanded(
                  child: Text(widget.name,
                      style: const TextStyle(fontSize: _Fs.title, fontWeight: FontWeight.w700))),
              if (_mineRoom)
                IconButton(tooltip: 'حذف الغرفة', onPressed: _deleteRoom, icon: const Icon(Icons.delete_outline_rounded)),
            ]),
            const Text('غرفة عامة، غير مشفرة. اضغط مطولاً على الرسالة للإبلاغ أو الحظر.',
                style: TextStyle(fontSize: _Fs.small, color: Color(0x99FFFFFF))),
            Expanded(
              child: msgs == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(_Sp.md),
                      itemCount: msgs.length,
                      itemBuilder: (_, i) {
                        final m = msgs[i];
                        final mine = m['sender'] == _me;
                        return Align(
                          alignment: mine ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                          child: GestureDetector(
                            onLongPress: () => _actions(m),
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                              decoration: BoxDecoration(
                                color: mine ? _blue : const Color(0x33FFFFFF),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                if (!mine)
                                  Text('@${m['sender_name']}',
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(fontSize: _Fs.small, color: Color(0xFF9CD0FF))),
                                Text('${m['body']}', style: const TextStyle(color: Colors.white)),
                              ]),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(_Sp.sm),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _c,
                    maxLength: 500,
                    minLines: 1,
                    maxLines: 4,
                    decoration: const InputDecoration(hintText: 'اكتب رسالة', counterText: ''),
                  ),
                ),
                IconButton.filled(tooltip: 'إرسال', onPressed: _send, icon: const Icon(Icons.send_rounded)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
