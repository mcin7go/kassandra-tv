import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'camera_api.dart';

/// Receive-only WebRTC peer (audio). Real one: [WebRtcAudioPeer]; tests use a fake.
abstract class AudioPeer {
  Future<String> createOffer();
  Future<void> setAnswer(String sdp);
  Future<void> addRemoteCandidate(Map<String, dynamic> candidate);

  /// Local ICE candidates (`{candidate, sdpMid, sdpMLineIndex}`) to send to HA.
  Stream<Map<String, dynamic>> get localCandidates;
  Future<void> close();
}

/// Listening only: one recv-only audio transceiver, nothing is sent to the camera.
/// flutter_webrtc on Android plays remote audio tracks on the TV output by itself.
class WebRtcAudioPeer implements AudioPeer {
  static bool _initialized = false;

  /// Play as media (not a call), so the remote's volume keys control it like any TV sound.
  /// Must run before the first peer connection: the audio device is created once per app.
  static Future<void> _initOnce() async {
    if (_initialized || !Platform.isAndroid) return;
    _initialized = true;
    await rtc.WebRTC.initialize(
      options: {
        'androidAudioConfiguration': rtc.AndroidAudioConfiguration.media.toMap(),
        'bypassVoiceProcessing': true, // listening only: no echo cancelling / call processing
      },
    );
    await rtc.Helper.setAndroidAudioConfiguration(rtc.AndroidAudioConfiguration.media);
  }

  rtc.RTCPeerConnection? _pc;
  final _candidates = StreamController<Map<String, dynamic>>.broadcast();

  @override
  Stream<Map<String, dynamic>> get localCandidates => _candidates.stream;

  @override
  Future<String> createOffer() async {
    await _initOnce();
    final pc = await rtc.createPeerConnection({'sdpSemantics': 'unified-plan'});
    _pc = pc;
    pc.onIceCandidate = (c) {
      if (c.candidate == null || c.candidate!.isEmpty) return;
      _candidates.add({'candidate': c.candidate, 'sdpMid': c.sdpMid ?? '0', 'sdpMLineIndex': c.sdpMLineIndex ?? 0});
    };
    await pc.addTransceiver(
      kind: rtc.RTCRtpMediaType.RTCRtpMediaTypeAudio,
      init: rtc.RTCRtpTransceiverInit(direction: rtc.TransceiverDirection.RecvOnly),
    );
    final offer = await pc.createOffer();
    await pc.setLocalDescription(offer);
    return offer.sdp!;
  }

  @override
  Future<void> setAnswer(String sdp) async => _pc?.setRemoteDescription(rtc.RTCSessionDescription(sdp, 'answer'));

  @override
  Future<void> addRemoteCandidate(Map<String, dynamic> c) async => _pc?.addCandidate(
    rtc.RTCIceCandidate(
      c['candidate'] as String?,
      c['sdpMid'] as String? ?? '0',
      (c['sdpMLineIndex'] as num?)?.toInt() ?? 0,
    ),
  );

  @override
  Future<void> close() async {
    await _candidates.close();
    await _pc?.close();
    _pc = null;
  }
}

Future<StreamChannel<dynamic>> _connect(Uri uri) async {
  final c = WebSocketChannel.connect(uri);
  await c.ready.timeout(const Duration(seconds: 10));
  return c;
}

/// Camera sound through HA's WebRTC (`camera/webrtc/offer`, built-in go2rtc) — the same path the
/// HA dashboard uses. The HLS video has no audio track (camera sends G.711, HLS needs AAC).
/// The WebSocket stays open while listening: HA ends the session when it closes.
class CameraAudio {
  final HaConfig config;
  final WsConnect wsConnect;
  final AudioPeer Function() peerFactory;

  CameraAudio(this.config, {WsConnect? wsConnect, AudioPeer Function()? peerFactory})
    : wsConnect = wsConnect ?? _connect,
      peerFactory = peerFactory ?? WebRtcAudioPeer.new;

