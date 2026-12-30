part of 'main.dart';

// ---------- رابط الدعوة و QR، نسمعها سوا، الملصقات ----------

const _joinBase = 'https://ahmed4mahdi.github.io/bainatna/join.html?c=';
String _joinLink(String code) => '$_joinBase$code';

/// رمز دعوة وصل من رابط (يستخدمه شاشة الربط)
final _pendingInvite = ValueNotifier<String?>(null);

void _listenInvites() {
  final links = AppLinks();
  void take(Uri? u) {
    if (u == null) return;
    final c = (u.queryParameters['c'] ?? '').toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    if (c.length == 6) _pendingInvite.value = c;
  }

  unawaited(links.getInitialLink().then(take).catchError((_) {}));
  links.uriLinkStream.listen(take, onError: (_) {});
}

/// بطاقة الدعوة: لشخصك (بالرمز) أو ستوري عام (بدون رمز)
Future<void> _showInviteQr(BuildContext context, String code) => showDialog<void>(
      context: context,
      builder: (_) => _InviteShareDialog(code: code),
    );

class _InviteShareDialog extends StatefulWidget {
  const _InviteShareDialog({required this.code});
  final String code;

  @override
  State<_InviteShareDialog> createState() => _InviteShareDialogState();
}

class _InviteShareDialogState extends State<_InviteShareDialog> {
  final _card = GlobalKey();
  final _note = TextEditingController();
  bool _story = false;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    final note = _note.text.trim();
    final story = _story;
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      await WidgetsBinding.instance.endOfFrame;
      final box = _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await box.toImage(pixelRatio: 4);
      final data = await img.toByteData(format: ImageByteFormat.png);
      img.dispose();
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/bainatna_invite.png');
      await f.writeAsBytes(data!.buffer.asUint8List());
      final body = story
          ? 'جرّب بيناتنا 💜\n$_playLink'
          : 'انضم لي في بيناتنا! 💜\n${_joinLink(widget.code)}\nالرمز صالح لمدة 15 دقيقة.';
      await SharePlus.instance.share(ShareParams(
        files: [XFile(f.path, mimeType: 'image/png')],
        text: note.isEmpty ? body : '$note\n$body',
      ));
    } catch (_) {
      if (mounted) _toast(context, 'تعذرت مشاركة البطاقة.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        contentPadding: const EdgeInsets.all(_Sp.md),
        content: SizedBox(
          width: 280,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('لشخصي المفضل')),
                  ButtonSegment(value: true, label: Text('ستوري عام')),
                ],
                selected: {_story},
                onSelectionChanged: (s) => setState(() => _story = s.first),
              ),
              const SizedBox(height: _Sp.md),
              TextField(
                controller: _note,
                maxLength: 80,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(labelText: 'اكتب كلامك على البطاقة'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: _Sp.sm),
              RepaintBoundary(
                key: _card,
                child: _InviteShareCard(code: _story ? null : widget.code, note: _note.text.trim()),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إغلاق')),
          FilledButton.icon(
            onPressed: _busy ? null : () => unawaited(_share()),
            icon: const Icon(Icons.share_rounded),
            label: Text(_story ? 'انشر' : 'أرسل'),
          ),
        ],
      );
}

/// code == null يعني بطاقة عامة برابط جوجل بلي وبدون رمز
class _InviteShareCard extends StatelessWidget {
  const _InviteShareCard({required this.code, required this.note});
  final String? code;
  final String note;

  @override
  Widget build(BuildContext context) {
    final c = code;
    return Container(
      width: 260,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1A1F4B), Color(0xFF3B1D5E), Color(0xFF0A4F7A)]),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('بيناتنا 💜',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white)),
        const SizedBox(height: 4),
        const Text('محادثة خاصة لشخصين بس',
            style: TextStyle(fontSize: _Fs.meta, color: Color(0xCCFFFFFF))),
        if (note.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(note,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(_Sp.md),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
          child: SizedBox(
            width: 180,
            height: 180,
            child: QrImageView(
                data: c == null ? _playLink : _joinLink(c), size: 180, backgroundColor: Colors.white),
          ),
        ),
        const SizedBox(height: 12),
        if (c != null)
          Text(c,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                  fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 6, color: Colors.white)),
        const SizedBox(height: 6),
        Text(
            c == null
                ? 'امسح الرمز ونزّل التطبيق من Google Play'
                : 'امسح الرمز بالكاميرا حتى تنضم لي\nصالح لمدة 15 دقيقة',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: _Fs.meta, color: Color(0xCCFFFFFF))),
      ]),
    );
  }
}

// ===== نسمعها سوا =====

final _musicRe = RegExp(
    r'(youtube\.com|youtu\.be|spotify\.com|anghami\.com|soundcloud\.com|music\.apple\.com|deezer\.com)',
    caseSensitive: false);

bool _isMusicLink(String text) {
  final u = _firstUrl(text);
  return u != null && _musicRe.hasMatch(u);
}

extension _ChatListen on _ChatState {
  Future<void> _listenTogether(Msg m) async {
    final url = _firstUrl(m.text);
    final ch = _typeCh;
    if (url == null || ch == null) return;
    final start = DateTime.now().add(const Duration(seconds: 6)).millisecondsSinceEpoch;
    try {
      await ch.sendBroadcastMessage(
          event: 'listen', payload: {'uid': _uid, 'url': url, 'start': start});
    } catch (_) {
      if (mounted) _toast(context, 'تعذر إرسال الدعوة.');
      return;
    }
    if (!mounted) return;
    await _countdownOpen(url, start, 'ننتظره يضغط «معاك»... ونبدأ سوا');
  }

