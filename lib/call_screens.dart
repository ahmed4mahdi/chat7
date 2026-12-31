part of 'main.dart';

// ---------- شاشات المكالمة ----------

String _two(int n) => n.toString().padLeft(2, '0');

class _CallBtn extends StatelessWidget {
  const _CallBtn({
    required this.icon,
    required this.onTap,
    this.bg = const Color(0x33FFFFFF),
    this.fg = Colors.white,
    this.label,
  });
  final IconData icon;
  final VoidCallback? onTap;
  final Color bg;
  final Color fg;
  final String? label;

  @override
  Widget build(BuildContext context) {
    // ثلاث حالات: زجاج عادي، زر مفعّل (أبيض صلب)، أو زجاج ملوّن متوهّج (إنهاء/رد)
    final plain = bg.a < 0.5;
    final solidWhite = bg == Colors.white;
    final glow = !plain && !solidWhite;
    return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: label,
            child: _Press(
              onTap: onTap,
              scale: 0.9,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: solidWhite
                      ? null
                      : LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: plain
                              ? const [Color(0x40FFFFFF), Color(0x14FFFFFF)]
                              : [
                                  Color.lerp(bg, Colors.white, 0.25)!,
                                  bg,
                                ],
                        ),
                  color: solidWhite ? Colors.white : null,
                  border: Border.all(
                      color: const Color(0x66FFFFFF), width: plain ? 1 : 0.8),
                  boxShadow: glow
                      ? [
                          BoxShadow(
                              color: bg.withValues(alpha: 0.55),
                              blurRadius: 26,
                              spreadRadius: 1),
                        ]
                      : null,
                ),
                child: Icon(icon, color: fg, size: 30),
              ),
            ),
          ),
          if (label != null) ...[
            const SizedBox(height: 6),
            Text(label!,
                style: const TextStyle(
                    fontSize: _Fs.small, color: Color(0xCCFFFFFF))),
          ],
        ],
      );
  }
}

class _Who extends StatelessWidget {
  const _Who({required this.name, required this.status, this.big = true});
  final String name;
  final String status;
  final bool big;

  @override
  Widget build(BuildContext context) => Column(children: [
        CircleAvatar(
          radius: big ? 56 : 26,
          backgroundColor: _blue,
          child: Icon(Icons.person_rounded, size: big ? 64 : 30, color: Colors.white),
        ),
        const SizedBox(height: 14),
        Text('@$name',
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: _Fs.big, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(status,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: _Fs.title, color: Color(0xCCFFFFFF))),
      ]);
}

// ---------- مكالمة واردة ----------

class IncomingCallScreen extends StatefulWidget {
  const IncomingCallScreen(
      {super.key, required this.session, required this.partner});
  final CallSession session;
  final String partner;

  @override
  State<IncomingCallScreen> createState() => _IncomingState();
}

class _IncomingState extends State<IncomingCallScreen> {
  Timer? _ring;
  Timer? _timeout;
  bool _busy = false;
  bool _left = false;
  CallSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.phase.addListener(_onPhase);
    _buzz();
    _ring = Timer.periodic(const Duration(seconds: 2), (_) => _buzz());
    _timeout = Timer(const Duration(seconds: 50),
        () => unawaited(s.end('مكالمة فائتة.')));
    WidgetsBinding.instance.addPostFrameCallback((_) => _onPhase());
  }

  @override
  void dispose() {
    _ring?.cancel();
    _timeout?.cancel();
    s.phase.removeListener(_onPhase);
    super.dispose();
  }

  void _buzz() {
    unawaited(SystemSound.play(SystemSoundType.alert));
    unawaited(HapticFeedback.heavyImpact());
  }

  void _onPhase() {
    if (_left || !mounted || s.phase.value != CallPhase.ended) return;
    _left = true;
    final msg = s.endReason;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    if (msg != null) {
      messenger.showSnackBar(
          SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
    }
  }

  Future<void> _accept() async {
    if (_busy) return;
    setState(() => _busy = true);
    _ring?.cancel();
    _timeout?.cancel();
    await s.accept();
    if (!mounted || s.phase.value == CallPhase.ended) return;
    s.phase.removeListener(_onPhase);
    Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => CallScreen(session: s, partner: widget.partner)));
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: Scaffold(
          body: Backdrop(
            child: SafeArea(
              child: Column(children: [
                const Spacer(flex: 2),
                _Who(
                  name: widget.partner,
                  status: s.video ? 'مكالمة فيديو واردة' : 'مكالمة صوتية واردة',
                ),
                const Spacer(flex: 3),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 48),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _CallBtn(
                        icon: Icons.call_end_rounded,
                        bg: const Color(0xFFE5392E),
                        label: 'رفض',
                        onTap: _busy ? null : () => unawaited(s.hangup()),
                      ),
                      _CallBtn(
                        icon: s.video ? Icons.videocam_rounded : Icons.call_rounded,
                        bg: const Color(0xFF2FB344),
                        label: _busy ? 'لحظة...' : 'رد',
                        onTap: _busy ? null : _accept,
                      ),
                    ],
                  ),
                ),
              ]),
            ),
          ),
        ),
      );
}