  AudioPeer? _peer;
  StreamChannel<dynamic>? _channel;
  StreamSubscription<dynamic>? _sub;
  StreamSubscription<Map<String, dynamic>>? _candSub;
  bool get active => _peer != null;

  /// Starts listening; completes when HA answered (sound follows within a second).
  Future<void> start(String entityId) async {
    await stop();
    final err = config.error;
    if (err != null) throw HaFailure(err);
    final ws = config.endpoint('/api/websocket');
    final channel = await wsConnect(ws.replace(scheme: ws.scheme == 'https' ? 'wss' : 'ws'));
    final peer = peerFactory();
    _channel = channel;
    _peer = peer;

    var nextId = 1;
    String? session;
    final pending = <Map<String, dynamic>>[];
    void send(Map<String, dynamic> m) => channel.sink.add(jsonEncode(m));
    void sendCandidate(Map<String, dynamic> c) => send({
      'id': ++nextId,
      'type': 'camera/webrtc/candidate',
      'entity_id': entityId,
      'session_id': session,
      'candidate': c,
    });

    final authed = Completer<void>();
    final answered = Completer<void>();
    // Errors can land on a completer nobody awaits yet (e.g. auth fails first).
    authed.future.ignore();
    answered.future.ignore();
    void fail(Object e) {
      if (!authed.isCompleted) authed.completeError(e);
      if (!answered.isCompleted) answered.completeError(e);
    }

    _sub = channel.stream.listen(
      (raw) async {
        final m = jsonDecode(raw is String ? raw : utf8.decode(raw as List<int>)) as Map<String, dynamic>;
        switch (m['type']) {
          case 'auth_required':
            send({'type': 'auth', 'access_token': config.token});
          case 'auth_ok':
            if (!authed.isCompleted) authed.complete();
          case 'auth_invalid':
            fail(HaFailure(tr('Brak autoryzacji HA.')));
          case 'result' when m['id'] == 1 && m['success'] != true:
            final e = m['error'];
            fail(HaFailure(tr('Dźwięk: {reason}', {'reason': e is Map ? e['message'] : tr('brak')})));
          case 'event' when m['id'] == 1:
            final ev = m['event'] as Map? ?? const {};
            switch (ev['type']) {
              case 'session':
                session = ev['session_id'] as String?;
                for (final c in pending) {
                  sendCandidate(c);
                }
                pending.clear();
              case 'answer':
                await peer.setAnswer(ev['answer'] as String);
                if (!answered.isCompleted) answered.complete();
              case 'candidate':
                final c = ev['candidate'];
                if (c is Map) await peer.addRemoteCandidate(Map<String, dynamic>.from(c));
                if (c is String) await peer.addRemoteCandidate({'candidate': c, 'sdpMid': '0', 'sdpMLineIndex': 0});
              case 'error':
                fail(HaFailure(tr('Dźwięk: {reason}', {'reason': ev['message'] ?? tr('błąd')})));
            }
        }
      },
      onError: fail,
      onDone: () => fail(HaFailure(tr('HA zamknęło połączenie.'))),
    );

    try {
      await authed.future.timeout(const Duration(seconds: 10));
      final offer = await peer.createOffer();
      _candSub = peer.localCandidates.listen((c) => session == null ? pending.add(c) : sendCandidate(c));
      send({'id': 1, 'type': 'camera/webrtc/offer', 'entity_id': entityId, 'offer': offer});
      await answered.future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      await stop();
      throw HaFailure(tr('Dźwięk: HA nie odpowiada.'));
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  Future<void> stop() async {
    final peer = _peer, channel = _channel;
    _peer = null;
    _channel = null;
    await _candSub?.cancel();
    _candSub = null;
    await _sub?.cancel();
    _sub = null;
    await peer?.close();
    await channel?.sink.close();
  }
}
