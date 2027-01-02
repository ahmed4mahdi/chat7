part of 'main.dart';

// ---------- المحتوى العام: الغرف والمنشورات (عرض وحذف وطرد) ----------

Future<List<Map<String, dynamic>>> _roomRows(String fn, [Map<String, dynamic>? params]) async =>
    List<Map<String, dynamic>>.from(await _sb.rpc(fn, params: params) as List);

Future<bool> _roomAsk(BuildContext context, String title) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
        ],
      ),
    ) ??
    false;

class ContentPage extends StatelessWidget {
  const ContentPage({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: Column(children: [
          TabBar(tabs: [Tab(text: 'المنشورات'), Tab(text: 'الغرف')]),
          Expanded(child: TabBarView(children: [PostsAdminPage(), RoomsPage()])),
        ]),
      );
}

class PostsAdminPage extends StatefulWidget {
  const PostsAdminPage({super.key});

  @override
  State<PostsAdminPage> createState() => _PostsAdminState();
}

class _PostsAdminState extends State<PostsAdminPage> {
  late Future<List<Map<String, dynamic>>> _data = _roomRows('admin_posts');

  Future<void> _reload() async {
    setState(() => _data = _roomRows('admin_posts'));
    try {
      await _data;
    } catch (_) {}
  }

  Future<void> _delete(Object id) async {
    if (!await _roomAsk(context, 'حذف المنشور؟')) return;
    var ok = true;
    try {
      await _sb.rpc('post_delete', params: {'p_post': id});
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'تم.' : 'تعذر التنفيذ.')));
    await _reload();
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _data,
          builder: (context, snap) {
            final rows = snap.data ?? const <Map<String, dynamic>>[];
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (snap.connectionState != ConnectionState.done) const LinearProgressIndicator(),
                if (snap.hasError)
                  const Padding(padding: EdgeInsets.all(24), child: Text('تعذر التحميل. اسحب للأسفل للإعادة.')),
                if (snap.connectionState == ConnectionState.done && !snap.hasError && rows.isEmpty)
                  const Padding(padding: EdgeInsets.all(24), child: Text('ماكو منشورات بعد.')),
                for (final p in rows)
                  ListTile(
                    title: Text('${p['body']}', maxLines: 4, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                        '@${p['username'] ?? '-'} • ${p['comments']} تعليق${(p['reports'] as num) > 0 ? ' • بلاغات: ${p['reports']}' : ''}${p['hidden'] == true ? ' • محذوف' : ''}'),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => PostCommentsAdmin(post: p['id'] as int))),
                    trailing: p['hidden'] == true
                        ? null
                        : IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(Icons.delete_rounded),
                            onPressed: () => _delete(p['id'] as Object),
                          ),
                  ),
              ],
            );
          },
        ),
      );
}

class PostCommentsAdmin extends StatefulWidget {
  const PostCommentsAdmin({super.key, required this.post});
  final int post;

  @override
  State<PostCommentsAdmin> createState() => _PostCommentsAdminState();
}

class _PostCommentsAdminState extends State<PostCommentsAdmin> {
  late Future<List<Map<String, dynamic>>> _data = _load();

  Future<List<Map<String, dynamic>>> _load() => _roomRows('admin_post_comments', {'p_post': widget.post});

  Future<void> _delete(Object id) async {
    if (!await _roomAsk(context, 'حذف التعليق؟')) return;
    try {
      await _sb.rpc('post_comment_delete', params: {'p_comment': id});
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر التنفيذ.')));
    }
    if (mounted) setState(() => _data = _load());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('التعليقات')),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _data,
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('تعذر التحميل.'));
            final rows = snap.data;
            if (rows == null) return const Center(child: CircularProgressIndicator());
            if (rows.isEmpty) return const Center(child: Text('ماكو تعليقات.'));
            return ListView(children: [
              for (final c in rows)
                ListTile(
                  title: Text('${c['body']}'),
                  subtitle: Text('@${c['username'] ?? '-'}${c['hidden'] == true ? ' • محذوف' : ''}'),
                  trailing: c['hidden'] == true
                      ? null
                      : IconButton(
                          tooltip: 'حذف',
                          icon: const Icon(Icons.delete_rounded),
                          onPressed: () => _delete(c['id'] as Object),
                        ),
                ),
            ]);
          },
        ),
      );
}