  void _onListen(Map<String, dynamic> payload) {
    final inner = payload['payload'];
    final p = inner is Map ? inner : payload;
    if (p['uid'] == _uid || !mounted) return;
    final url = '${p['url'] ?? ''}';
    final start = (p['start'] as num?)?.toInt() ?? 0;
    if (url.isEmpty || !url.startsWith('http')) return;
    unawaited(showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Text('🎧', style: TextStyle(fontSize: 36)),
        title: const Text('يبي تسمعونها سوا'),
        content: Text(Uri.tryParse(url)?.host ?? url, textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('مو الحين')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('معاك 🎧')),
        ],
      ),
    ).then((ok) {
      if (ok == true && mounted) unawaited(_countdownOpen(url, start, 'نبدأ سوا'));
    }));
  }

  /// عدّ تنازلي لين وقت البداية، بعدها يفتح الرابط
  Future<void> _countdownOpen(String url, int startMs, String note) async {
    final wait = startMs - DateTime.now().millisecondsSinceEpoch;
    if (wait > 0) {
      final m = ScaffoldMessenger.of(context);
      m.showSnackBar(SnackBar(
        content: Text('🎧 $note (${(wait / 1000).ceil()} ثواني)'),
        duration: Duration(milliseconds: wait),
      ));
      await Future<void>.delayed(Duration(milliseconds: wait));
    }
    if (mounted) await _openUrl(context, url);
  }
}

// ===== ملصقات بيناتنا (تنرسم بالجوال وتنرسل كصورة) =====

const _stickers = [
  ('🥰', 'أحبك', [Color(0xFFFF5FA2), Color(0xFFFF9FC6)]),
  ('🥺', 'اشتقتلك', [Color(0xFF7B5CFA), Color(0xFFBF9BFF)]),
  ('☀️', 'صباح الورد', [Color(0xFFFFB340), Color(0xFFFFE08A)]),
  ('🌙', 'تصبح على خير', [Color(0xFF1C2A6B), Color(0xFF5E5CE6)]),
  ('😂', 'هههههه', [Color(0xFF34C759), Color(0xFF9BE7A8)]),
  ('🤗', 'حضن', [Color(0xFFFF7EB6), Color(0xFFFFC7DD)]),
  ('😘', 'بوسة', [Color(0xFFFF453A), Color(0xFFFF8A80)]),
  ('🙈', 'استحيت', [Color(0xFFFF9F0A), Color(0xFFFFD29A)]),
  ('😤', 'زعلان', [Color(0xFF8E8E93), Color(0xFFC7C7CC)]),
  ('🥳', 'مبروك', [Color(0xFF0A84FF), Color(0xFF30D5C8)]),
  ('🤍', 'آسف', [Color(0xFF6E6E73), Color(0xFFE5E5EA)]),
  ('💪', 'تقدر', [Color(0xFF30B0C7), Color(0xFF9EE7F5)]),
  ('🍽️', 'جوعان', [Color(0xFFFF6B3D), Color(0xFFFFB199)]),
  ('😴', 'نعسان', [Color(0xFF3A3A8C), Color(0xFF8D8DE8)]),
  ('👀', 'وينك؟', [Color(0xFF5856D6), Color(0xFFAF52DE)]),
  ('❤️‍🔥', 'تموت فيني', [Color(0xFFFF2D55), Color(0xFFFF9500)]),
];

class _Sticker extends StatelessWidget {
  const _Sticker(this.i);
  final int i;

  @override
  Widget build(BuildContext context) {
    final s = _stickers[i];
    return Container(
      width: 160,
      height: 160,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: s.$3),
        border: Border.all(color: Colors.white, width: 6),
      ),
      alignment: Alignment.center,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(s.$1, style: const TextStyle(fontSize: 64)),
        Text(s.$2,
            style: const TextStyle(
                fontSize: _Fs.display,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                shadows: [Shadow(color: Color(0x88000000), blurRadius: 4)])),
      ]),
    );
  }
}

Future<void> _showStickers(BuildContext context, String chatId) async {
  final keys = List.generate(_stickers.length, (_) => GlobalKey());
  final pick = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.6,
        child: GridView.count(
          crossAxisCount: 3,
          padding: const EdgeInsets.all(_Sp.md),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            for (var i = 0; i < _stickers.length; i++)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, i),
                child: FittedBox(
                  child: RepaintBoundary(key: keys[i], child: _Sticker(i)),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (pick == null || !context.mounted) return;
  // نرسم الملصق بحجم كامل بطبقة مخفية ونحوله لصورة
  final key = GlobalKey();
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -1000,
      top: -1000,
      child: RepaintBoundary(key: key, child: Material(type: MaterialType.transparency, child: _Sticker(pick))),
    ),
  );
  Overlay.of(context).insert(entry);
  try {
    await WidgetsBinding.instance.endOfFrame;
    final box = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await box.toImage(pixelRatio: 2.5);
    final data = await img.toByteData(format: ImageByteFormat.png);
    img.dispose();
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/sticker_${DateTime.now().millisecondsSinceEpoch}.png');
    await f.writeAsBytes(data!.buffer.asUint8List());
    await _sendMedia(chatId: chatId, file: f, kind: 'image', ext: 'png', mime: 'image/png');
  } on PostgrestException catch (e) {
    if (context.mounted) {
      _toast(context,
          e.message.contains('media_locked') ? 'الصور تنفتح لما الطرفين يضغطون «أثق فيه».' : 'تعذر الإرسال.');
    }
  } catch (_) {
    if (context.mounted) _toast(context, 'تعذر إرسال الملصق.');
  } finally {
    entry.remove();
  }
}
