part of 'main.dart';

// ===== حفظ مفتاح التشفير بـ Google Block Store =====
// بعد حذف التطبيق وتنزيله يرجع المفتاح لحاله (يعتمد على النسخ الاحتياطي بالجهاز)

class _SeedVault {
  static const _channel = MethodChannel('bainatna/seedvault');
  static final _store = FlutterSecureStorage();
  static final _restores = <String, Future<void>>{};
  static final _saved = <String, String>{};

  static Future<void> restore() {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) {
      _restores.clear();
      _saved.clear();
      return Future<void>.value();
    }
    return _restores[uid] ??= _restore(uid);
  }

  static Future<void> _restore(String uid) async {
    try {
      if (await _store.read(key: 'e2e_seed_$uid') != null) return;
      final v = await _channel
          .invokeMethod<String>('read', {'key': 'seed_$uid'}).timeout(const Duration(seconds: 8));
      // e2e.dart يتأكد إن المفتاح يطابق المفتاح العام بالسيرفر
      if (v != null) await _store.write(key: 'e2e_seed_$uid', value: v);
    } catch (_) {}
  }

  static Future<void> backup() async {
    try {
      final uid = _db.auth.currentUser?.id;
      if (uid == null) return;
      final v = await _store.read(key: 'e2e_seed_$uid');
      if (v == null || _saved[uid] == v) return;
      final cloud = await _channel.invokeMethod<bool>('save', {'key': 'seed_$uid', 'value': v});
      // إذا ما انرفع للسحابة (ماكو قفل شاشة) نعيد المحاولة لاحقاً
      if (cloud == true) _saved[uid] = v;
    } catch (_) {}
  }
}

/// يضمن استرجاع المفتاح قبل أي طلب بيانات، حتى ما تطلع نافذة الرمز
class _VaultClient extends http.BaseClient {
  _VaultClient(this._inner);
  final http.Client _inner;

  @override
  void close() => _inner.close();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    // الرئيسية مغطية المحادثة: لا نعلّم الرسائل كمقروءة
    if (_shell != null && request.url.path.endsWith('/rpc/mark_read')) {
      return http.StreamedResponse(const Stream<List<int>>.empty(), 204, request: request);
    }
    if (request.url.path.startsWith('/rest/')) {
      try {
        await _SeedVault.restore();
      } catch (_) {}
    }
    return _inner.send(request);
  }
}