class RoomsPage extends StatefulWidget {
  const RoomsPage({super.key});

  @override
  State<RoomsPage> createState() => _RoomsPageState();
}

class _RoomsPageState extends State<RoomsPage> {
  late Future<List<Map<String, dynamic>>> _data = _roomRows('admin_rooms');

  Future<void> _reload() async {
    setState(() => _data = _roomRows('admin_rooms'));
    try {
      await _data;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: _reload,
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _data,
          builder: (context, snap) {
            final rows = snap.data ?? const <Map<String, dynamic>>[];
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (snap.connectionState != ConnectionState.done) const LinearProgressIndicator(),
                if (snap.hasError)
                  const Padding(padding: EdgeInsets.all(24), child: Text('تعذر التحميل. اسحب للأسفل للإعادة.')),
                if (snap.connectionState == ConnectionState.done && !snap.hasError && rows.isEmpty)
                  const Padding(padding: EdgeInsets.all(24), child: Text('ماكو غرف بعد.')),
                for (final r in rows)
                  ListTile(
                    leading: Icon(r['hidden'] == true ? Icons.visibility_off_rounded : Icons.forum_rounded),
                    title: Text('${r['name']}'),
                    subtitle: Text('@${r['owner_name'] ?? '-'} • ${r['messages']} رسالة${r['hidden'] == true ? ' • محذوفة' : ''}'),
                    onTap: () async {
                      await Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => RoomAdminScreen(id: r['id'] as int, name: '${r['name']}')));
                      if (mounted) await _reload();
                    },
                  ),
              ],
            );
          },
        ),
      );
}

class RoomAdminScreen extends StatefulWidget {
  const RoomAdminScreen({super.key, required this.id, required this.name});
  final int id;
  final String name;

  @override
  State<RoomAdminScreen> createState() => _RoomAdminState();
}

class _RoomAdminState extends State<RoomAdminScreen> {
  late Future<List<Map<String, dynamic>>> _data = _load();

  Future<List<Map<String, dynamic>>> _load() => _roomRows('admin_room_messages', {'p_room': widget.id});

  Future<bool> _run(String title, String fn, Map<String, dynamic> params) async {
    if (!await _roomAsk(context, title)) return false;
    var ok = true;
    try {
      await _sb.rpc(fn, params: params);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return ok;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'تم.' : 'تعذر التنفيذ.')));
    setState(() => _data = _load());
    return ok;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.name),
          actions: [
            IconButton(
              tooltip: 'تحديث',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => setState(() => _data = _load()),
            ),
            IconButton(
              tooltip: 'حذف الغرفة',
              icon: const Icon(Icons.delete_forever_rounded),
              onPressed: () async {
                final nav = Navigator.of(context);
                if (await _run('حذف الغرفة عن الكل؟', 'room_delete', {'p_room': widget.id})) nav.pop();
              },
            ),
          ],
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _data,
          builder: (context, snap) {
            if (snap.hasError) return const Center(child: Text('تعذر التحميل.'));
            final rows = snap.data;
            if (rows == null) return const Center(child: CircularProgressIndicator());
            return ListView(children: [
              for (final m in rows)
                ListTile(
                  title: Text('${m['body']}'),
                  subtitle: Text(
                      '@${m['sender_name']}${(m['reports'] as num) > 0 ? ' • بلاغات: ${m['reports']}' : ''}${m['hidden'] == true ? ' • محذوفة' : ''}'),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'del') {
                        _run('حذف الرسالة؟', 'room_delete_message', {'p_message': m['id']});
                      } else {
                        _run('طرد @${m['sender_name']} من الغرفة؟', 'room_ban',
                            {'p_room': widget.id, 'p_user': m['sender']});
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'del', child: Text('حذف الرسالة')),
                      PopupMenuItem(value: 'ban', child: Text('طرد من الغرفة')),
                    ],
                  ),
                ),
            ]);
          },
        ),
      );
}
