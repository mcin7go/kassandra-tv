import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kassandra_android_tv/features/cameras/camera_api.dart';
import 'package:kassandra_android_tv/features/cameras/camera_audio.dart';
import 'package:kassandra_android_tv/features/cameras/cameras_page.dart';
import 'package:kassandra_android_tv/shared/shared.dart';
import 'package:kassandra_android_tv/tv_shell/tv_canvas.dart';
import 'package:stream_channel/stream_channel.dart';

const _cfg = HaConfig('http://192.168.1.10:8123', 'secret-token');

/// 32×36 JPEG: two stacked halves like the iCSee dual-lens frame (2304×2592).
final _dualJpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAA0JCgsKCA0LCgsODg0PEyAVExISEyccHhcgLikxMC4pLSwzOko+MzZGNywtQFdBRkxOUlNSMj5aYVpQYEpRUk//2wBDAQ4ODhMREyYVFSZPNS01T09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0//wAARCAAkACADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwDJooor6I+ZCiiigC15Sf3f1o8pP7v60+ivkvrNb+d/ezeyGeUn939aPKT+7+tPoo+s1v5397CyCiiisRhRRRQB/9k=',
);

HaEntity _e(String id, String state, [Map<String, dynamic> attrs = const {}, String? changed]) => HaEntity({
  'entity_id': id,
  'state': state,
  'attributes': attrs,
  'last_changed': ?changed,
  'last_updated': ?changed,
});

HaReader _reader(List<HaEntity> list) {
  final ha = HaReader(_cfg);
  ha.fresh = true;
  ha.entities = {for (final x in list) x.id: x};
  return ha;
}

final _home = [
  _e('camera.nvt_mainstream', 'idle', {'friendly_name': 'NVT mainStream', 'supported_features': 2}),
  _e('camera.garaz_substream', 'idle', {'friendly_name': 'Garaż subStream', 'supported_features': 0}),
  _e('camera.stara', 'unavailable', {'friendly_name': 'Stara'}),
  _e('binary_sensor.nvt_motion_alarm', 'off'),
  _e('binary_sensor.nvt_cell_motion_detection', 'off'),
  _e('binary_sensor.nvt_tamper', 'off'),
  _e('binary_sensor.czujnik_ruchu_sien', 'on'),
];

