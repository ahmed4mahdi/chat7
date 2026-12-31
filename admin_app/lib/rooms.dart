part of 'main.dart';

// ---------- الغرف العامة: عرض وحذف وطرد ----------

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