// ---------- أثناء المكالمة ----------

class CallScreen extends StatefulWidget {
  const CallScreen({super.key, required this.session, required this.partner});
  final CallSession session;
  final String partner;

  @override
  State<CallScreen> createState() => _CallState();
}

class _CallState extends State<CallScreen> {
  Timer? _tick;
  bool _closing = false;
  bool _lastVideo = false;
  bool _locked = false; // قفل الشاشة بالمكالمة حتى ما تضغط شي بالغلط
  bool _minimized = false; // المكالمة صارت نافذة عائمة
  bool _swapped = false; // صورتي بالشاشة الكبيرة
  CallSession get s => widget.session;

  /// نرجع للمحادثة والمكالمة تبقى شغالة بنافذة صغيرة تنسحب بالإيد
  void _minimize() {
    if (_minimized || _closing || _locked || s.phase.value == CallPhase.ended) return;
    final overlay = _navKey.currentState?.overlay;
    if (overlay == null) return;
    _minimized = true;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _MiniCall(session: s, partner: widget.partner, close: () => entry.remove()),
    );
    final nav = Navigator.of(context);
    nav.pop();
    overlay.insert(entry);
  }

  Future<void> _pickOutput() async {
    try {
      final outs = await Helper.audiooutputs;
      if (!mounted) return;
      if (outs.isEmpty) {
        _toast(context, 'ما لقيت مخارج صوت.');
        return;
      }
      final id = await showModalBottomSheet<String>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(padding: EdgeInsets.all(14), child: Text('مخرج الصوت', style: TextStyle(fontWeight: FontWeight.bold))),
            for (final o in outs)
              ListTile(
                leading: const Icon(Icons.speaker_rounded),
                title: Text((((o.label as String?) ?? '').trim().isEmpty) ? o.deviceId : '${o.label}'),
                onTap: () => Navigator.pop(ctx, o.deviceId),
              ),
          ]),
        ),
      );
      if (id != null) await Helper.selectAudioOutput(id);
    } catch (_) {
      if (mounted) _toast(context, 'تعذر تغيير مخرج الصوت.');
    }
  }

  @override
  void initState() {
    super.initState();
    s.phase.addListener(_onPhase);
    s.camOff.addListener(_refresh);
    s.remoteCamOff.addListener(_refresh);
    unawaited(_R2Native.callMode(video: s.video));
    _lastVideo = s.video;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (s.video != _lastVideo) {
        _lastVideo = s.video;
        unawaited(_R2Native.callMode(video: s.video));
      }
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _onPhase());
  }

  @override
  void dispose() {
    _tick?.cancel();
    if (!_minimized) {
      unawaited(_R2Native.callEnd());
      unawaited(_R2Tone.ringback(false));
    }
    s.phase.removeListener(_onPhase);
    s.camOff.removeListener(_refresh);
    s.remoteCamOff.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _onPhase() {
    if (!mounted || _minimized) return;
    setState(() {});
    final ph = s.phase.value;
    unawaited(_R2Tone.ringback(ph == CallPhase.calling && s.outgoing));
    if (ph != CallPhase.ended || _closing) return;
    _closing = true;
    unawaited(_R2Tone.ended());
    final msg = s.endReason;
    final messenger = ScaffoldMessenger.of(context);
    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      Navigator.of(context).pop();
      if (msg != null) {
        messenger.showSnackBar(
            SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
      }
    });
  }

  String _status() {
    switch (s.phase.value) {
      case CallPhase.calling:
        final h = s.hint;
        return h == null ? 'يرن...' : 'يرن...\n$h';
      case CallPhase.ringing:
        return '';
      case CallPhase.connecting:
        return 'جاري الاتصال...';
      case CallPhase.connected:
        final d = DateTime.now().difference(s.connectedAt ?? DateTime.now());
        final t = '${_two(d.inMinutes)}:${_two(d.inSeconds % 60)}';
        if (s.reconnecting.value) return '$t\nانقطع الإنترنت، نرجّع المكالمة...';
        if (s.video && s.remoteCamOff.value) return '$t\nكاميرته مغلقة';
        if (s.video && !s.remoteVideoReady) {
          return d.inSeconds < 4
              ? t
              : (s.gotRemoteVideo
                  ? '$t\nبانتظار ظهور صورة الطرف الثاني...'
                  : '$t\nالطرف الثاني ما يرسل فيديو (تأكد من إذن الكاميرا عنده)');
        }
        final q = s.quality.value;
        return q == null ? t : '$t   $q';
      case CallPhase.ended:
        return s.endReason ?? 'انتهت المكالمة.';
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: _inPip,
        builder: (_, pip, __) {
          final r = s.remote;
          // بالنافذة العائمة: صورة الطرف الثاني بس
          if (pip && s.video && r != null && !s.remoteCamOff.value) {
            return ColoredBox(
              color: Colors.black,
              child: RTCVideoView(r,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
            );
          }
          return _full(context);
        },
      );

  Widget _video(RTCVideoRenderer v, {required bool mine}) => RTCVideoView(v,
      key: ValueKey(mine),
      mirror: mine,
      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover);

  Widget _full(BuildContext context) {
    final ended = s.phase.value == CallPhase.ended;
    final r = s.remote;
    final l = s.local;
    final theirs = (s.video && r != null && !ended && !s.remoteCamOff.value) ? r : null;
    final mine = (s.sendingVideo && l != null && !ended && !s.camOff.value) ? l : null;
    final swapped = _swapped && mine != null;
    final main = swapped ? mine : theirs;
    final small = swapped ? theirs : mine;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _minimize();
      },
      child: Scaffold(
        body: Backdrop(
          child: Stack(fit: StackFit.expand, children: [
            if (main != null) Positioned.fill(child: _video(main, mine: swapped)),
            SafeArea(
              child: Column(children: [
                const SizedBox(height: 32),
                _Who(
                  name: widget.partner,
                  status: _status(),
                  big: main == null,
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 20,
                    runSpacing: 16,
                    children: [
                      ValueListenableBuilder<bool>(
                        valueListenable: s.muted,
                        builder: (_, m, __) => _CallBtn(
                          icon: m ? Icons.mic_off_rounded : Icons.mic_rounded,
                          label: 'كتم',
                          bg: m ? Colors.white : const Color(0x33FFFFFF),
                          fg: m ? Colors.black : Colors.white,
                          onTap: s.toggleMute,
                        ),
                      ),
                      ValueListenableBuilder<bool>(
                        valueListenable: s.speaker,
                        builder: (_, on, __) => _CallBtn(
                          icon: on ? Icons.volume_up_rounded : Icons.volume_down_rounded,
                          label: 'السماعة',
                          bg: on ? Colors.white : const Color(0x33FFFFFF),
                          fg: on ? Colors.black : Colors.white,
                          onTap: s.toggleSpeaker,
                        ),
                      ),
                      if (!s.sendingVideo && !ended && s.phase.value == CallPhase.connected)
                        _CallBtn(
                          icon: Icons.videocam_rounded,
                          label: s.video ? 'كاميرتي' : 'فيديو',
                          onTap: () => unawaited(s.upgradeToVideo()),
                        ),
                      if (s.sendingVideo)
                        ValueListenableBuilder<bool>(
                          valueListenable: s.camOff,
                          builder: (_, off, __) => _CallBtn(
                            icon: off ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                            label: 'الكاميرا',
                            bg: off ? Colors.white : const Color(0x33FFFFFF),
                            fg: off ? Colors.black : Colors.white,
                            onTap: s.toggleCam,
                          ),
                        ),
                      if (s.sendingVideo)
                        _CallBtn(
                          icon: Icons.cameraswitch_rounded,
                          label: 'قلب',
                          onTap: () => unawaited(s.flipCamera()),
                        ),
                      if (s.phase.value == CallPhase.connected)
                        _CallBtn(
                          icon: Icons.headset_rounded,
                          label: 'المخرج',
                          onTap: () => unawaited(_pickOutput()),
                        ),
                      _CallBtn(
                        icon: Icons.lock_rounded,
                        label: 'قفل',
                        onTap: () => setState(() => _locked = true),
                      ),
                      _CallBtn(
                        icon: Icons.call_end_rounded,
                        bg: const Color(0xFFE5392E),
                        label: 'إنهاء',
                        onTap: () => unawaited(s.hangup()),
                      ),
                    ],
                  ),
                ),
              ]),
            ),
            // الصورة الصغيرة: تنسحب بالإيد، والضغط عليها يبدّل الشاشتين
            if (small != null || swapped)
              _DragBox(
                onTap: () => setState(() => _swapped = !_swapped),
                child: small != null
                    ? _video(small, mine: !swapped)
                    : const ColoredBox(
                        color: Color(0xFF20264A),
                        child: Icon(Icons.person_rounded, size: 48, color: Colors.white),
                      ),
              ),
            // زر الرجوع للمحادثة
            if (!ended)
              PositionedDirectional(
                top: MediaQuery.paddingOf(context).top + 8,
                start: 8,
                child: IconButton.filledTonal(
                  tooltip: 'ارجع للمحادثة',
                  onPressed: _minimize,
                  icon: const Icon(Icons.chat_rounded),
                ),
              ),
            if (_locked && !ended)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onLongPress: () => setState(() => _locked = false),
                  child: const ColoredBox(
                    color: Color(0xE6000000),
                    child: Center(
                      child: Text('🔒 الشاشة مقفلة\nاضغط مطولاً لفتح القفل',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 18, color: Colors.white70, height: 1.6)),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// مربع صغير ينسحب بالإيد ويلزق بأقرب حافة (لازم يكون داخل Stack بحجم الشاشة)
class _DragBox extends StatefulWidget {
  const _DragBox({required this.child, required this.onTap});
  final Widget child;
  final VoidCallback onTap;

  @override
  State<_DragBox> createState() => _DragBoxState();
}

class _DragBoxState extends State<_DragBox> {
  static const _w = 108.0, _h = 150.0, _m = 12.0;
  Offset? _pos;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final minY = mq.padding.top + 64;
    final maxY = math.max(minY, mq.size.height - mq.padding.bottom - _h - _m);
    final maxX = math.max(_m, mq.size.width - _w - _m);
    final start = _pos ?? Offset(_m, minY);
    final p = Offset(start.dx.clamp(_m, maxX), start.dy.clamp(minY, maxY));
    return AnimatedPositioned(
      duration: _dragging ? Duration.zero : const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      left: p.dx,
      top: p.dy,
      width: _w,
      height: _h,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onPanStart: (_) => setState(() {
          _dragging = true;
          _pos = p;
        }),
        onPanUpdate: (d) => setState(() {
          final n = (_pos ?? p) + d.delta;
          _pos = Offset(n.dx.clamp(_m, maxX), n.dy.clamp(minY, maxY));
        }),
        onPanEnd: (_) => setState(() {
          _dragging = false;
          final cur = _pos ?? p;
          _pos = Offset(cur.dx + _w / 2 < mq.size.width / 2 ? _m : maxX, cur.dy);
        }),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: IgnorePointer(child: widget.child),
        ),
      ),
    );
  }
}

// ---------- نافذة المكالمة العائمة داخل التطبيق ----------

class _MiniCall extends StatefulWidget {
  const _MiniCall({required this.session, required this.partner, required this.close});
  final CallSession session;
  final String partner;
  final VoidCallback close;

  @override
  State<_MiniCall> createState() => _MiniCallState();
}

class _MiniCallState extends State<_MiniCall> {
  Timer? _tick;
  Offset? _pos;
  bool _dragging = false;
  bool _done = false;
  late bool _lastVideo = s.video;
  CallSession get s => widget.session;

  @override
  void initState() {
    super.initState();
    s.phase.addListener(_onPhase);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (s.video != _lastVideo) {
        _lastVideo = s.video;
        unawaited(_R2Native.callMode(video: s.video));
      }
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _onPhase());
  }

  @override
  void dispose() {
    _tick?.cancel();
    s.phase.removeListener(_onPhase);
    super.dispose();
  }

  void _onPhase() {
    if (!mounted || _done) return;
    final ph = s.phase.value;
    unawaited(_R2Tone.ringback(ph == CallPhase.calling && s.outgoing));
    if (ph != CallPhase.ended) {
      setState(() {});
      return;
    }
    _done = true;
    unawaited(_R2Tone.ended());
    unawaited(_R2Native.callEnd());
    final msg = s.endReason;
    if (msg != null) _toast(context, msg);
    widget.close();
  }

  /// نرجع لشاشة المكالمة الكاملة
  void _expand() {
    final nav = _navKey.currentState;
    if (_done || nav == null) return;
    _done = true;
    widget.close();
    nav.push(MaterialPageRoute(builder: (_) => CallScreen(session: s, partner: widget.partner)));
  }

  String _time() {
    final c = s.connectedAt;
    if (c == null) return 'يتصل...';
    final d = DateTime.now().difference(c);
    return '${_two(d.inMinutes)}:${_two(d.inSeconds % 60)}';
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: _inPip,
        builder: (context, pip, _) {
          final r = s.remote;
          final l = s.local;
          final theirs = (r != null && s.remoteVideoReady && !s.remoteCamOff.value) ? r : null;
          // التطبيق نفسه صار نافذة صغيرة بالجوال: نعرض الفيديو بس
          if (pip && s.video && theirs != null) {
            return Positioned.fill(
              child: ColoredBox(
                color: Colors.black,
                child: RTCVideoView(theirs, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
              ),
            );
          }
          final mq = MediaQuery.of(context);
          final video = s.video;
          final w = video ? 120.0 : 190.0;
          final h = video ? 170.0 : 56.0;
          const m = 12.0;
          final minY = mq.padding.top + m;
          final maxY = math.max(minY, mq.size.height - math.max(mq.viewInsets.bottom, mq.padding.bottom) - h - m);
          final maxX = math.max(m, mq.size.width - w - m);
          final start = _pos ?? Offset(m, minY + 80);
          final p = Offset(start.dx.clamp(m, maxX), start.dy.clamp(minY, maxY));

          // صورته بالنافذة، وكاميرتي صغيرة بالزاوية
          final mine = (s.sendingVideo && l != null && !s.camOff.value) ? l : null;
          final main = theirs ?? mine;
          final body = video
              ? Stack(fit: StackFit.expand, children: [
                  if (main != null)
                    RTCVideoView(main,
                        key: ValueKey(identical(main, l)),
                        mirror: identical(main, l),
                        objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
                  else
                    const Center(child: Icon(Icons.person_rounded, size: 48, color: Colors.white)),
                  if (mine != null && theirs != null)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      width: 36,
                      height: 50,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: RTCVideoView(mine,
                            mirror: true,
                            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                      ),
                    ),
                ])
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.call_rounded, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(_time(),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'إنهاء',
                    onPressed: () => unawaited(s.hangup()),
                    icon: const Icon(Icons.call_end_rounded, color: Color(0xFFFF6B60)),
                  ),
                ]);

          return AnimatedPositioned(
            duration: _dragging ? Duration.zero : const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            left: p.dx,
            top: p.dy,
            width: w,
            height: h,
            child: GestureDetector(
              onTap: _expand,
              onPanStart: (_) => setState(() {
                _dragging = true;
                _pos = p;
              }),
              onPanUpdate: (d) => setState(() {
                final n = (_pos ?? p) + d.delta;
                _pos = Offset(n.dx.clamp(m, maxX), n.dy.clamp(minY, maxY));
              }),
              // لما تفلتها تلزق بأقرب حافة
              onPanEnd: (_) => setState(() {
                _dragging = false;
                final cur = _pos ?? p;
                _pos = Offset(cur.dx + w / 2 < mq.size.width / 2 ? m : maxX, cur.dy);
              }),
              child: Material(
                elevation: 10,
                color: video ? Colors.black : const Color(0xF01B7F4B),
                borderRadius: BorderRadius.circular(video ? 18 : 28),
                clipBehavior: Clip.antiAlias,
                child: body,
              ),
            ),
          );
        },
      );
}