void main() {
  group('camera discovery', () {
    test('lists HA cameras, skips unavailable, names and motion sensors', () {
      final ha = _reader(_home);
      addTearDown(ha.dispose);
      final cams = camerasIn(ha);
      expect(cams.map((c) => c.id), ['camera.garaz_substream', 'camera.nvt_mainstream']);
      expect(cams.map((c) => c.name), ['Garaż', 'Przed domem']);
      expect(cams.map((c) => c.canStream), [false, true]);
      expect(cams[1].motion, ['binary_sensor.nvt_cell_motion_detection', 'binary_sensor.nvt_motion_alarm']);
      expect(cams[0].motion, isEmpty);
      expect(camerasIn(null), isEmpty);
    });

    test('jpegSize reads the header; dual lens = two stacked 16:9 halves', () {
      expect(jpegSize(_dualJpeg), const Size(32, 36));
      expect(jpegSize(Uint8List.fromList([1, 2, 3])), isNull);
      expect(isDualLens(const Size(2304, 2592)), isTrue);
      expect(isDualLens(const Size(1920, 1080)), isFalse);
      expect(isDualLens(null), isFalse);
    });
  });

  group('HaCameraApi', () {
    test('snapshot: GET camera_proxy with token; HA errors in Polish', () async {
      final seen = <http.Request>[];
      var status = 200;
      final api = HaCameraApi(
        _cfg,
        clientFactory: () => MockClient((r) async {
          seen.add(r);
          return http.Response.bytes(_dualJpeg, status, headers: {'content-type': 'image/jpeg'});
        }),
      );
      expect(await api.snapshot('camera.nvt_mainstream'), _dualJpeg);
      expect(seen.single.method, 'GET');
      expect(seen.single.url.toString(), 'http://192.168.1.10:8123/api/camera_proxy/camera.nvt_mainstream');
      expect(seen.single.headers['Authorization'], 'Bearer secret-token');
      status = 401;
      await expectLater(
        api.snapshot('camera.x'),
        throwsA(isA<HaFailure>().having((e) => e.message, 'm', 'Brak autoryzacji HA.')),
      );
      status = 500;
      await expectLater(
        api.snapshot('camera.x'),
        throwsA(isA<HaFailure>().having((e) => e.message, 'm', 'Kamera: HA HTTP 500.')),
      );
    });

    /// Fake HA websocket: [script] answers each client message.
    (HaCameraApi, List<Map<String, dynamic>>, List<Uri>) fakeWs(
      List<Object?> Function(Map<String, dynamic> msg) script,
    ) {
      final sent = <Map<String, dynamic>>[];
      final uris = <Uri>[];
      final api = HaCameraApi(
        _cfg,
        wsConnect: (uri) async {
          uris.add(uri);
          final c = StreamChannelController<dynamic>();
          c.foreign.sink; // client side
          c.local.sink.add(jsonEncode({'type': 'auth_required', 'ha_version': '2026.11'}));
          c.local.stream.listen((raw) {
            final m = jsonDecode(raw as String) as Map<String, dynamic>;
            sent.add(m);
            for (final reply in script(m)) {
              c.local.sink.add(jsonEncode(reply));
            }
          });
          return c.foreign;
        },
      );
      return (api, sent, uris);
    }

    test('liveUrl: authenticates, asks camera/stream, returns the HLS URL', () async {
      final (api, sent, uris) = fakeWs(
        (m) => switch (m['type']) {
          'auth' => [
            {'type': 'auth_ok'},
          ],
          'camera/stream' => [
            {'id': 99, 'type': 'event'},
            {
              'id': m['id'],
              'type': 'result',
              'success': true,
              'result': {'url': '/api/hls/abc123/master_playlist.m3u8'},
            },
          ],
          _ => [],
        },
      );
      final url = await api.liveUrl('camera.nvt_mainstream');
      expect(url.toString(), 'http://192.168.1.10:8123/api/hls/abc123/master_playlist.m3u8');
      expect(uris.single.toString(), 'ws://192.168.1.10:8123/api/websocket');
      expect(sent[0], {'type': 'auth', 'access_token': 'secret-token'});
      expect(sent[1], {'id': 1, 'type': 'camera/stream', 'entity_id': 'camera.nvt_mainstream'});
    });

    test('liveUrl: bad token or camera error → HaFailure', () async {
      final (bad, _, _) = fakeWs(
        (m) => [
          {'type': 'auth_invalid', 'message': 'Invalid access token'},
        ],
      );
      await expectLater(
        bad.liveUrl('camera.x'),
        throwsA(isA<HaFailure>().having((e) => e.message, 'm', 'Brak autoryzacji HA.')),
      );

      final (noStream, _, _) = fakeWs(
        (m) => m['type'] == 'auth'
            ? [
                {'type': 'auth_ok'},
              ]
            : [
                {
                  'id': 1,
                  'type': 'result',
                  'success': false,
                  'error': {'code': 'start_stream_failed', 'message': 'Stream not available'},
                },
              ],
      );
      await expectLater(
        noStream.liveUrl('camera.x'),
        throwsA(isA<HaFailure>().having((e) => e.message, 'm', 'Kamera: Stream not available')),
      );
    });
  });

  group('CamerasPage', () {
    Future<(List<http.Request>, HaReader)> pump(WidgetTester tester, List<HaEntity> entities) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ha = _reader(entities);
      addTearDown(ha.dispose);
      final seen = <http.Request>[];
      final api = HaCameraApi(
        _cfg,
        clientFactory: () => MockClient((r) async {
          seen.add(r);
          return http.Response.bytes(_dualJpeg, 200);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: kassandraTvTheme(),
          builder: (context, child) => TvCanvas(child: child!),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(80, 136, 80, 92),
              child: CamerasPage(ha: ha, api: api, live: false, clock: () => DateTime(2026, 11, 22, 12, 30, 5)),
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      return (seen, ha);
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox()); // cancels the snapshot timer
    }

    testWidgets('dual-lens camera: both lenses, switch to one, motion and snapshot time', (tester) async {
      final (seen, _) = await pump(tester, [
        _e('camera.nvt_mainstream', 'idle', {'friendly_name': 'NVT mainStream', 'supported_features': 2}),
        _e('binary_sensor.nvt_motion_alarm', 'off', {}, '2026-11-22T12:25:00'),
      ]);
      expect(seen.first.url.path, '/api/camera_proxy/camera.nvt_mainstream');
      expect(find.text('Przed domem'), findsOneWidget);
      expect(find.text('Oba obiektywy'), findsOneWidget);
      expect(find.text('Bliżej'), findsNWidgets(2)); // pill + lens label
      expect(find.text('Szeroko'), findsNWidgets(2));
      expect(find.byType(Image), findsNWidgets(2));
      expect(find.text('zdjęcie 12:30:05'), findsOneWidget);
      expect(find.text('Ostatni ruch: 5 min temu'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Szeroko').first);
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Bliżej'), findsOneWidget); // pill only
      await finish(tester);
    });

    testWidgets('motion now is highlighted; snapshots keep refreshing', (tester) async {
      final (seen, _) = await pump(tester, [
        _e('camera.nvt_mainstream', 'idle', {'friendly_name': 'NVT mainStream', 'supported_features': 2}),
        _e('binary_sensor.nvt_motion_alarm', 'on'),
      ]);
      expect(find.text('Ruch teraz'), findsOneWidget);
      final before = seen.length;
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(seen.length, greaterThan(before));
      await finish(tester);
    });

    testWidgets('no cameras in HA → message, no requests', (tester) async {
      final (seen, _) = await pump(tester, [_e('light.salon', 'on')]);
      expect(find.text('Brak kamer w Home Assistant'), findsOneWidget);
      expect(seen, isEmpty);
      await finish(tester);
    });
  });

  group('PTZ', () {
    test('each arrow is one ONVIF ContinuousMove on the camera', () async {
      final seen = <http.Request>[];
      final api = HaCameraApi(
        _cfg,
        clientFactory: () => MockClient((r) async {
          seen.add(r);
          return http.Response('[]', 200);
        }),
      );
      for (final m in PtzMove.values) {
        await api.ptz('camera.nvt_mainstream', m);
      }
      expect(seen.map((r) => r.url.path).toSet(), {'/api/services/onvif/ptz'});
      expect(seen.first.headers['Authorization'], 'Bearer secret-token');
      final bodies = [for (final r in seen) jsonDecode(r.body) as Map];
      // This camera's pan is mirrored: ◀ must send RIGHT so the picture turns left. Tilt is not.
      expect(bodies.map((b) => b['pan'] ?? b['tilt']), ['RIGHT', 'LEFT', 'UP', 'DOWN']);
      for (final b in bodies) {
        expect(b['entity_id'], 'camera.nvt_mainstream');
        expect(b['move_mode'], 'ContinuousMove'); // RelativeMove gives HTTP 500 on this camera
        expect(b['continuous_duration'], 0.5);
      }
    });

    test('a camera without mirroring gets the arrow as is', () async {
      final seen = <String>[];
      final api = HaCameraApi(
        _cfg,
        clientFactory: () => MockClient((r) async {
          seen.add((jsonDecode(r.body) as Map)['pan'] as String);
          return http.Response('[]', 200);
        }),
      );
      await api.ptz('camera.inna', PtzMove.left);
      expect(seen, ['LEFT']);
    });

    test('only the configured camera and lens can turn', () {
      final ha = _reader(_home);
      addTearDown(ha.dispose);
      final cams = {for (final c in camerasIn(ha)) c.id: c};
      expect(cams['camera.nvt_mainstream']!.ptz, PtzLens.bottom);
      expect(cams['camera.garaz_substream']!.ptz, isNull);
    });

    testWidgets('OK opens full screen; arrows turn there; Back returns to the grid', (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ha = _reader([
        _e('camera.nvt_mainstream', 'idle', {'friendly_name': 'NVT mainStream', 'supported_features': 2}),
      ]);
      addTearDown(ha.dispose);
      final moves = <Map>[];
      var ptzStatus = 200;
      final api = HaCameraApi(
        _cfg,
        clientFactory: () => MockClient((r) async {
          if (r.url.path == '/api/services/onvif/ptz') {
            moves.add(jsonDecode(r.body) as Map);
            await Future<void>.delayed(const Duration(milliseconds: 200));
            return http.Response('[]', ptzStatus);
          }
          return http.Response.bytes(_dualJpeg, 200);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: kassandraTvTheme(),
          builder: (context, child) => TvCanvas(child: child!),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(80, 136, 80, 92),
              child: CamerasPage(ha: ha, api: api, live: false),
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();

      // Grid: both lenses are tiles; only the wide (lower) one can turn.
      expect(find.byType(CameraTile), findsNWidgets(2));
      expect(find.text('OK — pełny ekran i obracanie'), findsOneWidget);

      // In the grid the arrows only move focus (buttons ↔ tiles) — nothing goes to the camera.
      for (final key in [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp]) {
        await tester.sendKeyEvent(key);
        await tester.pump();
      }
      expect(moves, isEmpty);
      expect(find.byType(CameraFullscreen), findsNothing);

      // OK (here: tap = OK) on the wide lens → full screen with steering.
      await tester.tap(find.byType(CameraTile).last);
      await tester.pumpAndSettle();
      expect(find.byType(CameraFullscreen), findsOneWidget);
      expect(find.text('Przed domem · Szeroko'), findsOneWidget);
      expect(find.text('◀ ▶ ▲ ▼ obracaj · OK — dźwięk · Wstecz — powrót'), findsOneWidget);

      await tester.runAsync(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowLeft); // still turning → dropped
        await Future<void>.delayed(const Duration(milliseconds: 400));
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      expect(moves.map((b) => b['pan'] ?? b['tilt']), ['RIGHT', 'UP']); // ◀ → RIGHT (mirrored pan)

      ptzStatus = 500;
      await tester.runAsync(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      expect(find.text('Obrót: HA HTTP 500.'), findsOneWidget);

      // Back leaves the full screen only.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(CameraFullscreen), findsNothing);
      expect(find.byType(CameraTile), findsNWidgets(2));

      // The fixed lens opens full screen too, but arrows do not turn anything.
      moves.clear();
      await tester.tap(find.byType(CameraTile).first);
      await tester.pumpAndSettle();
      expect(find.text('Przed domem · Bliżej'), findsOneWidget);
      expect(find.text('OK — dźwięk · Wstecz — powrót'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(moves, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(CameraFullscreen), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Camera sound (listen only)', () {
    test('WebRTC through HA: auth, recv-only offer, answer, candidates both ways', () async {
      final ha = _FakeHaWs();
      final peer = _FakePeer();
      final audio = CameraAudio(_cfg, wsConnect: ha.connect, peerFactory: () => peer);
      await audio.start('camera.nvt_mainstream');
      expect(audio.active, isTrue);
      expect(ha.sent[0], {'type': 'auth', 'access_token': 'secret-token'});
      final offer = ha.sent[1];
      expect(offer['type'], 'camera/webrtc/offer');
      expect(offer['entity_id'], 'camera.nvt_mainstream');
      expect(offer['offer'], 'v=0 recvonly-audio');
      expect(peer.answer, 'v=0 answer');
      await Future<void>.delayed(Duration.zero);
      // The local candidate goes to HA with the session id HA gave us.
      expect(ha.sent.where((m) => m['type'] == 'camera/webrtc/candidate').single['session_id'], 'S1');
      expect(peer.remote.single['candidate'], 'candidate:1 1 udp 1 192.168.1.10 40000 typ host');

      await audio.stop();
      expect(peer.closed, isTrue);
      expect(ha.closed, isTrue);
      expect(audio.active, isFalse);
    });

    test('nothing is ever sent to the camera: the offer is receive-only audio', () async {
      // The real peer adds exactly one RecvOnly audio transceiver (see WebRtcAudioPeer);
      // here: no microphone / send path exists in the API at all.
      final ha = _FakeHaWs();
      final audio = CameraAudio(_cfg, wsConnect: ha.connect, peerFactory: _FakePeer.new);
      await audio.start('camera.nvt_mainstream');
      await Future<void>.delayed(Duration.zero);
      expect(
        ha.sent.map((m) => m['type']),
        everyElement(isIn(['auth', 'camera/webrtc/offer', 'camera/webrtc/candidate'])),
      );
      await audio.stop();
    });

    test('bad token or HA error → HaFailure, connection closed', () async {
      final bad = _FakeHaWs(authOk: false);
      final peer = _FakePeer();
      await expectLater(
        CameraAudio(_cfg, wsConnect: bad.connect, peerFactory: () => peer).start('camera.x'),
        throwsA(isA<HaFailure>().having((e) => e.message, 'm', 'Brak autoryzacji HA.')),
      );
      expect(bad.closed, isTrue);

      final err = _FakeHaWs(offerError: 'Camera does not support WebRTC');
      await expectLater(
        CameraAudio(_cfg, wsConnect: err.connect, peerFactory: _FakePeer.new).start('camera.x'),
        throwsA(isA<HaFailure>().having((e) => e.message, 'm', 'Dźwięk: Camera does not support WebRTC')),
      );
    });

    testWidgets('Dźwięk button: off by default, OK turns it on and off; full screen OK too', (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final ha = _reader([
        _e('camera.nvt_mainstream', 'idle', {'friendly_name': 'NVT mainStream', 'supported_features': 2}),
      ]);
      addTearDown(ha.dispose);
      final ws = _FakeHaWs();
      final peers = <_FakePeer>[];
      final audio = CameraAudio(_cfg, wsConnect: ws.connect, peerFactory: () => (peers..add(_FakePeer())).last);
      final api = HaCameraApi(_cfg, clientFactory: () => MockClient((r) async => http.Response.bytes(_dualJpeg, 200)));
      await tester.pumpWidget(
        MaterialApp(
          theme: kassandraTvTheme(),
          builder: (context, child) => TvCanvas(child: child!),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.fromLTRB(80, 136, 80, 92),
              child: CamerasPage(ha: ha, api: api, audio: audio, live: false),
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(find.text('Dźwięk: wył.'), findsOneWidget);
      expect(peers, isEmpty);

      await tester.tap(find.text('Dźwięk: wył.'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      expect(find.text('Dźwięk: wł.'), findsOneWidget);
      expect(peers, hasLength(1));

      // Full screen: OK turns it off.
      await tester.tap(find.byType(CameraTile).last);
      await tester.pumpAndSettle();
      expect(find.text('Dźwięk: wł.'), findsWidgets);
      await tester.runAsync(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(peers.single.closed, isTrue);
      expect(find.text('Dźwięk: wył.'), findsWidgets);

      // Leaving the tab stops the sound.
      await tester.runAsync(() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump();
      expect(peers, hasLength(2));
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      expect(peers.last.closed, isTrue);
    });
  });
}

/// HA WebSocket that answers a WebRTC offer like HA 2026.11 (session, answer, candidate).
class _FakeHaWs {
  final bool authOk;
  final String? offerError;
  _FakeHaWs({this.authOk = true, this.offerError});
  final sent = <Map<String, dynamic>>[];
  bool closed = false;

  Future<StreamChannel<dynamic>> connect(Uri uri) async {
    final c = StreamChannelController<dynamic>();
    closed = false;
    c.local.sink.add(jsonEncode({'type': 'auth_required'}));
    c.local.stream.listen((raw) {
      final m = jsonDecode(raw as String) as Map<String, dynamic>;
      sent.add(m);
      void reply(Map<String, dynamic> r) => c.local.sink.add(jsonEncode(r));
      switch (m['type']) {
        case 'auth':
          reply(authOk ? {'type': 'auth_ok'} : {'type': 'auth_invalid', 'message': 'bad'});
        case 'camera/webrtc/offer':
          if (offerError != null) {
            reply({
              'id': m['id'],
              'type': 'result',
              'success': false,
              'error': {'code': 'x', 'message': offerError},
            });
            return;
          }
          reply({'id': m['id'], 'type': 'result', 'success': true, 'result': null});
          reply({
            'id': m['id'],
            'type': 'event',
            'event': {'type': 'session', 'session_id': 'S1'},
          });
          reply({
            'id': m['id'],
            'type': 'event',
            'event': {'type': 'answer', 'answer': 'v=0 answer'},
          });
          reply({
            'id': m['id'],
            'type': 'event',
            'event': {
              'type': 'candidate',
              'candidate': {'candidate': 'candidate:1 1 udp 1 192.168.1.10 40000 typ host', 'sdpMLineIndex': 0},
            },
          });
      }
    }, onDone: () => closed = true);
    return c.foreign;
  }
}

class _FakePeer implements AudioPeer {
  final _cands = StreamController<Map<String, dynamic>>.broadcast();
  String? answer;
  final remote = <Map<String, dynamic>>[];
  bool closed = false;

  @override
  Stream<Map<String, dynamic>> get localCandidates => _cands.stream;

  @override
  Future<String> createOffer() async {
    // Found before HA sends the session id → must be queued.
    Future<void>.delayed(Duration.zero, () {
      if (!_cands.isClosed) {
        _cands.add({'candidate': 'candidate:9 1 udp 1 192.168.1.30 50000 typ host', 'sdpMid': '0', 'sdpMLineIndex': 0});
      }
    });
    return 'v=0 recvonly-audio';
  }

  @override
  Future<void> setAnswer(String sdp) async => answer = sdp;

  @override
  Future<void> addRemoteCandidate(Map<String, dynamic> c) async => remote.add(c);

  @override
  Future<void> close() async {
    closed = true;
    await _cands.close();
  }
}
