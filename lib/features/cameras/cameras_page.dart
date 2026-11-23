import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:video_player/video_player.dart';

import '../ha_panel.dart';
import 'camera_api.dart';
import 'camera_audio.dart';

enum LensView { both, top, bottom }

/// Kamery z HA: live HLS (ExoPlayer, H.265 on Mi Box / Sony) with a 2 s snapshot fallback,
/// both lenses of a dual-lens iCSee camera side by side, motion state.
class CamerasPage extends StatefulWidget {
  final HaReader? ha;
  final HaCameraApi? api;

  /// Camera sound (WebRTC through HA). Off until the user turns it on.
  final CameraAudio? audio;

  /// Try the HLS live stream (off in widget tests: no platform video player there).
  final bool live;
  final Duration snapshotEvery;
  final DateTime Function()? clock;

  const CamerasPage({
    super.key,
    required this.ha,
    this.api,
    this.audio,
    this.live = true,
    this.snapshotEvery = const Duration(seconds: 2),
    this.clock,
  });

  @override
  State<CamerasPage> createState() => _CamerasPageState();
}

class _CamerasPageState extends State<CamerasPage> {
  HaCameraApi? _api;
  String? _camId;
  LensView _view = LensView.both;

  Uint8List? _snap;
  DateTime? _snapAt;
  String? _snapErr;
  Size? _size;
  Timer? _timer;
  bool _fetching = false;

  VideoPlayerController? _video;
  bool _liveOk = false;
  String? _liveNote;
  bool _moving = false;
  String? _ptzError;

  CameraAudio? _audio;
  bool _audioOn = false;
  bool _audioBusy = false;
  String? _audioError;

  /// Rebuilds the full-screen route (it lives outside this widget) on every state change.
  final _changes = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _changes.value++;
  }

  int _session = 0; // drops results that arrive after switching camera / leaving the tab

  @override
  void initState() {
    super.initState();
    final ha = widget.ha;
    _api = widget.api ?? (ha == null ? null : HaCameraApi(ha.config));
    _audio = widget.audio ?? (ha == null ? null : CameraAudio(ha.config));
    ha?.addListener(_onHa);
    _initing = true;
    _onHa();
    _initing = false;
  }

  bool _initing = false;

  void _onHa() {
    if (_camId != null) return;
    final cams = camerasIn(widget.ha);
    if (cams.isNotEmpty) _select(cams.first);
  }

  void _select(CameraInfo cam) {
    _stop();
    if (_audioOn) {
      _audio?.stop();
      _audioOn = false;
    }
    final session = ++_session;
    setStateSafe(() {
      _camId = cam.id;
      _snap = null;
      _snapErr = null;
      _size = null;
      _liveOk = false;
      _liveNote = null;
    });
    _poll(session);
    _timer = Timer.periodic(widget.snapshotEvery, (_) => _poll(session));
    if (widget.live && cam.canStream) _startLive(cam.id, session);
  }

  /// _select also runs from initState, where setState is not allowed yet.
  void setStateSafe(VoidCallback f) {
    if (_initing) {
      f();
    } else if (mounted) {
      setState(f);
    }
  }

  Future<void> _poll(int session) async {
    final api = _api, id = _camId;
    if (api == null || id == null || _fetching || _liveOk) return;
    _fetching = true;
    try {
      final b = await api.snapshot(id);
      if (session != _session || !mounted) return;
      setState(() {
        _snap = b;
        _snapAt = (widget.clock ?? DateTime.now)();
        _snapErr = null;
        _size ??= jpegSize(b);
      });
    } on HaFailure catch (e) {
      if (session == _session && mounted) setState(() => _snapErr = e.message);
    } finally {
      _fetching = false;
    }
  }

  Future<void> _startLive(String id, int session) async {
    VideoPlayerController? c;
    try {
      final url = await _api!.liveUrl(id);
      if (session != _session || !mounted) return;
      c = VideoPlayerController.networkUrl(
        url,
        formatHint: VideoFormat.hls,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      await c.initialize().timeout(const Duration(seconds: 25));
      if (session != _session || !mounted) {
        await c.dispose();
        return;
      }
      await c.setVolume(0);
      await c.play();
      final ctrl = c;
      ctrl.addListener(() => _onVideo(ctrl, session));
      setState(() {
        _video = ctrl;
        _liveOk = true;
        _liveNote = null;
        if (ctrl.value.size.width > 0) _size = ctrl.value.size;
      });
      _timer?.cancel();
    } catch (_) {
      await c?.dispose();
      if (session == _session && mounted) {
        setState(() => _liveNote = tr('Na żywo niedostępne'));
        _retryLive(session);
      }
    }
  }

  void _onVideo(VideoPlayerController c, int session) {
    if (session != _session || !mounted || !c.value.hasError || !_liveOk) return;
    // Decoder / stream died: back to snapshots, keep the last frame size.
    setState(() {
      _liveOk = false;
      _liveNote = tr('Przerwa w obrazie na żywo');
      _video = null;
    });
    c.dispose();
    _timer?.cancel();
    _timer = Timer.periodic(widget.snapshotEvery, (_) => _poll(session));
    _poll(session);
    _retryLive(session);
  }

  /// HA ends idle / broken HLS streams now and then: keep showing snapshots and reconnect.
  void _retryLive(int session) {
    final id = _camId;
    if (!widget.live || id == null) return;
    Future<void>.delayed(liveRetry, () {
      if (session == _session && mounted && !_liveOk) _startLive(id, session);
    });
  }

  static const liveRetry = Duration(seconds: 10);

  /// One remote press = one short turn. Presses while the camera is still turning are dropped,
  /// so a held arrow (key repeat) turns it steadily instead of queueing moves.
  Future<void> _move(String camId, PtzMove m) async {
    final api = _api;
    if (api == null || _moving) return;
    setState(() {
      _moving = true;
      _ptzError = null;
    });
    try {
      await api.ptz(camId, m);
    } on HaFailure catch (e) {
      if (mounted) setState(() => _ptzError = e.message);
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  Future<void> _toggleAudio() async {
    final audio = _audio, id = _camId;
    if (audio == null || id == null || _audioBusy) return;
    if (_audioOn) {
      setState(() => _audioOn = false);
      await audio.stop();
      return;
    }
    setState(() {
      _audioBusy = true;
      _audioError = null;
    });
    try {
      await audio.start(id);
      if (mounted) setState(() => _audioOn = true);
    } on HaFailure catch (e) {
      if (mounted) setState(() => _audioError = e.message);
    } finally {
      if (mounted) setState(() => _audioBusy = false);
    }
  }

  String get _audioLabel => _audioBusy
      ? tr('Dźwięk: łączenie…')
      : _audioError != null
      ? tr('Dźwięk: błąd')
      : _audioOn
      ? tr('Dźwięk: wł.')
      : tr('Dźwięk: wył.');

  void _stop() {
    _timer?.cancel();
    _timer = null;
    final v = _video;
    _video = null;
    _liveOk = false;
    v?.dispose();
  }

  @override
  void dispose() {
    _session++;
    widget.ha?.removeListener(_onHa);
    _stop();
    _audio?.stop();
    _changes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => haLoadingOr(widget.ha, (ha) => _body(context, ha));

  Widget _body(BuildContext context, HaReader ha) {
    final k = context.k;
    final cams = camerasIn(ha);
    if (cams.isEmpty) {
      return Center(child: Text(tr('Brak kamer w Home Assistant'), style: context.text.titleMedium));
    }
    final cam = cams.firstWhere((c) => c.id == _camId, orElse: () => cams.first);
    final dual = isDualLens(_size);
    final now = (widget.clock ?? DateTime.now)();

    final motionNow = cam.motion.any(ha.on);
    DateTime? lastMotion;
    for (final id in cam.motion) {
      final t = ha.e(id)?.updated;
      if (t != null && (lastMotion == null || t.isAfter(lastMotion))) lastMotion = t;
    }

    var first = true;
    Widget pill(String label, bool active, VoidCallback onPressed) {
      final w = _Pill(label: label, active: active, autofocus: first, onPressed: onPressed);
      first = false;
      return Padding(padding: const EdgeInsets.only(right: 8), child: w);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 52,
          child: Row(
            children: [
              if (cams.length > 1)
                for (final c in cams) pill(c.name, c.id == cam.id, () => _select(c))
              else
                Padding(
                  padding: const EdgeInsets.only(right: 20),
                  child: Text(cam.name, style: context.text.headlineSmall),
                ),
              if (dual) ...[
                if (cams.length > 1) const SizedBox(width: 16),
                pill(tr('Oba obiektywy'), _view == LensView.both, () => setState(() => _view = LensView.both)),
                pill(tr('Bliżej'), _view == LensView.top, () => setState(() => _view = LensView.top)),
                pill(tr('Szeroko'), _view == LensView.bottom, () => setState(() => _view = LensView.bottom)),
              ],
              if (_audio != null && cam.canStream) ...[
                const SizedBox(width: 16),
                pill(_audioLabel, _audioOn, _toggleAudio),
              ],
              const Spacer(),
              if (_audioError != null) ...[
                TvBadge(icon: Icons.volume_off, text: _audioError!, color: k.danger),
                const SizedBox(width: 12),
              ],
              if (cam.motion.isNotEmpty) ...[
                TvBadge(
                  icon: Icons.directions_walk,
                  text: motionNow ? tr('Ruch teraz') : tr('Ostatni ruch: {agoPl}', {'agoPl': agoPl(lastMotion, now)}),
                  color: motionNow ? k.warning : k.secondaryLabel,
                ),
                const SizedBox(width: 12),
              ],
              _liveOk
                  ? TvBadge(icon: Icons.circle, text: tr('Na żywo'), color: k.danger)
                  : TvBadge(
                      icon: Icons.photo_camera_outlined,
                      text: [
                        ?_liveNote,
                        _snapAt == null ? tr('zdjęcie…') : tr('zdjęcie {_hms}', {'_hms': _hms(_snapAt!)}),
                      ].join(' · '),
                      color: k.secondaryLabel,
                    ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Expanded(child: _preview(context, dual, cam)),
      ],
    );
  }

  Widget _preview(BuildContext context, bool dual, CameraInfo cam) {
    final t = context.text;
    final Widget? source = _liveOk && _video != null
        ? VideoPlayer(_video!)
        : _snap != null
        ? Image.memory(_snap!, gaplessPlayback: true, fit: BoxFit.fill, cacheWidth: 1280)
        : null;
    final size = _size;
    if (source == null || size == null) {
      return Center(
        child: Text(
          _snapErr ?? tr('Łączenie z kamerą…'),
          style: t.titleMedium?.copyWith(color: context.k.secondaryLabel),
        ),
      );
    }
    Widget frame(Alignment? half, String? label) {
      final lens = half == null ? PtzLens.whole : (half == Alignment.topCenter ? PtzLens.top : PtzLens.bottom);
      final canTurn = cam.ptz == lens;
      return CameraTile(
        canTurn: canTurn,
        onOpen: () => _openFullscreen(cam, half, label, canTurn),
        child: _frame(context, _lens(source, size, half), label),
      );
    }

    if (!dual) return Center(child: frame(null, null));
    if (_view != LensView.both) {
      final top = _view == LensView.top;
      return Center(
        child: frame(top ? Alignment.topCenter : Alignment.bottomCenter, top ? tr('Bliżej') : tr('Szeroko')),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: frame(Alignment.topCenter, tr('Bliżej'))),
        const SizedBox(width: KTv.gap),
        Expanded(child: frame(Alignment.bottomCenter, tr('Szeroko'))),
      ],
    );
  }

  void _openFullscreen(CameraInfo cam, Alignment? half, String? label, bool canTurn) {
    setState(() => _ptzError = null);
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 150),
        pageBuilder: (_, _, _) => CameraFullscreen(
          title: label == null ? cam.name : '${cam.name} · $label',
          changes: _changes,
          canTurn: canTurn,
          moving: () => _moving,
          error: () => _ptzError,
          live: () => _liveOk,
          audio: () => _audio == null || !cam.canStream ? null : _audioLabel,
          onToggleAudio: _toggleAudio,
          onMove: (m) => _move(cam.id, m),
          view: (context) {
            final size = _size;
            final Widget? source = _liveOk && _video != null
                ? VideoPlayer(_video!)
                : _snap != null
                ? Image.memory(_snap!, gaplessPlayback: true, fit: BoxFit.fill)
                : null;
            if (source == null || size == null) return const SizedBox.shrink();
            return _lens(source, size, half);
          },
        ),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }

  /// The whole frame, or one half (top / bottom lens) cropped out of it.
  Widget _lens(Widget source, Size s, Alignment? half) {
    final full = SizedBox(width: s.width, height: s.height, child: source);
    if (half == null) {
      return AspectRatio(
        aspectRatio: s.width / s.height,
        child: FittedBox(child: full),
      );
    }
    return AspectRatio(
      aspectRatio: s.width / (s.height / 2),
      child: ClipRect(
        child: FittedBox(fit: BoxFit.fitWidth, alignment: half, child: full),
      ),
    );
  }

  Widget _frame(BuildContext context, Widget child, String? label) => ClipRRect(
    borderRadius: BorderRadius.circular(KTv.radius),
    child: Stack(
      children: [
        ColoredBox(color: Colors.black, child: child),
        if (label != null)
          Positioned(
            left: 14,
            top: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
              child: Text(label, style: context.text.labelMedium?.copyWith(color: Colors.white)),
            ),
          ),
      ],
    ),
  );
}

String _hms(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';

class _Pill extends StatelessWidget {
  final String label;
  final bool active;
  final bool autofocus;
  final VoidCallback onPressed;
  const _Pill({required this.label, required this.active, required this.autofocus, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return TvFocusable(
      radius: 999,
      autofocus: autofocus,
      color: active ? const Color(0xFF262B31) : k.cardElevated,
      borderColor: Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      onPressed: onPressed,
      child: Text(label, style: context.text.labelMedium?.copyWith(color: active ? k.label : k.secondaryLabel)),
    );
  }
}

/// One camera view in the grid. Arrows move focus as everywhere else; OK opens full screen
/// (where a turnable lens is steered with the arrows).
class CameraTile extends StatefulWidget {
  final Widget child;
  final bool canTurn;
  final VoidCallback onOpen;
  const CameraTile({super.key, required this.child, required this.canTurn, required this.onOpen});

  @override
  State<CameraTile> createState() => _CameraTileState();
}

class _CameraTileState extends State<CameraTile> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return TvFocusable(
      radius: KTv.radius + 3,
      color: Colors.transparent,
      padding: const EdgeInsets.all(3),
      onFocusChange: (f) => setState(() => _focused = f),
      onPressed: widget.onOpen,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          widget.child,
          if (_focused || widget.canTurn)
            Positioned(
              bottom: 14,
              child: _Hint(
                icon: widget.canTurn ? Icons.control_camera : Icons.fullscreen,
                text: widget.canTurn ? tr('OK — pełny ekran i obracanie') : tr('OK — pełny ekran'),
                color: _focused ? k.accent : Colors.white70,
              ),
            ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final Color? textColor;
  const _Hint({required this.icon, required this.text, required this.color, this.textColor});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: KTv.icon, color: color),
        const SizedBox(width: 8),
        Text(text, style: context.text.labelMedium?.copyWith(color: textColor ?? Colors.white)),
      ],
    ),
  );
}

/// Full-screen lens (own route: Back pops it, never leaves the app). On a turnable lens the
/// arrows turn the camera; a held arrow turns it steadily (presses during a move are dropped).
class CameraFullscreen extends StatefulWidget {
  final String title;
  final Listenable changes;
  final WidgetBuilder view;
  final bool canTurn;
  final bool Function() moving;
  final String? Function() error;
  final bool Function() live;

  /// Sound state label (null = no sound support); OK toggles it.
  final String? Function() audio;
  final VoidCallback onToggleAudio;
  final void Function(PtzMove move) onMove;

  const CameraFullscreen({
    super.key,
    required this.title,
    required this.changes,
    required this.view,
    required this.canTurn,
    required this.moving,
    required this.error,
    required this.live,
    required this.audio,
    required this.onToggleAudio,
    required this.onMove,
  });

  @override
  State<CameraFullscreen> createState() => _CameraFullscreenState();
}

class _CameraFullscreenState extends State<CameraFullscreen> {
  static final _keys = <LogicalKeyboardKey, PtzMove>{
    LogicalKeyboardKey.arrowLeft: PtzMove.left,
    LogicalKeyboardKey.arrowRight: PtzMove.right,
    LogicalKeyboardKey.arrowUp: PtzMove.up,
    LogicalKeyboardKey.arrowDown: PtzMove.down,
  };

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final key = e.logicalKey;
    // Remote Back is left to the system (it pops this route); handling the key too would pop
    // twice on Android TV (key event + system back) and also leave the tab. Escape = keyboard.
    if (key == LogicalKeyboardKey.escape) {
      if (e is KeyDownEvent) Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.select || key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.gameButtonA) {
      if (e is KeyDownEvent && widget.audio() != null) widget.onToggleAudio();
      return KeyEventResult.handled;
    }
    final m = _keys[key];
    if (m == null) return KeyEventResult.ignored;
    if (widget.canTurn) widget.onMove(m);
    return KeyEventResult.handled; // arrows never move focus out of the full screen
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Material(
        color: Colors.black,
        child: ListenableBuilder(
          listenable: widget.changes,
          builder: (context, _) {
            final err = widget.error();
            return Stack(
              fit: StackFit.expand,
              children: [
                Center(child: widget.view(context)),
                Positioned(
                  left: KTv.safeX,
                  top: KTv.safeY,
                  child: _Hint(icon: Icons.videocam_outlined, text: widget.title, color: Colors.white70),
                ),
                Positioned(
                  right: KTv.safeX,
                  top: KTv.safeY,
                  child: Row(
                    children: [
                      if (widget.audio() != null)
                        _Hint(
                          icon: widget.audio() == tr('Dźwięk: wł.') ? Icons.volume_up : Icons.volume_off,
                          text: widget.audio()!,
                          color: widget.audio() == tr('Dźwięk: wł.') ? k.accent : Colors.white70,
                        ),
                      if (widget.live()) ...[
                        const SizedBox(width: 12),
                        _Hint(icon: Icons.circle, text: tr('Na żywo'), color: k.danger),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: KTv.safeY,
                  child: Center(
                    child: _Hint(
                      icon: widget.canTurn ? Icons.control_camera : Icons.fullscreen_exit,
                      text:
                          err ??
                          (widget.moving()
                              ? tr('Obracanie…')
                              : [
                                  if (widget.canTurn) tr('◀ ▶ ▲ ▼ obracaj'),
                                  if (widget.audio() != null) tr('OK — dźwięk'),
                                  tr('Wstecz — powrót'),
                                ].join(' · ')),
                      color: err != null ? k.danger : k.accent,
                      textColor: err != null ? k.danger : null,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
